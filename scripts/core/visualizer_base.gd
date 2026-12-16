extends Control
class_name VisualizerBase

## 可视化形式抽象基类。所有可视化形式场景的根节点挂载本类或其子类。
## 扩展新形式时继承本类，实现 on_song_loaded()/on_note_triggered() 等钩子。

var song: SongData = null
var _running := false

## 由承载区域注入曲目数据。
func load_song(data: SongData) -> void:
	song = data
	on_song_loaded(data)

## 开始播放：子类重写以启动动画时间轴。
func begin() -> void:
	_running = true

## 停止播放：子类重写以清理活动元素。
func stop() -> void:
	_running = false

func is_running() -> bool:
	return _running

# ---- 供子类重写的钩子 ----

func on_song_loaded(_data: SongData) -> void:
	pass

func on_note_triggered(_note: NoteEvent) -> void:
	pass
