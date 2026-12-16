extends Control

## 底部钢琴键区。按设置中的音域生成白/黑键布局；后续迭代按音高触发高亮。
## 音域变更经 EventBus.pitch_range_changed 即时重建。

const WHITE_W := 26.0

@onready var _white_row: HBoxContainer = $VBox/WhiteRow

func _ready() -> void:
	EventBus.note_triggered.connect(_on_note_triggered)
	EventBus.pitch_range_changed.connect(_on_pitch_range_changed)
	_rebuild(SettingsStore.get_pitch_range())

func _rebuild(pitch_range: Vector2i) -> void:
	for child in _white_row.get_children():
		child.queue_free()
	var lo := pitch_range.x
	var hi := pitch_range.y
	for pitch in range(lo, hi + 1):
		if NoteEvent.is_black_key(pitch):
			continue
		var key := ColorRect.new()
		key.custom_minimum_size = Vector2(WHITE_W, 0)
		key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		key.color = Color(0.93, 0.93, 0.95)
		key.set_meta("pitch", pitch)
		_white_row.add_child(key)

func _on_pitch_range_changed(pitch_range: Vector2i) -> void:
	_rebuild(pitch_range)

func _on_note_triggered(note: NoteEvent) -> void:
	# 后续迭代：按 note.pitch 找到对应键并短暂高亮。
	pass
