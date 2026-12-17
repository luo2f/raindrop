extends Control

## 顶部乐谱叠加层（透明无底板，直接叠于背景之上，参考图一风格）。
## 双模式：五线谱与钢琴卷帘，经设置面板切换。
## 横向为时间轴，音符按 start_sec 排布；播放头随时间推进，当前音符高亮。

enum ScoreMode {
	STAFF = 0,       ## 五线谱。
	PIANO_ROLL = 1,  ## 钢琴卷帘。
}

const SIDE_PAD_LEFT_RATIO := 0.125   ## 左侧留白比例（避开左上标题信息区）。
const SIDE_PAD_RIGHT_RATIO := 0.075  ## 右侧留白比例。
const TIME_PAD_SEC := 0.3        ## 时间轴首尾留白。
const STAFF_LINE_GAP := 9.5      ## 五线谱相邻线间距（大号谱面）。
const NOTE_HEAD_RY := 5.2        ## 符头半高（半径）。
const STAFF_LINE_COLOR := Color(0.92, 0.96, 1.0, 0.42)
const NOTE_COLOR := Color(0.93, 0.96, 1.0, 0.94)
const ACTIVE_COLOR := Color(1.0, 0.84, 0.4, 1.0)
const PLAYHEAD_COLOR := Color(1.0, 0.82, 0.4, 0.65)

var _song: SongData = null
var _mode: ScoreMode = ScoreMode.STAFF
var _playhead := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	EventBus.song_loaded.connect(_on_song_loaded)
	EventBus.import_failed.connect(_on_import_failed)
	EventBus.playback_tick.connect(_on_playback_tick)
	EventBus.score_mode_changed.connect(_on_score_mode_changed)
	_mode = SettingsStore.score_mode as ScoreMode
	queue_redraw()

func _on_song_loaded(song: SongData) -> void:
	_song = song
	_playhead = 0.0
	queue_redraw()

func _on_import_failed(_path: String, _reason: String) -> void:
	_song = null
	queue_redraw()

func _on_playback_tick(time_sec: float) -> void:
	_playhead = time_sec
	queue_redraw()

func _on_score_mode_changed(mode: int) -> void:
	_mode = mode as ScoreMode
	queue_redraw()

func _draw() -> void:
	var size := get_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var area := Rect2(
		size.x * SIDE_PAD_LEFT_RATIO,
		size.y * 0.06,
		size.x * (1.0 - SIDE_PAD_LEFT_RATIO - SIDE_PAD_RIGHT_RATIO),
		size.y * 0.94
	)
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
	draw_string(
		ThemeDB.fallback_font,
		Vector2(area.position.x, area.position.y + 26.0),
		"导入 MIDI 后在此显示乐谱",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.45)
	)

func _draw_playhead(area: Rect2) -> void:
	var x := area.position.x + _x_for_time(_playhead, area.size.x)
	draw_line(Vector2(x, area.position.y), Vector2(x, area.end.y), PLAYHEAD_COLOR, 1.5)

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
		var col := Color(0.62, 0.85, 1.0, 0.7)
		if NoteEvent.is_black_key(note.pitch):
			col = Color(0.5, 0.74, 0.95, 0.75)
		if _is_active(note):
			col = ACTIVE_COLOR
		draw_rect(Rect2(x, y, w, maxf(row_h - 1.0, 1.0)), col)

## ---- 五线谱 ----

func _draw_staff(area: Rect2) -> void:
	var top_y := area.position.y + area.size.y * 0.27
	var bottom_y := area.position.y + area.size.y * 0.70
	_draw_one_staff(area, top_y, "G")
	_draw_one_staff(area, bottom_y, "F")
	for note in _song.notes:
		var clef := Notation.clef_for_pitch(note.pitch)
		var base_y := top_y if clef == Notation.TREBLE else bottom_y
		var step := Notation.staff_step(note.pitch, clef)
		var y := base_y - float(step) * STAFF_LINE_GAP * 0.5
		var x := area.position.x + _x_for_time(note.start_sec, area.size.x)
		_draw_note(note, Vector2(x, y), base_y)

func _draw_one_staff(area: Rect2, base_y: float, clef_label: String) -> void:
	# 五条线：step 0,2,4,6,8，对应 base_y 向上每 STAFF_LINE_GAP。
	for i in range(5):
		var y := base_y - float(i) * STAFF_LINE_GAP
		draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), STAFF_LINE_COLOR, 1.2)
	# 谱号以字母近似（避免依赖音乐字体；限制已在 README 登记）。
	draw_string(
		ThemeDB.fallback_font,
		Vector2(area.position.x - 28.0, base_y - STAFF_LINE_GAP * 2.0 + 6.0),
		clef_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(0.9, 0.94, 1.0, 0.75)
	)

func _draw_note(note: NoteEvent, pos: Vector2, base_y: float) -> void:
	var clef := Notation.clef_for_pitch(note.pitch)
	var step := Notation.staff_step(note.pitch, clef)
	var dclass := Notation.duration_class(note.duration_sec, _song.tempo_bpm)
	var hollow := Notation.is_hollow(dclass)
	var col := NOTE_COLOR
	if _is_active(note):
		col = ACTIVE_COLOR

	# 加线：step 为偶数且超出五线范围时。
	for ls in Notation.ledger_steps(step):
		var ly := base_y - float(ls) * STAFF_LINE_GAP * 0.5
		draw_line(Vector2(pos.x - NOTE_HEAD_RY - 4.0, ly), Vector2(pos.x + NOTE_HEAD_RY + 4.0, ly), STAFF_LINE_COLOR, 1.2)

	# 符头：空心（全/二分）用描边圆，实心（四分及以下）用填充圆。
	if hollow:
		draw_arc(pos, NOTE_HEAD_RY, 0.0, TAU, 14, col, 1.8, true)
	else:
		draw_circle(pos, NOTE_HEAD_RY, col)

	# 符干：step >= 4 向下，否则向上。
	if dclass != Notation.DurationClass.WHOLE:
		var stem_dir := 1.0 if step >= 4 else -1.0
		var sx := pos.x + NOTE_HEAD_RY * (1.0 if step >= 4 else -1.0)
		var sy := pos.y + STAFF_LINE_GAP * 3.4 * (-1.0 if step >= 4 else 1.0)
		draw_line(Vector2(sx, pos.y), Vector2(sx, sy), col, 1.6)
		# 符尾。
		var flags := Notation.flag_count(dclass)
		for f in range(flags):
			var fy := sy + float(f) * 5.0 * (-1.0 if step >= 4 else 1.0)
			draw_line(Vector2(sx, fy), Vector2(sx + 9.0, fy - 5.0 * (-1.0 if step >= 4 else 1.0)), col, 1.6)

	# 升号（黑键，C 大调简化表述）。
	if Notation.needs_accidental(note.pitch):
		draw_string(ThemeDB.fallback_font, pos + Vector2(-17, 4), "#", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)
