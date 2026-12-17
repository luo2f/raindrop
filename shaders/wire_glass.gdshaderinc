// 夹丝压花磨砂玻璃（wire glass）公共 include。
// 参照 B 站《热门 Shader 解析 01｜夹丝磨砂玻璃》与 Ranim Frosted Wire Glass 的光学拆解，在 2D 全屏层面复现：
//   1. 压花法线：两级旋转 37° 的平滑 Voronoi 凸包（滚压橘皮）+ 细涟漪 / 低频起伏，有限差分求法线；
//   2. 压花折射 + RGB 色散：用法线偏移背景采样 UV，R/G/B 分别按 1.07 / 1.00 / 0.93 倍偏移；
//   3. 夹层细密方格金属丝网：丝网 UV 受压花法线微折射（每根细丝随凹凸弯折），遮光衰减 + 银灰金属反射；
//   4. 双波瓣 GGX 微表面高光 + Schlick 菲涅尔：宽柔光波瓣 + 锐利压花微闪（随曲目时间缓慢流动）+ 次级天光；
//   5. 压花磨砂雾度：凹坑更雾、凸包更清（压花玻璃自身雾度），叠加 ACES 风格高光滚降。
// 引用前提：调用方已 include glass_bg.gdshaderinc 与 day_cycle.gdshaderinc（本文件调用 glass_bg_sample / day_apply）。
// 开关与参数由 autoload WireGlass 统一推送到背景 / 雨滴 / 水面三处材质（wg_* uniform）。

uniform float wg_enable = 0.0;                 // 0=清玻璃，1=夹丝压花磨砂玻璃
uniform float wg_emboss = 0.55;                // 压花折射 / 法线强度
uniform float wg_density = 28.0;               // 丝网密度（沿画面高度的格数）
uniform float wg_wire = 0.65;                  // 丝网可见度
uniform float wg_glint = 0.80;                 // 双波瓣高光 / 流光强度
uniform float wg_frost = 0.55;                 // 压花磨砂雾度
uniform vec2 wg_sun_dir = vec2(-0.55, -0.83);  // 屏幕空间指向光源的单位方向（y 向下）
uniform vec3 wg_sun_col = vec3(1.0, 0.96, 0.90);
uniform float wg_time = 0.0;                   // 流光相位（曲目时间，秒）

vec2 wg_hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float wg_hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float wg_vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = wg_hash21(i);
	float b = wg_hash21(i + vec2(1.0, 0.0));
	float c = wg_hash21(i + vec2(0.0, 1.0));
	float d = wg_hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// 顺序无关指数平滑最小融合的 Smooth Voronoi 凸包（0..1，凸包中心接近 1）。
float wg_voro(vec2 p, float smooth_k) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float sum = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 rnd = wg_hash22(cell + g);
			vec2 site = g + 0.14 + 0.72 * rnd;
			float d = length(site - f);
			sum += exp(-smooth_k * d);
		}
	}
	float smin_d = -log(max(sum, 1e-6)) / smooth_k;
	return clamp(1.0 - smin_d * 1.15, 0.0, 1.0);
}

// 压花高度场：双尺度旋转叠加（每个丝网方格内约 4–5 颗凸包）+ 细涟漪 + 低频起伏。
float wg_pebble_height(vec2 q) {
	float v1 = wg_voro(q * 44.0, 10.5);
	vec2 r2 = vec2(q.x * 0.7986 + q.y * 0.6018, -q.x * 0.6018 + q.y * 0.7986);
	float v2 = wg_voro(r2 * 74.0 + vec2(3.1, 7.3), 9.5);
	float ripple = wg_vnoise(q * 128.0);
	float macro = wg_vnoise(q * 9.0);
	return v1 * 0.58 + v2 * 0.26 + ripple * 0.08 + macro * 0.08;
}

// 有限差分求压花法线（切线空间，z 朝向观察者）；h 输出中心高度（供雾度用）。
vec3 wg_normal(vec2 q, float strength, out float h) {
	float e = 0.0016;
	float h0 = wg_pebble_height(q);
	float hx = wg_pebble_height(q + vec2(e, 0.0));
	float hy = wg_pebble_height(q + vec2(0.0, e));
	h = h0;
	vec2 g = vec2(hx - h0, hy - h0) / e;
	return normalize(vec3(-g * (0.018 * strength), 1.0));
}

float wg_d_ggx(float ndh, float rough) {
	float a = rough * rough;
	float a2 = a * a;
	float d = ndh * ndh * (a2 - 1.0) + 1.0;
	return a2 / (3.14159265 * d * d + 1e-6);
}

vec3 wg_bg_plain(sampler2D tex, vec2 suv, vec2 canvas_size, vec2 bg_size, float blur, float frost, float darken, float day_p, vec3 tint) {
	vec3 c = glass_bg_sample(tex, clamp(suv, vec2(0.0), vec2(1.0)), canvas_size, bg_size, blur, frost, darken);
	return day_apply(c, day_p) * tint;
}

// 夹丝压花磨砂玻璃完整着色：返回经折射 / 丝网 / 高光 / 雾度处理后的背景色。
// 传入的 blur / frost / darken 与普通玻璃路径共用（来自设置面板的毛玻璃 / 高斯模糊 / 背景暗化）。
vec3 wg_glass_bg(sampler2D tex, vec2 screen_uv, vec2 canvas_size, vec2 bg_size, float blur, float frost, float darken, float day_p, vec3 bg_tint) {
	vec2 suv = clamp(screen_uv, vec2(0.001), vec2(0.999));
	float aspect = canvas_size.x / max(canvas_size.y, 1.0);
	vec2 q = vec2(suv.x * aspect, suv.y);

	// 1. 压花法线
	float h;
	vec3 nb = wg_normal(q, wg_emboss, h);
	vec2 nxy = nb.xy;

	// 2. 压花折射 + RGB 色散（偏移量以画面高度归一化）
	vec2 off = vec2(nxy.x / aspect, nxy.y) * (0.013 * wg_emboss);
	vec3 c = wg_bg_plain(tex, suv + off, canvas_size, bg_size, blur, frost, darken, day_p, bg_tint);
	vec3 cr = wg_bg_plain(tex, suv + off * 1.07, canvas_size, bg_size, blur, frost, darken, day_p, bg_tint);
	vec3 cb = wg_bg_plain(tex, suv + off * 0.93, canvas_size, bg_size, blur, frost, darken, day_p, bg_tint);
	c.r = cr.r;
	c.b = cb.b;

	// 3. 夹层方格金属丝网（随压花法线微弯折）
	vec2 wuv = q * wg_density + nxy * 1.15;
	vec2 gw = fract(wuv + 0.5) - 0.5;
	float wd = min(abs(gw.x), abs(gw.y));
	float aa = clamp(fwidth(wd), 0.002, 0.09);
	float line = 1.0 - smoothstep(0.020 - aa, 0.038 + aa, wd);
	float wm = clamp(wg_wire, 0.0, 1.0);
	float luma = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 silver = mix(vec3(0.20, 0.25, 0.22), vec3(0.80, 0.84, 0.80), clamp(luma * 0.95 + 0.08, 0.0, 1.0));
	silver *= mix(vec3(1.0), wg_sun_col, 0.35);
	c *= 1.0 - line * wm * 0.22;
	c = mix(c, silver, line * wm * 0.44);

	// 4. 压花磨砂雾度：凹坑更雾、凸包更清
	float fog = clamp(wg_frost, 0.0, 1.0) * (0.35 + 0.65 * (1.0 - h)) * 0.50;
	float lum2 = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 frosted = mix(vec3(lum2), c, 0.70) * 0.97 + vec3(0.035, 0.040, 0.046);
	c = mix(c, frosted, clamp(fog, 0.0, 0.85));

	// 5. 双波瓣 GGX 微表面高光 + Schlick 菲涅尔
	vec3 v = vec3(0.0, 0.0, 1.0);
	vec3 l = normalize(vec3(wg_sun_dir, 0.62));
	// 流光：光源方向随曲目时间轻摆，高光在压花凸包间缓慢流动。
	float wob = sin(wg_time * 0.70 + q.x * 1.3) * 0.10 + sin(wg_time * 0.37 + 1.7) * 0.06;
	l = normalize(l + vec3(wob, -wob * 0.6, 0.0));
	vec3 hv = normalize(l + v);
	float ndh = max(dot(nb, hv), 0.0);
	float vdh = max(dot(v, hv), 0.0);
	float fh = 0.045 + 0.955 * pow(1.0 - max(vdh, 0.0), 5.0);
	float d_broad = wg_d_ggx(ndh, 0.30);
	float d_crisp = wg_d_ggx(ndh, 0.125);
	float glare = min((d_broad * 0.55 + d_crisp * 0.20) * fh * clamp(wg_glint, 0.0, 1.0), 0.9);
	// 次级天光微闪（冷调）
	vec3 l_sky = normalize(vec3(0.15, -0.62, 0.77));
	float d_sky = wg_d_ggx(max(dot(nb, normalize(l_sky + v)), 0.0), 0.18);
	float fres = 0.03 + 0.97 * pow(1.0 - max(nb.z, 0.0), 5.0);
	c += wg_sun_col * glare * 0.52;
	c += vec3(0.78, 0.85, 0.82) * (min(d_sky, 30.0) * 0.012 + fres * 0.05) * clamp(wg_glint, 0.0, 1.0);

	// 6. ACES 风格高光滚降（保留深影、柔化高光）
	c = max(c, vec3(0.0));
	c = (c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14);
	return c;
}
