extends Control

## 顶部乐谱叠加层（透明无底板，叠于背景之上，参考图一风格）。
## 自动分页：按音符起始时刻分组（和弦同组），组间距不小于 MIN_GROUP_GAP，
## 每页组数按可用宽度自动计算；同页各组等间距排布（记谱式），不再挤压。
## 只绘制当前页，播放头越过下一页首音时自动翻页（淡入过渡），并显示页码。
## 双模式：五线谱与钢琴卷帘，经设置面板切换；播放头随时间推进，当前音符高亮。

enum ScoreMode {
	STAFF = 0,       ## 五线谱。
	PIANO_ROLL = 1,  ## 钢琴卷帘。
}

const SIDE_PAD_LEFT_RATIO := 0.125   ## 左侧留白比例（避开左上标题信息区）。
const SIDE_PAD_RIGHT_RATIO := 0.075  ## 右侧留白比例。
const STAFF_LINE_GAP := 9.5          ## 五线谱相邻线间距（大号谱面）。
const NOTE_HEAD_RY := 5.2            ## 符头半高（半径）。
const MIN_GROUP_GAP := 44.0          ## 同页相邻发音组最小水平间距（像素）。
const GROUP_EPS := 0.04              ## 同组和弦判定时间容差（秒）。
const MAX_PAGE_SEC := 24.0           ## 单页最大时长（秒），稀疏曲目避免一页过久。
const PAGE_ANIM_SEC := 0.22          ## 翻页淡入时长。
const STAFF_LINE_COLOR := Color(0.92, 0.96, 1.0, 0.42)
const NOTE_COLOR := Color(0.93, 0.96, 1.0, 0.94)
const ACTIVE_COLOR := Color(0.40, 0.89, 1.0, 1.0)      ## 激活音符青色高亮（参照参考视频）。
const PLAYHEAD_COLOR := Color(0.55, 0.90, 1.0, 0.55)   ## 播放头细线（青色）。

var _song: SongData = null
var _mode: ScoreMode = ScoreMode.STAFF
var _playhead := 0.0
## 发音组：{time: float, notes: Array[int]（song.notes 索引）}
var _groups: Array[Dictionary] = []
## 分页：{groups: Array[int]（_groups 索引）, xs: Array[float]（同页水平像素位置）, start_time: float}
var _pages: Array[Dictionary] = []
var _page_index := 0
var _page_anim := 1.0
var _pages_dirty := true

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	EventBus.song_loaded.connect(_on_song_loaded)
	EventBus.import_failed.connect(_on_import_failed)
	EventBus.playback_tick.connect(_on_playback_tick)
	EventBus.score_mode_changed.connect(_on_score_mode_changed)
	resized.connect(_on_resized)
	_mode = SettingsStore.score_mode as ScoreMode
	queue_redraw()

func _on_resized() -> void:
	if _song != null:
		_pages_dirty = true
	queue_redraw()

func _on_song_loaded(song: SongData) -> void:
	_song = song
	_playhead = 0.0
	_page_index = 0
	_page_anim = 1.0
	_build_groups()
	_pages_dirty = true
	queue_redraw()

func _on_import_failed(_path: String, _reason: String) -> void:
	_song = null
	_groups.clear()
	_pages.clear()
	queue_redraw()

func _on_playback_tick(time_sec: float) -> void:
	_playhead = time_sec
	if not _pages.is_empty():
		var idx := _page_for_time(time_sec)
		if idx != _page_index:
			_page_index = idx
			_page_anim = 0.0
			set_process(true)
	queue_redraw()

func _on_score_mode_changed(mode: int) -> void:
	_mode = mode as ScoreMode
	queue_redraw()

func _process(delta: float) -> void:
	if _page_anim >= 1.0:
		set_process(false)
		return
	_page_anim = minf(_page_anim + delta / PAGE_ANIM_SEC, 1.0)
	queue_redraw()
	if _page_anim >= 1.0:
		set_process(false)

## ---- 自动分组与分页 ----

func _build_groups() -> void:
	_groups.clear()
	if _song == null:
		return
	var notes := _song.notes
	var cur_time := -9999.0
	var cur_notes: Array[int] = []
	for idx in range(notes.size()):
		var n: NoteEvent = notes[idx]
		if not cur_notes.is_empty() and absf(n.start_sec - cur_time) <= GROUP_EPS:
			cur_notes.append(idx)
		else:
			if not cur_notes.is_empty():
				_groups.append({"time": cur_time, "notes": cur_notes})
			cur_time = n.start_sec
			cur_notes = [idx]
	if not cur_notes.is_empty():
		_groups.append({"time": cur_time, "notes": cur_notes})

func _area(size: Vector2) -> Rect2:
	return Rect2(
		size.x * SIDE_PAD_LEFT_RATIO,
		size.y * 0.06,
		size.x * (1.0 - SIDE_PAD_LEFT_RATIO - SIDE_PAD_RIGHT_RATIO),
		size.y * 0.94
	)

func _rebuild_pages() -> void:
	_pages.clear()
	_pages_dirty = false
	if _groups.is_empty():
		return
	var size := get_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		_pages_dirty = true
		return
	var area := _area(size)
	var pad := area.size.x * 0.025
	var usable := maxf(area.size.x - pad * 2.0, 1.0)
	var max_groups := maxi(4, int(usable / MIN_GROUP_GAP))
	var i := 0
	while i < _groups.size():
		var page_groups: Array[int] = []
		var first_t := float(_groups[i]["time"])
		while i < _groups.size() and page_groups.size() < max_groups:
			var t := float(_groups[i]["time"])
			if not page_groups.is_empty() and t - first_t > MAX_PAGE_SEC:
				break
			page_groups.append(i)
			i += 1
		var xs: Array[float] = []
		var n := page_groups.size()
		for k in range(n):
			var frac := 0.0 if n <= 1 else float(k) / float(n - 1)
			xs.append(area.position.x + pad + usable * frac)
		_pages.append({
			"groups": page_groups,
			"xs": xs,
			"start_time": first_t,
		})
	if _page_index >= _pages.size():
		_page_index = maxi(_pages.size() - 1, 0)

func _page_for_time(t: float) -> int:
	var idx := 0
	for i in range(_pages.size()):
		if t + 0.001 >= float(_pages[i]["start_time"]):
			idx = i
		else:
			break
	return idx

## 当前页内播放头所在水平位置（按组位置分段线性插值）。
func _playhead_x(area: Rect2, page: Dictionary) -> float:
	var idxs: Array = page["groups"]
	var xs: Array = page["xs"]
	var n := idxs.size()
	if n == 0:
		return area.position.x
	if n == 1:
		return float(xs[0])
	var first_t := float(_groups[int(idxs[0])]["time"])
	var last_t := float(_groups[int(idxs[n - 1])]["time"])
	if _playhead <= first_t:
		return float(xs[0])
	if _playhead >= last_t:
		# 末尾按最后一段的速度外推，限制在谱面右边界。
		var t_prev := float(_groups[int(idxs[n - 2])]["time"])
		var dt := maxf(last_t - t_prev, 1e-3)
		var dx := float(xs[n - 1]) - float(xs[n - 2])
		return minf(float(xs[n - 1]) + (_playhead - last_t) / dt * dx, area.end.x)
	for k in range(n - 1):
		var t0 := float(_groups[int(idxs[k])]["time"])
		var t1 := float(_groups[int(idxs[k + 1])]["time"])
		if _playhead <= t1:
			var f := 0.0 if t1 <= t0 else (_playhead - t0) / (t1 - t0)
			return lerpf(float(xs[k]), float(xs[k + 1]), clampf(f, 0.0, 1.0))
	return float(xs[n - 1])

## ---- 绘制 ----

func _draw() -> void:
	var size := get_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var area := _area(size)
	if _song == null:
		_draw_empty(area)
		return
	if _pages_dirty or _pages.is_empty():
		_rebuild_pages()
	if _pages.is_empty():
		return
	var pi := clampi(_page_index, 0, _pages.size() - 1)
	var page: Dictionary = _pages[pi]
	var alpha := clampf(_page_anim, 0.0, 1.0)
	if _mode == ScoreMode.PIANO_ROLL:
		_draw_piano_roll(area, page, alpha)
	else:
		_draw_staff(area, page, alpha)
	_draw_playhead(area, page, alpha)
	# 页码提示（右上角，淡色）。
	draw_string(
		ThemeDB.fallback_font,
		Vector2(area.end.x - 96.0, area.position.y + 10.0),
		"PAGE %d / %d" % [pi + 1, _pages.size()],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.48 * alpha)
	)

func _is_active(note: NoteEvent) -> bool:
	return _playhead >= note.start_sec and _playhead <= note.start_sec + note.duration_sec

func _dim(col: Color, alpha: float) -> Color:
	return Color(col.r, col.g, col.b, col.a * alpha)

func _draw_empty(area: Rect2) -> void:
	draw_string(
		ThemeDB.fallback_font,
		Vector2(area.position.x, area.position.y + 26.0),
		"导入 MIDI 后在此显示乐谱（自动分页）",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.45)
	)

func _draw_playhead(area: Rect2, page: Dictionary, alpha: float) -> void:
	var x := _playhead_x(area, page)
	draw_line(
		Vector2(x, area.position.y),
		Vector2(x, area.end.y),
		_dim(PLAYHEAD_COLOR, alpha),
		1.5
	)

## ---- 钢琴卷帘 ----

func _draw_piano_roll(area: Rect2, page: Dictionary, alpha: float) -> void:
	var rng := _song.get_pitch_range()
	var lo := rng.x
	var hi := rng.y
	var span := float(maxi(hi - lo + 1, 1))
	var row_h := maxf(area.size.y / span, 1.0)
	var pg := _page_groups(page)
	var xs := _page_xs(page)
	var page_span := _page_time_span(page)
	for k in range(pg.size()):
		var x := float(xs[k])
		for idx in pg[k]:
			var note: NoteEvent = _song.notes[idx]
			var w := maxf(note.duration_sec / page_span * area.size.x * 0.5, 4.0)
			var row := float(hi - note.pitch)
			var y := area.position.y + row * row_h
			var col := Color(0.62, 0.85, 1.0, 0.7)
			if NoteEvent.is_black_key(note.pitch):
				col = Color(0.5, 0.74, 0.95, 0.75)
			if _is_active(note):
				col = ACTIVE_COLOR
			draw_rect(Rect2(x - 2.0, y, w, maxf(row_h - 1.0, 1.0)), _dim(col, alpha))

func _page_groups(page: Dictionary) -> Array:
	var out: Array = []
	for gi in page["groups"]:
		out.append(_groups[int(gi)]["notes"])
	return out

func _page_xs(page: Dictionary) -> Array:
	return page["xs"]

func _page_time_span(page: Dictionary) -> float:
	var pg: Array = page["groups"]
	if pg.is_empty():
		return 1.0
	var t0 := float(_groups[int(pg[0])]["time"])
	var t1 := float(_groups[int(pg[pg.size() - 1])]["time"])
	return maxf(t1 - t0, 1.0)

## ---- 五线谱 ----

func _draw_staff(area: Rect2, page: Dictionary, alpha: float) -> void:
	var top_y := area.position.y + area.size.y * 0.27
	var bottom_y := area.position.y + area.size.y * 0.70
	_draw_one_staff(area, top_y, "G", alpha)
	_draw_one_staff(area, bottom_y, "F", alpha)
	var pg := _page_groups(page)
	var xs := _page_xs(page)
	for k in range(pg.size()):
		var x := float(xs[k])
		for idx in pg[k]:
			var note: NoteEvent = _song.notes[idx]
			var clef := Notation.clef_for_pitch(note.pitch)
			var base_y := top_y if clef == Notation.TREBLE else bottom_y
			var step := Notation.staff_step(note.pitch, clef)
			var y := base_y - float(step) * STAFF_LINE_GAP * 0.5
			_draw_note(note, Vector2(x, y), base_y, alpha)

func _draw_one_staff(area: Rect2, base_y: float, clef_label: String, alpha: float) -> void:
	# 五条线：step 0,2,4,6,8，对应 base_y 向上每 STAFF_LINE_GAP。
	for i in range(5):
		var y := base_y - float(i) * STAFF_LINE_GAP
		draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), _dim(STAFF_LINE_COLOR, alpha), 1.2)
	# 谱号以字母近似（避免依赖音乐字体；限制已在 README 登记）。
	draw_string(
		ThemeDB.fallback_font,
		Vector2(area.position.x - 28.0, base_y - STAFF_LINE_GAP * 2.0 + 6.0),
		clef_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(0.9, 0.94, 1.0, 0.75 * alpha)
	)

func _draw_note(note: NoteEvent, pos: Vector2, base_y: float, alpha: float) -> void:
	var clef := Notation.clef_for_pitch(note.pitch)
	var step := Notation.staff_step(note.pitch, clef)
	var dclass := Notation.duration_class(note.duration_sec, _song.tempo_bpm)
	var hollow := Notation.is_hollow(dclass)
	var active := _is_active(note)
	var col := ACTIVE_COLOR if active else NOTE_COLOR
	if active:
		# 激活音符柔光（青色外晕，两层圆近似辉光）。
		draw_circle(pos, NOTE_HEAD_RY + 7.0, Color(0.35, 0.85, 1.0, 0.10 * alpha))
		draw_circle(pos, NOTE_HEAD_RY + 3.5, Color(0.45, 0.90, 1.0, 0.16 * alpha))
	col = _dim(col, alpha)

	# 加线：step 为偶数且超出五线范围时。
	for ls in Notation.ledger_steps(step):
		var ly := base_y - float(ls) * STAFF_LINE_GAP * 0.5
		draw_line(Vector2(pos.x - NOTE_HEAD_RY - 4.0, ly), Vector2(pos.x + NOTE_HEAD_RY + 4.0, ly), _dim(STAFF_LINE_COLOR, alpha), 1.2)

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
