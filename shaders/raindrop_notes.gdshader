shader_type canvas_item;

// 玻璃水珠层（全屏叠加，折射背景图；不读取屏幕纹理，避免与后处理层冲突）。
// 参照《Shader 解析与应用（一）：雨天》的动态雨滴做法：
//   网格 hash 散布 + 分列周期下落 + r = sqrt(S(1., y, st.y)) 泪滴轮廓
//   + trailFront 截去头部前方 + wiggle 弯曲 + 尾部残留小珠。
// 与教程不同之处：水珠不是白底高度图，而是对背景纹理做折射采样（按背景的 COVER 居中映射），
// 叠加暗边（rim）与主高光 / 底部反光，让水珠在任何背景上都有体积感。
// 三层：全屏静态微珠；全屏下滑环境泪滴（由 t 驱动、循环重生）；音符驱动的大泪滴（uniform 上传）。
// t 由脚本按曲目时间轴传入，暂停与离线导出时相位一致。

const int MAX_DROPS = 32;

uniform sampler2D bg_tex : source_color, repeat_disable, filter_linear;
uniform vec2 bg_size = vec2(1820.0, 899.0);
uniform vec2 canvas_size = vec2(1280.0, 720.0);
uniform float t = 0.0;
uniform int drop_count = 0;
// 音符水珠：x=横向归一化位置，y=头部中心纵向归一化位置，z=头部半径（按高度归一化），w=强度(0..1)
uniform vec4 drop_main[MAX_DROPS];
// x=尾巴长度（按高度归一化），y=随机种子(0..1)，z=是否带尾部残珠(0/1)，w=保留
uniform vec4 drop_extra[MAX_DROPS];

const vec3 BG_TINT = vec3(0.90, 0.94, 0.98);

vec3 hash33(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yxz + 33.33);
	return fract((p3.xxy + p3.yxx) * p3.zyx);
}

// 屏幕 UV -> 背景纹理 UV（复现 TextureRect 的 KEEP_ASPECT_COVERED 居中裁切）。
vec2 bg_map(vec2 suv) {
	vec2 size = max(canvas_size, vec2(1.0));
	vec2 tex = max(bg_size, vec2(1.0));
	float s = max(size.x / tex.x, size.y / tex.y);
	vec2 disp = tex * s;
	vec2 off = (size - disp) * 0.5;
	vec2 pix = suv * size - off;
	return clamp(pix / disp, vec2(0.0), vec2(1.0));
}

vec3 sample_bg(vec2 suv) {
	return texture(bg_tex, bg_map(suv)).rgb * BG_TINT;
}

// 单个水珠截面着色：rel_n 为珠内单位圆坐标（长度 < 1），z 为球面高度（0 边缘..1 中心）。
// center_uv 为折射压缩中心（屏幕 UV）；tail_k 0=圆头 1=尾巴（折射与高光减弱）。
vec3 shade_drop(vec3 col, vec2 screen_uv, vec2 center_uv, vec2 rel_n, float z, float bright, float tail_k) {
	float amp = mix(0.40, 0.16, tail_k);
	vec2 smp = screen_uv + (center_uv - screen_uv) * amp + rel_n * mix(0.036, 0.014, tail_k);
	vec3 refr = sample_bg(smp);
	// 边部压暗（水珠边缘的暗环）
	float rim = smoothstep(0.0, 0.60, z);
	refr *= mix(0.58, 1.0, rim);
	// 底部焦散亮弧（水珠下缘的聚光亮带）
	float caustic = smoothstep(0.15, 0.75, rel_n.y) * smoothstep(0.05, 0.55, z) * 0.30;
	refr += vec3(0.95, 0.98, 1.0) * caustic * bright * (1.0 - tail_k * 0.7);
	refr = mix(refr, refr * vec3(1.02, 1.03, 1.05), 0.5);
	// 主高光（左上）：紧致白点 + 柔和光晕
	vec3 N = vec3(rel_n, z);
	vec3 L = normalize(vec3(-0.45, -0.58, 0.68));
	float spec = pow(max(dot(N, L), 0.0), 48.0);
	float glow = pow(max(dot(N, L), 0.0), 9.0) * 0.10;
	refr += vec3(1.0, 0.99, 0.96) * (spec * 2.6 + glow) * bright;
	return mix(col, refr, 0.97);
}

// 层 1：全屏静态微珠（附着在玻璃上的细小水珠，长时间不动）。
vec3 layer_static(vec3 col, vec2 screen_uv, vec2 asp_uv, float aspect) {
	const float CELLS = 8.0;
	vec2 g = asp_uv * CELLS;
	vec2 id = floor(g);
	vec2 f = fract(g) - 0.5;
	vec3 h = hash33(id + vec2(3.1, 9.7));
	if (h.z < 0.34) {
		return col;
	}
	vec2 c = (h.xy - 0.5) * 0.48;
	float rad = mix(0.040, 0.100, fract(h.z * 13.7));
	vec2 rel = (f - c) / rad;
	float d2 = dot(rel, rel);
	if (d2 < 1.0) {
		float z = sqrt(1.0 - d2);
		vec2 cuv = (id + 0.5 + c) / CELLS;
		cuv.x /= aspect;
		float bright = mix(0.55, 0.95, fract(h.x * 7.9));
		col = shade_drop(col, screen_uv, cuv, rel, z, bright, 0.0);
	}
	return col;
}

// 层 2：全屏下滑环境泪滴（每格一颗，周期下落，泪滴 = 圆头 + 上方渐细尾巴 + 尾部残珠）。
vec3 layer_env(vec3 col, vec2 screen_uv, vec2 asp_uv, float aspect, float time) {
	const float CELLS = 4.0;
	vec2 g = asp_uv * CELLS;
	vec2 id = floor(g);
	vec2 f = fract(g);
	vec3 h = hash33(id + vec2(23.4, 5.8));
	if (h.z < 0.32) {
		return col;
	}
	float speed = mix(0.34, 0.58, fract(h.x * 9.1));
	float yy = fract(time * speed + h.y);
	float cx = 0.5 + (h.x - 0.5) * 0.52;
	float r0 = mix(0.040, 0.078, fract(h.z * 5.3));
	float tx = f.x - cx;
	// 圆头
	vec2 hn = vec2(tx, f.y - yy) / r0;
	float hd2 = dot(hn, hn);
	if (hd2 < 1.0) {
		float z = sqrt(1.0 - hd2);
		vec2 cuv = vec2((id.x + cx) / CELLS / aspect, (id.y + yy) / CELLS);
		col = shade_drop(col, screen_uv, cuv, hn, z, 1.0, 0.0);
	}
	// 尾巴（头部上方、格内，随尾部收窄）
	float up = yy - f.y;
	float tail = min(mix(0.16, 0.42, fract(h.x * 17.3)), yy);
	if (up > 0.0 && up < tail) {
		float k = up / max(tail, 1e-4);
		float w = r0 * 0.95 * pow(1.0 - k, 1.2) + 0.005;
		float ax = tx / w;
		if (abs(ax) < 1.0) {
			float z = sqrt(max(0.0, 1.0 - ax * ax)) * (1.0 - 0.35 * k);
			vec2 cuv = vec2((id.x + cx) / CELLS / aspect, (id.y + f.y) / CELLS);
			col = shade_drop(col, screen_uv, cuv, vec2(ax, -0.10), z, 0.8 * (1.0 - 0.55 * k), 1.0);
		}
	}
	// 尾部遗留小珠
	if (fract(h.y * 11.7) > 0.42) {
		float up2 = tail * 0.55;
		float r2 = r0 * 0.34;
		vec2 rel2 = vec2(tx, f.y - (yy - up2)) / r2;
		float d2 = dot(rel2, rel2);
		if (d2 < 1.0) {
			float z = sqrt(1.0 - d2);
			vec2 cuv = vec2((id.x + cx) / CELLS / aspect, (id.y + yy - up2) / CELLS);
			col = shade_drop(col, screen_uv, cuv, rel2, z, 0.7, 0.0);
		}
	}
	return col;
}

// 层 3：音符驱动的大泪滴（每音符一颗，按音高定位 x，按 start_sec 抵达水面，颜色更亮）。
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
		vec2 center = vec2(m.x * aspect, m.y);
		float r = m.z;
		float bright = 0.75 + 0.55 * m.w;
		// 圆头
		vec2 rel = (asp_uv - center) / r;
		float d2 = dot(rel, rel);
		if (d2 < 1.0) {
			float z = sqrt(1.0 - d2);
			vec2 cuv = vec2(center.x / aspect, center.y);
			col = shade_drop(col, screen_uv, cuv, rel, z, bright, 0.0);
		}
		// 尾巴（向上渐细 + 轻微摆动）
		float up = center.y - asp_uv.y;
		float tail = e.x;
		if (up > 0.0 && up < tail) {
			float k = up / max(tail, 1e-4);
			float w = r * 0.92 * pow(1.0 - k, 1.2) + r * 0.04;
			float sway = sin(k * 5.0 + e.y * 6.2831) * r * 0.55 * k;
			float dx = asp_uv.x - (center.x + sway);
			float ax = dx / w;
			if (abs(ax) < 1.0) {
				float z = sqrt(max(0.0, 1.0 - ax * ax)) * (1.0 - 0.30 * k);
				vec2 cuv = vec2((center.x + sway) / aspect, asp_uv.y);
				col = shade_drop(col, screen_uv, cuv, vec2(ax, 0.0), z, bright * mix(1.0, 0.45, k), 1.0);
			}
		}
		// 尾部残留小珠
		if (e.z > 0.5) {
			float k2 = 0.52;
			float sx = center.x + sin(k2 * 5.0 + e.y * 6.2831) * r * 0.55 * k2;
			vec2 c2 = vec2(sx, center.y - tail * k2);
			vec2 rel2 = (asp_uv - c2) / (r * 0.34);
			float d2b = dot(rel2, rel2);
			if (d2b < 1.0) {
				float z = sqrt(1.0 - d2b);
				vec2 cuv = vec2(c2.x / aspect, c2.y);
				col = shade_drop(col, screen_uv, cuv, rel2, z, bright * 0.85, 0.0);
			}
		}
	}
	return col;
}

void fragment() {
	vec2 suv = SCREEN_UV;
	float aspect = canvas_size.x / max(canvas_size.y, 1.0);
	vec2 asp_uv = vec2(suv.x * aspect, suv.y);
	vec3 col = sample_bg(suv);
	col = layer_static(col, suv, asp_uv, aspect);
	col = layer_env(col, suv, asp_uv, aspect, t);
	col = layer_notes(col, suv, asp_uv, aspect);
	COLOR = vec4(col, 1.0);
}
