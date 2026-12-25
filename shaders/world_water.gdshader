shader_type spatial;
// Simple mobile water: scrolling wave bands + Fresnel sky tint, opaque so it
// needs no transparency sorting.

uniform vec3 deep_color : source_color = vec3(0.045, 0.16, 0.24);
uniform vec3 shallow_color : source_color = vec3(0.10, 0.30, 0.38);
uniform vec3 sky_color : source_color = vec3(0.62, 0.76, 0.88);
uniform float wave_scale = 0.045;
uniform float wave_speed = 0.6;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz * wave_scale;
	float t = TIME * wave_speed;
	float w = sin(p.x * 1.3 + t) * 0.45
		+ sin(p.y * 1.7 - t * 0.8) * 0.35
		+ sin((p.x + p.y) * 0.9 + t * 0.6) * 0.25
		+ sin((p.x - p.y * 0.6) * 2.6 - t * 1.3) * 0.12;
	vec3 flat_n = normalize(NORMAL);
	float ndv = clamp(dot(normalize(VIEW), flat_n), 0.0, 1.0);
	float fres = pow(1.0 - ndv, 3.0);
	vec3 col = mix(shallow_color, deep_color, clamp(0.55 + w * 0.35, 0.0, 1.0));
	col = mix(col, sky_color, clamp(fres * 0.75, 0.0, 1.0));
	// Bright sparkle lines along wave crests, strongest on the near-horizontal.
	col += sky_color * smoothstep(0.62, 0.95, w) * (0.35 + 0.65 * fres);
	ALBEDO = col;
	ROUGHNESS = 0.10 + 0.06 * w;
	METALLIC = 0.15;
	SPECULAR = 0.7;
}
