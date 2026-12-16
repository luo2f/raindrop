extends Control

## 底部钢琴键区。首版生成白/黑键静态布局；后续迭代按音高映射触发高亮。

const MIN_MIDI := 36  ## C2
const MAX_MIDI := 96  ## C7
const WHITE_W := 26.0

@onready var _white_row: HBoxContainer = $VBox/WhiteRow

func _ready() -> void:
	_build_keys()
	EventBus.note_triggered.connect(_on_note_triggered)

func _build_keys() -> void:
	for pitch in range(MIN_MIDI, MAX_MIDI + 1):
		if NoteEvent.is_black_key(pitch):
			continue
		var key := ColorRect.new()
		key.custom_minimum_size = Vector2(WHITE_W, 0)
		key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		key.color = Color(0.93, 0.93, 0.95)
		key.set_meta("pitch", pitch)
		_white_row.add_child(key)

func _on_note_triggered(note: NoteEvent) -> void:
	# 后续迭代：按 note.pitch 找到对应键并短暂高亮。
	pass
