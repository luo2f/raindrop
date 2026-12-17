shader_type canvas_item;

// 水面层 shader（相机与水平面平行 / 平视水缸：水面退化为水平视线上的水线）。
// 几何关系：摄像机与水面同高（eye level = 水面高度），水平望向水面：
//   - 水平面与视线共面 → 水面投影为一条水平线（screen y = water_top），不是俯视看到的「水面面积」；
//   - 水面波高场 h(x, z) 在平视下表现为水线的上下起伏：屏幕竖向偏移 ∝ h / z（近大远小），
//     取各深度列的最大值作为水线轮廓（波峰高出水线、波谷沉到线下），涟漪 = 沿水线左右扩散的起伏，
//     不再是圆环 / 椭圆（圆环在平面内，平视下被压进同一条线里）；
//   - 水线以下：透过水体正面看到的场景（折射偏移 + 水色吸收 + 随深度变暗 + 波面曲率焦散）；
//   - 水线处：掠射角菲涅尔最强，一条镜面反射带（镜像采样水线上方背景，带波面扭曲）+ 细亮水线；
//   - 落水水花：水线处向上升起的小水柱 + 两侧溅出小水珠（仅在水面以上可见）；
//   - 2D 光照：水线轮廓坡度写入 NORMAL_MAP，由 SunLight 光源（light_mask 第 2 层）在 light() 计镜面高光。
// 背景采样不读屏幕纹理（避免与后处理层的 hint_screen_texture 在兼容渲染器下冲突）。

const int MAX_SPLASHES = 24;
const int SIL_STEPS = 18;
const float Z_NEAR = 0.55;           // 波场最近深度（与 gd 一致）
const float Z_FAR = 3.6;             // 波场最远深度
const float SPLASH_LIFE = 0.55;

#include "res://shaders/glass_bg.gdshaderinc"
#include "res://shaders/day_cycle.gdshaderinc"

uniform sampler2D bg_tex : source_color, repeat_disable, filter_linear;
uniform vec2 bg_size = vec2(1820.0, 899.0);
uniform vec2 canvas_size = vec2(1280.0, 720.0);
uniform float bg_blur = 0.0;
uniform float bg_frost = 0.0;
uniform float bg_darken = 0.0;
uniform float day_p = 0.0;
uniform float water_top = 0.78;      // 水线屏幕高度比例（摄像机水平视线高度）
uniform float node_top = 0.70;       // 本节点上边缘的屏幕高度比例（给波峰 / 水花留出上方空间）
uniform sampler2D height_tex : filter_linear, repeat_disable;
uniform vec2 tex_size = vec2(128.0, 64.0);
uniform float sil_px = 20.0;         // 波高 → 屏幕竖向像素投影系数（px / (h/z)）
uniform float now = 0.0;
// 每朵水花：x=落点横向(0..1), y=触发时刻(秒), z=力度(0..1), w=落点深度(0..1，近大远小)
uniform vec4 splashes[MAX_SPLASHES];
uniform int splash_count = 0;

const vec3 BG_TINT = vec3(0.90, 0.94, 0.98);

vec3 sample_bg(vec2 suv) {
	vec3 c = glass_bg_sample(bg_tex, clamp(suv, vec2(0.0), vec2(1.0)), canvas_size, bg_size, bg_blur, bg_frost, bg_darken);
	return day_apply(c, day_p) * BG_TINT;
}

float depth_z(float fj) {
	return mix(Z_FAR, Z_NEAR, fj);
}

void fragment() {
	vec2 suv = vec2(UV.x, mix(node_top, 1.0, UV.y));
	vec2 hs = 1.0 / tex_size;
	float hpx = max(canvas_size.y, 1.0);
	float y_horizon = (suv.y - water_top) * hpx;      // + 在水线下方，- 在水线上方

	// ---- 平视水线轮廓：对每个横向列取各深度处 h/z 的最大值（近处波高的视投影更大） ----
	float maxv = -1e9;
	float best_j = 1.0;
	for (int k = 0; k < SIL_STEPS; k++) {
		float fj = (float(k) + 0.5) / float(SIL_STEPS);
		float h = texture(height_tex, vec2(UV.x, fj)).r;
		float v = h / depth_z(fj);
		if (v > maxv) {
			maxv = v;
			best_j = fj;
		}
	}
	float z_best = depth_z(best_j);
	// 平滑的横向坡度（固定深度采样高度场，线性滤波 → 随 x 连续变化，避免逐列跳变产生竖向接缝）
	float js = 0.72;
	float hxl = texture(height_tex, vec2(UV.x - hs.x, js)).r;
	float hxr = texture(height_tex, vec2(UV.x + hs.x, js)).r;
	float slope_x = (hxr - hxl) * 0.5 * tex_size.x / depth_z(js);   // 波面横向坡度 dh/dx（除以深度）

	float top_px = -maxv * sil_px;                     // 轮廓相对水线的像素偏移（向上为负）
	float d_px = y_horizon - top_px;                   // >0 在水体内，<0 在水线上方空气
	vec3 wt = day_water_tint(day_p);
	vec3 nrm = vec3(0.0, 0.0, 1.0);
	vec3 col;

	if (d_px < 0.0) {
		// 水线上方（波谷处露出的空气侧）：原样显示背景
		col = sample_bg(suv);
	} else {
		float region_px = max((1.0 - water_top) * hpx, 1.0);
		float depth_k = clamp(d_px / region_px, 0.0, 1.0);   // 0 水线 .. 1 画面底部

		// ---- 水下：折射后的背景 + 水色吸收 + 越深越暗 ----
		float nk = exp(-d_px / 42.0);
		float wob = clamp(slope_x * 0.010, -0.022, 0.022) * (0.25 + 0.75 * exp(-d_px / 80.0));
		vec3 under = sample_bg(suv + vec2(wob, -abs(wob) * 0.5));
		vec3 absorb = mix(vec3(0.70, 0.88, 0.92), vec3(0.26, 0.43, 0.54), smoothstep(0.0, 1.0, depth_k));
		under *= absorb * mix(vec3(1.0), wt, 0.50);

		// 水下线附近的波面压暗 / 提亮（波峰挡光处偏暗，波谷透光处偏亮）
		float crest_ao = clamp(maxv * 1.8, -0.25, 0.25) * nk;
		under *= 1.0 + crest_ao;

		// ---- 水下焦散：程序化焦散光网（零值细亮纹，随时间缓慢流动）+ 随深度渐隐 ----
		// 注：不直接用圆形脉冲波的曲率（单点脉冲会在水下画出同心圆环，平视下像俯视涟漪）。
		float tm = now * 0.45;
		vec2 cuv = vec2(UV.x * canvas_size.x, d_px) / 150.0;
		float n1 = sin(cuv.x * 3.1 + tm + sin(cuv.y * 2.3 + tm * 0.7) * 1.25);
		float n2 = sin(cuv.y * 3.7 - tm * 1.15 + sin(cuv.x * 2.6 - tm * 0.6) * 1.15);
		float cv = (n1 + n2) * 0.5;
		float caust = pow(max(0.0, 1.0 - abs(cv) * 1.55), 5.0);
		caust *= 0.30 + 0.70 * exp(-depth_k * 3.2);
		under += wt * vec3(0.86, 0.96, 1.0) * caust * 0.42;

		// 波峰对水下的透光调制（近水线随波面明暗轻微变化）
		under *= 1.0 + clamp(maxv * 1.2, -0.18, 0.18) * exp(-d_px / 26.0);

		// ---- 水线反射带：掠射角（视线与水面平行）菲涅尔最强 → 镜像采样水线上方背景 ----
		float band = exp(-d_px / 15.0);
		vec2 mir_uv = vec2(suv.x + clamp(slope_x * 0.012, -0.02, 0.02), water_top - (suv.y - water_top) * 2.3 - 0.003);
		// 靠近水线的反射带里，倒影随波面坡度在竖向抖动（对应波面镜面扭曲）
		vec3 refl = sample_bg(mir_uv + vec2(wob, clamp(slope_x * 0.006, -0.012, 0.012)));
		refl *= 1.04;
		col = mix(under, refl, clamp(band * 0.82, 0.0, 1.0));

		// ---- 真实 2D 光照法线：水线附近由波面坡度给出（向水下趋平） ----
		float sl = clamp(slope_x * 0.45, -1.4, 1.4) * exp(-d_px / 34.0);
		nrm = normalize(vec3(-sl, 0.0, 1.0));
	}

	// ---- 水线：一条细亮水平线（随波高轻微起伏）+ 柔光 ----
	float lw = 1.35;
	float line = exp(-(d_px * d_px) / (lw * lw));
	float halo = exp(-(d_px * d_px) / (lw * lw * 34.0)) * 0.22;
	vec3 lc = mix(vec3(1.0), wt, 0.32);
	col = mix(col, lc, clamp(line, 0.0, 1.0) * 0.86);
	col += lc * halo;

	// ---- 落水水花（平视：从水线向上升起的水柱 + 两侧溅出小水珠） ----
	for (int i = 0; i < MAX_SPLASHES; i++) {
		if (i >= splash_count) {
			break;
		}
		vec4 sp = splashes[i];
		float age = now - sp.y;
		if (age < 0.0 || age > SPLASH_LIFE) {
			continue;
		}
		float dx = (suv.x - sp.x) * canvas_size.x;
		float up = -y_horizon;                    // 水线以上为正（像素）
		float sc = mix(0.70, 1.15, sp.w);         // 落点越近越大
		if (abs(dx) > 64.0 * sc || up < -2.0 || up > 64.0 * sc) {
			continue;
		}
		float k = clamp(age / SPLASH_LIFE, 0.0, 1.0);
		float rise = sin(k * 3.14159265);
		float sf = 0.62 + 0.55 * sp.z;
		vec3 scol = mix(vec3(1.0), wt, 0.24);

		// 水冠：两侧杯壁向上张开 + 中央水柱 + 顶端圆珠 + 两颗溅出小水珠
		if (up > -1.5) {
			float H = (13.0 + 25.0 * sp.z) * rise * sc;
			float k2 = clamp(up / max(H, 1e-3), 0.0, 1.0);
			float wall_x = mix(2.2, 6.5 + 4.0 * sp.z, k2 * k2) * sf * sc;     // 杯口向上张开
			float wall_w = mix(1.7, 0.75, k2) * sc;
			float in_cup = smoothstep(1.0, 0.86, k2) * smoothstep(0.0, 0.08, k2);
			float wall = smoothstep(wall_w, wall_w * 0.2, abs(abs(dx) - wall_x)) * in_cup;
			// 杯底薄水膜（两侧壁之间的半透明连接，中下部最弱、底部最亮）
			float film = smoothstep(wall_x, wall_x * 0.55, abs(dx)) * smoothstep(0.45, 0.0, k2) * 0.55;
			// 中央水柱（水冠中心被挤压上升的细柱）+ 顶端圆珠
			float cw = mix(2.2, 0.8, k2) * sf * sc;
			float jet = smoothstep(cw, cw * 0.2, abs(dx)) * smoothstep(0.0, 0.08, k2) * smoothstep(1.0, 0.82, k2) * 0.8;
			float hd = length(vec2(dx, (up - H * 1.02) * 0.9)) / max((1.6 + 1.6 * sp.z) * sc, 1e-3);
			float bead = smoothstep(1.0, 0.25, hd);
			float m = clamp(max(max(wall, film), max(jet, bead)), 0.0, 1.0);
			col = mix(col, scol, m * (0.92 - 0.45 * k));
		}

		// 两侧溅出的小水珠（抛物线起落）
		for (int d = 0; d < 2; d++) {
			float sgn = (d == 0) ? -1.0 : 1.0;
			vec2 dp = vec2(sgn * (4.0 + 26.0 * k) * sf * sc,
				(14.0 + 26.0 * sp.z) * sin(k * 3.14159265) * sc - 7.0 * k * k);
			float dd = length(vec2(dx, up) - dp);
			float rad = (1.5 + 1.6 * sp.z) * sc * (1.0 - 0.35 * k);
			float drop = smoothstep(rad, rad * 0.3, dd);
			col = mix(col, scol, drop * (1.0 - 0.55 * k));
		}
	}

	NORMAL_MAP = nrm * 0.5 + 0.5;
	COLOR = vec4(col, 1.0);
}

// 水线波峰高光：由 SunLight 的 2D 光照管线计算；平坦处不叠加。
void light() {
	if (NORMAL.z >= 0.9995) {
		LIGHT = vec4(0.0);
	} else {
		vec3 n = normalize(NORMAL);
		vec3 tl = LIGHT_POSITION - LIGHT_VERTEX;
		vec3 l = normalize(vec3(normalize(tl.xy + vec2(1e-6)), 0.62));
		vec3 h = normalize(l + vec3(0.0, 0.0, 1.0));
		float ndh = max(dot(n, h), 0.0);
		float spec = pow(ndh, 150.0) * 1.5 + pow(ndh, 22.0) * 0.10;
		float fres = pow(1.0 - clamp(dot(n, vec3(0.0, 0.0, 1.0)), 0.0, 1.0), 2.0);
		LIGHT = vec4(LIGHT_COLOR.rgb * LIGHT_ENERGY * (spec + fres * 0.12), 1.0);
	}
}
