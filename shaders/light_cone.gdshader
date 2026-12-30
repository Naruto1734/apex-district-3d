shader_type spatial;
// Fake volumetric light shaft: an additive cone under each street lamp.
// Works in the Compatibility renderer. WorldMaterials.set_night() fades it in
// at dusk and out at dawn.

render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 cone_color : source_color = vec4(1.0, 0.80, 0.52, 1.0);
uniform float night = 0.0;
uniform float intensity = 0.32;

varying float v_along;

void vertex() {
	// UV.y is 0 at the lamp head and 1 at the ground.
	v_along = UV.y;
}

void fragment() {
	float edge = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float soft_edge = pow(edge, 1.7);
	float height_fade = pow(clamp(1.0 - v_along, 0.0, 1.0), 1.5);
	ALBEDO = cone_color.rgb * intensity;
	ALPHA = clamp(night * soft_edge * height_fade, 0.0, 1.0);
}
