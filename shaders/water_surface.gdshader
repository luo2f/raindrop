shader_type canvas_item;

// 水面层 shader（摄像机与水平面平行 / 平视水缸：水面退化为水平视线上的水线）。
// 画面参照参考视频《水没都市》的连续帧：水线不是描出来的白线，而是水面掠射反光的一条碎亮光带；
// 水下不画任何变化的纹路，只是干净地透过水体看到背景。
// 几何关系：摄像机与水面同高（eye level），水平望向水面：
//   - 水平面与视线共面 → 水面投影为一条水平线（screen y = water_top）；
//   - 波高场 h(x, z) 在平视下表现为水线的轻微起伏：屏幕竖向偏移 ∝ h / z（近大远小），
//     取各深度列最大值作为水线轮廓；涟漪 = 沿水线扩散的小幅起伏（不是圆环 / 椭圆）；
//   - 水线反光（v0.6.6）：整条水线贯通的连续发光带（亮芯 + 柔和光晕，波峰更亮、波谷不断开），
//     叠加少量波光碎点；颜色随时间色调变化（白昼白 / 黄昏金 / 夜晚冷青白），非描边白线；
//   - 水线以下：干净的水下透视（背景 + 轻微折射扰动 + 水色吸收 + 随深度变暗，无焦散网 / 无水下花纹）；
//   - 落水水花：落点处短促的小水珠（几颗细小亮点轻弹），不画水冠 / 水柱造型；
//   - 2D 光照：水线波面坡度写入 NORMAL_MAP，由 SunLight（light_mask 第 2 层）在 light() 计镜面高光。
// 背景采样不读屏幕纹理（避免与后处理层的 hint_screen_texture 在兼容渲染器下冲突）。

const int MAX_SPLASHES = 24;
const int SIL_STEPS = 18;
const float Z_NEAR = 0.55;           // 波场最近深度（与 gd 一致）
const float Z_FAR = 3.6;             // 波场最远深度
const float SPLASH_LIFE = 0.34;

#include "res://shaders/glass_bg.gdshaderinc"
#include "res://shaders/day_cycle.gdshaderinc"
#include "res://shaders/wire_glass.gdshaderinc"

uniform sampler2D bg_tex : source_color, repeat_disable, filter_linear;
uniform vec2 bg_size = vec2(1820.0, 899.0);
uniform vec2 canvas_size = vec2(1280.0, 720.0);
uniform float bg_blur = 0.0;
uniform float bg_frost = 0.0;
uniform float bg_darken = 0.0;
uniform float day_p = 0.0;
uniform float water_top = 0.78;      // 水线屏幕高度比例（摄像机水平视线高度）
uniform float node_top = 0.70;       // 本节点上边缘的屏幕高度比例（给波峰反光 / 水珠留出上方空间）
uniform sampler2D height_tex : filter_linear, repeat_disable;
uniform vec2 tex_size = vec2(128.0, 64.0);
uniform float sil_px = 17.0;         // 波高 → 屏幕竖向像素投影系数（px / (h/z)），小幅起伏
uniform float now = 0.0;
// 每朵水花：x=落点横向(0..1), y=触发时刻(秒), z=力度(0..1), w=落点深度(0..1，近大远小)
uniform vec4 splashes[MAX_SPLASHES];
uniform int splash_count = 0;

const vec3 BG_TINT = vec3(0.90, 0.94, 0.98);

vec3 sample_bg(vec2 suv) {
	if (wg_enable > 0.001) {
		return wg_glass_bg(bg_tex, suv, canvas_size, bg_size, bg_blur, bg_frost, bg_darken, day_p, BG_TINT);
	}
	vec3 c = glass_bg_sample(bg_tex, clamp(suv, vec2(0.0), vec2(1.0)), canvas_size, bg_size, bg_blur, bg_frost, bg_darken);
	return day_apply(c, day_p) * BG_TINT;
}

float depth_z(float fj) {
	return mix(Z_FAR, Z_NEAR, fj);
}

float hash11(float n) {
	return fract(sin(n * 127.1 + 31.7) * 43758.5453);
}

void fragment() {
	vec2 suv = vec2(UV.x, mix(node_top, 1.0, UV.y));
	vec2 hs = 1.0 / tex_size;
	float hpx = max(canvas_size.y, 1.0);
	float y_horizon = (suv.y - water_top) * hpx;      // + 在水线下方，- 在水线上方

	// ---- 平视水线轮廓：对每个横向列取各深度处 h/z 的最大值（近处波高的视投影更大） ----
	float maxv = -1e9;
	for (int k = 0; k < SIL_STEPS; k++) {
		float fj = (float(k) + 0.5) / float(SIL_STEPS);
		float h = texture(height_tex, vec2(UV.x, fj)).r;
		float v = h / depth_z(fj);
		if (v > maxv) {
			maxv = v;
		}
	}

	// 平滑的波面横向坡度（固定深度采样高度场，线性滤波 → 随 x 连续，无逐列跳变）
	float js = 0.78;
	float hxl = texture(height_tex, vec2(UV.x - hs.x, js)).r;
	float hxr = texture(height_tex, vec2(UV.x + hs.x, js)).r;
	float hjs = texture(height_tex, vec2(UV.x, js)).r;
	float slope_x = (hxr - hxl) * 0.5 * tex_size.x / depth_z(js);

	float top_px = -maxv * sil_px;                     // 轮廓相对水线的像素偏移（向上为负）
	float d_px = y_horizon - top_px;                   // >0 在水体内，<0 在水线上方空气
	vec3 wt = day_water_tint(day_p);
	vec3 nrm = vec3(0.0, 0.0, 1.0);
	vec3 col;
	float wmerge = 0.0;                                 // 波高遮罩（编码进 NORMAL_MAP.y，供 light() 整线受光按波峰加权）

	if (d_px < 0.0) {
		// 水线上方（波谷处露出的空气侧）：原样显示背景
		col = sample_bg(suv);
	} else {
		float region_px = max((1.0 - water_top) * hpx, 1.0);
		float depth_k = clamp(d_px / region_px, 0.0, 1.0);   // 0 水线 .. 1 画面底部

		// ---- 干净的水下透视：背景 + 水色吸收 + 越深越暗（无扭曲 / 无水下花纹） ----
		vec3 under = sample_bg(suv);
		vec3 absorb = mix(vec3(0.86, 0.95, 0.97), vec3(0.50, 0.63, 0.68), smoothstep(0.0, 1.0, depth_k));
		under *= absorb * mix(vec3(1.0), wt, 0.30);

		// 水线处掠射倒影（镜像采样水线上方背景，随波面坡度微抖）
		vec2 mir_uv = vec2(suv.x + clamp(slope_x * 0.006, -0.012, 0.012), water_top - (suv.y - water_top) * 2.0 - 0.002);
		vec3 refl = sample_bg(mir_uv);
		float band = exp(-d_px / 9.0);
		col = mix(under, refl, clamp(band * 0.62, 0.0, 1.0));

		// ---- 真实 2D 光照法线：仅水线附近由波面坡度给出，向水下趋平 ----
		float sl = clamp(slope_x * 0.35, -1.2, 1.2) * exp(-d_px / 26.0);
		nrm = normalize(vec3(-sl, 0.0, 1.0));
	}

	// ---- 水线整线发光（v0.6.6）：连续亮芯 + 柔光晕贯通整条水线，波峰更亮、波谷略暗但不断开 ----
	float px = suv.x * canvas_size.x;
	vec2 g_uv = vec2(UV.x, js);
	vec3 refl_band = sample_bg(vec2(suv.x, water_top - max(d_px, 0.0) / hpx * 2.0 - 0.004));
	float wv = clamp(hjs * 3.2 + 0.45, 0.0, 1.6);                       // 该列波高 → 亮度 / 厚度调制
	float wob = 0.5 + 0.5 * sin(px * 0.021 + hjs * 7.0 + now * 0.7);    // 沿岸宽缓明暗
	float flick = 0.88 + 0.12 * sin(px * 0.083 - now * 2.3 + hjs * 13.0);
	float core_w = 1.30 + 0.80 * wv;                                     // 亮芯高斯半宽（px）
	float core = exp(-(d_px * d_px) / (2.0 * core_w * core_w));
	float halo_w = 5.0 + 3.0 * wv;                                       // 外发光晕半宽（px）
	float halo = exp(-(d_px * d_px) / (2.0 * halo_w * halo_w));
	// 线色随时间色调：白昼暖白、黄昏金、夜晚冷青白；掠射镜像背景提供环境色，亮芯微提纯（不过曝成死白）
	vec3 hot = mix(vec3(1.0, 0.96, 0.88), wt, 0.42);
	hot = mix(hot, vec3(1.0, 0.99, 0.95), core * 0.25);
	vec3 line_c = mix(hot, refl_band * 1.15, 0.22);
	// 亮度随波高明显起伏：波峰明亮、波谷变细变暗但整条不熄灭
	float lum = 0.30 + 0.62 * wv * (0.74 + 0.26 * wob);
	col *= 1.0 - clamp(halo * 0.20, 0.0, 0.50);                          // 轻压底色，让光晕跳出
	col += line_c * (core * (0.60 * lum) + halo * (0.34 * lum)) * (0.88 + 0.12 * flick);
	col += line_c * core * 0.10 * flick;                                 // 亮芯微微白热
	wmerge = clamp(wv / 1.6, 0.0, 1.0) * exp(-(d_px * d_px) / (2.0 * 30.0 * 30.0));
	// 细碎闪烁亮点（水线波光）：沿水线稀疏明灭，作为整线发光上的碎光（不是唯一光源）
	float cell = 14.0;
	float cid = floor(px / cell);
	for (int j = -1; j <= 1; j++) {
		float id = cid + float(j);
		float h1 = hash11(id * 1.37 + 3.1);
		float h2 = hash11(id * 7.13 + 9.7);
		if (h1 < 0.46) {
			continue;
		}
		float gx = (id + 0.12 + 0.76 * h2) * cell;
		float tw = sin(now * (3.2 + 5.0 * h1) + h2 * 6.2831);
		float alive = smoothstep(-0.25, 0.65, tw);
		float gy = (h1 - 0.5) * 5.0;
		vec2 dv = vec2(px - gx, d_px - gy);
		float rr = 0.85 + 1.0 * h2;
		float speck = exp(-(dv.x * dv.x + dv.y * dv.y) / (rr * rr));
		col += mix(vec3(1.0), wt, 0.18) * speck * alive * (0.30 + 0.40 * h1) * 0.80;
	}

	// ---- 落水水花（参照视频连续帧）：落点处短促的几颗细小亮点轻弹，无造型 ----
	for (int i = 0; i < MAX_SPLASHES; i++) {
		if (i >= splash_count) {
			break;
		}
		vec4 spd = splashes[i];
		float age = now - spd.y;
		if (age < 0.0 || age > SPLASH_LIFE) {
			continue;
		}
		float dx = (suv.x - spd.x) * canvas_size.x;
		float up = -y_horizon;                    // 水线以上为正（像素）
		float sc = mix(0.70, 1.15, spd.w);
		if (abs(dx) > 30.0 * sc || up < -2.0 || up > 22.0 * sc) {
			continue;
		}
		vec3 scol = mix(vec3(1.0), wt, 0.22);
		float k = clamp(age / SPLASH_LIFE, 0.0, 1.0);
		float fade = (1.0 - k) * (1.0 - k);
		// 落点处一小撮碎亮（减弱，避免落水扰动显得过大）
		float flash = exp(-(dx * dx * 0.5 + (up - 1.0) * (up - 1.0) * 0.9) / (10.0 + 8.0 * spd.z) / (sc * sc));
		col += scol * flash * fade * 0.42;
		// 3 颗细小小水珠：轻弹起落、各自散开
		for (int d = 0; d < 3; d++) {
			float fd = float(d) - 1.0;
			float seed = fract(spd.y * 7.31 + float(d) * 0.37 + spd.x * 3.7);
			float vx = fd * (2.2 + 2.6 * spd.z) + (seed - 0.5) * 1.6;
			float vy = (5.0 + 7.0 * spd.z) * (0.75 + 0.5 * seed);
			vec2 dp = vec2(vx * k * sc, (vy * sin(k * 3.14159265) - 1.2 * k * k) * sc);
			float dd = length(vec2(dx, up) - dp);
			float rad = (1.05 + 0.75 * spd.z) * sc * (1.0 - 0.30 * k);
			col = mix(col, scol, smoothstep(rad, rad * 0.35, dd) * fade * 0.92);
		}
	}

	NORMAL_MAP = vec3(nrm.x, wmerge, nrm.z) * 0.5 + 0.5;
	COLOR = vec4(col, 1.0);
}

// 水线高光：由 SunLight 的 2D 光照管线计算；波峰坡度高光 + 整条水线受光（随光源颜色 / 能量变化）。
void light() {
	float wmask = clamp(NORMAL.y, 0.0, 1.0);            // 波高遮罩（NORMAL_MAP.y）
	vec3 n = normalize(vec3(NORMAL.x, 0.0, NORMAL.z));
	vec3 tl = LIGHT_POSITION - LIGHT_VERTEX;
	vec3 l = normalize(vec3(normalize(tl.xy + vec2(1e-6)), 0.62));
	vec3 h = normalize(l + vec3(0.0, 0.0, 1.0));
	float ndh = max(dot(n, h), 0.0);
	// 史诗梦幻加强：更紧致的水线高光 + 中层闪光 + 菲涅尔边缘微光
	float spec = pow(ndh, 170.0) * 2.2 + pow(ndh, 26.0) * 0.16;
	float fres = pow(1.0 - clamp(dot(n, vec3(0.0, 0.0, 1.0)), 0.0, 1.0), 2.0);
	float suv_y = mix(node_top, 1.0, UV.y);
	float dl = (suv_y - water_top) * canvas_size.y;
	// 整条水线的受光：水线附近（±3.4px 高斯）不论坡度大小都接受光色，波峰更强、波谷保留微光
	float line_w = exp(-(dl * dl) / (2.0 * 3.4 * 3.4));
	float line_gain = 0.30 + 0.70 * wmask;
	LIGHT = vec4(LIGHT_COLOR.rgb * LIGHT_ENERGY * (spec + fres * 0.14 + line_w * line_gain * 0.40), 1.0);
}
