extends Control

## 中部瀑布音符承载区。
## 依据 VisualizerRegistry 动态实例化可视化形式场景，挂载到 VisualizerHost。
## 新增可视化形式无需改动本脚本，仅在注册中心登记即可。

@onready var _host: Control = $VisualizerHost
@onready var _placeholder: Label = $Placeholder

var _current_visualizer: VisualizerBase = null

func _ready() -> void:
	EventBus.song_loaded.connect(_on_song_loaded)
	EventBus.visualizer_changed.connect(_on_visualizer_changed)
	EventBus.visualizer_registry_changed.connect(_on_registry_changed)
	install_visualizer("waterfall")

## 安装指定可视化形式；替换当前实例。
func install_visualizer(mode_id: String) -> void:
	if not VisualizerRegistry.has(mode_id):
		push_warning("未知可视化形式: %s" % mode_id)
		return
	if _current_visualizer != null:
		_current_visualizer.queue_free()
		_current_visualizer = null
	var scene_path := VisualizerRegistry.get_scene_path(mode_id)
	var packed: PackedScene = load(scene_path)
	if packed == null:
		push_error("无法加载可视化场景: %s" % scene_path)
		return
	var instance := packed.instantiate()
	if not instance is VisualizerBase:
		push_error("可视化场景根节点未继承 VisualizerBase: %s" % scene_path)
		instance.queue_free()
		return
	_host.add_child(instance)
	_current_visualizer = instance as VisualizerBase
	_placeholder.visible = false

func _on_song_loaded(song: SongData) -> void:
	if _current_visualizer != null:
		_current_visualizer.load_song(song)

func _on_visualizer_changed(mode_id: String) -> void:
	install_visualizer(mode_id)

func _on_registry_changed() -> void:
	# 注册中心变更后，保留当前曲目的前提下可重建；首版仅刷新占位。
	pass
