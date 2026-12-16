extends Control

## 顶部乐谱区。首版显示曲名与状态占位；后续迭代渲染五线谱与同步高亮。

@onready var _title: Label = $Margin/VBox/Title
@onready var _meta: Label = $Margin/VBox/Meta

func _ready() -> void:
	EventBus.song_loaded.connect(_on_song_loaded)
	EventBus.import_failed.connect(_on_import_failed)
	_clear()

func _clear() -> void:
	_title.text = "乐谱区 · 等待导入 MIDI"
	_meta.text = "—"

func _on_song_loaded(song: SongData) -> void:
	_title.text = song.title
	_meta.text = "来源 %s · 音符 %d · 时长 %.1fs · %.0f BPM" % [
		song.source_format.to_upper(), song.get_note_count(), song.duration_sec, song.tempo_bpm
	]

func _on_import_failed(_path: String, reason: String) -> void:
	_title.text = "乐谱区 · 导入失败"
	_meta.text = reason
