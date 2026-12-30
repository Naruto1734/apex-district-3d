shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Calibrated dark aggregate road surface.
//   dry asphalt   #23262b, roughness ~0.78 (coarse aggregate)
//   damp asphalt  #14171c in tyre tracks and puddles, roughness 0.12..0.22
//   metallic      0.0
// A high-tiling micro-normal map gives the aggregate grain. Distance fog is
// clamped so far roads keep contrast instead of washing out into the horizon.

uniform sampler2D aggregate_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D aggregate_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 dry_color : source_color = vec3(0.137, 0.149, 0.169);
uniform vec3 damp_color : source_color = vec3(0.078, 0.090, 0.110);
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float roughness_dry : hint_range(0.0, 1.0) = 0.78;
uniform float roughness_track : hint_range(0.0, 1.0) = 0.22;
uniform float roughness_wet : hint_range(0.0, 0.30) = 0.12;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float tile_scale : hint_range(0.05, 4.0) = 0.44;
uniform float micro_normal_strength : hint_range(0.0, 2.0) = 0.85;
uniform float road_width = 0.0;
uniform float road_half = 0.0;
uniform float across_norm = 1.0;
uniform vec3 fog_color_clamp : source_color = vec3(0.28, 0.34, 0.44);
uniform float fog_max : hint_range(0.0, 1.0) = 0.58;
uniform float fog_start = 140.0;
uniform float fog_distance = 1200.0;

varying vec3 world_pos;
varying vec3 world_normal;

float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float vnoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + vec2(1.0, 0.0));
    float c = hash21(i + vec2(0.0, 1.0));
    float d = hash21(i + vec2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
    vec3 n = normalize(world_normal);
    vec2 wuv = world_pos.xz * tile_scale;

    // Aggregate grain: fine speckle plus broad patch variation.
    vec3 agg = texture(aggregate_albedo, wuv).rgb;
    float lum = dot(agg, vec3(0.3333));
    float grain = clamp(lum / 0.5, 0.35, 1.75);
    float patch_n = vnoise(world_pos.xz * 0.045) * 0.6 + vnoise(world_pos.xz * 0.013) * 0.4;

    // Lateral position across the carriageway in metres (0 = centre).
    float across_m = mix(UV.x, (UV.x - 0.5) * road_width, across_norm);
    float abs_across = abs(across_m);
    float tracks = 0.0;
    float gutter = 0.0;
    if (road_width > 0.01) {
        float t1 = exp(-pow((abs_across - road_width * 0.165) / 0.95, 2.0));
        float t2 = exp(-pow((abs_across - road_width * 0.335) / 0.95, 2.0));
        tracks = clamp(t1 + t2, 0.0, 1.0);
        // Gutter ambient occlusion: a soft dark band hugging the kerb.
        gutter = smoothstep(road_half - 0.85, road_half, abs_across);
    }

    // Puddles sit in low, flat patches and grow with wet weather.
    float pn = vnoise(world_pos.xz * 0.11) * 0.6 + vnoise(world_pos.xz * 0.37) * 0.4;
    float puddle_shape = smoothstep(0.56, 0.70, pn);
    float puddle = puddle_shape * wetness;

    // Tyre tracks stay slightly damp and glossy even on a dry day.
    float damp = clamp(tracks * (0.35 + 0.35 * puddle_shape + 0.30 * wetness) + puddle, 0.0, 1.0);

    float rough = mix(roughness_dry, roughness_track, clamp(tracks * 0.8 + puddle * 0.6, 0.0, 1.0));
    rough = mix(rough, roughness_wet, puddle);
    rough += (lum - 0.5) * 0.22;
    rough -= tracks * wetness * 0.06;
    rough = clamp(rough, 0.10, 0.92);

    vec3 col = mix(dry_color, damp_color, damp);
    col *= mix(0.86, 1.14, grain);
    col *= mix(0.90, 1.08, patch_n);
    col *= 1.0 - gutter * 0.55;

    // Faint hairline cracks.
    float ridge = abs(vnoise(world_pos.xz * 0.55) - 0.5);
    float crack = 1.0 - smoothstep(0.0, 0.028, ridge);
    col *= 1.0 - crack * 0.22;

    // High-tiling micro normal (flattened inside puddles).
    vec3 tn = texture(aggregate_normal, wuv * 2.0).rgb * 2.0 - 1.0;
    vec3 wn = normalize(n + vec3(tn.x, 0.0, tn.y) * micro_normal_strength * (1.0 - puddle * 0.85));

    ALBEDO = col;
    METALLIC = metallic;
    ROUGHNESS = rough;
    SPECULAR = 0.5;
    NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);

    // Clamp the fog blend so distant roads keep readable contrast.
    float dist = length(world_pos - CAMERA_POSITION_WORLD);
    float fmix = clamp((dist - fog_start) / fog_distance, 0.0, fog_max);
    FOG = vec4(fog_color_clamp, fmix);
}
