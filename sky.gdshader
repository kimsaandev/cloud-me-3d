shader_type sky;

uniform vec3 top_col : source_color = vec3(0.30, 0.64, 0.93);
uniform vec3 mid_col : source_color = vec3(0.52, 0.78, 0.97);
uniform vec3 hor_col : source_color = vec3(0.80, 0.92, 0.99);
uniform vec3 sun_pos = vec3(-0.5, 0.75, -0.4);

void sky() {
	float y = EYEDIR.y;
	vec3 c = mix(hor_col, mid_col, smoothstep(-0.02, 0.25, y));
	c = mix(c, top_col, smoothstep(0.25, 0.85, y));
	float s = max(dot(EYEDIR, normalize(sun_pos)), 0.0);
	c += vec3(1.0, 0.97, 0.88) * pow(s, 8.0) * 0.12;
	COLOR = c;
}
