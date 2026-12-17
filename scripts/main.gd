extends Control

## 主场景控制器：负责装配四区、发起文件导入、分发播放控制。
## 与具体文件格式、可视化形式均解耦，二者经注册中心扩展。

@onready var _file_dialog: FileDialog = $FileDialog
@onready var _status: Label = $Layout/TopBar/Status
@onready var _import_button: Button = $Layout/TopBar/ImportButton
@onready var _play_button: Button = $Layout/TopBar/PlayButton
@onready var _export_button: Button = $Layout/TopBar/ExportButton
@onready var _settings_button: Button = $Layout/TopBar/SettingsButton
@onready var _mode_option: OptionButton = $Layout/TopBar/ModeOption
@onready var _settings_panel: Control = $SettingsPanel
@onready var _export_dialog: Control = $ExportDialog

var _current_song: SongData = null
var _playing := false

## 播放时钟：曲目时间（秒）与下一个待触发音符的索引。
## 音符在 start_sec 时刻抵达水面，此时派发 note_triggered 驱动涟漪与琴键。
var _playhead := 0.0
var _next_note_index := 0

const TAIL_SEC := 1.0  ## 播放结束后保留的尾帧时长，供涟漪与尾光衰减。

func _ready() -> void:
	_file_dialog.file_selected.connect(_on_file_selected)
	_import_button.pressed.connect(_on_import_button_pressed)
	_play_button.pressed.connect(_on_play_button_pressed)
	_export_button.pressed.connect(_on_export_button_pressed)
	_settings_button.pressed.connect(_on_settings_button_pressed)
	_mode_option.item_selected.connect(_on_mode_option_item_selected)
	EventBus.import_requested.connect(_open_import_dialog)
	EventBus.song_loaded.connect(_on_song_loaded)
	EventBus.export_progress.connect(_on_export_progress)
	EventBus.export_finished.connect(_on_export_finished)
	_play_button.disabled = true
	_export_button.disabled = true
	_setup_file_dialog()
	_setup_mode_options()
	_status.text = "就绪 · 点击「导入 MIDI」开始"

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

func _on_file_selected(path: String) -> void:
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

func _on_mode_option_item_selected(index: int) -> void:
	var ids := VisualizerRegistry.ids()
	if index >= 0 and index < ids.size():
		EventBus.visualizer_changed.emit(ids[index])

func _on_settings_button_pressed() -> void:
	_settings_panel.visible = not _settings_panel.visible

func _on_export_button_pressed() -> void:
	if _current_song == null:
		return
	_export_dialog.visible = true

func _on_export_progress(phase: String, ratio: float) -> void:
	_status.text = "导出中 · %s · %d%%" % [phase, int(ratio * 100)]

func _on_export_finished(_path: String, ok: bool, message: String) -> void:
	_status.text = ("导出完成 · " if ok else "导出失败 · ") + message
