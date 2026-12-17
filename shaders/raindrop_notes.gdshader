shader_type canvas_item;

// 玻璃雨滴层（透明叠加，参与 Godot 2D 光照，绘于水面层之上）。
// 雨滴本身即音符：每颗音符 = 一条沿玻璃下流的水迹（长条，长度 = 音符时值）+ 前端一颗水珠头；
// 另有不随音符移动的自然水痕（静止小水珠 + 少量极淡短水痕，只在上半玻璃、水面以上）。
// 本层只绘制水体（alpha 混合）：非水体像素 alpha=0，透出下方的背景 / 水面层。
// 光照（真实 2D 光照管线）：碎片算出表面法线写入 NORMAL_MAP，场景 DirectionalLight2D（SunLight，cull mask=2）
//   在 light() 中依据 LIGHT_DIRECTION / LIGHT_COLOR / LIGHT_ENERGY 计算镜面高光、菲涅尔与漫射。
// 折射：背景经 glass_bg.gdshaderinc 处理（与背景层同一套模糊 / 毛玻璃 / 暗化）再施加 day_cycle 时间色调。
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
// x=水迹长度（按高度归一化，由音符时值决定），y=随机种子(0..1)，z/w=保留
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

// 单个水珠 / 水迹截面着色：返回折射底色（未加光照）；表面法线经 nrm 输出，高光由 light() 计算。
vec3 shade_drop(vec2 screen_uv, vec2 center_uv, vec2 rel_n, float z, float bright, float tail_k, out vec3 nrm) {
	float amp = mix(0.40, 0.26, tail_k);
	vec2 smp = screen_uv + (center_uv - screen_uv) * amp + rel_n * mix(0.036, 0.022, tail_k);
	vec3 refr = sample_bg(smp);
	// 边部压暗（水珠边缘的暗环；水迹条稍轻，避免条身发虚）
	float rim = smoothstep(0.0, 0.60, z);
	refr *= mix(mix(0.58, 0.74, tail_k), 1.0, rim);
	// 球体内部消光：越厚越暗，增加体积感
	refr *= mix(0.88, 1.0, z);
	vec3 wt = day_water_tint(day_p);
	// 底部焦散亮弧（水珠下缘聚光亮带；水迹条 rel_n.y=0 不触发）
	float caustic = smoothstep(0.15, 0.75, rel_n.y) * smoothstep(0.05, 0.55, z) * 0.30;
	refr += vec3(0.95, 0.98, 1.0) * caustic * bright * (1.0 - tail_k * 0.7) * wt;
	// 水迹条：水膜泛白 + 两侧边光，保证在模糊背景上仍读作一条水迹
	refr = mix(refr, refr * 1.06 + vec3(0.020, 0.024, 0.030), tail_k * 0.55);
	float side = smoothstep(0.80, 0.98, abs(rel_n.x)) * tail_k;
	refr += vec3(0.85, 0.92, 1.0) * side * 0.08 * bright * wt;
	nrm = vec3(rel_n, max(z, 0.0));
	return refr;
}

// 自然水痕：玻璃上静止的小水珠 + 少量淡淡的短水痕（只在水面以上，不随风 / 时间移动，不是音符）。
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
	vec2 center_cell = (id + 0.5 + (h.xy - 0.5) * 0.62) * MARK_CELL;
	float rr = fract(h.z * 17.31);
	float r = mix(0.0012, 0.0044, rr * rr * 0.65 + rr * 0.35);
	vec2 p = asp_uv - center_cell;

	// 短水痕：在水珠上方，极淡、宽度细、略弯
	if (h.x > (1.0 - MARK_TRAIL_PROB) && p.y < 0.0) {
		float len = r * mix(2.4, 5.5, h.y);
		float k = (-p.y) / len;
		if (k < 1.0) {
			float w = r * 0.52 * (1.0 - 0.55 * k);
			float wob = sin(k * 7.0 + h.x * 20.0) * r * 0.22 * k;
			float ax = (p.x - wob) / max(w, 1e-5);
			if (abs(ax) < 1.0) {
				float zt = sqrt(max(0.0, 1.0 - ax * ax));
				vec2 smp = screen_uv + p * 0.55;
				vec3 refr = sample_bg(smp);
				refr *= mix(0.94, 1.0, zt);
				refr += vec3(0.025, 0.030, 0.036) * zt * day_water_tint(day_p);
				over(acc, nrm_out, refr, (1.0 - k) * 0.55, vec3(ax * 0.55, 0.0, zt));
			}
		}
	}

	// 小水珠（略纵长）
	vec2 q = vec2(p.x / r, p.y / (r * 1.10));
	float d2 = dot(q, q);
	if (d2 < 1.0) {
		float z = sqrt(1.0 - d2);
		vec2 center_uv = vec2(center_cell.x / aspect, center_cell.y);
		vec2 smp = screen_uv + (center_uv - screen_uv) * 0.30 + vec2(q.x / aspect, q.y) * r * 3.2;
		vec3 refr = sample_bg(smp);
		refr *= mix(0.62, 1.0, smoothstep(0.0, 0.66, z));
		float caust = smoothstep(0.20, 0.86, q.y) * smoothstep(0.05, 0.50, z) * 0.20;
		refr += vec3(0.92, 0.96, 1.0) * caust * day_water_tint(day_p);
		refr = mix(refr, refr * 1.06 + vec3(0.012), 0.45);
		// 静止小水珠不参与过强高光：法线略收敛以减弱镜面点
		over(acc, nrm_out, refr, 0.82, normalize(vec3(q.x * 0.45, q.y * 0.45, z)));
	}
}

// 音符雨滴：水迹条（头上方）+ 水珠头（下端，最后绘制盖住接缝）。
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
		float bright = 0.72 + 0.55 * m.w;
		float seed = e.y;
		float tail = e.x;
		vec3 n;

		// ---- 水迹条：在头上方，等宽长条 + 尾端圆角收口 + 轻微波动 ----
		float up = head.y - asp_uv.y;
		if (tail > 0.0001 && up > 0.0 && up < tail) {
			float k = up / tail;                      // 0 靠头 .. 1 尾端
			// 半宽：靠头与珠身衔接，主体保持接近头宽的条状，尾端 5% 收圆。
			float w = r * mix(1.0, 0.92, smoothstep(0.0, 0.10, k));
			w *= 1.0 + 0.04 * sin(k * 14.0 + seed * 9.0);
			w *= sqrt(clamp((1.0 - k) / 0.05, 0.0, 1.0));
			float sway = sin(k * 6.0 + seed * 6.2831) * r * 0.30 * k;
			float dx = asp_uv.x - (head.x + sway);
			float ax = dx / max(w, 1e-5);
			if (abs(ax) < 1.0) {
				float z = sqrt(max(0.0, 1.0 - ax * ax));
				vec2 cuv = vec2((head.x + sway) / aspect, asp_uv.y);
				float fade = 1.0 - 0.32 * smoothstep(0.60, 0.98, k);
				float tb = bright * mix(1.0, 0.70, k);
				vec3 refr = shade_drop(screen_uv, cuv, vec2(ax, 0.0), z, tb, 1.0, n);
				over(acc, nrm_out, refr, fade, n);
			}
		}

		// ---- 水珠头：圆珠，绘于水迹之上 ----
		vec2 rel = (asp_uv - head) / r;
		float d2 = dot(rel, rel);
		if (d2 < 1.0) {
			float z = sqrt(1.0 - d2);
			vec2 cuv = vec2(head.x / aspect, head.y);
			vec3 refr = shade_drop(screen_uv, cuv, rel, z, bright, 0.0, n);
			over(acc, nrm_out, refr, 0.97, n);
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

// 真实 2D 光照：太阳 DirectionalLight2D 照射水珠 / 水迹法线产生的镜面高光、菲涅尔边缘光与漫射。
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
		float spec = pow(ndh, 96.0) * 2.3 + pow(ndh, 20.0) * 0.18;
		float fres = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 3.0);
		LIGHT = vec4(LIGHT_COLOR.rgb * LIGHT_ENERGY * (spec + fres * 0.16 + ndl * 0.04), 1.0);
	}
}
