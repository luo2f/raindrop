shader_type canvas_item;

// 水面多涟漪叠加着色器。
// 每个涟漪以 (中心x, 触发时刻, 强度) 描述，按当前时间计算同心波纹并叠加衰减。
// 与具体音频/文件格式解耦，由 water_surface.gd 在 note_triggered 时注册涟漪。

const int MAX_RIPPLES = 24;

uniform vec4 water_base : source_color = vec4(0.06, 0.22, 0.34, 1.0);
uniform vec4 ripple_tint : source_color = vec4(0.55, 0.85, 1.0, 1.0);
uniform float ripple_speed = 0.55;      // 波纹扩散速度（UV/秒）。
uniform float ripple_width = 0.035;     // 波纹环宽度（UV）。
uniform float fade_seconds = 1.6;       // 单个涟漪衰减时长（秒）。
uniform float wave_freq = 34.0;         // 波纹环数频率。

// 每个涟漪：x=中心U(0-1), y=触发时刻(秒), z=强度(0-1), w=未用。
uniform vec4 ripples[MAX_RIPPLES];
uniform int ripple_count = 0;
uniform float now = 0.0;                // 当前时间（秒），由脚本注入。

void fragment() {
	vec3 col = water_base.rgb;
	float aspect = 1.0;
	// 细微静态水纹底噪，避免纯色死板。
	vec2 p = UV * vec2(aspect, 1.0);
	col += ripple_tint.rgb * (sin(p.y * 120.0 + now * 1.5) * 0.5 + 0.5) * 0.02;

	float glow = 0.0;
	for (int i = 0; i < MAX_RIPPLES; i++) {
		if (i >= ripple_count) {
			break;
		}
		vec4 rp = ripples[i];
		float age = now - rp.y;
		if (age < 0.0 || age > fade_seconds) {
			continue;
		}
		vec2 center = vec2(rp.x, 0.5);
		vec2 d = UV - center;
		d.x *= aspect;
		float dist = length(d);
		float radius = age * ripple_speed;
		// 环带：距离接近扩散半径处出现波纹，随时间衰减。
		float band = 1.0 - smoothstep(0.0, ripple_width, abs(dist - radius));
		float decay = 1.0 - age / fade_seconds;
		float wave = sin((dist - radius) * wave_freq) * 0.5 + 0.5;
		glow += band * wave * decay * rp.z;
	}
	col += ripple_tint.rgb * clamp(glow, 0.0, 1.5) * 0.9;
	COLOR = vec4(col, 1.0);
}
