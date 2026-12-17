extends Control

## 底部钢琴键区。以 _draw() 程序化绘制白键与黑键；音高→X 映射与瀑布区共用
## NoteEvent.normalized_key_x，确保落点对齐。note_triggered 时按音高高亮并渐隐尾光。
## 音域变更经 EventBus.pitch_range_changed 即时重建。

const TOP_RESERVE := 20.0       ## 顶部标题占位。
const GLOW_SEC := 0.45          ## 高亮尾光衰减时长。

# 每个音高的高亮剩余强度：pitch -> {intensity, born}
var _active: Dictionary = {}
var _pitch_lo := 36
var _pitch_hi := 96

func _ready() -> void:
	EventBus.note_triggered.connect(_on_note_triggered)
	EventBus.pitch_range_changed.connect(_on_pitch_range_changed)
	_rebuild(SettingsStore.get_pitch_range())

func _rebuild(pitch_range: Vector2i) -> void:
	_pitch_lo = pitch_range.x
	_pitch_hi = pitch_range.y
	_active.clear()
	queue_redraw()

func _on_pitch_range_changed(pitch_range: Vector2i) -> void:
	_rebuild(pitch_range)

func _on_note_triggered(note: NoteEvent) -> void:
	_active[note.pitch] = {
		"intensity": clampf(float(note.velocity) / 127.0, 0.3, 1.0),
		"born": Time.get_ticks_msec() / 1000.0,
	}
	queue_redraw()

func _process(_delta: float) -> void:
	if _active.is_empty():
		return
	var now := Time.get_ticks_msec() / 1000.0
	var expired: Array[int] = []
	for pitch in _active.keys():
		var born := float(_active[pitch]["born"])
		if now - born > GLOW_SEC:
			expired.append(pitch)
	for p in expired:
		_active.erase(p)
	queue_redraw()

func _draw() -> void:
	var size := get_rect().size
	if size.x <= 0.0 or size.y <= TOP_RESERVE:
		return
	var area := Rect2(0, TOP_RESERVE, size.x, size.y - TOP_RESERVE)
	var white_count := NoteEvent.white_key_count(_pitch_lo, _pitch_hi)
	if white_count <= 0:
		return
	var white_w := area.size.x / float(white_count)

	# 先绘制所有白键。
	for pitch in range(_pitch_lo, _pitch_hi + 1):
		if NoteEvent.is_black_key(pitch):
			continue
		var x := area.position.x + NoteEvent.normalized_key_x(pitch, _pitch_lo, _pitch_hi) * area.size.x - white_w * 0.5
		var glow := _glow_for(pitch)
		var col := Color(0.93, 0.93, 0.95)
		if glow > 0.0:
			col = col.lerp(Color(1.0, 0.8, 0.35), glow * 0.75)
		draw_rect(Rect2(x, area.position.y, white_w, area.size.y), col)
		draw_rect(Rect2(x, area.position.y, white_w, area.size.y), Color(0.2, 0.25, 0.3, 0.5), false, 1.0)

	# 再绘制黑键（窄于白键，叠在白键上方约 60% 高度）。
	var black_w := white_w * 0.62
	var black_h := area.size.y * 0.62
	for pitch in range(_pitch_lo, _pitch_hi + 1):
		if not NoteEvent.is_black_key(pitch):
			continue
		var x := area.position.x + NoteEvent.normalized_key_x(pitch, _pitch_lo, _pitch_hi) * area.size.x - black_w * 0.5
		var glow := _glow_for(pitch)
		var col := Color(0.12, 0.13, 0.16)
		if glow > 0.0:
			col = col.lerp(Color(1.0, 0.7, 0.25), glow * 0.85)
		draw_rect(Rect2(x, area.position.y, black_w, black_h), col)

func _glow_for(pitch: int) -> float:
	if not _active.has(pitch):
		return 0.0
	var now := Time.get_ticks_msec() / 1000.0
	var born := float(_active[pitch]["born"])
	var intensity := float(_active[pitch]["intensity"])
	var age := now - born
	if age >= GLOW_SEC:
		return 0.0
	return intensity * (1.0 - age / GLOW_SEC)
