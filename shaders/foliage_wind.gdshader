shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Foliage wind and leaf translucency.
// - Vertex wind shader: the top of each tree / bush / cactus bends with a
//   layered sine sway and high-frequency leaf flutter. The phase uses the
//   instance origin, so every MultiMesh instance moves on its own.
// - Leaf translucency: BACKLIGHT sends sunlight through thin leaves, giving a
//   warm-green glow when the sun is behind the foliage (fake SSS in
//   Compatibility, real subsurface scattering in Forward+).

uniform vec4 albedo_color : source_color = vec4(0.20, 0.38, 0.18, 1.0);
uniform vec3 backlight_color : source_color = vec3(0.50, 0.78, 0.32);
uniform float roughness = 0.92;
uniform float wind_strength = 0.22;
uniform float wind_scale = 1.0;
uniform float wind_speed = 1.7;
uniform float tree_height = 7.0;
uniform float leaf_flutter = 0.035;
uniform float translucency = 0.65;

varying float v_height;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float h = clamp(VERTEX.y / max(tree_height, 0.5), 0.0, 1.0);
	v_height = h;
	float phase = origin.x * 0.17 + origin.z * 0.13;
	float t = TIME * wind_speed + phase;
	float gust = 0.65 + 0.35 * sin(TIME * 0.37 + phase * 0.43);
	float sway = sin(t) * 0.72 + sin(t * 1.73 + 1.3) * 0.28;
	float bend = h * h * wind_strength * wind_scale * gust;
	// Flutter runs a little faster on the outer leaves.
	float flutter = sin(TIME * 5.1 + VERTEX.y * 2.1 + VERTEX.x * 1.3 + phase) * leaf_flutter;
	VERTEX.x += (sway + flutter) * bend;
	VERTEX.z += (cos(t * 0.83) * 0.55 + flutter * 0.7) * bend;
	VERTEX.y += abs(sway) * bend * 0.12;
}

void fragment() {
	ALBEDO = albedo_color.rgb;
	ROUGHNESS = roughness;
	METALLIC = 0.0;
	SPECULAR = 0.25;
	// Translucent leaf backlight, strongest at the outer canopy.
	float t = translucency * mix(0.65, 1.0, v_height);
	BACKLIGHT = backlight_color.rgb * t * albedo_color.rgb * 1.6;
	EMISSION = backlight_color.rgb * albedo_color.rgb * 0.015;
}
