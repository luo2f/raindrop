extends Control

## 全屏信息叠加层（HUD）：
## 1. 固定真实信息：底部时间 / 进度条、右侧实时和弦名（由 ChordRecognizer 识别）。
## 2. 可自定义信息元素：读取 SettingsStore.info_elements（动态数组，索引 0 为最顶层），
##    按图层顺序自底向上绘制文字、内置矢量符号、图片与效果（参数串解析见 REffectGuide.md）。
## 3. 布局编辑模式：由元素编辑器触发，元素可鼠标拖拽，坐标归一化写回 SettingsStore。
## 本层默认不拦截鼠标；仅编辑模式下接管输入。

const SIDE_PAD_RATIO := 0.085
const PROGRESS_END_RATIO := 0.72
const PROGRESS_Y_RATIO := 0.928
const CHORD_X_RATIO := 0.855
const CHORD_Y_RATIO := 0.275
const SYMBOL_BOX := 30.0
const SYMBOL_GAP := 8.0

var _song: SongData = null
var _time := 0.0
var _chord_name := "—"
var _chord_tones := ""
var _now := 0.0
var _editing := false
var _dragging_id := ""
var _drag_offset := Vector2.ZERO
var _rects: Dictionary = {}       # id -> Rect2（像素，绘制时刷新）
var _textures: Dictionary = {}    # path -> Texture2D 或 null
var _has_anim := false
var _finish_button: Button = null
var _edit_hint: Label = null

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)
	_build_edit_controls()
	EventBus.song_loaded.connect(_on_song_loaded)
	EventBus.playback_tick.connect(_on_playback_tick)
	EventBus.info_elements_changed.connect(_on_info_elements_changed)
	EventBus.layout_edit_mode_changed.connect(_on_layout_edit_mode_changed)
	resized.connect(_on_resized)
	_refresh_anim_flag()

func _build_edit_controls() -> void:
	_finish_button = Button.new()
	_finish_button.text = "完成布局"
	_finish_button.visible = false
	add_child(_finish_button)
	_finish_button.pressed.connect(_exit_edit)
	_edit_hint = Label.new()
	_edit_hint.text = "拖拽元素调整位置 · 坐标自动保存 · 点击「完成布局」或按 ESC 结束"
	_edit_hint.visible = false
	_edit_hint.modulate = Color(1, 0.92, 0.6, 0.95)
	_edit_hint.add_theme_font_size_override("font_size", 13)
	add_child(_edit_hint)

func _layout_edit_controls() -> void:
	if _finish_button == null:
		return
	var size := get_rect().size
	_finish_button.size = Vector2(110, 34)
	_finish_button.position = Vector2(size.x * 0.5 - 55.0, 14.0)
	_edit_hint.size = Vector2(size.x, 24)
	_edit_hint.position = Vector2(0.0, 54.0)
	_edit_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _on_resized() -> void:
	_layout_edit_controls()
	queue_redraw()

## ---- 事件 ----

func _on_song_loaded(song: SongData) -> void:
	_song = song
	_time = 0.0
	_chord_name = "—"
	_chord_tones = ""
	queue_redraw()

func _on_playback_tick(time_sec: float) -> void:
	_time = time_sec
	_update_chord()
	queue_redraw()

func _on_info_elements_changed() -> void:
	_refresh_anim_flag()
	queue_redraw()

func _on_layout_edit_mode_changed(active: bool) -> void:
	if _editing == active:
		return
	_set_editing(active)

func _refresh_anim_flag() -> void:
	_has_anim = false
	for el in SettingsStore.info_elements:
		var eff := str(el.get("effect", "type=none"))
		var parsed := _parse_effect(eff)
		var t := str(parsed.get("type", "none"))
		if t == "typewriter" or t == "blink":
			_has_anim = true
			return

func _process(delta: float) -> void:
	_now += delta
	if _has_anim and visible:
		queue_redraw()

func _update_chord() -> void:
	if _song == null:
		return
	var pcs: Array[int] = []
	var seen: Array[bool] = []
	seen.resize(12)
	seen.fill(false)
	var bass_pitch := 128
	for note in _song.notes:
		if _time + 0.02 < note.start_sec:
			break
		if _time <= note.start_sec + maxf(note.duration_sec, 0.02):
			var pc := ((note.pitch % 12) + 12) % 12
			if not seen[pc]:
				seen[pc] = true
				pcs.append(pc)
			if note.pitch < bass_pitch:
				bass_pitch = note.pitch
	if pcs.is_empty():
		return
	var bass_pc := ((bass_pitch % 12) + 12) % 12 if bass_pitch < 128 else pcs[0]
	var res: Dictionary = ChordRecognizer.recognize(pcs, bass_pc)
	_chord_name = str(res["name"])
	_chord_tones = str(res["tones"])

## ---- 编辑模式 ----

func _set_editing(active: bool) -> void:
	_editing = active
	mouse_filter = Control.MOUSE_FILTER_STOP if active else Control.MOUSE_FILTER_IGNORE
	if _finish_button != null:
		_finish_button.visible = active
	if _edit_hint != null:
		_edit_hint.visible = active
	if active:
		_dragging_id = ""
		_layout_edit_controls()
	queue_redraw()

func _exit_edit() -> void:
	if not _editing:
		return
	_set_editing(false)
	EventBus.layout_edit_mode_changed.emit(false)

func _unhandled_input(event: InputEvent) -> void:
	if _editing and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_exit_edit()

func _gui_input(event: InputEvent) -> void:
	if not _editing:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var id := _hit_test(event.position)
			if id != "":
				_dragging_id = id
				_drag_offset = event.position - _element_origin(id)
				accept_event()
		elif _dragging_id != "":
			_commit_drag()
			accept_event()
	elif event is InputEventMouseMotion and _dragging_id != "":
		var size := get_rect().size
		if size.x <= 0.0 or size.y <= 0.0:
			return
		var new_pos: Vector2 = (event as InputEventMouseMotion).position - _drag_offset
		var norm: Vector2 = Vector2(clampf(new_pos.x / size.x, 0.0, 1.0), clampf(new_pos.y / size.y, 0.0, 1.0))
		_set_local_position(_dragging_id, norm)
		queue_redraw()
		accept_event()

func _element_origin(id: String) -> Vector2:
	var size := get_rect().size
	for el in SettingsStore.info_elements:
		if str(el.get("id", "")) == id:
			var p: Vector2 = el.get("pos", Vector2.ZERO)
			return Vector2(p.x * size.x, p.y * size.y)
	return Vector2.ZERO

func _set_local_position(id: String, norm: Vector2) -> void:
	for el in SettingsStore.info_elements:
		if str(el.get("id", "")) == id:
			el["pos"] = norm
			return

func _commit_drag() -> void:
	if _dragging_id == "":
		return
	var id := _dragging_id
	_dragging_id = ""
	for el in SettingsStore.info_elements:
		if str(el.get("id", "")) == id:
			var p: Vector2 = el.get("pos", Vector2.ZERO)
			SettingsStore.set_info_position(id, p)
			return

func _hit_test(point: Vector2) -> String:
	for el in SettingsStore.info_elements:
		var id := str(el.get("id", ""))
		if _rects.has(id):
			var r: Rect2 = _rects[id]
			if r.grow(4.0).has_point(point):
				return id
	return ""

## ---- 效果参数解析（键值见 REffectGuide.md） ----

func _parse_effect(text: String) -> Dictionary:
	var out: Dictionary = {"type": "none"}
	for part in text.split(",", false):
		var kv := part.split("=", true, 1)
		if kv.size() < 2:
			continue
		var k := kv[0].strip_edges()
		var v := kv[1].strip_edges()
		match k:
			"type":
				out["type"] = v
			"color":
				out["color"] = Color.from_string(v, Color(0.95, 0.97, 1.0))
			"alpha":
				out["alpha"] = clampf(float(v), 0.0, 1.0)
			"font_size":
				out["font_size"] = maxi(int(v), 6)
			"offset_x":
				out["offset_x"] = int(v)
			"offset_y":
				out["offset_y"] = int(v)
			"strength":
				out["strength"] = clampf(float(v), 0.0, 1.0)
			"outline_color":
				out["outline_color"] = Color.from_string(v, Color(0.04, 0.07, 0.12))
			"outline_size":
				out["outline_size"] = maxi(int(v), 1)
			"speed":
				out["speed"] = maxf(float(v), 0.05)
			"hold":
				out["hold"] = maxf(float(v), 0.0)
	return out

## ---- 绘制 ----

func _draw() -> void:
	var size := get_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		return
	_draw_fixed_hud(size)
	_draw_elements(size)

func _draw_fixed_hud(size: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var dur := _song.duration_sec if _song != null else 0.0
	var ratio := clampf(_time / dur, 0.0, 1.0) if dur > 0.0 else 0.0
	var x0 := size.x * SIDE_PAD_RATIO
	var x1 := size.x * PROGRESS_END_RATIO
	var bar_y := size.y * PROGRESS_Y_RATIO
	# 时间文字
	var time_text := "%s / %s" % [_fmt_time(_time), _fmt_time(dur)]
	draw_string(font, Vector2(x0, bar_y - 12.0), time_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.96, 0.97, 1.0, 0.88))
	# 进度条
	draw_line(Vector2(x0, bar_y), Vector2(x1, bar_y), Color(1, 1, 1, 0.28), 2.0)
	draw_line(Vector2(x0, bar_y), Vector2(lerpf(x0, x1, ratio), bar_y), Color(1, 1, 1, 0.9), 2.5)
	draw_circle(Vector2(lerpf(x0, x1, ratio), bar_y), 3.0, Color(1, 1, 1, 0.95))

	# 右侧和弦名（真实识别）
	var cx := size.x * CHORD_X_RATIO
	var cy := size.y * CHORD_Y_RATIO
	draw_string(font, Vector2(cx, cy), "CHORD", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 1, 1, 0.45))
	draw_string(font, Vector2(cx, cy + 36.0), _chord_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(0.97, 0.98, 1.0, 0.95))
	if _chord_tones != "":
		draw_string(font, Vector2(cx, cy + 54.0), _chord_tones, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.62))

func _fmt_time(sec: float) -> String:
	var s := maxi(int(floor(sec)), 0)
	return "%d:%02d" % [s / 60, s % 60]

func _draw_elements(size: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var elems: Array = SettingsStore.info_elements
	for i in range(elems.size() - 1, -1, -1):
		var el: Dictionary = elems[i]
		var id := str(el.get("id", ""))
		var enabled: bool = bool(el.get("enabled", true))
		if not enabled and not _editing:
			continue
		var eff := _parse_effect(str(el.get("effect", "type=none")))
		var base_alpha := float(eff.get("alpha", 0.92))
		if not enabled:
			base_alpha *= 0.35
		var pos: Vector2 = el.get("pos", Vector2(0.05, 0.05))
		var origin := Vector2(pos.x * size.x, pos.y * size.y)
		var symbol := str(el.get("symbol", "无"))
		var image_path := str(el.get("image", ""))
		var txt := str(el.get("text", ""))

		var content_x := origin.x
		var content_h := 0.0
		var content_w := 0.0
		var has_visual := false

		# 图片优先；无图片时绘制内置矢量符号。
		var tex := _load_texture(image_path)
		if image_path != "" and tex != null:
			draw_texture_rect(tex, Rect2(origin, Vector2(SYMBOL_BOX, SYMBOL_BOX)), false, Color(1, 1, 1, clampf(base_alpha + 0.08, 0.0, 1.0)))
			content_x = origin.x + SYMBOL_BOX + SYMBOL_GAP
			content_w = SYMBOL_BOX
			content_h = SYMBOL_BOX
			has_visual = true
		elif symbol != "无":
			_draw_symbol(symbol, origin, SYMBOL_BOX, Color(1, 1, 1, base_alpha))
			content_x = origin.x + SYMBOL_BOX + SYMBOL_GAP
			content_w = SYMBOL_BOX
			content_h = SYMBOL_BOX
			has_visual = true

		# 效果类型
		var etype := str(eff.get("type", "none"))
		var full_text := txt
		var draw_alpha := base_alpha
		if etype == "typewriter" and full_text != "":
			var cps := float(eff.get("speed", 12.0))
			var hold := float(eff.get("hold", 2.0))
			var total := full_text.length()
			var cycle := maxf(float(total) / cps + hold, 0.1)
			var phase := fmod(_now, cycle)
			var n := clampi(int(phase * cps), 0, total)
			txt = full_text.substr(0, n)
		elif etype == "blink":
			var sp := float(eff.get("speed", 1.5))
			draw_alpha *= 0.55 + 0.45 * sin(_now * sp * TAU)

		var fs := int(eff.get("font_size", InfoElements.default_font_size(el)))
		if fs <= 0:
			fs = 16
		var text_w := 0.0
		var text_h := 0.0
		if full_text != "" or _editing:
			var measure_txt := full_text if full_text != "" else "（空元素）"
			var ts := font.get_string_size(measure_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			text_w = ts.x
			text_h = float(fs) + 6.0

		if txt != "":
			var col: Color = eff.get("color", Color(0.95, 0.97, 1.0))
			var text_pos := Vector2(content_x, origin.y + float(fs) + maxf((SYMBOL_BOX - float(fs)) * 0.5, 0.0))
			if not has_visual:
				text_pos.y = origin.y + float(fs)
			_draw_text_with_effect(font, text_pos, txt, fs, col, draw_alpha, eff)
		elif _editing and not has_visual:
			var ph := "（空元素）"
			draw_string(font, Vector2(origin.x, origin.y + 16.0), ph, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.55 * base_alpha))

		var total_w := content_w + (text_w + (SYMBOL_GAP if has_visual else 0.0))
		var total_h := maxf(content_h, text_h)
		if total_w < 40.0:
			total_w = 40.0
		if total_h < 24.0:
			total_h = 24.0
		var rect := Rect2(origin, Vector2(total_w, total_h))
		_rects[id] = rect

		if _editing:
			var border := Color(0.55, 0.9, 1.0, 0.9)
			if id == _dragging_id:
				border = Color(1.0, 0.85, 0.4, 0.95)
			draw_rect(rect.grow(4.0), border, false, 1.2)

func _draw_text_with_effect(font: Font, pos: Vector2, txt: String, fs: int, col: Color, alpha: float, eff: Dictionary) -> void:
	var etype := str(eff.get("type", "none"))
	var main_col := Color(col.r, col.g, col.b, col.a * alpha)
	if etype == "shadow":
		var off := Vector2(float(eff.get("offset_x", 2)), float(eff.get("offset_y", 2)))
		draw_string(font, pos + off, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.0, 0.0, 0.0, 0.62 * alpha))
		draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, main_col)
	elif etype == "glow":
		var strength := float(eff.get("strength", 0.8))
		var glow_col: Color = eff.get("color", col)
		var radius := 2.0 + strength * 4.0
		for i in range(8):
			var ang := TAU * float(i) / 8.0
			var gp := pos + Vector2(cos(ang), sin(ang)) * radius
			draw_string(font, gp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(glow_col.r, glow_col.g, glow_col.b, 0.16 * strength * alpha))
		draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, main_col)
	elif etype == "outline":
		var ocol: Color = eff.get("outline_color", Color(0.04, 0.07, 0.12))
		var osize := float(eff.get("outline_size", 2))
		for i in range(8):
			var ang := TAU * float(i) / 8.0
			var op := pos + Vector2(cos(ang), sin(ang)) * osize
			draw_string(font, op, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(ocol.r, ocol.g, ocol.b, alpha))
		draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, main_col)
	else:
		draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, main_col)

func _load_texture(path: String) -> Texture2D:
	if path == "":
		return null
	if _textures.has(path):
		return _textures[path]
	var tex: Texture2D = null
	if path.begins_with("res://"):
		if ResourceLoader.exists(path):
			tex = load(path) as Texture2D
	elif FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img != null:
			tex = ImageTexture.create_from_image(img)
	_textures[path] = tex
	return tex

func _draw_symbol(symbol: String, origin: Vector2, box: float, col: Color) -> void:
	match symbol:
		"云":
			var c := Color(col.r, col.g, col.b, col.a * 0.92)
			draw_circle(origin + Vector2(box * 0.32, box * 0.60), box * 0.24, c)
			draw_circle(origin + Vector2(box * 0.56, box * 0.46), box * 0.30, c)
			draw_circle(origin + Vector2(box * 0.78, box * 0.62), box * 0.20, c)
			draw_rect(Rect2(origin + Vector2(box * 0.24, box * 0.58), Vector2(box * 0.62, box * 0.22)), c)
		"雨滴":
			var c2 := Color(col.r, col.g, col.b, col.a * 0.92)
			draw_circle(origin + Vector2(box * 0.5, box * 0.66), box * 0.24, c2)
			draw_colored_polygon(PackedVector2Array([
				origin + Vector2(box * 0.5, box * 0.14),
				origin + Vector2(box * 0.3, box * 0.58),
				origin + Vector2(box * 0.7, box * 0.58),
			]), c2)
		"音符":
			var c3 := Color(col.r, col.g, col.b, col.a * 0.95)
			draw_circle(origin + Vector2(box * 0.34, box * 0.76), box * 0.17, c3)
			draw_line(origin + Vector2(box * 0.5, box * 0.74), origin + Vector2(box * 0.5, box * 0.2), c3, 2.0)
			draw_line(origin + Vector2(box * 0.5, box * 0.2), origin + Vector2(box * 0.78, box * 0.32), c3, 2.0)
		"闪电":
			var c4 := Color(col.r, col.g, col.b, col.a * 0.95)
			draw_colored_polygon(PackedVector2Array([
				origin + Vector2(box * 0.58, box * 0.12),
				origin + Vector2(box * 0.24, box * 0.56),
				origin + Vector2(box * 0.48, box * 0.56),
				origin + Vector2(box * 0.38, box * 0.88),
				origin + Vector2(box * 0.78, box * 0.44),
				origin + Vector2(box * 0.54, box * 0.44),
			]), c4)
		_:
			pass
