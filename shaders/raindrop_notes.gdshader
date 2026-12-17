shader_type canvas_item;

// 雨滴落痕着色器。
// 参照参考图《Shader 解析与应用（一）：雨天》的动态雨滴代码实现：
//   落痕形状：r = sqrt(S(1., y, st.y));  trail = S(.23*r, .15*r*r, cd);
//   截去头部前方痕迹：trailFront = S(-.02, .02, st.y - y);
//   路径弯曲：wiggle = sin(y + sin(y)); x += wiggle * (.5 - abs(x)) * (n.z - .5);
//   路径小水滴：沿落痕分布的离散小珠 droplets。
// 本应用将每个 MIDI 音符映射为一枚下落雨滴：x 由音高决定（与水面涟漪 / 琴键对齐），
// 亮头 y 抵达水面（0.78 高）的时刻 = note.start_sec；颜色为白中带淡蓝、透明叠加在背景上。

const int MAX_DROPS = 32;

uniform vec2 canvas_size = vec2(1280.0, 720.0);
uniform int drop_count = 0;
// x = 归一化 X(0..1)，y = 亮头归一化 Y(0..1，向下)，z = 落痕长度（归一化高度），w = 强度(0..1)
uniform vec4 drop_main[MAX_DROPS];
// x = 弯曲随机(0..1)，y = 头部半宽（归一化高度），z = 小水滴开关(0/1)，w = 未用
uniform vec4 drop_extra[MAX_DROPS];

float S(float a, float b, float x) {
	float t = clamp((x - a) / (b - a), 0.0, 1.0);
	return t * t * (3.0 - 2.0 * t);
}

void fragment() {
	float aspect = canvas_size.x / canvas_size.y;
	vec2 p = vec2(UV.x * aspect, UV.y);
	float glow = 0.0;
	float soft_glow = 0.0;
	for (int i = 0; i < MAX_DROPS; i++) {
		if (i >= drop_count) {
			break;
		}
		vec4 m = drop_main[i];
		vec4 e = drop_extra[i];
		float cx = m.x * aspect;
		float head_y = m.y;
		float len = max(m.z, 1e-4);
		float strength = m.w;
		float wh = max(e.y, 1e-5);

		// 落痕局部纵向坐标：d = 0 亮头，d = 1 尾端。
		float d = (head_y - p.y) / len;
		// 截去雨滴前面的痕迹（头部以下不要）+ 尾部收束。
		float front = S(-0.04, 0.015, d) * S(1.03, 0.92, d);
		if (front <= 0.0001) {
			continue;
		}

		// 落痕路径自然弯曲（参考 wiggle 公式，幅度收敛以保持纤细雨丝感）。
		float yw = clamp(d, 0.0, 1.0) * 6.0;
		float wiggle = sin(yw + sin(yw));
		float bend = wiggle * (e.x - 0.5) * len * 0.15 * (0.35 + 0.65 * clamp(d, 0.0, 1.0));
		float xoff = p.x - (cx + bend);

		// 参考 r = sqrt(S(1., y, st.y))：头部圆润、向尾部逐渐收细。
		float r = sqrt(clamp(1.0 - clamp(d, 0.0, 1.0), 0.0, 1.0));
		// 参考 trail = S(.23*r, .15*r*r, cd)，cd 归一化到头宽。
		float cd = abs(xoff) / wh * 0.15;
		float core = S(0.23 * r + 1e-5, 0.15 * r * r + 1e-5, cd);
		float trail = core * r * r * front;
		// 外层柔光（宽度放大 1.9 倍）。
		float soft = S(0.60 * r + 1e-5, 0.15 * r * r + 1e-5, cd / 1.9) * front;

		// 亮头圆点：头部位置向上下各延伸少量，圆润收口。
		float hd = length(vec2(xoff, p.y - head_y)) / wh;
		float head = S(1.45, 0.22, hd) * S(-0.30, -0.02, d) * S(0.85, 0.30, d);

		// 落痕路径上的小水滴（参考 droplets）。
		float beads = 0.0;
		if (e.z > 0.5) {
			float bt = fract(clamp(d, 0.0, 1.0) * 5.0 + e.x * 3.0);
			float bd = length(vec2(xoff, (bt - 0.5) * len / 5.0)) / wh;
			beads = S(0.55, 0.08, bd) * front * 0.42;
		}

		glow += clamp(max(trail * 0.9, beads) + head * 1.15, 0.0, 1.0) * strength;
		soft_glow += soft * strength;
	}
	vec3 tint = vec3(0.88, 0.95, 1.0);
	float alpha = clamp(glow * 0.84 + soft_glow * 0.16, 0.0, 1.0);
	COLOR = vec4(tint, alpha);
}
