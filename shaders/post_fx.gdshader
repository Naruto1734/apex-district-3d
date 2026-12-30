shader_type canvas_item;
// Screen-space post FX, drawn under the HUD (CanvasLayer 0) so menus stay sharp.
//  - heat haze distortion (desktop): warps the hot lower road band with noise
//  - radial speed motion blur
//  - screen-space god rays (desktop): 12 taps toward the sun with Poisson
//    scatter jitter (soft light shafts)
//  - cinematic colour grade: contrast, saturation, split tone, vignette, grain
// Bloom / emissive glow itself comes from the Environment glow pass, which
// runs in the 3D pipeline before this pass.

uniform sampler2D screen_texture : hint_screen_texture, filter_linear, repeat_disable;
uniform float blur_strength = 0.0;
uniform float grade_strength = 1.0;
uniform float contrast = 1.07;
uniform float saturation = 1.07;
uniform float vignette_strength = 0.34;
uniform float grain_strength = 0.022;
uniform vec3 shadow_tint = vec3(0.93, 0.98, 1.08);
uniform vec3 highlight_tint = vec3(1.07, 1.01, 0.93);
uniform float haze_strength = 0.0;
uniform float godray_strength = 0.0;
uniform vec2 sun_screen = vec2(0.5, 0.2);
uniform vec3 godray_color : source_color = vec3(1.0, 0.88, 0.66);
uniform float poisson_strength = 1.0;

float rand(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 dir = uv - vec2(0.5);

	// Heat haze: shimmering air above the hot road / lower screen. Two crossed
	// sine noise bands warp the sample position slightly; stronger in daylight.
	if (haze_strength > 0.001) {
		float band = smoothstep(0.33, 0.56, uv.y) * (1.0 - smoothstep(0.86, 1.0, uv.y));
		vec2 hp = uv * vec2(13.0, 26.0) + vec2(TIME * 1.6, TIME * 0.8);
		float n1 = sin(hp.y + sin(hp.x) * 1.4) * cos(hp.x * 0.7 - hp.y * 0.35);
		float n2 = sin(hp.y * 1.9 + n1 * 2.2) * sin(hp.x * 1.1 + TIME * 0.9);
		uv += vec2(n1, n2 * 0.7) * vec2(0.0017, 0.0010) * haze_strength * band;
	}

	vec3 col = texture(screen_texture, uv).rgb;

	// Radial speed blur: a short 7-tap smear away from screen centre.
	if (blur_strength > 0.001) {
		float d = length(dir);
		float amt = blur_strength * (0.0015 + 0.0075 * d);
		vec3 acc = vec3(0.0);
		float wsum = 0.0;
		for (int i = 0; i < 7; i++) {
			float t = (float(i) - 3.0) / 3.0;
			float w = 1.0 - abs(t) * 0.55;
			acc += texture(screen_texture, uv + dir * amt * t * 2.0).rgb * w;
			wsum += w;
		}
		col = acc / wsum;
	}

	// Screen-space god rays. Walk from this pixel toward the sun and collect
	// bright sky pixels. Each step is jittered with a golden-angle (Poisson
	// disk style) offset so the shafts break into soft scattered streaks.
	if (godray_strength > 0.001) {
		vec2 to_sun = sun_screen - uv;
		vec2 perp = normalize(vec2(-to_sun.y, to_sun.x) + vec2(0.0001));
		vec3 rays = vec3(0.0);
		for (int i = 0; i < 12; i++) {
			float f = (float(i) + 0.5) / 12.0;
			vec2 p = uv + to_sun * f * 0.82;
			float a = float(i) * 2.39996323;
			p += perp * sin(a) * 0.0045 * poisson_strength * (0.4 + 0.6 * f);
			p = clamp(p, vec2(0.002), vec2(0.998));
			vec3 s = texture(screen_texture, p).rgb;
			float lum = dot(s, vec3(0.2126, 0.7152, 0.0722));
			rays += s * smoothstep(0.68, 0.96, lum) * (1.0 - f * 0.72);
		}
		col += rays * (godray_strength * 0.085) * godray_color;
	}

	// Colour grade: contrast, saturation, split-tone tint, vignette and grain.
	if (grade_strength > 0.001) {
		vec3 g = (col - 0.5) * contrast + 0.5;
		float l = dot(g, vec3(0.2126, 0.7152, 0.0722));
		g = mix(vec3(l), g, saturation);
		vec3 tint = mix(shadow_tint, highlight_tint, smoothstep(0.05, 0.78, l));
		g *= tint;
		float v = smoothstep(1.05, 0.30, length(dir));
		g *= mix(1.0, v, vignette_strength);
		float n = rand(floor(uv * vec2(960.0, 540.0)) + floor(TIME * 24.0));
		g += (n - 0.5) * grain_strength;
		col = mix(col, g, grade_strength);
	}

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
