// 지금 서 있는 사람의 실루엣을 은은한 빛 안개로 보여줌 (마스크 L8 텍스처)
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D mask_tex : filter_linear, repeat_disable;
uniform vec2 texel = vec2(0.0078125, 0.0104167);
uniform float glow = 1.0;          // 멈춰 있을수록 밝아짐
uniform vec3 tint : source_color = vec3(0.86, 0.93, 1.0);

void fragment() {
	float s = 0.0;
	float ws = 0.0;
	for (int y = -2; y <= 2; y++) {
		for (int x = -2; x <= 2; x++) {
			float w = 1.0 / (1.0 + float(x * x + y * y));
			s += texture(mask_tex, UV + vec2(float(x), float(y)) * texel * 1.3).r * w;
			ws += w;
		}
	}
	float soft = s / ws;
	float core = texture(mask_tex, UV).r;
	float a = soft * 0.45 + smoothstep(0.45, 0.95, core) * 0.3;
	ALBEDO = mix(tint, vec3(1.0), core);
	ALPHA = clamp(a * glow, 0.0, 0.95);
}
