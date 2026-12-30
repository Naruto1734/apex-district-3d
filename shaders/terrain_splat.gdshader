shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Terrain splat mapping + parallax occlusion mapping + triplanar texture
// mapping. Each terrain biome material blends its base albedo / normal /
// roughness maps with a rock detail layer:
//   - splat weight: steep slopes and a low-frequency Perlin-like noise mask
//   - parallax occlusion mapping: a short view-space height march on the
//     detail roughness texture offsets the texture sample, so rock faces show
//     depth at grazing angles
//   - triplanar projection: no UV stretching on cliffs and slopes

uniform sampler2D base_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D base_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D base_roughness : filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_roughness : filter_linear_mipmap, repeat_enable;
uniform float uv_scale = 0.09;
uniform float detail_scale = 0.21;
uniform float base_normal_scale = 0.9;
uniform float detail_normal_scale = 1.15;
uniform float splat_slope = 0.72;
uniform float splat_patch = 0.34;
uniform float pom_depth = 0.065;
uniform float detail_strength = 1.0;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 tri_weights(vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	return w / max(dot(w, vec3(1.0)), 0.0001);
}

vec4 sample_tri(sampler2D tex, vec3 p, vec3 w, float scale) {
	vec4 x = texture(tex, p.zy * scale);
	vec4 y = texture(tex, p.xz * scale);
	vec4 z = texture(tex, p.xy * scale);
	return x * w.x + y * w.y + z * w.z;
}

// Deterministic value noise for the splat mask (Perlin-style smooth noise).
float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y);
}

float patch_noise(vec2 p) {
	return vnoise(p * 0.045) * 0.62 + vnoise(p * 0.14 + vec2(7.1, 3.3)) * 0.38;
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec3 w = tri_weights(n);
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - wpos);

	// Splat mask: steep slopes plus broken noise patches inside flatter ground.
	float slope = 1.0 - clamp(n.y, 0.0, 1.0);
	float slope_mask = smoothstep(splat_slope - 0.16, splat_slope + 0.12, slope);
	float patch = patch_noise(wpos.xz);
	float patch_mask = smoothstep(0.52, 0.80, patch) * splat_patch;
	float splat = clamp(max(slope_mask, patch_mask) * detail_strength, 0.0, 1.0);

	// Parallax occlusion mapping: march 4 steps along the view ray using the
	// detail roughness texture as a height field. The offset grows with the
	// height sample, so rock grains sink behind their lit edges.
	vec3 p = wpos;
	float h_acc = 0.0;
	for (int i = 0; i < 4; i++) {
		float h = sample_tri(detail_roughness, p, w, detail_scale).r;
		h_acc += h;
		float step_h = (h_acc / float(i + 1)) * pom_depth * splat;
		p = wpos - view_dir * step_h * (1.0 + float(i) * 0.35);
	}

	vec3 base_col = sample_tri(base_albedo, p, w, uv_scale).rgb;
	vec3 detail_col = sample_tri(detail_albedo, p, w, detail_scale).rgb;
	vec3 col = mix(base_col, detail_col, splat * 0.72);

	float base_rough = sample_tri(base_roughness, p, w, uv_scale).r;
	float detail_rough = sample_tri(detail_roughness, p, w, detail_scale).r;
	float rough = mix(base_rough, detail_rough, splat);

	vec3 bn = sample_tri(base_normal, p, w, uv_scale).rgb * 2.0 - 1.0;
	vec3 dn = sample_tri(detail_normal, p, w, detail_scale).rgb * 2.0 - 1.0;
	vec3 n_world = normalize(n
		+ vec3(bn.x, bn.y * 0.5, bn.z) * base_normal_scale * (1.0 - splat) * 0.55
		+ dn * detail_normal_scale * splat * 0.65);
	// Convert the world-space normal to view space for the PBR lighting.
	vec3 view_n = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

	ALBEDO = col;
	METALLIC = 0.0;
	ROUGHNESS = clamp(rough, 0.3, 1.0);
	SPECULAR = 0.35;
	NORMAL = view_n;
}
