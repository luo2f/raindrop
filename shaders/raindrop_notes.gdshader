shader_type canvas_item;

// 雨滴层（全屏叠加）：雨滴即音符，无环境雨——和弦 = 同一时刻多个音符 = 多颗雨滴。
// 参照参考视频《水没都市》的雨效：
//   小水珠：白色亮珠（略纵长）+ 极短向上拖影 + 柔光，尺寸随力度；
//   近景大水珠（按 hash 与力度挑出部分音符）：半透明水珠，折射背景 + 左上高光 + 底部焦散 + 暗边；
//   水流方向向下，抵达水面（start_sec）即消失，落水水花由 WaterSurface（water_line.gdshader）绘制。
// 背景采样经 glass_bg.gdshaderinc（与背景层同一套玻璃处理）并叠加 day_cycle.gdshaderinc 的时间色调。

const int MAX_DROPS = 64;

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
// 雨滴：x=横向归一化位置，y=头部中心纵向归一化位置，z=半径（按高度归一化），w=力度强度(0..1)
uniform vec4 drop_main[MAX_DROPS];
// x=随机种子(0..1)，y=类型（0 小水珠 / 1 近景大水珠），z=纵长比，w=保留
uniform vec4 drop_extra[MAX_DROPS];

const vec3 BG_TINT = vec3(0.90, 0.94, 0.98);

vec3 sample_bg(vec2 suv) {
	vec3 c = glass_bg_sample(bg_tex, suv, canvas_size, bg_size, bg_blur, bg_frost, bg_darken);
	c = day_apply(c, day_p);
	return c * BG_TINT;
}

// 小水珠：白色亮珠 + 极短上拖影 + 柔光。
vec3 draw_small_drop(vec3 col, vec2 rel, float r, float elong, float bright, vec3 wt) {
	vec2 q = vec2(rel.x, rel.y / max(elong, 1.0)) / r;
	float d = length(q);
	if (d > 2.8) {
		return col;
	}
	float core = smoothstep(1.0, 0.58, d);
	float halo = smoothstep(2.8, 0.8, d) * 0.20;
	float alpha = clamp(core + halo, 0.0, 1.0) * 0.92;
	vec3 cbody = mix(wt * 0.92, vec3(1.0, 0.995, 0.98), core);
	col = mix(col, cbody, alpha);
	// 左上高光点
	float hi = smoothstep(0.42, 0.0, length(q - vec2(-0.28, -0.30)));
	col += vec3(1.0) * hi * 0.40 * bright;
	// 极短拖影（上方，低强度）
	float ty = -rel.y;
	if (ty > 0.0 && ty < r * 2.4) {
		float k = ty / (r * 2.4);
		float w = r * 0.62 * (1.0 - k);
		float ax = abs(rel.x) / max(w, 1e-4);
		float tm = smoothstep(1.0, 0.15, ax) * (1.0 - k) * (1.0 - k);
		col = mix(col, wt, tm * 0.28);
	}
	return col;
}

// 近景大水珠：水滴形（球面 + 轻微不规则），折射背景 + 高光 + 底部焦散 + 暗边。
vec3 draw_big_drop(vec3 col, vec2 screen_uv, vec2 center_uv, vec2 rel, float r, float elong, float seed, float bright, vec3 wt) {
	vec2 q = vec2(rel.x, rel.y / max(elong, 1.0)) / r;
	// 轻微不规则摆动 + 上半部略收窄（水滴感）
	q.x += sin(q.y * 2.6 + seed * 6.283) * 0.10;
	float tip = smoothstep(0.0, -1.0, q.y);
	q.x *= 1.0 - 0.12 * tip;
	float d2 = dot(q, q);
	if (d2 >= 1.0) {
		return col;
	}
	float z = sqrt(1.0 - d2);
	// 折射背景（向中心收缩 + 法线偏移）
	vec2 smp = screen_uv + (center_uv - screen_uv) * 0.34 + q * 0.030;
	vec3 refr = sample_bg(smp);
	// 暗边
	float rim = smoothstep(0.0, 0.60, z);
	refr *= mix(0.62, 1.0, rim);
	// 底部焦散亮弧
	float caustic = smoothstep(0.15, 0.75, q.y) * smoothstep(0.05, 0.55, z) * 0.28;
	refr += wt * caustic * bright;
	// 主高光（左上）+ 柔和光晕
	vec3 N = vec3(q, z);
	vec3 L = normalize(vec3(-0.45, -0.58, 0.68));
	float spec = pow(max(dot(N, L), 0.0), 42.0);
	float glow = pow(max(dot(N, L), 0.0), 8.0) * 0.10;
	refr += vec3(1.0, 0.99, 0.96) * (spec * 2.4 + glow) * bright;
	// 带一点水色
	refr = mix(refr, refr * wt * 1.08, 0.25);
	return mix(col, refr, 0.94);
}

vec3 layer_drops(vec3 col, vec2 screen_uv, vec2 asp_uv, float aspect) {
	vec3 wt = day_water_tint(day_p);
	for (int i = 0; i < MAX_DROPS; i++) {
		if (i >= drop_count) {
			break;
		}
		vec4 m = drop_main[i];
		vec4 e = drop_extra[i];
		if (m.w <= 0.001) {
			continue;
		}
		vec2 c = vec2(m.x * aspect, m.y);
		vec2 rel = asp_uv - c;
		float r = m.z;
		float bright = 0.75 + 0.5 * m.w;
		if (e.y < 0.5) {
			col = draw_small_drop(col, rel, r, e.z, bright, wt);
		} else {
			vec2 cuv = vec2(c.x / aspect, c.y);
			col = draw_big_drop(col, screen_uv, cuv, rel, r, e.z, e.x, bright, wt);
		}
	}
	return col;
}

void fragment() {
	vec2 suv = SCREEN_UV;
	float aspect = canvas_size.x / max(canvas_size.y, 1.0);
	vec2 asp_uv = vec2(suv.x * aspect, suv.y);
	vec3 col = sample_bg(suv);
	col = layer_drops(col, suv, asp_uv, aspect);
	COLOR = vec4(col, 1.0);
}
