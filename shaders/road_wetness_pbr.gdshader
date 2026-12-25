shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Road / terrain wetness PBR shader: world-space triplanar UV tiling with
// roughness breakup maps, puddle/dampness masks driving roughness down to
// ~0.08-0.18 in low/flat zones, micro-normal detail so asphalt catches sun
// and streetlights realistically. Lane markings stay crisp.

uniform sampler2D albedo_texture : hint_default_white;
uniform sampler2D normal_texture : hint_normal;
uniform sampler2D roughness_texture : hint_default_white;
uniform sampler2D puddle_mask : hint_default_black;
uniform float uv_scale : hint_range(0.01, 2.0) = 0.1;
uniform float normal_scale : hint_range(0.0, 2.0) = 0.9;
uniform float micro_normal_strength : hint_range(0.0, 1.0) = 0.35;
uniform float roughness_dry : hint_range(0.0, 1.0) = 0.85;
uniform float roughness_wet : hint_range(0.0, 0.3) = 0.12;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform vec3 albedo_tint : source_color = vec3(1.0, 1.0, 1.0);

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    world_normal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

// Triplanar world-space UV.
vec2 triplanar_uv(vec3 p, vec3 n, float scale) {
    vec3 ap = abs(n);
    vec2 uv;
    if (ap.x > ap.y && ap.x > ap.z) {
        uv = p.zy;
    } else if (ap.y > ap.z) {
        uv = p.xz;
    } else {
        uv = p.xy;
    }
    return uv * scale;
}

void fragment() {
    vec3 n = normalize(world_normal);
    vec2 uv = triplanar_uv(world_pos, n, uv_scale);

    vec3 albedo = texture(albedo_texture, uv).rgb * albedo_tint;
    vec3 nm = texture(normal_texture, uv).rgb * 2.0 - 1.0;
    float rmap = texture(roughness_texture, uv).r;

    // Micro-normal detail (high frequency).
    vec2 muv = uv * 4.0;
    vec3 micro = vec3(
        sin(muv.x * 12.9898 + muv.y * 78.233),
        cos(muv.y * 37.719 + muv.x * 13.37),
        0.5
    ) * micro_normal_strength;

    // Puddle mask: wetter in low/flat zones. Use world Y + mask.
    float puddle = texture(puddle_mask, uv * 0.5).r;
    float flatness = clamp(1.0 - abs(n.y), 0.0, 1.0);
    float puddle_factor = puddle * (1.0 - flatness * 0.3) * wetness;

    float rough = mix(roughness_dry, roughness_wet, puddle_factor);
    rough = mix(rough, rough * 0.6, rmap * 0.3);
    rough = clamp(rough, 0.08, 1.0);

    // Lane markings stay crisp: if albedo is bright (marking), keep roughness higher.
    float brightness = dot(albedo, vec3(0.333));
    if (brightness > 0.7) {
        rough = max(rough, 0.35);
    }

    ALBEDO = albedo;
    METALLIC = metallic;
    ROUGHNESS = rough;
    NORMAL = normalize(n + nm * normal_scale + micro);
}