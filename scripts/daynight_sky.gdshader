shader_type sky;
// Day-night sky: day HDRI and night HDRI panoramas blended with the time of
// day, a procedural cloud layer (two parallax heights, sun-lit, drifting), a
// Rayleigh/Mie-style atmospheric scattering term, sun disc, moon and stars.
// The HDRI textures are optional: hdri_strength stays 0 without them.

uniform sampler2D hdri_sky : filter_linear, repeat_enable;
uniform sampler2D hdri_night_sky : filter_linear, repeat_enable;
uniform float hdri_strength = 0.0;
uniform float hdri_night_strength = 0.0;
uniform float hdri_rotation = 0.0;
uniform vec3 top_color : source_color = vec3(0.16, 0.40, 0.76);
uniform vec3 horizon_color : source_color = vec3(0.70, 0.80, 0.90);
uniform vec3 ground_color : source_color = vec3(0.07, 0.07, 0.09);
uniform vec3 sun_dir = vec3(0.3, 0.8, 0.3);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.85);
uniform vec3 moon_dir = vec3(-0.3, 0.7, -0.2);
uniform vec3 sunset_color : source_color = vec3(1.0, 0.45, 0.15);
uniform float sun_strength = 1.0;
uniform float moon_strength = 0.0;
uniform float star_strength = 0.0;
uniform float horizon_glow = 0.0;
uniform float cloud_strength = 0.0;
uniform float cloud_cover = 0.46;
uniform float cloud_speed = 1.0;
uniform float atmosphere_strength = 0.8;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float hash2(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash2(i);
	float b = hash2(i + vec2(1.0, 0.0));
	float c = hash2(i + vec2(0.0, 1.0));
	float d = hash2(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Small fbm used for the cloud sheet. Three octaves keeps the sky cheap.
float cloud_fbm(vec2 p) {
	float v = 0.0;
	v += vnoise(p) * 0.55;
	v += vnoise(p * 2.07 + vec2(17.3, 4.1)) * 0.28;
	v += vnoise(p * 4.11 + vec2(3.7, 21.9)) * 0.17;
	return v;
}

vec2 equirect_uv(vec3 dir, float rotation) {
	vec3 rdir = vec3(
		cos(rotation) * dir.x - sin(rotation) * dir.z,
		dir.y,
		sin(rotation) * dir.x + cos(rotation) * dir.z
	);
	float ang = atan(rdir.x, -rdir.z);
	return vec2(ang / TAU + 0.5, acos(clamp(rdir.y, -1.0, 1.0)) / PI);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float h = clamp(dir.y, -1.0, 1.0);
	vec3 col = mix(horizon_color, top_color, pow(clamp(h, 0.0, 1.0), 0.55));
	if (h < 0.0) {
		col = mix(horizon_color, ground_color, clamp(-h * 4.0, 0.0, 1.0));
	}

	// Day HDRI in daylight, night HDRI after dusk. Both fade at the horizon
	// into the ground colour so the sea line stays clean.
	float day = 1.0 - smoothstep(0.02, 0.55, moon_strength);
	float night = smoothstep(0.35, 0.92, moon_strength);
	float day_mix = clamp(hdri_strength * day, 0.0, 1.0);
	float night_mix = clamp(hdri_night_strength * night, 0.0, 1.0);
	if (day_mix > 0.001 && h > -0.015) {
		vec2 uv = equirect_uv(dir, hdri_rotation);
		vec3 hdri = texture(hdri_sky, uv).rgb;
		// Pull the HDRI toward the current time-of-day keys so sunset/dusk
		// keep the warm horizon and cool zenith of the keyframes.
		vec3 tint = mix(vec3(1.0), top_color * 1.8 + horizon_color * 0.35, 0.18);
		hdri *= tint;
		float band = smoothstep(-0.015, 0.075, h);
		col = mix(col, hdri, day_mix * band);
	}
	if (night_mix > 0.001 && h > -0.015) {
		vec2 nuv = equirect_uv(dir, hdri_rotation);
		vec3 nhdri = texture(hdri_night_sky, nuv).rgb * vec3(0.85, 0.92, 1.12);
		float nband = smoothstep(-0.015, 0.06, h);
		col = mix(col, nhdri, night_mix * nband);
		// Faint blue city skyglow: keeps the night readable and gives the
		// image-based lighting a usable cool ambient colour.
		float skyglow = 0.28 + 0.72 * pow(1.0 - clamp(h, 0.0, 1.0), 1.8);
		col += vec3(0.12, 0.17, 0.30) * night * skyglow;
	}

	// Volumetric-style cloud deck: two projected cloud heights (lower puffs
	// and higher wisps), domain-warped with a Perlin-style value noise fbm,
	// drifting with time and lit from the sun side.
	float cloud_alpha = 0.0;
	vec3 cloud_col = vec3(0.0);
	if (cloud_strength > 0.001 && h > 0.015) {
		vec2 wind = vec2(0.0075, 0.0030) * TIME * cloud_speed;
		// Project the view ray onto a cloud plane; the perspective stretch
		// makes the sheet look like a thick layer rather than a flat sticker.
		vec2 p = dir.xz / (h + 0.16);
		vec2 warp = vec2(
			cloud_fbm(p * 0.65 + wind * 0.5 + vec2(2.1, 7.3)),
			cloud_fbm(p * 0.65 + wind * 0.5 + vec2(9.4, 1.8))
		) - 0.5;
		float n_low = cloud_fbm(p * 1.15 + wind + warp * 1.7);
		float n_high = cloud_fbm(p * 2.30 + wind * 1.6 + warp * 1.1 + vec2(5.2, 3.6));
		float dens = n_low * 0.72 + n_high * 0.28;
		float edge = 1.0 - cloud_cover;
		float mask = smoothstep(edge, edge + 0.24, dens);
		// Soft cloud underside / height shading.
		float lit = smoothstep(edge + 0.03, edge + 0.30, dens);
		float sun_side = 0.5 + 0.5 * dot(normalize(vec3(dir.x, 0.35, dir.z)), normalize(sun_dir));
		vec3 day_cloud = mix(vec3(0.50, 0.57, 0.68), vec3(1.02, 1.03, 1.06), clamp(lit * 0.75 + sun_side * 0.35, 0.0, 1.0));
		vec3 night_cloud = vec3(0.045, 0.055, 0.085);
		vec3 cc = mix(night_cloud, day_cloud, day);
		// Warm rim near the horizon at sunset / sunrise.
		cc = mix(cc, sunset_color * 1.15, horizon_glow * (1.0 - smoothstep(0.0, 0.42, h)) * 0.55);
		float fade = smoothstep(0.015, 0.19, h);
		cloud_alpha = clamp(mask * cloud_strength * fade, 0.0, 1.0);
		cloud_col = cc;
		col = mix(col, cc, cloud_alpha);
	}

	// Analytical atmospheric scattering: Rayleigh blue haze toward the horizon
	// plus a forward Mie halo around the sun. Sun angle changes the warmth.
	vec3 sd = normalize(sun_dir);
	float sdot = max(dot(dir, sd), 0.0);
	if (atmosphere_strength > 0.001) {
		float sun_alt = clamp(sd.y, 0.0, 1.0);
		float ray = pow(1.0 - clamp(h, 0.0, 1.0), 3.5);
		float mie = pow(sdot, 16.0);
		vec3 ray_col = mix(vec3(0.34, 0.56, 1.0), vec3(1.0, 0.66, 0.38), clamp(horizon_glow * 0.8 + (1.0 - sun_alt) * 0.35, 0.0, 1.0));
		vec3 sc = ray_col * (ray * 0.13 * (0.55 + 0.45 * sun_alt) + mie * 0.09 * (1.0 - sun_alt * 0.4));
		col += sc * atmosphere_strength * mix(1.0, 0.35, night);
	}

	// Warm glow at the horizon toward the sun.
	col += sunset_color * horizon_glow * pow(1.0 - abs(h), 6.0) * (0.22 + 0.55 * pow(sdot, 3.0));

	// Sun disc and soft halo.
	float sun_disc = smoothstep(0.9992, 0.9997, sdot);
	col += sun_color * sun_strength * (sun_disc * 2.2 + pow(sdot, 96.0) * 0.22 + pow(sdot, 8.0) * 0.05);

	// Moon disc with faint mottling and a cool halo.
	vec3 md = normalize(moon_dir);
	float mdot = max(dot(dir, md), 0.0);
	float moon_disc = smoothstep(0.9990, 0.9996, mdot);
	float mottle = 0.84 + 0.16 * sin(dir.x * 240.0) * sin(dir.y * 190.0);
	col += vec3(0.86, 0.90, 1.0) * moon_strength * (moon_disc * 1.25 * mottle + pow(mdot, 48.0) * 0.10);

	// Subtle stars high in the night sky.
	if (star_strength > 0.001 && h > 0.0) {
		vec3 cell = floor(dir * 230.0);
		float s = hash3(cell);
		float star = step(0.9965, s) * ((s - 0.9965) / 0.0035);
		col += vec3(0.90, 0.94, 1.0) * star * star_strength * smoothstep(0.0, 0.25, h);
	}

	COLOR = col;
}
