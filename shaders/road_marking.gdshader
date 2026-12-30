shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Road marking decal overlay. The albedo is a pure mask; the shader turns it
// into a crisp tinted line with a tight alpha edge and a distance fade. The
// colour is an unshaded, non-HDR off-white / muted yellow, so bloom never
// blows out intersections.

uniform sampler2D mask_texture : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 marking_color : source_color = vec3(0.847, 0.863, 0.878);
uniform float edge_lo : hint_range(0.0, 1.0) = 0.36;
uniform float edge_hi : hint_range(0.0, 1.0) = 0.62;
uniform float fade_start = 150.0;
uniform float fade_end = 460.0;

varying vec3 world_pos;

void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
    float a = texture(mask_texture, UV).a;
    float crisp = smoothstep(edge_lo, edge_hi, a);
    float dist = length(world_pos - CAMERA_POSITION_WORLD);
    crisp *= 1.0 - smoothstep(fade_start, fade_end, dist);
    if (crisp < 0.02) {
        discard;
    }
    ALBEDO = marking_color;
    ALPHA = crisp;
}
