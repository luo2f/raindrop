shader_type canvas_item;

// 玻璃雨滴层（全屏叠加）。雨滴本身即音符：每颗音符 = 一条沿玻璃下流的水迹（长条） + 水迹前端的水珠头。
//   - 水迹长度由音符时值决定（脚本按 duration_sec 换算为 tail 长度，见 waterfall_visualizer.gd）；
//   - 水迹是条：等宽圆柱截面 + 尾端圆角收口 + 轻微横向摆动，靠头处与珠身圆滑衔接；
//   - 水珠是头：圆珠（球面法线），高光 / 暗边 / 底部焦散 / 折射背景；
//   - 音符抵达水面（start_sec）时整条随头一起消失，不留残余（结束即无）。
// 无环境珠 / 静态珠：画面上的每一条水迹都对应一个真实音符。
// 背景折射经 glass_bg.gdshaderinc 统一施加高斯模糊 / 毛玻璃 / 暗化（与背景层一致）；不读取屏幕纹理。

const int MAX_DROPS = 32;

#include "res://shaders/glass_bg.gdshaderinc"

uniform sampler2D bg_tex : source_color, repeat_disable, filter_linear;
uniform vec2 bg_size = vec2(1820.0, 899.0);
uniform vec2 canvas_size = vec2(1280.0, 720.0);
uniform float bg_blur = 0.0;
uniform float bg_frost = 0.0;
uniform float bg_darken = 0.0;
uniform int drop_count = 0;
// 音符雨滴：x=横向归一化位置，y=头部中心纵向归一化位置，z=头部半径（按高度归一化），w=力度强度(0..1)
uniform vec4 drop_main[MAX_DROPS];
// x=水迹长度（按高度归一化，由音符时值决定），y=随机种子(0..1)，z/w=保留
uniform vec4 drop_extra[MAX_DROPS];

const vec3 BG_TINT = vec3(0.90, 0.94, 0.98);

vec3 sample_bg(vec2 suv) {
	return glass_bg_sample(bg_tex, suv, canvas_size, bg_size, bg_blur, bg_frost, bg_darken) * BG_TINT;
}

// 单个水珠截面着色：rel_n 为珠内单位圆坐标（长度 < 1），z 为柱面 / 球面高度（0 边缘..1 中心）。
// center_uv 为折射压缩中心（屏幕 UV）；tail_k 0=圆头 1=水迹条（折射与高光减弱）。
vec3 shade_drop(vec3 col, vec2 screen_uv, vec2 center_uv, vec2 rel_n, float z, float bright, float tail_k) {
	float amp = mix(0.40, 0.26, tail_k);
	vec2 smp = screen_uv + (center_uv - screen_uv) * amp + rel_n * mix(0.036, 0.022, tail_k);
	vec3 refr = sample_bg(smp);
	// 边部压暗（水珠边缘的暗环；水迹条稍轻，避免条身发虚）
	float rim = smoothstep(0.0, 0.60, z);
	refr *= mix(mix(0.58, 0.74, tail_k), 1.0, rim);
	// 底部焦散亮弧（水珠下缘的聚光亮带；水迹条 rel_n.y=0 不触发）
	float caustic = smoothstep(0.15, 0.75, rel_n.y) * smoothstep(0.05, 0.55, z) * 0.30;
	refr += vec3(0.95, 0.98, 1.0) * caustic * bright * (1.0 - tail_k * 0.7);
	refr = mix(refr, refr * vec3(1.02, 1.03, 1.05), 0.5);
	// 水迹条：水膜泛白 + 两侧边光，保证在模糊背景上仍读作一条水迹
	refr = mix(refr, refr * 1.06 + vec3(0.020, 0.024, 0.030), tail_k * 0.55);
	float side = smoothstep(0.80, 0.98, abs(rel_n.x)) * tail_k;
	refr += vec3(0.85, 0.92, 1.0) * side * 0.08 * bright;
	// 主高光（左上）：紧致白点 + 柔和光晕
	vec3 N = vec3(rel_n, z);
	vec3 L = normalize(vec3(-0.45, -0.58, 0.68));
	float spec = pow(max(dot(N, L), 0.0), 48.0);
	float glow = pow(max(dot(N, L), 0.0), 9.0) * 0.10;
	refr += vec3(1.0, 0.99, 0.96) * (spec * 2.6 + glow) * bright;
	return mix(col, refr, 0.97);
}

// 音符雨滴：水迹条（头上方）+ 水珠头（下端，最后绘制盖住接缝）。
vec3 layer_notes(vec3 col, vec2 screen_uv, vec2 asp_uv, float aspect) {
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
				vec3 shaded = shade_drop(col, screen_uv, cuv, vec2(ax, 0.0), z, tb, 1.0);
				col = mix(col, shaded, fade);
			}
		}

		// ---- 水珠头：圆珠，绘于水迹之上 ----
		vec2 rel = (asp_uv - head) / r;
		float d2 = dot(rel, rel);
		if (d2 < 1.0) {
			float z = sqrt(1.0 - d2);
			vec2 cuv = vec2(head.x / aspect, head.y);
			col = shade_drop(col, screen_uv, cuv, rel, z, bright, 0.0);
		}
	}
	return col;
}

void fragment() {
	vec2 suv = SCREEN_UV;
	float aspect = canvas_size.x / max(canvas_size.y, 1.0);
	vec2 asp_uv = vec2(suv.x * aspect, suv.y);
	vec3 col = sample_bg(suv);
	col = layer_notes(col, suv, asp_uv, aspect);
	COLOR = vec4(col, 1.0);
}
