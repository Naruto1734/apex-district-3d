shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Vehicle clearcoat shader: dual-lobe specular, Schlick Fresnel grazing
// reflections, metallic flake micro-normal variation, emissive masks for
// headlights, taillights, brake lights and interior glow.

uniform vec4 albedo_color : source_color = vec4(0.8, 0.8, 0.85, 1.0);
uniform sampler2D albedo_texture : hint_default_white;
uniform float metallic : hint_range(0.0, 1.0) = 0.88;
uniform float roughness : hint_range(0.0, 1.0) = 0.28;
uniform float metallic_specular : hint_range(0.0, 1.0) = 0.55;
uniform float clearcoat : hint_range(0.0, 1.0) = 1.0;
uniform float clearcoat_roughness : hint_range(0.0, 1.0) = 0.04;
uniform float flake_strength : hint_range(0.0, 1.0) = 0.15;
uniform float flake_scale : hint_range(1.0, 200.0) = 80.0;
uniform sampler2D normal_texture : hint_normal;
uniform float normal_scale : hint_range(0.0, 2.0) = 0.45;
uniform float rim : hint_range(0.0, 1.0) = 0.22;
uniform float rim_tint : hint_range(0.0, 1.0) = 0.35;

// Emissive masks (white = lit). Packed as separate textures/floats for the
// headlights, taillights, brake lights and interior glow.
uniform sampler2D emissive_mask : hint_default_black;
uniform vec3 emissive_color : source_color = vec3(1.0, 0.95, 0.82);
uniform float emissive_energy : hint_range(0.0, 8.0) = 1.0;
uniform float headlight_mask : hint_range(0.0, 1.0) = 0.0;
uniform float taillight_mask : hint_range(0.0, 1.0) = 0.0;
uniform float brake_mask : hint_range(0.0, 1.0) = 0.0;
uniform float interior_glow : hint_range(0.0, 1.0) = 0.0;

varying vec3 world_normal;
varying vec3 world_pos;

void vertex() {
    world_normal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float schlick_fresnel(float cos_theta, float f0) {
    return f0 + (1.0 - f0) * pow(clamp(1.0 - cos_theta, 0.0, 1.0), 5.0);
}

void fragment() {
    vec2 uv = UV;
    vec4 tex = texture(albedo_texture, uv);
    vec3 base = albedo_color.rgb * tex.rgb;

    // Metallic flake micro-normal variation.
    vec3 flake = vec3(
        sin(world_pos.x * flake_scale) * cos(world_pos.z * flake_scale * 0.7),
        cos(world_pos.y * flake_scale * 1.3),
        sin(world_pos.z * flake_scale * 0.9)
    );
    vec3 n = normalize(NORMAL);
    n = normalize(n + flake * flake_strength * 0.15);

    // Normal map.
    vec3 nm = texture(normal_texture, uv).rgb * 2.0 - 1.0;
    n = normalize(mix(n, n + nm * normal_scale, 0.5));

    ALBEDO = base;
    METALLIC = metallic;
    ROUGHNESS = roughness;
    SPECULAR = metallic_specular;

    // Clearcoat layer.
    CLEARCOAT = clearcoat;
    CLEARCOAT_ROUGHNESS = clearcoat_roughness;

    // Rim light (Fresnel grazing).
    float ndotv = clamp(dot(n, normalize(VIEW)), 0.0, 1.0);
    float fres = schlick_fresnel(ndotv, 0.04);
    EMISSION = base * 0.0;
    // Emissive masks.
    float emask = texture(emissive_mask, uv).r;
    vec3 emit = emissive_color * (emask + headlight_mask + taillight_mask + brake_mask + interior_glow) * emissive_energy;
    // Boost brake lights red.
    if (brake_mask > 0.0) {
        emit += vec3(1.0, 0.1, 0.05) * brake_mask * emissive_energy * 2.0;
    }
    if (taillight_mask > 0.0) {
        emit += vec3(1.0, 0.15, 0.08) * taillight_mask * emissive_energy * 1.5;
    }
    if (headlight_mask > 0.0) {
        emit += vec3(1.0, 0.95, 0.85) * headlight_mask * emissive_energy * 1.2;
    }
    if (interior_glow > 0.0) {
        emit += vec3(0.6, 0.8, 1.0) * interior_glow * emissive_energy * 0.6;
    }
    EMISSION = emit + (fres * rim * rim_tint * vec3(0.9, 0.95, 1.0));

    NORMAL = n;
}