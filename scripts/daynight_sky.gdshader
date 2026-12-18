shader_type sky;
// Lightweight day-night sky: gradient, glowing sun disc, moon and faint stars.
// No textures and no extra passes, so it stays cheap in the Compatibility
// renderer on Android and iOS.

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

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float h = clamp(dir.y, -1.0, 1.0);
	vec3 col = mix(horizon_color, top_color, pow(clamp(h, 0.0, 1.0), 0.55));
	if (h < 0.0) {
		col = mix(horizon_color, ground_color, clamp(-h * 4.0, 0.0, 1.0));
	}

	// Warm glow at the horizon toward the sun.
	vec3 sd = normalize(sun_dir);
	float sdot = max(dot(dir, sd), 0.0);
	col += sunset_color * horizon_glow * pow(1.0 - abs(h), 6.0) * (0.30 + 0.70 * pow(sdot, 3.0));

	// Sun disc and soft halo.
	float sun_disc = smoothstep(0.9992, 0.9997, sdot);
	col += sun_color * sun_strength * (sun_disc * 2.6 + pow(sdot, 64.0) * 0.35 + pow(sdot, 8.0) * 0.10);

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
