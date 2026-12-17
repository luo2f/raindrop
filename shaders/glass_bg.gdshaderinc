// 背景玻璃处理（公共 include）：COVER 居中映射 + 高斯模糊 + 毛玻璃雾化颗粒 + 背景暗化。
// 被 background_glass.gdshader（背景层本体）与 raindrop_notes.gdshader（水珠折射采样）共同引用，
// 保证水珠内外看到的是经过同一套玻璃处理后的背景。
//
// 参数约定（两处 shader 使用同一组 uniform 语义）：
//   blur_amt  0..1  高斯模糊强度（0=清晰，1≈21.6px @720p 高度）
//   frost     0..1  毛玻璃强度（去饱和 + 雾白 + 细颗粒，并附带少量基础模糊）
//   darken    0..1  背景暗化强度（0=原亮度，1=压至 22%）

vec2 bg_cover_uv(vec2 screen_uv, vec2 canvas_size, vec2 bg_size) {
	vec2 size = max(canvas_size, vec2(1.0));
	vec2 tex = max(bg_size, vec2(1.0));
	float s = max(size.x / tex.x, size.y / tex.y);
	vec2 disp = tex * s;
	vec2 off = (size - disp) * 0.5;
	vec2 pix = screen_uv * size - off;
	return clamp(pix / disp, vec2(0.0), vec2(1.0));
}

float glass_hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

// 采样背景并施加玻璃处理。
// screen_uv 为屏幕归一化坐标（0..1），canvas_size 为屏幕像素尺寸，bg_size 为背景纹理像素尺寸。
vec3 glass_bg_sample(sampler2D tex, vec2 screen_uv, vec2 canvas_size, vec2 bg_size, float blur_amt, float frost, float darken) {
	float aspect = canvas_size.x / max(canvas_size.y, 1.0);
	float radius = blur_amt * 0.030 + frost * 0.008;
	vec3 c;
	if (radius < 0.0004) {
		c = texture(tex, bg_cover_uv(screen_uv, canvas_size, bg_size)).rgb;
	} else {
		// 3 环 × 8 向 + 中心的高斯近似（半径以高度归一化为单位）。
		c = texture(tex, bg_cover_uv(screen_uv, canvas_size, bg_size)).rgb * 0.20;
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 0.78539816 + 0.39269908;
			vec2 dir = vec2(cos(a) / aspect, sin(a));
			c += texture(tex, bg_cover_uv(screen_uv + dir * radius * 0.38, canvas_size, bg_size)).rgb * 0.070;
			c += texture(tex, bg_cover_uv(screen_uv + dir * radius * 0.72, canvas_size, bg_size)).rgb * 0.040;
			c += texture(tex, bg_cover_uv(screen_uv + dir * radius * 1.00, canvas_size, bg_size)).rgb * 0.015;
		}
		c /= 1.20;
	}
	// 毛玻璃：去饱和 + 雾白 + 细颗粒。
	if (frost > 0.001) {
		float lum = dot(c, vec3(0.299, 0.587, 0.114));
		vec3 frosted = mix(vec3(lum), c, 0.62) * 0.96 + vec3(0.045, 0.050, 0.058);
		c = mix(c, frosted, clamp(frost, 0.0, 1.0) * 0.75);
		vec2 px = floor(screen_uv * canvas_size);
		float grain = (glass_hash(px) - 0.5) * 0.045 * frost;
		c += vec3(grain);
	}
	// 背景暗化。
	c *= mix(1.0, 0.22, clamp(darken, 0.0, 1.0));
	return c;
}
