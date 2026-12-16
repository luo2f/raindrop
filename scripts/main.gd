extends Control

## 主场景控制器：负责装配四区、发起文件导入、分发播放控制。
## 与具体文件格式、可视化形式均解耦，二者经注册中心扩展。

@onready var _file_dialog: FileDialog = $FileDialog
@onready var _status: Label = $Layout/TopBar/Status
@onready var _import_button: Button = $Layout/TopBar/ImportButton
@onready var _play_button: Button = $Layout/TopBar/PlayButton
@onready var _mode_option: OptionButton = $Layout/TopBar/ModeOption

var _current_song: SongData = null
var _playing := false

func _ready() -> void:
	_file_dialog.file_selected.connect(_on_file_selected)
	_import_button.pressed.connect(_on_import_button_pressed)
	_play_button.pressed.connect(_on_play_button_pressed)
	_mode_option.item_selected.connect(_on_mode_option_item_selected)
	EventBus.import_requested.connect(_open_import_dialog)
	EventBus.song_loaded.connect(_on_song_loaded)
	_play_button.disabled = true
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
	_play_button.disabled = false
	_status.text = "已载入 · %s · %d 音符" % [song.title, song.get_note_count()]

func _on_import_button_pressed() -> void:
	_open_import_dialog()

func _on_play_button_pressed() -> void:
	_toggle_playback()

func _toggle_playback() -> void:
	if _current_song == null:
		return
	_playing = not _playing
	_play_button.text = "暂停" if _playing else "播放"
	_status.text = ("播放中 · " if _playing else "已暂停 · ") + _current_song.title

func _on_mode_option_item_selected(index: int) -> void:
	var ids := VisualizerRegistry.ids()
	if index >= 0 and index < ids.size():
		EventBus.visualizer_changed.emit(ids[index])
