extends Node

## 可视化形式注册中心（autoload 单例名 VisualizerRegistry）。
## 扩展新可视化形式：实现 VisualizerBase 子类，调用 register() 登记场景路径即可。

var _entries: Dictionary = {}  # id -> {name, scene}

func _ready() -> void:
	# 内置可视化形式；后续新形式在此追加一行即可。
	register("waterfall", "瀑布流", "res://scenes/visualizers/waterfall_visualizer.tscn")

## 登记可视化形式。scene 为对应的 .tscn 路径。
func register(id: String, display_name: String, scene_path: String) -> void:
	_entries[id] = {"name": display_name, "scene": scene_path}

func has(id: String) -> bool:
	return _entries.has(id)

func get_scene_path(id: String) -> String:
	if _entries.has(id):
		return _entries[id]["scene"]
	return ""

func get_display_name(id: String) -> String:
	if _entries.has(id):
		return _entries[id]["name"]
	return id

func ids() -> Array:
	return _entries.keys()
