shader_type canvas_item;
render_mode blend_add;

// 水面涟漪叠加着色器（叠加混合，透明贴合背景，不遮挡底图）。
// 每个涟漪以 (中心x, 触发时刻, 强度) 描述，按当前时间计算同心波纹并叠加衰减。
// 作用于水面细线上下的一条窄带（WaterBody），band_aspect = 带宽/带高，用于把横向 UV 折算为等比例圆。
// 与具体音频/文件格式解耦，由 water_surface.gd 在 note_triggered 时注册涟漪。

const int MAX_RIPPLES = 24;

uniform vec4 ripple_tint : source_color = vec4(0.62, 0.88, 1.0, 1.0);
uniform float band_aspect = 9.14;       // 带宽 / 带高（由脚本按窗口尺寸注入）。
uniform float ripple_speed = 0.55;      // 波纹扩散速度（带高/秒）。
uniform float ripple_width = 0.05;      // 波纹环宽度（带高单位）。
uniform float fade_seconds = 1.4;       // 单个涟漪衰减时长（秒）。
uniform float wave_freq = 28.0;         // 波纹环数频率。

// 每个涟漪：x=中心U(0-1), y=触发时刻(秒), z=强度(0-1), w=未用。
uniform vec4 ripples[MAX_RIPPLES];
uniform int ripple_count = 0;
uniform float now = 0.0;                // 当前时间（秒），由脚本注入。

void fragment() {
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
		vec2 d = (UV - center) * vec2(band_aspect, 1.0);
		float dist = length(d);
		float radius = age * ripple_speed;
		// 环带：距离接近扩散半径处出现波纹，随时间衰减。
		float band = 1.0 - smoothstep(0.0, ripple_width, abs(dist - radius));
		float decay = 1.0 - age / fade_seconds;
		float wave = sin((dist - radius) * wave_freq) * 0.5 + 0.5;
		glow += band * wave * decay * rp.z;
	}
	// 细线附近的微弱底光，避免水面完全无存在感。
	float base = (1.0 - smoothstep(0.0, 0.18, abs(UV.y - 0.5))) * 0.04;
	vec3 col = ripple_tint.rgb * (clamp(glow, 0.0, 1.5) * 0.42 + base);
	COLOR = vec4(col, 1.0);
}
