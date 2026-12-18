// Tilt-shift přes celou obrazovku: ostrý vodorovný pás, nad ním a pod ním plynulé rozmazání.
// Rozmazání závisí na řádku obrazovky, ne na hloubce (na rozdíl od DOF kamery).
// Profil je stejný jako LookdevRig.tilt_shift_amount() (ten má testy).
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float band_center = 0.5;
uniform float band_half_width = 0.12;
uniform float falloff = 0.35;
uniform float bottom_scale = 0.4;
uniform float strength = 1.0;
uniform float max_blur_px = 12.0;
// Ladění: červeně ukáže, kde a jak moc se rozmazává.
uniform bool show_mask = false;

const int TAPS = 16;
const float GOLDEN_ANGLE = 2.39996323;

float tilt_amount(float y) {
	float d = y - band_center;
	float t = clamp((abs(d) - band_half_width) / max(falloff, 0.0001), 0.0, 1.0);
	t = t * t * (3.0 - 2.0 * t);
	if (d > 0.0) {
		t *= clamp(bottom_scale, 0.0, 1.0);
	}
	return t;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float a = clamp(tilt_amount(uv.y) * strength, 0.0, 1.0);
	float radius = a * max_blur_px;
	vec3 col;
	if (radius < 0.5) {
		col = textureLod(screen_tex, uv, 0.0).rgb;
	} else {
		// Vogelův disk: 16 vzorků rovnoměrně v kruhu, každý z menší mipmapy,
		// aby se mezery mezi vzorky slily (měkké rozmazání bez pruhů).
		float lod = max(0.0, log2(radius / 3.0));
		vec3 acc = vec3(0.0);
		for (int i = 0; i < TAPS; i++) {
			float r = sqrt((float(i) + 0.5) / float(TAPS));
			float th = float(i) * GOLDEN_ANGLE;
			vec2 off = vec2(cos(th), sin(th)) * r * radius * SCREEN_PIXEL_SIZE;
			acc += textureLod(screen_tex, uv + off, lod).rgb;
		}
		col = acc / float(TAPS);
	}
	if (show_mask) {
		col = mix(col, vec3(1.0, 0.0, 0.0), a * 0.6);
	}
	COLOR = vec4(col, 1.0);
}
