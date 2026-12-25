// 말랑한 3D 장난감 구름: 공(로브)들을 부드럽게 합친 거리장(SDF)을 레이마칭
// 부드러운 감싸는 빛 + 틈새 그늘(AO) + 밝은 테두리 + 보송보송한 털 가장자리
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_always, shadows_disabled, fog_disabled;

uniform vec4 lobes[80];               // xyz 중심(로컬), w 반지름
uniform int lobe_count = 0;
uniform vec3 box_size = vec3(1.0);
uniform float grow = 1.0;             // 0→1: 큰 공부터 하나씩 통통 부풀어 오름
uniform float blend_k = 0.14;         // 공끼리 붙는 부드러움
uniform float fuzz = 0.01;           // 표면 털 높이
uniform float fuzz_scale = 7.0;
uniform float halo = 0.035;           // 가장자리 털 번짐 폭
uniform float alpha_mul = 1.0;
uniform float wobble = 0.018;         // 숨쉬듯 말랑말랑
uniform sampler3D noise_tex : filter_linear, repeat_enable;
uniform vec3 sun_dir = vec3(-0.35, 0.85, 0.4);
uniform vec3 col_lit : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 col_shadow : source_color = vec3(0.68, 0.75, 0.92);
uniform vec3 col_bounce : source_color = vec3(0.90, 0.96, 0.86);

float back_out(float t) {
	t = clamp(t, 0.0, 1.0);
	float u = t - 1.0;
	return 1.0 + 2.70158 * u * u * u + 1.70158 * u * u;
}

float smin(float a, float b, float k) {
	float h = max(k - abs(a - b), 0.0) / k;
	return min(a, b) - h * h * k * 0.25;
}

float sdf(vec3 p, float tm) {
	float d = 1e5;
	float n = float(max(lobe_count, 1));
	for (int i = 0; i < lobe_count; i++) {
		vec4 L = lobes[i];
		float s = back_out((grow - float(i) / n * 0.55) / 0.45);
		if (s <= 0.001) continue;
		float r = L.w * s * (1.0 + wobble * sin(tm * 1.7 + float(i) * 1.3));
		d = smin(d, length(p - L.xyz) - r, blend_k);
	}
	return d;
}

float sdf_fuzz(vec3 p, float tm) {
	return sdf(p, tm) + (texture(noise_tex, p * fuzz_scale).r - 0.5) * fuzz;
}

void fragment() {
	mat4 inv_model = inverse(MODEL_MATRIX);
	vec3 cam_w = INV_VIEW_MATRIX[3].xyz;
	vec3 pos_w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 ro = (inv_model * vec4(cam_w, 1.0)).xyz;
	vec3 rd = normalize((inv_model * vec4(pos_w, 1.0)).xyz - ro);
	vec3 b = box_size * 0.5;
	vec3 inv = 1.0 / rd;
	vec3 ta = (-b - ro) * inv;
	vec3 tb = (b - ro) * inv;
	vec3 tmn = min(ta, tb);
	vec3 tmx = max(ta, tb);
	float tn = max(max(max(tmn.x, tmn.y), tmn.z), 0.0);
	float tf = min(min(tmx.x, tmx.y), tmx.z);
	if (tf <= tn) discard;

	float tm = TIME;
	float t = tn;
	float min_d = 1e5;
	float t_min = tn;
	bool hit = false;
	for (int i = 0; i < 110; i++) {
		vec3 p = ro + rd * t;
		float d = sdf_fuzz(p, tm);
		if (d < min_d) { min_d = d; t_min = t; }
		if (d < 0.0015) { hit = true; break; }
		t += max(d * 0.8, 0.0025);
		if (t > tf) break;
	}

	vec3 L = normalize((inv_model * vec4(sun_dir, 0.0)).xyz);
	vec3 V = -rd;
	vec3 col;
	float alpha;
	vec3 p_out;
	if (hit) {
		vec3 p = ro + rd * t;
		p_out = p;
		vec2 e = vec2(1.0, -1.0) * 0.006;
		vec3 nrm = normalize(e.xyy * sdf_fuzz(p + e.xyy, tm) + e.yyx * sdf_fuzz(p + e.yyx, tm)
			+ e.yxy * sdf_fuzz(p + e.yxy, tm) + e.xxx * sdf_fuzz(p + e.xxx, tm));
		// 틈새 그늘
		float ao = 0.0;
		float sca = 1.0;
		for (int k = 1; k <= 4; k++) {
			float h = 0.06 * float(k);
			ao += (h - sdf(p + nrm * h, tm)) * sca;
			sca *= 0.65;
		}
		ao = clamp(1.0 - ao * 3.2, 0.0, 1.0);
		float wrap = clamp((dot(nrm, L) + 0.3) / 1.3, 0.0, 1.0);
		col = mix(col_shadow, col_lit, smoothstep(0.0, 1.0, wrap));
		col = mix(col, col * col_bounce * 1.06, clamp(-nrm.y, 0.0, 1.0) * 0.55);
		col *= mix(0.62, 1.0, ao);
		float rim = pow(1.0 - clamp(dot(nrm, V), 0.0, 1.0), 2.5);
		col += vec3(0.10, 0.11, 0.14) * rim;
		col += pow(max(dot(nrm, normalize(L + V)), 0.0), 20.0) * 0.05;
		col = min(col, vec3(1.0));
		alpha = mix(1.0, 0.82, rim * rim);
	} else {
		// 살짝 빗나간 광선 → 가장자리 털 번짐
		alpha = smoothstep(halo, 0.0, min_d) * 0.5;
		if (alpha < 0.01) discard;
		col = mix(col_shadow, col_lit, 0.85);
		p_out = ro + rd * t_min;
	}
	ALBEDO = col;
	ALPHA = alpha * alpha_mul;
	vec4 clip = PROJECTION_MATRIX * (VIEW_MATRIX * (MODEL_MATRIX * vec4(p_out, 1.0)));
	DEPTH = clip.z / clip.w;
}
