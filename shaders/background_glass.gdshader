shader_type canvas_item;

// 背景层：对背景图施加玻璃处理（高斯模糊 / 毛玻璃 / 背景暗化）与时间色调（晨→午→午后→黄昏→夜）。
// 处理逻辑与采样映射在 glass_bg.gdshaderinc 中，与水珠 / 水面层共用 day_cycle.gdshaderinc 的色调函数。
// 启用「夹丝压花磨砂玻璃」材质（glass_style = 1）时改走 wire_glass.gdshaderinc：
//   压花法线折射 + RGB 色散 + 夹层方格丝网 + 双波瓣 GGX 高光 + 压花磨砂雾度（参数由 autoload WireGlass 推送）。
// 本节点 modulate（0.90, 0.94, 0.98）由场景继续施加，水珠层以 BG_TINT 常量对应复现。

#include "res://shaders/glass_bg.gdshaderinc"
#include "res://shaders/day_cycle.gdshaderinc"
#include "res://shaders/wire_glass.gdshaderinc"

uniform sampler2D bg_tex : source_color, repeat_disable, filter_linear;
uniform vec2 bg_size = vec2(1820.0, 899.0);
uniform vec2 canvas_size = vec2(1280.0, 720.0);
uniform float blur = 0.0;
uniform float frosted = 0.0;
uniform float darken = 0.0;
uniform float day_p = 0.0;

void fragment() {
	vec3 c;
	if (wg_enable > 0.001) {
		// 本节点 modulate 已施加 BG_TINT，此处不再乘（传 vec3(1.0)）。
		c = wg_glass_bg(bg_tex, SCREEN_UV, canvas_size, bg_size, blur, frosted, darken, day_p, vec3(1.0));
	} else {
		c = glass_bg_sample(bg_tex, SCREEN_UV, canvas_size, bg_size, blur, frosted, darken);
		c = day_apply(c, day_p);
	}
	COLOR = vec4(c, 1.0);
}
