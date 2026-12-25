// 말랑한 잔디 언덕: 초록 얼룩 + 작은 꽃 점
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;

uniform vec3 green_a : source_color = vec3(0.40, 0.74, 0.30);
uniform vec3 green_b : source_color = vec3(0.62, 0.86, 0.40);
uniform float flower_density = 0.1;

varying vec3 wpos;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 q = wpos.xz + wpos.y * 0.7;
	float n = vnoise(q * 0.3) * 0.55 + vnoise(q * 1.6) * 0.3 + vnoise(q * 11.0) * 0.15;
	vec3 col = mix(green_a, green_b, n);
	vec2 g = q * 2.4;
	vec2 id = floor(g);
	vec2 f = fract(g) - 0.5;
	float h = hash(id);
	vec2 off = vec2(hash(id + 3.1), hash(id + 7.7)) - 0.5;
	float dd = length(f - off * 0.6);
	if (h < flower_density && dd < 0.09) {
		float k = h / flower_density;
		vec3 fc = k < 0.35 ? vec3(1.0, 0.97, 0.92) : (k < 0.7 ? vec3(1.0, 0.85, 0.35) : vec3(1.0, 0.62, 0.62));
		col = mix(col, fc * fc, smoothstep(0.09, 0.06, dd));
	}
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
