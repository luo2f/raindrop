shader_type canvas_item;

// 玻璃雨滴层（透明叠加，参与 Godot 2D 光照，绘于水面层之上）。
// 雨滴本身即音符：每颗音符 = 一条沿玻璃下流的水迹（长条，长度 = 音符时值）+ 前端一颗泪滴形水珠头；
// 另有不随音符移动的自然水痕（静止小水珠 + 少量极淡短水痕，只在上半玻璃、水面以上）。
// 每颗雨滴 / 每个水痕由种子派生多重随机小参数（大小、宽扁 / 纵长、倾斜、水迹宽窄与摆动、折射强度、
// 亮度、残珠数量与位置、收口张力），避免所有水滴同一形态。
// 本层只绘制水体（alpha 混合）：非水体像素 alpha=0，透出下方的背景 / 水面层。
// 光照（真实 2D 光照管线）：碎片算出表面法线写入 NORMAL_MAP，场景 PointLight2D 太阳光（SunLight，cull mask=2）
//   在 light() 中依据 LIGHT_POSITION / LIGHT_VERTEX / LIGHT_COLOR / LIGHT_ENERGY 计算强镜面高光、菲涅尔与漫射。
// 折射：背景经 glass_bg.gdshaderinc 处理（与背景层同一套模糊 / 毛玻璃 / 暗化）再施加 day_cycle 时间色调；
//   水珠有暗边、内侧聚光、底部焦散亮弧与轻微色散。
// 背景采样不读屏幕纹理（避免与后处理层的 hint_screen_texture 在兼容渲染器下冲突）。

const int MAX_DROPS = 32;
const float MARK_CELL = 0.05;        // 自然水痕网格（高度归一化单位）
const float MARK_TRAIL_PROB = 0.32;  // 自然水珠带短水痕的比例

#include "res://shaders/glass_bg.gdshaderinc"
#include "res://shaders/day_cycle.gdshaderinc"

uniform sampler2D bg_tex : source_color, repeat_disable, filter_linear;
uniform vec2 bg_size = vec2(1820.0, 899.0);
uniform vec2 canvas_size = vec2(1280.0, 720.0);
uniform float bg_blur = 0.0;
uniform float bg_frost = 0.0;
uniform float bg_darken = 0.0;
uniform float day_p = 0.0;
uniform int drop_count = 0;
// 音符雨滴：x=横向归一化位置，y=头部中心纵向归一化位置，z=头部半径（按高度归一化），w=力度强度(0..1)
uniform vec4 drop_main[MAX_DROPS];
// x=水迹长度（按高度归一化，由音符时值决定），y=随机种子(0..1)，z/w=每滴额外随机数(0..1)
uniform vec4 drop_extra[MAX_DROPS];

const vec3 BG_TINT = vec3(0.90, 0.94, 0.98);

vec3 sample_bg(vec2 suv) {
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

// 单个水珠 / 水迹截面着色：返回折射底色（未加光照）；表面法线经 nrm 输出，镜面高光由 light() 计算。
// amp_k(0..1) 折射强度随机量；tail_k=1 表示水迹条截面（0 为水珠头）。
vec3 shade_drop(vec2 screen_uv, vec2 center_uv, vec2 rel_n, float z, float bright, float tail_k, float amp_k, out vec3 nrm) {
	float amp = mix(0.26, 0.52, amp_k) * mix(1.0, 0.70, tail_k);
	vec2 smp = screen_uv + (center_uv - screen_uv) * amp + rel_n * mix(0.064, 0.034, tail_k) * (0.72 + 0.62 * amp_k);
	vec3 refr = sample_bg(smp);
	// 轻微色散：R / B 通道沿法线方向微微错位（只在珠体明显，水迹条几乎无色边）
	vec2 disp = rel_n * mix(0.0050, 0.0012, tail_k);
	vec3 refr_r = sample_bg(smp + disp);
	vec3 refr_b = sample_bg(smp - disp);
	refr.r = mix(refr.r, refr_r.r, 0.40);
	refr.b = mix(refr.b, refr_b.b, 0.32);

	// 暗边（玻璃厚度）：参照原视频亮滴风格——暗边轻，主体通透偏亮
	float rim = smoothstep(0.0, 0.55, z);
	refr *= mix(mix(0.50, 0.42, tail_k), 1.0, rim);
	// 内侧聚光（越靠球心越亮，透亮暖感）
	refr *= mix(0.92, 1.16, z);

	vec3 wt = day_water_tint(day_p);
	// 底部焦散亮弧：下缘聚光更亮更暖（加强光影对比）
	float caustic = smoothstep(0.05, 0.80, rel_n.y) * smoothstep(0.02, 0.40, z) * (0.55 + 0.40 * bright);
	refr += vec3(1.0, 0.95, 0.86) * caustic * (1.0 - tail_k * 0.65) * wt;

	// 水迹条：薄水膜半透明白 + 柔和双侧边光 + 流动明暗
	refr = mix(refr, refr * 1.04 + vec3(0.022, 0.026, 0.030), tail_k * 0.38);
	float side = smoothstep(0.68, 0.97, abs(rel_n.x)) * tail_k;
	refr += vec3(0.90, 0.94, 1.0) * side * 0.18 * bright * wt;

	// 水迹条法线收敛（避免细尾变成一条刺眼亮针）
	nrm = vec3(rel_n * (1.0 - 0.55 * tail_k), max(z, 0.0));
	return refr;
}

// 自然水痕：玻璃上静止的小水珠 + 少量淡淡的短水痕（只在水面以上，不随风 / 时间移动，不是音符）。
// 每个水痕的扁长比例、倾斜、大小、亮度、折射强度均由网格 hash 派生，避免同质化。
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

	// 短水痕：在水珠上方，极淡、宽度细、略弯
	if (h.x > (1.0 - MARK_TRAIL_PROB) && p.y < 0.0) {
		float len = r * mix(2.2, 6.0, h.y);
		float k = (-p.y) / len;
		if (k < 1.0) {
			float w = r * mix(0.36, 0.60, h2.z) * (1.0 - 0.58 * k);
			float wob = sin(k * (5.5 + 4.0 * h2.x) + h.x * 20.0) * r * (0.16 + 0.20 * h2.y) * k;
			float ax = (p.x - wob) / max(w, 1e-5);
			if (abs(ax) < 1.0) {
				float zt = sqrt(max(0.0, 1.0 - ax * ax));
				vec2 smp = screen_uv + p * (0.40 + 0.30 * h2.z);
				vec3 refr = sample_bg(smp);
				refr *= mix(0.86, 1.06, zt);
				refr += vec3(0.028, 0.033, 0.040) * zt * day_water_tint(day_p);
				over(acc, nrm_out, refr, (1.0 - k) * (0.34 + 0.28 * h2.x) * m_bright, vec3(ax * 0.55, 0.0, zt));
			}
		}
	}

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

// 音符雨滴：水迹条（头上方）+ 残珠 + 泪滴形水珠头（最后绘制盖住接缝）。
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
		float seed = e.y + e.z * 0.61 + e.w * 0.37;
		// ---- 每滴随机小参数（由种子派生，互相独立）----
		float q1 = hash11(seed * 173.31 + 1.7);   // 头部宽扁
		float q2 = hash11(seed * 217.17 + 4.3);   // 头部纵长 / 倾斜
		float q3 = hash11(seed * 291.73 + 8.9);   // 水迹宽窄
		float q4 = hash11(seed * 357.19 + 2.1);   // 水迹摆动幅度 / 频率
		float q5 = hash11(seed * 419.53 + 6.7);   // 折射强度
		float q6 = hash11(seed * 487.61 + 3.9);   // 亮度
		float q7 = hash11(seed * 557.93 + 5.1);   // 尾部收口 / 渐隐
		float q8 = hash11(seed * 631.37 + 0.7);   // 残珠数量
		float bright = (0.82 + 0.46 * strength) * (0.84 + 0.42 * q6);
		float tail = e.x * (0.74 + 0.50 * q7);
		float rx = r * (0.80 + 0.42 * q1);
		float ry = r * (0.95 + 0.55 * q2 * q2);
		float tilt = (q1 - 0.5) * 0.36;
		vec3 n;

		// ---- 水迹条：在头上方；窄于头、不规则收窄、多频摆动、尾端圆角、沿程渐隐 ----
		float up = head.y - asp_uv.y;
		if (tail > 0.0001 && up > 0.0 && up < tail) {
			float k = up / tail;                      // 0 靠头 .. 1 尾端
			float f1 = 1.8 + 2.2 * q4;
			float f2 = 4.6 + 2.8 * q1;
			float sw_amp = r * (0.30 + 0.52 * q4);
			float sw = (sin(k * f1 * 3.14159 + seed * 6.283) * 0.62
				+ sin(k * f2 * 3.14159 + seed * 17.1) * 0.38) * sw_amp * pow(k, 1.10);
			float cx = head.x + sw;
			// 水迹比珠头窄（细流水痕）：半宽约头径 30%–52%，向上不规则收细
			float w = r * (0.30 + 0.24 * q3);
			w *= mix(1.0, 0.52, smoothstep(0.20, 0.95, k));
			w *= 1.0 + 0.22 * sin(k * (8.0 + 9.0 * q3) * 3.14159 + seed * 23.0) + 0.08 * sin(k * 31.0 + seed * 7.0);
			w *= sqrt(clamp((1.0 - k) / 0.06, 0.0, 1.0));          // 尾端圆角
			w *= 0.72 + 0.28 * smoothstep(0.0, 0.05, k);           // 靠头略收，与珠头衔接
			float dx = asp_uv.x - cx;
			float ax = dx / max(w, 1e-5);
			if (abs(ax) < 1.0) {
				float z = sqrt(max(0.0, 1.0 - ax * ax));
				vec2 cuv = vec2(cx / aspect, asp_uv.y);
				float fade = 1.0 - (0.12 + 0.30 * q7) * smoothstep(0.55, 0.98, k);
				float flow = 0.86 + 0.14 * sin(k * (26.0 + 18.0 * q4) + seed * 40.0);
				float tb = bright * mix(1.0, 0.62, k) * flow;
				vec3 refr = shade_drop(screen_uv, cuv, vec2(ax, 0.0), z, tb, 1.0, q5, n);
				// 水迹薄而半透明，透明度随滴差异（有的几乎透明只剩一道亮边，有的较清晰）
				float ta = (0.42 + 0.40 * z) * (0.48 + 0.48 * q6);
				over(acc, nrm_out, refr, fade * ta, n);
			}

			// 沿水迹的残珠 1–2 颗（随机有无 / 位置 / 大小，独立球面高光）
			for (int b = 0; b < 2; b++) {
				float qb = hash11(seed * (701.3 + 61.0 * float(b)) + 2.7 + float(b) * 3.1);
				if (b == 0 && q8 < 0.30) {
					continue;
				}
				float kb = (b == 0) ? (0.20 + 0.32 * qb) : (0.56 + 0.30 * q7);
				if (kb >= 0.94) {
					continue;
				}
				float br = r * (0.18 + 0.20 * qb) * (1.0 - 0.35 * kb);
				float bsw = (sin(kb * f1 * 3.14159 + seed * 6.283) * 0.65
					+ sin(kb * f2 * 3.14159 + seed * 17.1) * 0.35) * sw_amp * pow(kb, 1.25);
				vec2 bc = vec2(head.x + bsw, head.y - kb * tail);
				vec2 relb = (asp_uv - bc) / vec2(br * (0.86 + 0.30 * qb), br * (1.04 + 0.36 * q7));
				float d2b = dot(relb, relb);
				if (d2b < 1.0) {
					float zb = sqrt(1.0 - d2b);
					vec2 cuvb = vec2(bc.x / aspect, bc.y);
					vec3 refrb = shade_drop(screen_uv, cuvb, relb, zb, bright * 1.12, 0.0, q5, n);
					over(acc, nrm_out, refrb, 0.94, n);
				}
			}
		}

		// ---- 水珠头：泪滴形（上窄下宽）+ 随机宽扁 / 纵长 / 倾斜；绘于水迹之上 ----
		vec2 hp = asp_uv - head;
		vec2 hpr = vec2(hp.x * cos(tilt) + hp.y * sin(tilt), -hp.x * sin(tilt) + hp.y * cos(tilt));
		vec2 q = vec2(hpr.x / rx, hpr.y / ry);
		q.x /= mix(0.72, 1.0, smoothstep(-1.0, 0.35, q.y));      // 朝水迹方向收窄
		float d2 = dot(q, q);
		// 外圈柔光晕（亮滴在光里微微晕开）
		float halo = exp(-d2 * 2.1) * (0.10 + 0.10 * q6) * (0.7 + 0.5 * strength);
		if (halo > 0.004) {
			over(acc, nrm_out, mix(vec3(1.0), day_water_tint(day_p), 0.35), halo, vec3(0.0, 0.0, 1.0));
		}
		if (d2 < 1.0) {
			float z = sqrt(1.0 - d2);
			vec2 cuv = vec2(head.x / aspect, head.y);
			vec3 refr = shade_drop(screen_uv, cuv, vec2(q.x, q.y), z, bright, 0.0, q5, n);
			over(acc, nrm_out, refr, 0.96, n);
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

// 真实 2D 光照：太阳 PointLight2D（画面外远处）照射水珠 / 水迹法线产生的强镜面高光、菲涅尔边缘光与漫射。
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
		// 加强光影：紧致主高光 + 中频亮斑 + 宽幅微光；菲涅尔边缘更亮
		float spec = pow(ndh, 130.0) * 5.2 + pow(ndh, 26.0) * 0.82 + pow(ndh, 8.0) * 0.13;
		float fres = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 2.4);
		LIGHT = vec4(LIGHT_COLOR.rgb * LIGHT_ENERGY * (spec + fres * 0.50 + ndl * 0.16), 1.0);
	}
}
