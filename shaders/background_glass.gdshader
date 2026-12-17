shader_type canvas_item;

// 背景层：对背景图施加玻璃处理（高斯模糊 / 毛玻璃 / 背景暗化）。
// 处理逻辑与采样映射在 glass_bg.gdshaderinc 中，与水珠层的折射采样共用，确保水珠内外一致。
// 本节点 modulate（0.90, 0.94, 0.98）由场景继续施加，水珠层以 BG_TINT 常量对应复现。

#include "res://shaders/glass_bg.gdshaderinc"

uniform sampler2D bg_tex : source_color, repeat_disable, filter_linear;
uniform vec2 bg_size = vec2(1820.0, 899.0);
uniform vec2 canvas_size = vec2(1280.0, 720.0);
uniform float blur = 0.0;
uniform float frosted = 0.0;
uniform float darken = 0.0;

void fragment() {
	COLOR = vec4(glass_bg_sample(bg_tex, SCREEN_UV, canvas_size, bg_size, blur, frosted, darken), 1.0);
}
