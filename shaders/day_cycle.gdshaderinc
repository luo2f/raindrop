// 画面时间色调公共 include（参照参考视频《水没都市》的一天光照变化）。
// 按曲目进度 p(0..1) 平滑插值：晨（亮绿中性）→ 午（亮暖）→ 午后（金黄逆光）→ 黄昏（暗橙紫）→ 夜（深蓝暗）。
// 背景层（background_glass.gdshader）、雨滴（raindrop_notes.gdshader）、水面（water_surface.gdshader）共用，
// 各自只负责把脚本注入的 day_p 传给这里的函数，保证全画面色调统一。

vec3 day_tint(float p) {
	float t1 = smoothstep(0.00, 0.22, p);
	float t2 = smoothstep(0.22, 0.50, p);
	float t3 = smoothstep(0.50, 0.72, p);
	float t4 = smoothstep(0.72, 0.92, p);
	vec3 c = mix(vec3(0.96, 1.03, 0.99), vec3(1.04, 1.00, 0.92), t1);  // 晨 → 午
	c = mix(c, vec3(1.16, 0.95, 0.70), t2);                              // 午后金黄
	c = mix(c, vec3(0.95, 0.68, 0.58), t3);                              // 黄昏
	c = mix(c, vec3(0.40, 0.50, 0.78), t4);                              // 夜晚
	return c;
}

// 返回 vec2(饱和度系数, 亮度系数)。
vec2 day_tonemap(float p) {
	float t1 = smoothstep(0.00, 0.22, p);
	float t2 = smoothstep(0.22, 0.50, p);
	float t3 = smoothstep(0.50, 0.72, p);
	float t4 = smoothstep(0.72, 0.92, p);
	float sat = mix(1.12, 1.06, t1);
	sat = mix(sat, 1.14, t2);
	sat = mix(sat, 1.02, t3);
	sat = mix(sat, 0.92, t4);
	float br = mix(1.03, 1.07, t1);
	br = mix(br, 1.02, t2);
	br = mix(br, 0.82, t3);
	br = mix(br, 0.56, t4);
	return vec2(sat, br);
}

// 对 RGB 图像施加时间色调（背景用）。
vec3 day_apply(vec3 c, float p) {
	vec2 tm = day_tonemap(p);
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(lum), c, tm.x);
	return c * day_tint(p) * tm.y;
}

// 水（雨滴 / 水花 / 水线）受光色：保持较亮，只染上环境色（夜晚偏蓝、午后偏金）。
vec3 day_water_tint(float p) {
	vec2 tm = day_tonemap(p);
	return mix(vec3(1.0), day_tint(p), 0.55) * mix(0.82, 1.04, clamp(tm.y, 0.0, 1.04));
}
