extends VisualizerBase

## 瀑布流可视化形式（首版骨架）。
## 后续迭代：按 note.start_sec 生成自上而下坠落的水滴节点，落点与水面线对齐，
## 触及水面时经 EventBus.note_triggered 广播，驱动涟漪与琴键高亮。

@onready var _status: Label = $Status

func _ready() -> void:
	EventBus.note_triggered.connect(_on_note_triggered)

func on_song_loaded(data: SongData) -> void:
	var range_pitch := data.get_pitch_range()
	_status.text = "瀑布流 · %s · %d 音符 · 音域 %d-%d" % [
		data.title, data.get_note_count(), range_pitch.x, range_pitch.y
	]

func _on_note_triggered(note: NoteEvent) -> void:
	_status.text = "音符触发 · 音高 %d · 力度 %d" % [note.pitch, note.velocity]
