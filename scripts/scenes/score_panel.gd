extends Control

## 顶部乐谱区。双模式：五线谱与钢琴卷帘，经设置面板切换。
## 横向为时间轴，音符按 start_sec 排布；播放头随时间推进，当前音符高亮。
## 记谱算法委托 Notation；本脚本仅负责几何绘制。

enum ScoreMode {
	STAFF = 0,       ## 五线谱。
	PIANO_ROLL = 1,  ## 钢琴卷帘。
}

@onready var _title: Label = $Margin/VBox/Title
@onready var _meta: Label = $Margin/VBox/Meta

const TOP_RESERVE := 46.0        ## 顶部文字信息占用高度，乐谱绘制从其下方开始。
const TIME_PAD_SEC := 0.3        ## 时间轴首尾留白。
const STAFF_LINE_GAP := 6.0      ## 五线谱相邻线间距。
const NOTE_HEAD_RY := 3.4        ## 符头半高（半径）。

var _song: SongData = null
var _mode: ScoreMode = ScoreMode.STAFF
var _playhead := 0.0

func _ready() -> void:
	EventBus.song_loaded.connect(_on_song_loaded)
	EventBus.import_failed.connect(_on_import_failed)
	EventBus.playback_tick.connect(_on_playback_tick)
	EventBus.score_mode_changed.connect(_on_score_mode_changed)
	_mode = SettingsStore.score_mode as ScoreMode
	_clear()

func _clear() -> void:
	_title.text = "乐谱区 · 等待导入 MIDI"
	_meta.text = "—"
	_song = null
	queue_redraw()

func _on_song_loaded(song: SongData) -> void:
	_song = song
	_playhead = 0.0
	_title.text = song.title
	_refresh_meta()
	queue_redraw()

func _on_import_failed(_path: String, reason: String) -> void:
	_title.text = "乐谱区 · 导入失败"
	_meta.text = reason
	_song = null
	queue_redraw()

func _on_playback_tick(time_sec: float) -> void:
	_playhead = time_sec
	queue_redraw()

func _on_score_mode_changed(mode: int) -> void:
	_mode = mode as ScoreMode
	_refresh_meta()
	queue_redraw()

func _refresh_meta() -> void:
	if _song == null:
		return
	_meta.text = "来源 %s · 音符 %d · 时长 %.1fs · %.0f BPM · %s" % [
		_song.source_format.to_upper(), _song.get_note_count(), _song.duration_sec, _song.tempo_bpm,
		"五线谱" if _mode == ScoreMode.STAFF else "钢琴卷帘"
	]

func _draw() -> void:
	var size := get_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var area := Rect2(0, TOP_RESERVE, size.x, maxf(size.y - TOP_RESERVE, 1.0))
	if _song == null:
		_draw_empty(area)
		return
	if _mode == ScoreMode.PIANO_ROLL:
		_draw_piano_roll(area)
	else:
		_draw_staff(area)
	_draw_playhead(area)

func _time_span() -> float:
	if _song == null:
		return 1.0
	return maxf(_song.duration_sec + TIME_PAD_SEC * 2.0, 0.1)

func _x_for_time(time_sec: float, width: float) -> float:
	return (time_sec + TIME_PAD_SEC) / _time_span() * width

func _is_active(note: NoteEvent) -> bool:
	return _playhead >= note.start_sec and _playhead <= note.start_sec + note.duration_sec

func _draw_empty(area: Rect2) -> void:
	draw_line(Vector2(area.position.x, area.position.y + area.size.y * 0.5), Vector2(area.end.x, area.position.y + area.size.y * 0.5), Color(0.25, 0.32, 0.42, 0.5), 1.0)
	draw_string(ThemeDB.fallback_font, Vector2(8, area.position.y + area.size.y * 0.5 + 4), "导入 MIDI 后显示乐谱", 0, -1, 12, Color(0.5, 0.6, 0.7, 0.8))

func _draw_playhead(area: Rect2) -> void:
	var x := area.position.x + _x_for_time(_playhead, area.size.x)
	draw_line(Vector2(x, area.position.y), Vector2(x, area.end.y), Color(1.0, 0.75, 0.3, 0.85), 2.0)

## ---- 钢琴卷帘 ----

func _draw_piano_roll(area: Rect2) -> void:
	var rng := _song.get_pitch_range()
	var lo := rng.x
	var hi := rng.y
	var span := float(maxi(hi - lo + 1, 1))
	var row_h := maxf(area.size.y / span, 1.0)
	for note in _song.notes:
		var x := area.position.x + _x_for_time(note.start_sec, area.size.x)
		var w := maxf(note.duration_sec / _time_span() * area.size.x, 3.0)
		var row := float(hi - note.pitch)
		var y := area.position.y + row * row_h
		var col := Color(0.45, 0.78, 1.0, 0.75)
		if NoteEvent.is_black_key(note.pitch):
			col = Color(0.35, 0.6, 0.9, 0.8)
		if _is_active(note):
			col = Color(1.0, 0.85, 0.4, 1.0)
		draw_rect(Rect2(x, y, w, maxf(row_h - 1.0, 1.0)), col)

## ---- 五线谱 ----

func _draw_staff(area: Rect2) -> void:
	var top_clef_y := area.position.y + area.size.y * 0.26
	var bottom_clef_y := area.position.y + area.size.y * 0.74
	_draw_one_staff(area, top_clef_y, Notation.TREBLE, "G")
	_draw_one_staff(area, bottom_clef_y, Notation.BASS, "F")
	# 收窄音符时间映射，避免首尾音贴边。
	for note in _song.notes:
		var clef := Notation.clef_for_pitch(note.pitch)
		var base_y := top_clef_y if clef == Notation.TREBLE else bottom_clef_y
		var step := Notation.staff_step(note.pitch, clef)
		var y := base_y - float(step) * STAFF_LINE_GAP * 0.5
		var x := area.position.x + _x_for_time(note.start_sec, area.size.x)
		_draw_note(note, Vector2(x, y), base_y)

func _draw_one_staff(area: Rect2, base_y: float, _clef: int, label: String) -> void:
	# 五条线：step 0,2,4,6,8，对应 base_y 向上每 STAFF_LINE_GAP。
	for i in range(5):
		var y := base_y - float(i) * STAFF_LINE_GAP
		draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), Color(0.7, 0.78, 0.86, 0.55), 1.0)
	# 谱号以字母近似（避免依赖音乐字体；限制已在 README 登记）。
	draw_string(ThemeDB.fallback_font, Vector2(area.position.x + 2, base_y - STAFF_LINE_GAP * 2), label, 0, -1, 14, Color(0.8, 0.88, 0.96, 0.85))

func _draw_note(note: NoteEvent, pos: Vector2, base_y: float) -> void:
	var clef := Notation.clef_for_pitch(note.pitch)
	var step := Notation.staff_step(note.pitch, clef)
	var dclass := Notation.duration_class(note.duration_sec, _song.tempo_bpm)
	var hollow := Notation.is_hollow(dclass)
	var col := Color(0.9, 0.94, 1.0, 0.95)
	if _is_active(note):
		col = Color(1.0, 0.82, 0.35, 1.0)

	# 加线：step 为偶数且超出五线范围时。
	for ls in Notation.ledger_steps(step):
		var ly := base_y - float(ls) * STAFF_LINE_GAP * 0.5
		draw_line(Vector2(pos.x - NOTE_HEAD_RY - 3, ly), Vector2(pos.x + NOTE_HEAD_RY + 3, ly), Color(0.7, 0.78, 0.86, 0.6), 1.0)

	# 符头：空心（全/二分）用描边圆，实心（四分及以下）用填充圆。
	if hollow:
		draw_arc(pos, NOTE_HEAD_RY, 0.0, TAU, 12, col, 1.4, true)
	else:
		draw_circle(pos, NOTE_HEAD_RY, col)

	# 符干：step >= 4 向下，否则向上。
	if dclass != Notation.DurationClass.WHOLE:
		var stem_dir := 1.0 if step >= 4 else -1.0
		var sx := pos.x + NOTE_HEAD_RY * (1.0 if step >= 4 else -1.0)
		var sy := pos.y + STAFF_LINE_GAP * 3.5 * (-1.0 if step >= 4 else 1.0)
		draw_line(Vector2(sx, pos.y), Vector2(sx, sy), col, 1.2)
		# 符尾。
		var flags := Notation.flag_count(dclass)
		for f in range(flags):
			var fy := sy + float(f) * 4.0 * (-1.0 if step >= 4 else 1.0)
			draw_line(Vector2(sx, fy), Vector2(sx + 8, fy - 4 * (-1.0 if step >= 4 else 1.0)), col, 1.2)

	# 升号（黑键，C 大调简化表述）。
	if Notation.needs_accidental(note.pitch):
		draw_string(ThemeDB.fallback_font, pos + Vector2(-14, 4), "#", 0, -1, 12, col)
