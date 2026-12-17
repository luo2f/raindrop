shader_type canvas_item;
render_mode blend_add;

// 水面层（叠加混合）。宏观上水面只有「一条水平亮线」（不波动、不是波浪线、不铺成面）；
// 只有当音符雨滴落到水面（note_triggered）时，落点处才有向外的波纹与高光抖动。
// 光照：波纹坡度写入 NORMAL_MAP，由场景 DirectionalLight2D（light_mask=2）实时算镜面高光；
// 颜色随时间色调（day_cycle）变化。band_aspect = 带宽/带高，用于把横向 UV 折算为等比例圆。

const int MAX_RIPPLES = 24;

#include "res://shaders/day_cycle.gdshaderinc"

uniform vec4 ripple_tint : source_color = vec4(0.74, 0.90, 1.0, 1.0);
uniform float band_aspect = 9.14;       // 带宽 / 带高（由脚本按窗口尺寸注入）。
uniform float band_h_px = 140.0;        // 水面带像素高度（由脚本注入，用于像素级线宽）。
uniform float line_half_px = 1.1;       // 水平线半宽（像素）。
uniform float ripple_speed = 0.42;      // 波纹扩散速度（带高/秒）。
uniform float ripple_width = 0.055;     // 波纹环基础宽度（带高单位）。
uniform float fade_seconds = 1.8;       // 单个涟漪衰减时长（秒）。
uniform float wave_freq = 30.0;         // 波纹环数频率。
uniform float day_p = 0.0;

// 每个涟漪：x=中心U(0-1), y=触发时刻(秒), z=强度(0-1), w=随机相位。
uniform vec4 ripples[MAX_RIPPLES];
uniform int ripple_count = 0;
uniform float now = 0.0;                // 当前时间（秒），由脚本注入。

void fragment() {
	float glow = 0.0;
	vec2 grad = vec2(0.0);
	for (int i = 0; i < MAX_RIPPLES; i++) {
		if (i >= ripple_count) {
			break;
		}
		vec4 rp = ripples[i];
		float age = now - rp.y;
		if (age < 0.0 || age > fade_seconds) {
			continue;
		}
		vec2 cuv = vec2((UV.x - rp.x) * band_aspect, (UV.y - 0.5) * 2.2);
		float dist = length(cuv) + 1e-5;
		float radius = age * ripple_speed;
		float decay = pow(1.0 - age / fade_seconds, 1.5);
		// 波包：以扩散半径为中心的高斯环，随时间展宽变淡。
		float sigma = ripple_width * (0.55 + age * 0.85);
		float xw = (dist - radius) / max(sigma, 1e-4);
		float env = exp(-xw * xw) * decay * rp.z;
		if (env < 0.002) {
			continue;
		}
		float phase = (dist - radius) * wave_freq + rp.w * 6.2831;
		float wave = 0.58 + 0.42 * sin(phase);
		glow += env * wave;
		// 环形波坡度（用于 2D 光照高光）：压扁的椭圆环，像侧视水面上的涟漪。
		grad += normalize(vec2(cuv.x, cuv.y * 2.2)) * cos(phase) * env;
	}
	// 唯一一条水平水面线：像素级细线 + 柔和光晕；不随时间 / x 位置起伏。
	float dline = abs(UV.y - 0.5) * band_h_px;
	float line = exp(-(dline * dline) / max(line_half_px * line_half_px * 1.4, 1e-4));
	float halo = exp(-(dline * dline) / max(line_half_px * line_half_px * 22.0, 1e-4)) * 0.16;
	// 落点附近水线被水滴撞击轻微增亮（局部，不是整条波动）。
	float local = clamp(glow, 0.0, 1.5);
	vec3 tint = ripple_tint.rgb * day_water_tint(day_p);
	vec3 col = tint * (line * 0.60 * (0.85 + 0.35 * min(local, 1.0)) + halo + clamp(glow, 0.0, 1.6) * 0.34);
	COLOR = vec4(col, 1.0);

	// 法线：仅波纹处倾斜，平线 / 无波纹处为平面法线（light() 不加光）。
	if (dot(grad, grad) > 1e-6) {
		vec3 nrm = normalize(vec3(grad * 0.9, 1.0));
		NORMAL_MAP = nrm * 0.5 + 0.5;
	} else {
		NORMAL_MAP = vec3(0.5, 0.5, 1.0);
	}
}

// 真实 2D 光照：落水波纹对太阳光的镜面反射高光。
void light() {
	if (NORMAL.z >= 0.9995) {
		LIGHT = vec4(0.0);
	} else {
		vec3 n = normalize(NORMAL);
		vec3 l = normalize(-LIGHT_DIRECTION);
		vec3 h = normalize(l + vec3(0.0, 0.0, 1.0));
		float spec = pow(max(dot(n, h), 0.0), 140.0);
		LIGHT = vec4(LIGHT_COLOR.rgb * LIGHT_ENERGY * spec * 1.8, 1.0);
	}
}
