shader_type canvas_item;

// 梦幻光效后处理（叠加于画面之上，不替换原画面）：
//   1. 泛光（Bloom）：多环亮部采样（阈值 0.58）→ 暖色柔光晕，让高光与雨珠「发光」；
//   2. 体积光束（God rays）：沿指向光源方向逐步径向采样亮部 → 光束自光源侧穿过林荫洒向画面；
//   3. 暖色空气雾 + 缓慢流动的斜向光柱纹理；
//   4. 梦幻柔焦反差（轻提饱和 / 柔和对比）。
// 读取 hint_screen_texture；强度 / 光向 / 光色 / 时间由 PostProcessLayer 注入（随 day_p 变化）。

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform float intensity = 0.65;             // 0..1 梦幻光效强度（已含时段修正）
uniform vec2 sun_dir = vec2(-0.55, -0.83);  // 屏幕空间指向光源的单位方向（y 向下）
uniform vec3 sun_col = vec3(1.0, 0.96, 0.90);
uniform float day_p = 0.0;
uniform float time = 0.0;
uniform vec2 canvas_size = vec2(1280.0, 720.0);

float dg_hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec3 dg_bright(vec3 c, float thresh) {
	float lum = max(max(c.r, c.g), c.b);
	return c * smoothstep(thresh, thresh + 0.34, lum);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float aspect = canvas_size.x / max(canvas_size.y, 1.0);
	vec3 base = texture(screen_tex, uv).rgb;
	float k = clamp(intensity, 0.0, 1.0);
	vec3 glow_col = mix(vec3(1.0), sun_col, 0.45);

	// 1. 泛光：3 环 × 8 向亮部采样，半径随环数增大（按画面高度归一化）
	vec3 bloom = vec3(0.0);
	float wsum = 0.0;
	for (int i = 0; i < 3; i++) {
		float rad = 0.009 + 0.015 * float(i);
		float wt = 1.0 / (1.0 + float(i) * 1.25);
		for (int j = 0; j < 8; j++) {
			float a = float(j) * 0.78539816 + float(i) * 0.47;
			vec2 dir = vec2(cos(a) / aspect, sin(a));
			vec3 s = texture(screen_tex, clamp(uv + dir * rad, vec2(0.001), vec2(0.999))).rgb;
			bloom += dg_bright(s, 0.64) * wt;
			wsum += wt;
		}
	}
	bloom /= max(wsum, 1e-4);

	// 2. 体积光束：沿指向光源方向步进采样亮部（越靠近光源权重越大）
	vec3 rays = vec3(0.0);
	float rw = 0.0;
	vec2 sdir = normalize(sun_dir + vec2(1e-5));
	for (int s = 1; s <= 14; s++) {
		vec2 suv = uv + sdir * (float(s) * 0.024);
		if (suv.x < 0.002 || suv.x > 0.998 || suv.y < 0.002 || suv.y > 0.998) {
			break;
		}
		vec3 c = texture(screen_tex, suv).rgb;
		float w = 1.0 - float(s) / 16.0;
		rays += dg_bright(c, 0.66) * w;
		rw += w;
	}
	rays /= max(rw, 1e-4);

	// 3. 暖色空气雾（靠光源一侧更浓）+ 缓慢流动的斜向光柱
	float sun_side = clamp(dot(uv - vec2(0.5), sdir) * 1.55 + 0.18, 0.0, 1.0);
	float haze = pow(sun_side, 2.1) * 0.13;
	float perp = uv.x * (-sdir.y) + uv.y * sdir.x;
	float drift = sin(time * 0.22 + 1.3) * 0.55 + sin(time * 0.11) * 0.35;
	float shafts = 0.5 + 0.5 * sin(perp * (22.0 + 4.0 * aspect) + drift * 2.0 + sdir.x * 7.0);
	shafts = pow(shafts, 3.0) * (0.35 + 0.65 * sun_side);

	// 4. 合成：泛光 + 光束 + 雾 / 光柱，再轻提梦幻反差
	vec3 out_c = base;
	out_c += bloom * glow_col * (0.50 * k);
	out_c += rays * glow_col * (0.72 * k);
	out_c += sun_col * (haze * (0.45 + 0.55 * shafts) * k * 1.6);
	// 柔和对比（S 曲线）+ 微提饱和，让亮部通透、暗部更沉（史诗感）
	float lum = dot(out_c, vec3(0.299, 0.587, 0.114));
	out_c = mix(vec3(lum), out_c, 1.0 + 0.11 * k);
	vec3 sc = clamp(out_c, 0.0, 1.0);
	sc = sc * sc * (3.0 - 2.0 * sc);
	out_c = mix(out_c, sc, 0.13 * k);
	COLOR = vec4(clamp(out_c, 0.0, 1.0), 1.0);
}
