shader_type canvas_item;

// 玻璃雨滴层（透明叠加，参与 Godot 2D 光照；绘于背景 / 水面之上）。
// 雨滴即音符：每颗音符 = 一颗沿玻璃下落的雨滴头 + 沿路径「留下」的一串小水珠（固定留在玻璃上的小珠，跨度 = 音符时值）。
// 不再绘制流水痕长条；音符在 start_sec 抵达水线时雨滴头消失，尾随小水珠留存片刻后渐隐。
// 头部两种样式（设置 → 雨滴样式，uniform drop_style）：
//   0 泪滴亮珠：泪滴形（上窄下宽）+ 暗边轻 / 内侧聚光 / 暖焦散亮弧 / 外圈柔光（保留原样式）；
//   1 原视频复刻（仿真透镜）：不规则圆润水珠 + 球形透镜点对称倒立采样（珠内清晰倒立倒影、高对比、边缘色散、
//     亮边白环、暖色焦散），对应参考图/视频中真实水滴的折射效果。
// 尾随小水珠：由路径格 hash 决定位置 / 大小 / 扁长 / 有无 / 横向抖动的小水珠，固定留在玻璃上，
// 头经过后出现、尾端渐隐；两种头部样式下小水珠分别为亮珠 / 微型透镜。
// 另有不随音符移动的静止自然水痕（小水珠，只在水面以上）。
// 折射：背景经 glass_bg.gdshaderinc 处理（与背景层同一套模糊 / 毛玻璃 / 暗化）；启用夹丝压花磨砂玻璃时
//   改走 wire_glass.gdshaderinc（与背景 / 水面一致）。
// 2D 光照：fragment() 把表面法线写入 NORMAL_MAP，场景 SunLight（light_mask 第 2 层，仅照第 2 层）在 light() 中
//   依据 LIGHT_POSITION / LIGHT_VERTEX / LIGHT_COLOR / LIGHT_ENERGY 计算强镜面高光、菲涅尔边缘光与漫射。

const int MAX_DROPS = 32;
const int MAX_BEADS = 10;
const float MARK_CELL = 0.05;        // 自然水痕网格（高度归一化单位）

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
uniform int drop_style = 1;
uniform int drop_count = 0;
// 音符雨滴：x=横向归一化位置，y=头部中心纵向归一化位置，z=头部半径（按高度归一化），w=力度强度(0..1)
uniform vec4 drop_main[MAX_DROPS];
// x=尾迹跨度（按高度归一化，由音符时值决定），y=随机种子(0..1)，z=淡出因子(1=下落中，<1=已落水·小水珠渐隐)，w=额外随机量(0..1)
uniform vec4 drop_extra[MAX_DROPS];

const vec3 BG_TINT = vec3(0.90, 0.94, 0.98);

vec3 sample_bg(vec2 suv) {
	if (wg_enable > 0.001) {
		return wg_glass_bg(bg_tex, suv, canvas_size, bg_size, bg_blur, bg_frost, bg_darken, day_p, BG_TINT);
	}
	vec3 c = glass_bg_sample(bg_tex, clamp(suv, vec2(0.0), vec2(1.0)), canvas_size, bg_size, bg_blur, bg_frost, bg_darken);
	return day_apply(c, day_p) * BG_TINT;
}

vec3 hash32(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yxz + 33.33);
	return fract((p3.xxy + p3.yzz) * p3.zyx);
}

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

// 直线 alpha 合成：把 (color, alpha) 叠到现有 acc 之上；顶层法线写入 nrm_out。
void over(inout vec4 acc, inout vec3 nrm_out, vec3 color, float alpha, vec3 n) {
	alpha = clamp(alpha, 0.0, 1.0);
	if (alpha <= 0.002) {
		return;
	}
	float out_a = alpha + acc.a * (1.0 - alpha);
	if (out_a > 1e-5) {
		acc.rgb = (color * alpha + acc.rgb * acc.a * (1.0 - alpha)) / out_a;
	}
	acc.a = out_a;
	nrm_out = n;
}

// ---- 样式 0：泪滴亮珠（保留原样式） ----
// 泪滴截面着色：返回折射底色；表面法线经 nrm 输出，镜面高光由 light() 计算。
// amp_k(0..1) 折射强度随机量；周围背景轻微缩小拉入 + 暗边轻 / 内侧聚光 / 暖色底部焦散。
vec3 shade_teardrop(vec2 screen_uv, vec2 center_uv, vec2 rel_n, float z, float bright, float amp_k, out vec3 nrm) {
	float amp = mix(0.26, 0.52, amp_k);
	vec2 smp = screen_uv + (center_uv - screen_uv) * amp + rel_n * 0.064 * (0.72 + 0.62 * amp_k);
	vec3 refr = sample_bg(smp);
	// 轻微色散：R / B 通道沿法线方向微微错位
	vec2 disp = rel_n * 0.0050;
	vec3 refr_r = sample_bg(smp + disp);
	vec3 refr_b = sample_bg(smp - disp);
	refr.r = mix(refr.r, refr_r.r, 0.40);
	refr.b = mix(refr.b, refr_b.b, 0.32);

	// 暗边（玻璃厚度）：亮滴风格——暗边轻，主体通透偏亮
	float rim = smoothstep(0.0, 0.55, z);
	refr *= mix(0.50, 1.0, rim);
	// 内侧聚光（越靠球心越亮，透亮暖感）
	refr *= mix(0.92, 1.16, z);

	vec3 wt = day_water_tint(day_p);
	// 底部焦散亮弧：下缘聚光更亮更暖
	float caustic = smoothstep(0.05, 0.80, rel_n.y) * smoothstep(0.02, 0.40, z) * (0.55 + 0.40 * bright);
	refr += vec3(1.0, 0.95, 0.86) * caustic * wt;
	nrm = vec3(rel_n, max(z, 0.0));
	return refr;
}

// ---- 样式 1：原视频复刻（仿真透镜水珠） ----
// 球形水透镜：水珠内部呈现倒立、清晰、高对比的背景倒影（以珠心点对称采样，带边缘场曲）；
// R / B 通道按半径错位产生边缘色散；珠内增强饱和与对比；外缘亮白环 + 右下暗边勾轮廓 + 底部暖焦散。
// rn = 水珠半径（按画面高度归一化的物理尺寸）；rel_n = 归一化珠内坐标（|rel|<1）；z = sqrt(1-|rel|^2)。
vec3 shade_lens(vec2 screen_uv, vec2 center_uv, float rn, float aspect, vec2 rel_n, float z, float bright, float amp_k, out vec3 nrm) {
	float d2 = clamp(dot(rel_n, rel_n), 0.0, 1.0);
	vec2 delta = center_uv - screen_uv;
	// 透镜曲率：中心平缓、边缘更强（场曲 / 鱼眼）；强折射把更大范围的环境倒立收进水珠（真实水珠的广角倒影）
	float lens = mix(1.90, 2.55, amp_k) * (1.0 + 0.42 * d2);
	// 倒立采样：负号 → 以水珠中心点对称翻转，得到真实水珠的倒立倒影
	vec2 shift = vec2(-rel_n.x * rn / aspect, -rel_n.y * rn) * lens;
	vec2 smp = screen_uv + delta * 0.40 + shift;
	// 球差色散：R / B 通道沿径向略微错位（越靠边缘越明显）
	vec2 chroma = vec2(-rel_n.x * rn / aspect, -rel_n.y * rn) * (0.11 * (0.30 + d2));
	vec3 c;
	c.r = sample_bg(smp + chroma).r;
	c.g = sample_bg(smp).g;
	c.b = sample_bg(smp - chroma).b;

	// 倒影增强：更高对比与饱和（像真实水珠里清晰的倒置环境），不提亮整体以免过曝成白团
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(lum), c, 1.18);
	c = max((c - 0.5) * 1.08 + 0.5, vec3(0.0));

	vec3 wt = day_water_tint(day_p);
	// 珠内边缘略压暗（玻璃厚度），底部暖色焦散
	float rim = smoothstep(0.0, 0.55, z);
	c *= mix(0.80, 1.0, rim);
	float caust = smoothstep(0.05, 0.85, rel_n.y) * smoothstep(0.05, 0.55, z) * (0.20 + 0.26 * bright);
	c += vec3(1.0, 0.95, 0.86) * caust * wt * 0.40;

	// 亮边白环：外缘一圈清晰白亮轮廓（左上侧更亮、右下侧收敛），对应参考图水珠的白色高光边
	float edge = smoothstep(0.78, 0.99, d2);
	float lit = 0.42 + 0.58 * smoothstep(-0.35, 0.75, -rel_n.x * 0.45 - rel_n.y * 0.89);
	c += vec3(1.0, 0.985, 0.955) * edge * lit * (0.28 + 0.18 * bright) * wt;
	// 右下暗边勾出轮廓
	c *= 1.0 - 0.24 * edge * (1.0 - lit);
	nrm = normalize(vec3(rel_n * 0.92, max(z, 0.02)));
	return c;
}

// 自然水痕：玻璃上静止的小水珠（只在水面以上，不随曲目移动，不是音符；无流水痕短尾）。
// 每颗水珠的扁长比例、倾斜、大小、亮度、折射强度由网格 hash 派生，避免同质化。
void layer_water_marks(inout vec4 acc, inout vec3 nrm_out, vec2 screen_uv, vec2 asp_uv, float aspect) {
	if (screen_uv.y > 0.775) {
		return;
	}
	vec2 g = asp_uv / MARK_CELL;
	vec2 id = floor(g);
	vec3 h = hash32(id);
	if (h.z < 0.58) {
		return;
	}
	vec3 h2 = hash32(id + vec2(17.3, 5.9));
	vec2 center_cell = (id + 0.5 + (h.xy - 0.5) * 0.62) * MARK_CELL;
	float rr = fract(h.z * 17.31);
	float r = mix(0.0011, 0.0048, rr * rr * 0.62 + rr * 0.38);
	float m_amp = 0.24 + 0.26 * h2.x;
	float m_bright = 0.80 + 0.42 * h2.y;
	vec2 p = asp_uv - center_cell;

	// 小水珠：随机扁长比例 + 轻微倾斜
	float ex = 0.82 + 0.42 * h2.x;
	float ey = 1.02 + 0.58 * h2.y;
	float tilt = (h2.z - 0.5) * 0.55;
	float ct = cos(tilt);
	float st = sin(tilt);
	vec2 pr = vec2(p.x * ct + p.y * st, -p.x * st + p.y * ct);
	vec2 q = vec2(pr.x / (r * ex), pr.y / (r * ey));
	float d2 = dot(q, q);
	if (d2 < 1.0) {
		float z = sqrt(1.0 - d2);
		vec2 center_uv = vec2(center_cell.x / aspect, center_cell.y);
		vec2 smp = screen_uv + (center_uv - screen_uv) * m_amp + vec2(q.x / aspect, q.y) * r * (2.6 + 1.4 * h2.x);
		vec3 refr = sample_bg(smp);
		refr *= mix(0.36, 1.0, smoothstep(0.0, 0.62, z));
		refr *= mix(0.90, 1.08, z);
		float caust = smoothstep(0.18, 0.86, q.y) * smoothstep(0.04, 0.46, z) * (0.24 + 0.26 * h2.y);
		refr += vec3(0.96, 0.98, 1.0) * caust * day_water_tint(day_p);
		refr = mix(refr, refr * 1.06 + vec3(0.012), 0.42);
		// 静止小水珠不参与过强高光：法线略收敛以减弱镜面点
		over(acc, nrm_out, refr, 0.84, normalize(vec3(q.x * 0.48, q.y * 0.48, z)));
	}
}

// 音符雨滴：尾随小水珠（固定留在玻璃上）+ 头部（泪滴亮珠 / 仿真透镜）。
void layer_notes(inout vec4 acc, inout vec3 nrm_out, vec2 screen_uv, vec2 asp_uv, float aspect) {
	for (int i = 0; i < MAX_DROPS; i++) {
		if (i >= drop_count) {
			break;
		}
		vec4 m = drop_main[i];
		vec4 e = drop_extra[i];
		if (m.w <= 0.001) {
			continue;
		}
		vec2 head = vec2(m.x * aspect, m.y);
		float r = m.z;
		float strength = m.w;
		float tail = max(e.x, 0.0);
		float fade = e.z;                    // 1=下落中；<1=已落水，小水珠渐隐
		bool alive = fade > 0.9995;

		// 快速剔除：只有落在「头部包围盒 + 尾迹条带」内的像素才进入重计算。
		if (asp_uv.y < head.y - tail - 0.012 || asp_uv.y > head.y + r * 2.8 || abs(asp_uv.x - head.x) > r * 2.4) {
			continue;
		}

		float seed = e.y + e.w * 0.37;
		// ---- 每滴随机小参数（由种子派生，互相独立）----
		float q1 = hash11(seed * 173.31 + 1.7);   // 头部宽扁
		float q2 = hash11(seed * 217.17 + 4.3);   // 头部纵长
		float q3 = hash11(seed * 291.73 + 8.9);   // 透镜偏移 / 形状随机
		float q4 = hash11(seed * 357.19 + 2.1);   // 形状谐波相位
		float q5 = hash11(seed * 419.53 + 6.7);   // 折射强度
		float q6 = hash11(seed * 487.61 + 3.9);   // 亮度
		float bright = (0.82 + 0.46 * strength) * (0.84 + 0.42 * q6);
		float rx = r * (0.80 + 0.42 * q1);
		float ry = r * (0.95 + 0.55 * q2 * q2);
		float tilt = (q1 - 0.5) * 0.36;
		float ct = cos(tilt);
		float st = sin(tilt);
		vec3 n;

		// ---- 尾随小水珠：头已碾过的路径上固定留在玻璃上的小珠（不是长条） ----
		// 路径格 hash 决定小珠的位置 / 大小 / 扁长 / 有无 / 横向抖动；头经过后出现，超过尾迹跨度（音符时值）渐隐；
		// 音符落水后整串小水珠按 fade 留存渐隐。
		float cellY = max(tail / float(MAX_BEADS - 2), 0.020);
		float j0 = floor((head.y - tail) / cellY);
		int nb = int(ceil(tail / cellY)) + 1;
		for (int b = 0; b < MAX_BEADS; b++) {
			if (b >= nb) {
				break;
			}
			float j = j0 + float(b);
			vec3 hb = hash32(vec2(j * 1.93 + seed * 57.0, seed * 31.7 + 4.2));
			float cy = (j + 0.12 + 0.76 * hb.x) * cellY;
			float up = head.y - cy;
			if (up > tail || cy > head.y - r * 0.40) {
				continue;                     // 只在头已走过、且在音符时值跨度内
			}
			if (hb.y < 0.14) {
				continue;                     // 随机缺珠（轨迹不是等距点列）
			}
			float br = r * (0.19 + 0.21 * hb.z);
			float bx = head.x + (hash11(j * 3.71 + seed * 61.3) - 0.5) * r * 0.95;
			float tail_fade = 1.0 - smoothstep(0.70, 1.0, up / max(tail, 1e-4));
			float a_b = clamp(fade * mix(0.45, 1.0, tail_fade), 0.0, 1.0);
			if (a_b <= 0.003) {
				continue;
			}
			vec2 relb = (asp_uv - vec2(bx, cy)) / vec2(br * (0.88 + 0.26 * hb.x), br * (1.06 + 0.38 * hb.z));
			float d2b = dot(relb, relb);
			if (d2b < 1.0) {
				float zb = sqrt(1.0 - d2b);
				vec2 cuvb = vec2(bx / aspect, cy);
				vec3 refrb;
				if (drop_style == 1) {
					// 小水珠同样是微型透镜：倒立倒影 + 亮边白环，略提亮成散落的小亮点
					refrb = shade_lens(screen_uv, cuvb, br, aspect, relb, zb, bright * 1.10, q5, n);
					refrb = mix(refrb, refrb * 1.10 + vec3(0.020, 0.022, 0.024) * day_water_tint(day_p), 0.35);
				} else {
					refrb = shade_teardrop(screen_uv, cuvb, relb, zb, bright * 1.12, q5, n);
				}
				over(acc, nrm_out, refrb, 0.94 * a_b, n);
			}
		}

		if (!alive) {
			continue;
		}

		// ---- 头部（两种样式，随设置切换） ----
		vec2 hp = asp_uv - head;
		if (drop_style == 1) {
			// 原视频复刻：不规则圆润水珠（低阶谐波扰动轮廓、轻微上收下坠）+ 球形透镜倒影
			float ang = atan(hp.x, -hp.y);    // 0 在正上方
			float wob = 1.0 + 0.085 * sin(ang * 2.0 + seed * 9.0 + q4 * 6.283)
				+ 0.065 * sin(ang * 3.0 + seed * 17.0 + q1 * 6.283)
				+ 0.035 * sin(ang * 5.0 + seed * 23.7 + q2 * 6.283);
			vec2 hpr = vec2(hp.x * ct + hp.y * st, -hp.x * st + hp.y * ct);
			vec2 q = hpr / vec2(rx * wob, ry * wob);
			q.x /= mix(0.86, 1.0, smoothstep(-1.0, 0.25, q.y));
			float d2 = dot(q, q);
			// 外圈柔光晕（暖白宽晕，梦幻光感）
			float halo = exp(-d2 * 1.9) * (0.12 + 0.12 * q6) * (0.75 + 0.5 * strength);
			if (halo > 0.004) {
				over(acc, nrm_out, mix(vec3(1.0), day_water_tint(day_p), 0.30), halo, vec3(0.0, 0.0, 1.0));
			}
			if (d2 < 1.0) {
				float z = sqrt(1.0 - d2);
				vec2 cuv = vec2(head.x / aspect, head.y);
				float rn = r * (0.86 + 0.16 * q1);
				vec3 refr = shade_lens(screen_uv, cuv, rn, aspect, vec2(q.x, q.y), z, bright, q3, n);
				over(acc, nrm_out, refr, 0.965, n);
			}
		} else {
			// 泪滴亮珠：泪滴形（朝上方收窄）+ 随机宽扁 / 纵长 / 倾斜
			vec2 hpr = vec2(hp.x * ct + hp.y * st, -hp.x * st + hp.y * ct);
			vec2 q = vec2(hpr.x / rx, hpr.y / ry);
			q.x /= mix(0.72, 1.0, smoothstep(-1.0, 0.35, q.y));
			float d2 = dot(q, q);
			float halo = exp(-d2 * 2.1) * (0.10 + 0.10 * q6) * (0.7 + 0.5 * strength);
			if (halo > 0.004) {
				over(acc, nrm_out, mix(vec3(1.0), day_water_tint(day_p), 0.35), halo, vec3(0.0, 0.0, 1.0));
			}
			if (d2 < 1.0) {
				float z = sqrt(1.0 - d2);
				vec2 cuv = vec2(head.x / aspect, head.y);
				vec3 refr = shade_teardrop(screen_uv, cuv, vec2(q.x, q.y), z, bright, q5, n);
				over(acc, nrm_out, refr, 0.96, n);
			}
		}
	}
}

void fragment() {
	vec2 suv = SCREEN_UV;
	float aspect = canvas_size.x / max(canvas_size.y, 1.0);
	vec2 asp_uv = vec2(suv.x * aspect, suv.y);
	vec3 nrm = vec3(0.0, 0.0, 1.0);
	vec4 acc = vec4(0.0);
	layer_water_marks(acc, nrm, suv, asp_uv, aspect);
	layer_notes(acc, nrm, suv, asp_uv, aspect);
	NORMAL_MAP = nrm * 0.5 + 0.5;
	COLOR = acc;
}

// 真实 2D 光照（史诗梦幻加强版）：太阳 PointLight2D（画面外远处）照射水珠法线产生强镜面高光、菲涅尔边缘光与漫射。
// 非水体像素（NORMAL 为 (0,0,1)）不叠加任何光，保持透明。
void light() {
	if (NORMAL.z >= 0.9995) {
		LIGHT = vec4(0.0);
	} else {
		vec3 n = normalize(NORMAL);
		// 点光源太阳在画面外远处：由 LIGHT_POSITION - LIGHT_VERTEX 得到指向光源的方向（屏幕空间）。
		vec3 tl = LIGHT_POSITION - LIGHT_VERTEX;
		vec3 l = normalize(vec3(normalize(tl.xy + vec2(1e-6)), 0.62));
		vec3 v = vec3(0.0, 0.0, 1.0);
		vec3 h = normalize(l + v);
		float ndl = max(dot(n, l), 0.0);
		float ndh = max(dot(n, h), 0.0);
		// 加强光影：紧致主高光 + 中频亮斑 + 宽幅柔光；菲涅尔边缘更亮（史诗 / 梦幻）
		float spec = pow(ndh, 170.0) * 5.2 + pow(ndh, 30.0) * 0.78 + pow(ndh, 8.0) * 0.15;
		float fres = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 2.2);
		float gain = (drop_style == 1) ? 1.05 : 1.0;
		LIGHT = vec4(LIGHT_COLOR.rgb * LIGHT_ENERGY * (spec + fres * 0.38 + ndl * 0.16) * gain, 1.0);
	}
}
