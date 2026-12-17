extends RefCounted
class_name InfoElements

## 信息元素模板与默认配置（纯数据，无渲染依赖）。
## 每个元素为 Dictionary：
## {id, template, name, enabled, text, symbol, image, has_image, pos(归一化 Vector2), effect(String)}
## effect 为可自由编辑的参数串（形如 "type=glow, color=#ffd27a, strength=0.8"），
## 支持的键值与示例见项目根目录 REffectGuide.md。

const SYMBOLS: Array[String] = ["无", "云", "雨滴", "音符", "闪电"]

## 效果预设：界面显示名 -> 参数串模板。
const EFFECT_PRESETS: Array[Dictionary] = [
	{"label": "无", "text": "type=none"},
	{"label": "阴影", "text": "type=shadow, offset_x=2, offset_y=2"},
	{"label": "外发光", "text": "type=glow, color=#ffd27a, strength=0.8"},
	{"label": "描边", "text": "type=outline, outline_color=#0a1220, outline_size=2"},
	{"label": "打字机渐显", "text": "type=typewriter, speed=12, hold=2"},
	{"label": "呼吸闪烁", "text": "type=blink, speed=1.5"},
]

## 模板列表：包含默认启用的模板与仅用于新增的模板（has_image 为真的模板详情里显示图片槽）。
static func templates() -> Array[Dictionary]:
	return [
		{"template": "weather", "name": "天气", "text": "", "symbol": "云", "image": "", "has_image": true, "pos": Vector2(0.025, 0.045), "default_font_size": 0},
		{"template": "title", "name": "左上标题", "text": "このピアノ曲", "symbol": "无", "image": "", "has_image": false, "pos": Vector2(0.02, 0.10), "default_font_size": 16},
		{"template": "marker", "name": "右上标记", "text": "Pf.", "symbol": "无", "image": "", "has_image": false, "pos": Vector2(0.945, 0.06), "default_font_size": 18},
		{"template": "speed", "name": "左侧风速", "text": "12.0 m/s", "symbol": "无", "image": "", "has_image": false, "pos": Vector2(0.07, 0.44), "default_font_size": 26},
		{"template": "wind", "name": "右下风速", "text": "37.5 km/h", "symbol": "无", "image": "", "has_image": false, "pos": Vector2(0.70, 0.885), "default_font_size": 22},
		{"template": "temp", "name": "右下温度", "text": "24.4°C", "symbol": "无", "image": "", "has_image": false, "pos": Vector2(0.83, 0.885), "default_font_size": 22},
		{"template": "humidity", "name": "右下湿度", "text": "80 %", "symbol": "无", "image": "", "has_image": false, "pos": Vector2(0.93, 0.885), "default_font_size": 22},
		{"template": "sections", "name": "底部分段标签", "text": "Morning / Brain / Afternoon", "symbol": "无", "image": "", "has_image": false, "pos": Vector2(0.09, 0.945), "default_font_size": 11},
	]

## 生成一个唯一元素 id。
static func make_id() -> String:
	return "el_%d_%d" % [Time.get_ticks_usec(), randi() % 100000]

## 默认元素列表（全部内置模板，按图层顺序：靠前为顶层）。
static func default_elements() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t in templates():
		out.append(new_from_template(str(t["template"]), 0))
	return out

## 按模板新建元素。index 仅用于错开初始位置。
static func new_from_template(template_id: String, index: int) -> Dictionary:
	for t in templates():
		if str(t["template"]) == template_id:
			var pos: Vector2 = t["pos"]
			pos += Vector2(0.02 * float((index + 1) % 6), 0.03 * float((index + 1) % 6))
			return {
				"id": make_id(),
				"template": template_id,
				"name": str(t["name"]),
				"enabled": true,
				"text": str(t["text"]),
				"symbol": str(t["symbol"]),
				"image": str(t["image"]),
				"has_image": bool(t["has_image"]),
				"pos": pos,
				"effect": "type=none",
			}
	return new_empty(index)

## 空新增元素：无符号、无图片、文本为空，位置按序错开。
static func new_empty(index: int) -> Dictionary:
	return {
		"id": make_id(),
		"template": "custom",
		"name": "元素",
		"enabled": true,
		"text": "",
		"symbol": "无",
		"image": "",
		"has_image": false,
		"pos": Vector2(0.08 + 0.03 * float(index % 5), 0.12 + 0.04 * float(index % 5)),
		"effect": "type=none",
	}

## 模板默认字号（0 表示仅符号不绘制文字）。
static func default_font_size(el: Dictionary) -> int:
	var tpl := str(el.get("template", "custom"))
	for t in templates():
		if str(t["template"]) == tpl:
			return int(t["default_font_size"])
	return 18
