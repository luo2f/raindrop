extends Control

## 主场景控制器：全屏沉浸式装配（背景、瀑布、乐谱、水面、信息叠加层、钢琴键）、
## 播放时钟、隐藏式顶栏与弹层调度。
## 文件导入入口：顶栏「导入 MIDI」对话框 FileDialog，或直接把文件拖入窗口（桌面平台 files_dropped）。
## 与具体文件格式、可视化形式均解耦，二者经注册中心扩展。

const BAR_HEIGHT := 50.0
const TAIL_SEC := 1.0  ## 播放结束后保留的尾帧时长，供涟漪与尾光衰减。

@onready var _file_dialog: FileDialog = $FileDialog
@onready var _top_bar: Control = $TopBar
@onready var _status: Label = $TopBar/Bg/Margin/Row/Status
@onready var _import_button: Button = $TopBar/Bg/Margin/Row/ImportButton
@onready var _play_button: Button = $TopBar/Bg/Margin/Row/PlayButton
@onready var _export_button: Button = $TopBar/Bg/Margin/Row/ExportButton
@onready var _settings_button: Button = $TopBar/Bg/Margin/Row/SettingsButton
@onready var _mode_option: OptionButton = $TopBar/Bg/Margin/Row/ModeOption
@onready var _pin_button: Button = $TopBar/Bg/Margin/Row/PinButton
@onready var _settings_panel: Control = $SettingsPanel
@onready var _export_dialog: Control = $ExportDialog
@onready var _element_editor: Control = $ElementEditor
@onready var _piano_keys: Control = $PianoKeys

var _current_song: SongData = null
var _playing := false

## 播放时钟：曲目时间（秒）与下一个待触发音符的索引。
## 音符在 start_sec 时刻抵达水面，此时派发 note_triggered 驱动涟漪与琴键。
var _playhead := 0.0
var _next_note_index := 0

## 隐藏式顶栏状态：鼠标靠近顶部下滑出现；点击固定按钮常驻；
## 未固定时鼠标离开上滑隐藏。
var _bar_shown := false
var _bar_pinned := false
var _bar_tween: Tween = null
var _bar_hold_until := 0     ## 拖入文件后顶栏短暂停驻显示结果的截止时刻（毫秒）
var _layout_editing := false

func _ready() -> void:
	_file_dialog.file_selected.connect(_load_file)
	# 桌面平台：把文件拖入窗口导入（取首个受支持的文件，流程与 FileDialog 相同）。
	get_window().files_dropped.connect(_on_files_dropped)
	_import_button.pressed.connect(_on_import_button_pressed)
	_play_button.pressed.connect(_on_play_button_pressed)
	_export_button.pressed.connect(_on_export_button_pressed)
	_settings_button.pressed.connect(_on_settings_button_pressed)
	_mode_option.item_selected.connect(_on_mode_option_item_selected)
	_pin_button.pressed.connect(_on_pin_button_pressed)
	EventBus.import_requested.connect(_open_import_dialog)
	EventBus.song_loaded.connect(_on_song_loaded)
	EventBus.export_progress.connect(_on_export_progress)
	EventBus.export_finished.connect(_on_export_finished)
	EventBus.element_editor_requested.connect(_on_element_editor_requested)
	EventBus.layout_edit_mode_changed.connect(_on_layout_edit_mode_changed)
	EventBus.piano_keys_visible_changed.connect(_on_piano_keys_visible_changed)
	_play_button.disabled = true
	_export_button.disabled = true
	_setup_file_dialog()
	_setup_mode_options()
	_piano_keys.visible = SettingsStore.piano_keys_visible
	_top_bar.visible = false
	_top_bar.position.y = -BAR_HEIGHT
	_status.text = "就绪 · 鼠标移到屏幕顶部呼出工具栏 · 点击「导入 MIDI」开始"

func _setup_file_dialog() -> void:
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.use_native_dialog = true
	_file_dialog.clear_filters()
	for pattern in ImportRegistry.get_filters():
		_file_dialog.add_filter(pattern)

func _setup_mode_options() -> void:
	_mode_option.clear()
	for id in VisualizerRegistry.ids():
		_mode_option.add_item(VisualizerRegistry.get_display_name(id))
	if _mode_option.item_count > 0:
		_mode_option.select(0)

func _open_import_dialog() -> void:
	_file_dialog.popup_centered(Vector2i(900, 600))

## 导入指定文件（文件对话框选中与窗口拖入共用）：按扩展名选导入器、解析并广播 song_loaded。
func _load_file(path: String) -> void:
	_status.text = "解析中 · %s" % path.get_file()
	var importer := ImportRegistry.get_importer(path)
	if importer == null:
		EventBus.import_failed.emit(path, "不支持的文件类型: %s" % path.get_extension())
		return
	var song := importer.parse(path)
	if song == null or song.get_note_count() == 0:
		EventBus.import_failed.emit(path, "未解析到有效音符")
		return
	if _playing:
		_toggle_playback()
	EventBus.song_loaded.emit(song)

## 窗口拖入文件：选首个已注册类型（MIDI .mid / .midi 等）导入；不支持时状态栏提示。
## 无论成功与否短暂滑出顶栏（未固定时 2.6s 后照常随鼠标离开自动隐藏）。
func _on_files_dropped(files: PackedStringArray) -> void:
	var target := ""
	for f in files:
		if f.strip_edges() != "" and ImportRegistry.supports(f):
			target = f
			break
	if target == "":
		if files.size() > 0:
			var first := files[0]
			_status.text = "拖入失败 · 仅支持 MIDI 文件（.mid / .midi）"
			EventBus.import_failed.emit(first, "不支持的文件类型: %s" % first.get_extension())
		else:
			_status.text = "拖入失败 · 未检测到文件"
	else:
		_load_file(target)
	_show_bar()
	_bar_hold_until = Time.get_ticks_msec() + 2600

func _on_song_loaded(song: SongData) -> void:
	_current_song = song
	_reset_playback()
	_play_button.disabled = false
	_export_button.disabled = false
	_status.text = "已载入 · %s · %d 音符" % [song.title, song.get_note_count()]

func _reset_playback() -> void:
	_playhead = 0.0
	_next_note_index = 0
	EventBus.playback_tick.emit(0.0)

func _on_import_button_pressed() -> void:
	_open_import_dialog()

func _on_play_button_pressed() -> void:
	_toggle_playback()

func _toggle_playback() -> void:
	if _current_song == null:
		return
	_playing = not _playing
	_play_button.text = "暂停" if _playing else "播放"
	EventBus.playback_toggled.emit(_playing)
	_status.text = ("播放中 · " if _playing else "已暂停 · ") + _current_song.title

## 每帧推进播放时钟，按 start_sec 升序派发已抵达水面的音符。
func _process(delta: float) -> void:
	_update_top_bar_hover()
	if not _playing or _current_song == null:
		return
	_playhead += delta
	EventBus.playback_tick.emit(_playhead)
	var notes := _current_song.notes
	while _next_note_index < notes.size():
		var note: NoteEvent = notes[_next_note_index]
		if note.start_sec > _playhead:
			break
		EventBus.note_triggered.emit(note)
		_next_note_index += 1
	if _playhead >= _current_song.duration_sec + TAIL_SEC:
		_playing = false
		_play_button.text = "播放"
		EventBus.playback_toggled.emit(false)
		_status.text = "播放结束 · " + _current_song.title

## ---- 隐藏式顶栏 ----

func _any_modal_open() -> bool:
	return _settings_panel.visible or _export_dialog.visible or _element_editor.visible

func _update_top_bar_hover() -> void:
	if _bar_pinned or _layout_editing or _any_modal_open():
		return
	# 拖入文件后顶栏短暂停驻，让「已载入 / 拖入失败」状态可见（到期后恢复随鼠标隐藏）。
	if _bar_shown and Time.get_ticks_msec() < _bar_hold_until:
		return
	var mouse := get_viewport().get_mouse_position()
	if not _bar_shown:
		if mouse.y <= 6.0:
			_show_bar()
	elif mouse.y > BAR_HEIGHT + 12.0:
		_hide_bar()

func _show_bar() -> void:
	_bar_shown = true
	_top_bar.visible = true
	if _bar_tween != null:
		_bar_tween.kill()
	_top_bar.position.y = -BAR_HEIGHT
	_bar_tween = create_tween()
	# 下滑出现：ease-in。
	_bar_tween.tween_property(_top_bar, "position:y", 0.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)

func _hide_bar() -> void:
	_bar_shown = false
	if _bar_tween != null:
		_bar_tween.kill()
	_bar_tween = create_tween()
	# 上滑隐藏：ease-out。
	_bar_tween.tween_property(_top_bar, "position:y", -BAR_HEIGHT, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_bar_tween.tween_callback(_on_hide_bar_finished)

func _on_hide_bar_finished() -> void:
	if not _bar_shown:
		_top_bar.visible = false

func _on_pin_button_pressed() -> void:
	_bar_pinned = not _bar_pinned
	_pin_button.text = "取消固定" if _bar_pinned else "固定"
	if _bar_pinned:
		_show_bar()

func _on_mode_option_item_selected(index: int) -> void:
	var ids := VisualizerRegistry.ids()
	if index >= 0 and index < ids.size():
		EventBus.visualizer_changed.emit(ids[index])

func _on_settings_button_pressed() -> void:
	_settings_panel.open()

func _on_element_editor_requested() -> void:
	_settings_panel.close()
	_element_editor.open()

func _on_layout_edit_mode_changed(active: bool) -> void:
	_layout_editing = active
	if active and not _bar_pinned and _bar_shown:
		_hide_bar()

func _on_piano_keys_visible_changed(visible_flag: bool) -> void:
	_piano_keys.visible = visible_flag

func _on_export_button_pressed() -> void:
	if _current_song == null:
		return
	_export_dialog.visible = true

func _on_export_progress(phase: String, ratio: float) -> void:
	_status.text = "导出中 · %s · %d%%" % [phase, int(ratio * 100)]

func _on_export_finished(_path: String, ok: bool, message: String) -> void:
	_status.text = ("导出完成 · " if ok else "导出失败 · ") + message
