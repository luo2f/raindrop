shader_type canvas_item;
render_mode blend_mix;

// 水面层 shader（参照参考视频《水没都市》）：波纹起伏的亮白水线 + 落水水花（水冠 + 溅出小水珠）。
// 作用于水面线上下一段窄带（WaterBody，140px 高，线居中），band_aspect = 带宽 / 带高
// 用于把横向 UV 折算为等比例长度。水花由 water_surface.gd 在 note_triggered 时注册（每个音符一朵），
// 随时间升起回落消散；时间 now 与触发时刻同一时基（秒）。色调随 day_p（时间色调）变化。

#include "res://shaders/day_cycle.gdshaderinc"

const int MAX_SPLASHES = 24;

uniform float band_aspect = 9.14;
uniform float now = 0.0;
uniform float day_p = 0.0;
uniform int splash_count = 0;
// 水花：x=横向归一化位置(0..1)，y=触发时刻（秒），z=强度(0.3..1)，w=随机种子(0..1)
uniform vec4 splashes[MAX_SPLASHES];

// 水面波浪线：几路正弦叠加（幅度按带高归一化，1.0 = 140px）。
float line_wave(float x, float t) {
	return sin(x * 41.0 + t * 1.6) * 0.016
		+ sin(x * 83.0 - t * 2.3) * 0.008
		+ sin(x * 19.0 + t * 1.0) * 0.011;
}

// 水花生长包络：起势快、回落慢的钟形。
float splash_grow(float u) {
	float s = sin(clamp(u, 0.0, 1.0) * 3.14159265);
	return pow(max(s, 0.0), 0.6);
}

void fragment() {
	float t = now;
	vec3 wt = day_water_tint(day_p);

	// ---- 水线局部起伏（含落点隆起） ----
	float bump = 0.0;
	for (int i = 0; i < MAX_SPLASHES; i++) {
		if (i >= splash_count) {
			break;
		}
		vec4 sp = splashes[i];
		float age = t - sp.y;
		float life = 0.55 + 0.35 * sp.z;
		if (age < 0.0 || age > life) {
			continue;
		}
		float g = splash_grow(age / life);
		float W = 0.045 + 0.045 * sp.z;
		float dx = (UV.x - sp.x) * band_aspect;
		bump += 0.030 * g * exp(-dx * dx / (0.49 * W * W));
	}
	float line_y = 0.5 + line_wave(UV.x, t) - bump;
	float ad = abs(UV.y - line_y);
	float core = smoothstep(0.016, 0.003, ad);
	float halo = smoothstep(0.11, 0.0, ad);
	float shimmer = 0.72 + 0.28 * sin(UV.x * 140.0 + t * 3.1) * sin(UV.x * 37.0 - t * 1.3);
	vec3 line_col = mix(wt, vec3(1.0, 0.99, 0.97), 0.55);
	float line_alpha = clamp(core * (0.72 + 0.25 * shimmer) + halo * halo * 0.16, 0.0, 1.0);
	vec3 col = line_col;
	float alpha = line_alpha;

	// ---- 水花：水冠 + 两侧溅出小水珠 ----
	for (int i = 0; i < MAX_SPLASHES; i++) {
		if (i >= splash_count) {
			break;
		}
		vec4 sp = splashes[i];
		float age = t - sp.y;
		float life = 0.55 + 0.35 * sp.z;
		if (age < 0.0 || age > life) {
			continue;
		}
		float u = age / life;
		float g = splash_grow(u);
		float H = (0.10 + 0.14 * sp.z) * g;
		float W = (0.030 + 0.032 * sp.z) * (0.55 + 0.45 * min(1.0, u * 4.0));
		float dx = (UV.x - sp.x) * band_aspect;
		float ly = 0.5 + line_wave(sp.x, t);
		float up = ly - UV.y;
		if (up > 0.0 && up < H) {
			float k = up / max(H, 1e-4);
			float sarg = 3.14159265 * clamp(k * 0.92 + 0.04, 0.0, 1.0);
			float prof = pow(max(sin(sarg), 0.0), 0.75);
			float wob = 1.0 + 0.16 * sin(k * 9.0 + sp.w * 20.0);
			float w = W * prof * wob;
			float cx = sin(k * 3.14159265 + sp.w * 6.283) * W * 0.35;
			float tx = (dx - cx) / max(w, 1e-4);
			float mask = smoothstep(1.0, 0.72, abs(tx));
			mask *= smoothstep(0.0, 0.08, k) * smoothstep(1.0, 0.88, k);
			float hl = clamp(smoothstep(0.25, -0.75, tx) * 0.9 + smoothstep(0.55, 0.0, k) * 0.25, 0.0, 1.0);
			vec3 cc = mix(wt * 0.72, vec3(1.0, 0.99, 0.96), hl);
			float ca = mask * (0.80 - 0.28 * u);
			col = mix(col, cc, ca);
			alpha = ca + alpha * (1.0 - ca);
		}
		// 水冠两侧的溅起水舌（向外张开的细弧，构成水花冠形）
		for (int j = 0; j < 2; j++) {
			float sgn = (j == 0) ? -1.0 : 1.0;
			float arm_h = H * (0.58 + 0.16 * float(j)) * (0.85 + 0.15 * fract(sp.w * 5.3));
			if (up > 0.0 && up < arm_h) {
				float kk = up / max(arm_h, 1e-4);
				float sarg2 = 3.14159265 * clamp(kk * 0.90 + 0.05, 0.0, 1.0);
				float prof2 = pow(max(sin(sarg2), 0.0), 0.80);
				float w2 = W * 0.40 * prof2;
				float arm_cx = sgn * W * (0.92 + 0.45 * kk);
				float tx2 = (dx - arm_cx) / max(w2, 1e-4);
				float m2 = smoothstep(1.0, 0.62, abs(tx2)) * smoothstep(0.0, 0.12, kk) * smoothstep(1.0, 0.85, kk);
				float hl2 = clamp(smoothstep(0.25, -0.75, tx2) * 0.85 + kk * 0.22, 0.0, 1.0);
				vec3 c2 = mix(wt * 0.70, vec3(1.0, 0.99, 0.96), hl2);
				float ca2 = m2 * (0.74 - 0.26 * u);
				col = mix(col, c2, ca2);
				alpha = ca2 + alpha * (1.0 - ca2);
			}
		}
		// 两侧溅出的小水珠（各一颗小圆点）
		float dr = 0.010 + 0.008 * sp.z;
		for (int j = 0; j < 2; j++) {
			float sgn = (j == 0) ? -1.0 : 1.0;
			vec2 p = vec2(sgn * W * (1.15 + 0.35 * fract(sp.w * 7.3 + float(j) * 0.37)), H * (0.30 + 0.25 * float(j)));
			float d = length(vec2(dx - p.x, up - p.y)) / dr;
			float mm = smoothstep(1.0, 0.35, d);
			if (mm > 0.0) {
				col = mix(col, vec3(1.0, 0.99, 0.97), mm * 0.85);
				alpha = mm * 0.85 + alpha * (1.0 - mm * 0.85);
			}
		}
	}
	COLOR = vec4(col, clamp(alpha, 0.0, 1.0));
}
