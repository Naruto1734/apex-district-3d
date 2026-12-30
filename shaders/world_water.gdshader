shader_type spatial;
// Mobile water: scrolling wave bands + Fresnel sky tint, opaque so it needs no
// transparency sorting. When planar reflection is enabled (desktop, tier
// dependent) the scene reflection texture replaces part of the sky tint.
// Extras: gentle vertex swell displacement and an analytic ripple simulation
// (rain drop rings plus drifting ambient rings) that perturbs the surface
// normal and reflection distortion.

uniform vec3 deep_color : source_color = vec3(0.045, 0.16, 0.24);
uniform vec3 shallow_color : source_color = vec3(0.10, 0.30, 0.38);
uniform vec3 sky_color : source_color = vec3(0.50, 0.66, 0.82);
uniform float wave_scale = 0.045;
uniform float wave_speed = 0.6;
uniform float swell_height = 0.22;
uniform float ripple_strength = 1.0;
uniform float rain_ripples = 0.0;
uniform sampler2D reflection_tex : filter_linear, repeat_disable;
uniform float reflection_enabled = 0.0;
uniform float reflection_strength = 0.95;
uniform float reflection_distort = 0.0045;

varying vec3 world_pos;

float wave_value(vec2 p, float t) {
	return sin(p.x * 1.3 + t) * 0.45
		+ sin(p.y * 1.7 - t * 0.8) * 0.35
		+ sin((p.x + p.y) * 0.9 + t * 0.6) * 0.25
		+ sin((p.x - p.y * 0.6) * 2.6 - t * 1.3) * 0.12;
}

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

// Expanding rings in world space. A 3x3 cell neighbourhood around each point
// holds one ring per cell; each ring grows and fades over its own phase. Rain
// fills many more cells with short-lived drops.
float ripple_rings(vec2 xz, float t, float rain) {
	float total = 0.0;
	float cell = mix(2.2, 0.95, clamp(rain, 0.0, 1.0));
	vec2 g = xz / cell;
	vec2 base = floor(g);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 c = base + vec2(float(i), float(j));
			float h = hash21(c);
			// Rain activates most cells; wind ripples use sparse cells.
			float gate = mix(step(0.80, h), step(0.08, h), clamp(rain, 0.0, 1.0));
			if (gate < 0.5) {
				continue;
			}
			vec2 center = (c + vec2(hash21(c + 11.3), hash21(c + 27.1))) * cell;
			float phase = fract(t * mix(0.22, 0.62, rain) + h * 7.0);
			float radius = mix(0.12, 0.85, phase) * cell;
			float d = length(xz - center);
			float ring = exp(-pow((d - radius) / (0.085 * cell), 2.0));
			total += ring * (1.0 - phase) * (1.0 - phase);
		}
	}
	return total;
}

void vertex() {
	vec2 p = VERTEX.xz * wave_scale;
	float t = TIME * wave_speed;
	float swell = sin(p.x * 0.42 + t * 0.45) * 0.6 + sin(p.y * 0.36 - t * 0.32) * 0.4;
	// PlaneMesh is a flat grid in the XZ plane; displace along local Y.
	VERTEX.y += swell * swell_height;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz * wave_scale;
	float t = TIME * wave_speed;
	float w = wave_value(p, t);
	float ripple = 0.0;
	if (ripple_strength > 0.001) {
		ripple = ripple_rings(world_pos.xz, TIME, rain_ripples) * ripple_strength;
		w += ripple * 0.30;
	}
	vec3 flat_n = normalize(NORMAL);
	float ndv = clamp(dot(normalize(VIEW), flat_n), 0.0, 1.0);
	float fres = pow(1.0 - ndv, 3.0);
	vec3 col = mix(shallow_color, deep_color, clamp(0.55 + w * 0.35, 0.0, 1.0));
	col = mix(col, sky_color, clamp(fres * 0.75, 0.0, 1.0));
	// Bright sparkle lines along wave crests and ripple rings.
	col += sky_color * smoothstep(0.62, 0.95, w) * (0.35 + 0.65 * fres);
	col += vec3(0.75, 0.86, 0.95) * smoothstep(0.55, 0.95, ripple) * 0.045;
	if (reflection_enabled > 0.5) {
		vec2 ruv = SCREEN_UV + vec2(w * reflection_distort, (w * 0.6 + 0.2) * reflection_distort + ripple * 0.0022);
		// The mirror camera stays upright, so the reflected image is flipped in V.
		ruv.y = 1.0 - ruv.y;
		ruv = clamp(ruv, vec2(0.002), vec2(0.998));
		vec3 refl = texture(reflection_tex, ruv).rgb;
		float amount = clamp(0.08 + fres * reflection_strength, 0.0, 0.80);
		col = mix(col, refl, amount);
	}
	ALBEDO = col;
	ROUGHNESS = 0.10 + 0.06 * w - ripple * 0.03;
	METALLIC = 0.15;
	SPECULAR = 0.7;
}
