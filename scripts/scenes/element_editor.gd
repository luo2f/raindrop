extends Control

## 元素编辑浮窗（元素管理 + 详情）。
## 列表顺序即图层顺序（靠前为顶层）：每行 勾选框 / ↑ / ↓ / 名称 / 删除。
## 单击名称选中元素后，下方展开详情：图片（模板含图片时）、符号、文字、坐标 xy、效果。
## 顶部「新增…」支持空新增与按模板新增；「删除选中」删除当前选中元素。
## 所有修改即时写盘（SettingsStore）并广播，HUD 叠加层实时刷新。

var _panel: PanelContainer
var _list_vbox: VBoxContainer
var _count_label: Label
var _delete_selected_btn: Button
var _detail_root: VBoxContainer
var _detail_placeholder: Label
var _d_enabled: CheckBox
var _d_up: Button
var _d_down: Button
var _d_name: LineEdit
var _d_delete: Button
var _d_image_row: HBoxContainer
var _d_image: LineEdit
var _d_symbol: OptionButton
var _d_text: LineEdit
var _d_x: SpinBox
var _d_y: SpinBox
var _d_effect_preset: OptionButton
var _d_effect_text: LineEdit
var _add_menu: MenuButton
var _image_dialog: FileDialog

var _templates: Array[Dictionary] = []
var _selected_id := ""
var _name_buttons: Dictionary = {}
var _syncing := false
var _internal_call := false
var _waiting_drag := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_templates = InfoElements.templates()
	_build_ui()
	EventBus.info_elements_changed.connect(_on_store_changed)
	EventBus.layout_edit_mode_changed.connect(_on_layout_edit_mode_changed)

func open() -> void:
	_selected_id = ""
	visible = true
	_refresh_list()
	_refresh_detail()
	_refresh_meta()

func close() -> void:
	visible = false
	_waiting_drag = false

## ---- UI 构建 ----

func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.anchor_right = 1.0
	dim.anchor_bottom = 1.0
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	_panel = PanelContainer.new()
	_panel.anchor_left = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -500.0
	_panel.offset_top = -345.0
	_panel.offset_right = 500.0
	_panel.offset_bottom = 345.0
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	_panel.add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)

	# 标题行
	var header := HBoxContainer.new()
	var heading := Label.new()
	heading.text = "元素管理"
	heading.add_theme_font_size_override("font_size", 20)
	heading.modulate = Color(0.65, 0.88, 1.0, 1.0)
	header.add_child(heading)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	var close_btn := Button.new()
	close_btn.text = "关闭"
	close_btn.pressed.connect(close)
	header.add_child(close_btn)
	root.add_child(header)

	# 工具行：新增… / 删除选中 / 计数 / 恢复默认
	var tool_row := HBoxContainer.new()
	tool_row.add_theme_constant_override("separation", 8)
	root.add_child(tool_row)

	_add_menu = MenuButton.new()
	_add_menu.text = "新增…"
	var popup := _add_menu.get_popup()
	popup.add_item("空元素", 0)
	popup.add_separator()
	for i in range(_templates.size()):
		popup.add_item("模板 · " + str(_templates[i]["name"]), i + 1)
	popup.id_pressed.connect(_on_add_id_pressed)
	tool_row.add_child(_add_menu)

	_delete_selected_btn = Button.new()
	_delete_selected_btn.text = "删除选中"
	_delete_selected_btn.pressed.connect(_on_delete_selected_pressed)
	tool_row.add_child(_delete_selected_btn)

	_count_label = Label.new()
	_count_label.modulate = Color(0.78, 0.82, 0.88, 1.0)
	tool_row.add_child(_count_label)

	var tool_spacer := Control.new()
	tool_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tool_row.add_child(tool_spacer)

	var reset_btn := Button.new()
	reset_btn.text = "恢复默认"
	reset_btn.pressed.connect(_on_reset_pressed)
	tool_row.add_child(reset_btn)

	var hint := Label.new()
	hint.text = "列表顺序即图层：靠上为顶层；单击元素名称展开详情。"
	hint.modulate = Color(0.62, 0.67, 0.74, 1.0)
	hint.add_theme_font_size_override("font_size", 12)
	root.add_child(hint)

	# 元素列表
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 190)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	_list_vbox = VBoxContainer.new()
	_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vbox.add_theme_constant_override("separation", 4)
	scroll.add_child(_list_vbox)

	root.add_child(HSeparator.new())

	_detail_placeholder = Label.new()
	_detail_placeholder.text = "单击上方元素名称，在此展开详情（图片 / 符号 / 文字 / 坐标 / 效果）。"
	_detail_placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_placeholder.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_detail_placeholder.custom_minimum_size = Vector2(0, 200)
	_detail_placeholder.modulate = Color(0.62, 0.67, 0.74, 1.0)
	root.add_child(_detail_placeholder)

	# 详情区
	_detail_root = VBoxContainer.new()
	_detail_root.add_theme_constant_override("separation", 6)
	root.add_child(_detail_root)

	var d_head := HBoxContainer.new()
	d_head.add_theme_constant_override("separation", 6)
	_detail_root.add_child(d_head)
	_d_enabled = CheckBox.new()
	_d_enabled.text = ""
	_d_enabled.tooltip_text = "启用 / 禁用"
	_d_enabled.toggled.connect(_on_detail_enabled_toggled)
	d_head.add_child(_d_enabled)
	_d_up = Button.new()
	_d_up.text = "↑"
	_d_up.tooltip_text = "上移一层"
	_d_up.pressed.connect(_on_detail_move.bind(-1))
	d_head.add_child(_d_up)
	_d_down = Button.new()
	_d_down.text = "↓"
	_d_down.tooltip_text = "下移一层"
	_d_down.pressed.connect(_on_detail_move.bind(1))
	d_head.add_child(_d_down)
	_d_name = LineEdit.new()
	_d_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_d_name.placeholder_text = "元素名称"
	_d_name.text_changed.connect(_on_detail_name_changed)
	d_head.add_child(_d_name)
	_d_delete = Button.new()
	_d_delete.text = "删除"
	_d_delete.pressed.connect(_on_delete_selected_pressed)
	d_head.add_child(_d_delete)

	_d_image_row = _make_row("图片")
	_d_image = LineEdit.new()
	_d_image.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_d_image.placeholder_text = "本地图片路径（png / jpg / webp / svg）"
	_d_image.text_changed.connect(_on_detail_image_changed)
	_d_image_row.add_child(_d_image)
	var browse := Button.new()
	browse.text = "浏览…"
	browse.pressed.connect(_on_image_browse)
	_d_image_row.add_child(browse)
	var clear := Button.new()
	clear.text = "清除"
	clear.pressed.connect(_on_image_clear)
	_d_image_row.add_child(clear)

	var symbol_row := _make_row("符号")
	_d_symbol = OptionButton.new()
	for s in InfoElements.SYMBOLS:
		_d_symbol.add_item(s)
	_d_symbol.item_selected.connect(_on_detail_symbol_selected)
	symbol_row.add_child(_d_symbol)

	var text_row := _make_row("文字")
	_d_text = LineEdit.new()
	_d_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_d_text.text_changed.connect(_on_detail_text_changed)
	text_row.add_child(_d_text)

	var pos_row := _make_row("坐标")
	pos_row.add_child(_small_label("X"))
	_d_x = SpinBox.new()
	_d_x.min_value = 0.0
	_d_x.max_value = 1.0
	_d_x.step = 0.001
	_d_x.custom_minimum_size = Vector2(120, 0)
	_d_x.value_changed.connect(_on_detail_pos_changed)
	pos_row.add_child(_d_x)
	pos_row.add_child(_small_label("Y"))
	_d_y = SpinBox.new()
	_d_y.min_value = 0.0
	_d_y.max_value = 1.0
	_d_y.step = 0.001
	_d_y.custom_minimum_size = Vector2(120, 0)
	_d_y.value_changed.connect(_on_detail_pos_changed)
	pos_row.add_child(_d_y)
	var drag_btn := Button.new()
	drag_btn.text = "拖拽定位"
	drag_btn.tooltip_text = "隐藏浮窗，在主画面上直接拖动该元素"
	drag_btn.pressed.connect(_on_drag_button_pressed)
	pos_row.add_child(drag_btn)

	var effect_row := _make_row("效果预设")
	_d_effect_preset = OptionButton.new()
	for p in InfoElements.EFFECT_PRESETS:
		_d_effect_preset.add_item(str(p["label"]))
	_d_effect_preset.item_selected.connect(_on_effect_preset_selected)
	effect_row.add_child(_d_effect_preset)

	var effect_text_row := _make_row("效果参数")
	_d_effect_text = LineEdit.new()
	_d_effect_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_d_effect_text.placeholder_text = "type=glow, color=#ffd27a, strength=0.8"
	_d_effect_text.text_changed.connect(_on_effect_text_changed)
	effect_text_row.add_child(_d_effect_text)

	var effect_hint := Label.new()
	effect_hint.text = "参数可自由编辑；预设仅填充模板串。全部键值、语法与示例见 REffectGuide.md。"
	effect_hint.modulate = Color(0.62, 0.67, 0.74, 1.0)
	effect_hint.add_theme_font_size_override("font_size", 12)
	_detail_root.add_child(effect_hint)

	_image_dialog = FileDialog.new()
	_image_dialog.title = "选择图片"
	_image_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_image_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_image_dialog.use_native_dialog = true
	_image_dialog.add_filter("*.png ; PNG 图片")
	_image_dialog.add_filter("*.jpg,*.jpeg ; JPEG 图片")
	_image_dialog.add_filter("*.webp ; WebP 图片")
	_image_dialog.add_filter("*.svg ; SVG 图片")
	_image_dialog.file_selected.connect(_on_image_file_selected)
	add_child(_image_dialog)

func _make_row(label_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(72, 0)
	row.add_child(label)
	_detail_root.add_child(row)
	return row

func _small_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l

## ---- 列表 ----

func _refresh_list() -> void:
	for c in _list_vbox.get_children():
		_list_vbox.remove_child(c)
		c.queue_free()
	_name_buttons.clear()
	var elems: Array = SettingsStore.info_elements
	if elems.is_empty():
		var empty := Label.new()
		empty.text = "（暂无元素，点击「新增…」添加）"
		empty.modulate = Color(0.7, 0.74, 0.8, 1.0)
		_list_vbox.add_child(empty)
		return
	for i in range(elems.size()):
		var el: Dictionary = elems[i]
		var id := str(el.get("id", ""))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var cb := CheckBox.new()
		cb.button_pressed = bool(el.get("enabled", true))
		cb.tooltip_text = "启用 / 禁用"
		cb.toggled.connect(_on_row_enabled.bind(id))
		row.add_child(cb)
		var up := Button.new()
		up.text = "↑"
		up.tooltip_text = "上移一层"
		up.disabled = (i == 0)
		up.pressed.connect(_on_row_move.bind(id, -1))
		row.add_child(up)
		var down := Button.new()
		down.text = "↓"
		down.tooltip_text = "下移一层"
		down.disabled = (i == elems.size() - 1)
		down.pressed.connect(_on_row_move.bind(id, 1))
		row.add_child(down)
		var name_btn := Button.new()
		name_btn.flat = true
		name_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_btn.text = _row_caption(el)
		name_btn.pressed.connect(_on_row_select.bind(id))
		row.add_child(name_btn)
		_name_buttons[id] = name_btn
		var del := Button.new()
		del.text = "删除"
		del.pressed.connect(_on_row_delete.bind(id))
		row.add_child(del)
		if id == _selected_id:
			row.modulate = Color(0.72, 0.9, 1.0, 1.0)
		_list_vbox.add_child(row)

func _row_caption(el: Dictionary) -> String:
	var name := str(el.get("name", "元素"))
	var text := str(el.get("text", ""))
	var symbol := str(el.get("symbol", "无"))
	var preview := text
	if preview == "" and symbol != "无":
		preview = "[符号:%s]" % symbol
	if preview == "":
		preview = "（空）"
	return "%s · %s" % [name, preview]

func _refresh_meta() -> void:
	var n := SettingsStore.info_elements.size()
	_count_label.text = "共 %d 项" % n
	_delete_selected_btn.disabled = (_selected_id == "")

## ---- 详情 ----

func _refresh_detail() -> void:
	var el := SettingsStore.get_info_element(_selected_id)
	if el.is_empty():
		_detail_root.visible = false
		_detail_placeholder.visible = true
		_refresh_meta()
		return
	_detail_root.visible = true
	_detail_placeholder.visible = false
	_syncing = true
	var idx := -1
	var total := SettingsStore.info_elements.size()
	for i in range(total):
		if str(SettingsStore.info_elements[i].get("id", "")) == _selected_id:
			idx = i
			break
	_d_enabled.button_pressed = bool(el.get("enabled", true))
	_d_up.disabled = (idx <= 0)
	_d_down.disabled = (idx < 0 or idx >= total - 1)
	_d_name.text = str(el.get("name", "元素"))
	_d_image_row.visible = bool(el.get("has_image", false))
	_d_image.text = str(el.get("image", ""))
	_d_symbol.select(_symbol_index(str(el.get("symbol", "无"))))
	_d_text.text = str(el.get("text", ""))
	var p: Vector2 = el.get("pos", Vector2(0.05, 0.1))
	_d_x.value = p.x
	_d_y.value = p.y
	var effect_text := str(el.get("effect", "type=none"))
	_d_effect_text.text = effect_text
	var ptype := _effect_type(effect_text)
	_d_effect_preset.select(_preset_index(ptype))
	_syncing = false
	_refresh_meta()

func _symbol_index(symbol: String) -> int:
	for i in range(InfoElements.SYMBOLS.size()):
		if InfoElements.SYMBOLS[i] == symbol:
			return i
	return 0

func _preset_index(effect_type: String) -> int:
	for i in range(InfoElements.EFFECT_PRESETS.size()):
		var pt := _effect_type(str(InfoElements.EFFECT_PRESETS[i]["text"]))
		if pt == effect_type:
			return i
	return 0

func _effect_type(effect_text: String) -> String:
	for part in effect_text.split(",", false):
		var kv := part.split("=", true, 1)
		if kv.size() == 2 and kv[0].strip_edges() == "type":
			return kv[1].strip_edges()
	return "none"

func _refresh_rows_for(id: String) -> void:
	if not _name_buttons.has(id):
		return
	var el := SettingsStore.get_info_element(id)
	if el.is_empty():
		return
	var btn: Button = _name_buttons[id]
	btn.text = _row_caption(el)

## ---- 操作：新增 / 删除 / 排序 ----

func _on_add_id_pressed(id: int) -> void:
	var template_id := ""
	if id > 0 and id - 1 < _templates.size():
		template_id = str(_templates[id - 1]["template"])
	_internal_call = true
	var el: Dictionary = SettingsStore.add_info_element(template_id)
	_internal_call = false
	_selected_id = str(el.get("id", ""))
	_refresh_list()
	_refresh_detail()

func _on_delete_selected_pressed() -> void:
	if _selected_id == "":
		return
	var id := _selected_id
	_internal_call = true
	SettingsStore.remove_info_element(id)
	_internal_call = false
	_selected_id = ""
	_refresh_list()
	_refresh_detail()

func _on_reset_pressed() -> void:
	_internal_call = true
	SettingsStore.reset_info_elements()
	_internal_call = false
	_selected_id = ""
	_refresh_list()
	_refresh_detail()

func _on_row_delete(id: String) -> void:
	_internal_call = true
	SettingsStore.remove_info_element(id)
	_internal_call = false
	if _selected_id == id:
		_selected_id = ""
	_refresh_list()
	_refresh_detail()

func _on_row_move(id: String, delta: int) -> void:
	_internal_call = true
	SettingsStore.move_info_element(id, delta)
	_internal_call = false
	_refresh_list()
	_refresh_detail()

func _on_row_select(id: String) -> void:
	_selected_id = id
	_refresh_list()
	_refresh_detail()

func _on_row_enabled(pressed: bool, id: String) -> void:
	_internal_call = true
	SettingsStore.update_info_element(id, "enabled", pressed)
	_internal_call = false
	if _selected_id == id:
		_syncing = true
		_d_enabled.button_pressed = pressed
		_syncing = false

## ---- 详情事件 ----

func _on_detail_enabled_toggled(pressed: bool) -> void:
	if _syncing or _selected_id == "":
		return
	_update_selected("enabled", pressed)
	_refresh_rows_for(_selected_id)

func _on_detail_move(delta: int) -> void:
	if _selected_id == "":
		return
	_internal_call = true
	SettingsStore.move_info_element(_selected_id, delta)
	_internal_call = false
	_refresh_list()
	_refresh_detail()

func _on_detail_name_changed(text: String) -> void:
	if _syncing or _selected_id == "":
		return
	_update_selected("name", text)
	_refresh_rows_for(_selected_id)

func _on_detail_image_changed(text: String) -> void:
	if _syncing or _selected_id == "":
		return
	_update_selected("image", text)

func _on_image_browse() -> void:
	if _selected_id == "":
		return
	_image_dialog.popup_centered(Vector2i(820, 560))

func _on_image_file_selected(path: String) -> void:
	if _selected_id == "":
		return
	_syncing = true
	_d_image.text = path
	_syncing = false
	_update_selected("image", path)

func _on_image_clear() -> void:
	if _selected_id == "":
		return
	_syncing = true
	_d_image.text = ""
	_syncing = false
	_update_selected("image", "")

func _on_detail_symbol_selected(index: int) -> void:
	if _syncing or _selected_id == "":
		return
	if index >= 0 and index < InfoElements.SYMBOLS.size():
		_update_selected("symbol", InfoElements.SYMBOLS[index])
		_refresh_rows_for(_selected_id)

func _on_detail_text_changed(text: String) -> void:
	if _syncing or _selected_id == "":
		return
	_update_selected("text", text)
	_refresh_rows_for(_selected_id)

func _on_detail_pos_changed(_value: float) -> void:
	if _syncing or _selected_id == "":
		return
	var pos := Vector2(float(_d_x.value), float(_d_y.value))
	_internal_call = true
	SettingsStore.set_info_position(_selected_id, pos)
	_internal_call = false

func _on_effect_preset_selected(index: int) -> void:
	if _syncing or _selected_id == "":
		return
	if index < 0 or index >= InfoElements.EFFECT_PRESETS.size():
		return
	var text := str(InfoElements.EFFECT_PRESETS[index]["text"])
	_syncing = true
	_d_effect_text.text = text
	_syncing = false
	_update_selected("effect", text)

func _on_effect_text_changed(text: String) -> void:
	if _syncing or _selected_id == "":
		return
	_update_selected("effect", text)
	var ptype := _effect_type(text)
	_syncing = true
	_d_effect_preset.select(_preset_index(ptype))
	_syncing = false

func _on_drag_button_pressed() -> void:
	if _selected_id == "":
		return
	_waiting_drag = true
	visible = false
	EventBus.layout_edit_mode_changed.emit(true)

func _on_layout_edit_mode_changed(active: bool) -> void:
	if not active and _waiting_drag:
		_waiting_drag = false
		visible = true
		_refresh_list()
		_refresh_detail()

func _update_selected(field: String, value: Variant) -> void:
	if _selected_id == "":
		return
	_internal_call = true
	SettingsStore.update_info_element(_selected_id, field, value)
	_internal_call = false

func _on_store_changed() -> void:
	if _internal_call or not visible:
		return
	_refresh_list()
	_refresh_detail()

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
