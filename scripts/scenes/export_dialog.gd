extends Control

## 视频导出对话框。独立指定导出参数，与窗口设置解耦。
## 收集配置后经 EventBus.export_started 广播；显示导出进度与结果。

@onready var _mode_option: OptionButton = $Panel/Margin/VBox/ModeRow/ModeOption
@onready var _resolution_option: OptionButton = $Panel/Margin/VBox/ResolutionRow/ResolutionOption
@onready var _custom_width: SpinBox = $Panel/Margin/VBox/ResolutionRow/CustomWidth
@onready var _custom_height: SpinBox = $Panel/Margin/VBox/ResolutionRow/CustomHeight
@onready var _fps_option: OptionButton = $Panel/Margin/VBox/FpsRow/FpsOption
@onready var _format_option: OptionButton = $Panel/Margin/VBox/FormatRow/FormatOption
@onready var _quality_option: OptionButton = $Panel/Margin/VBox/QualityRow/QualityOption
@onready var _path_edit: LineEdit = $Panel/Margin/VBox/PathRow/PathEdit
@onready var _browse_button: Button = $Panel/Margin/VBox/PathRow/BrowseButton
@onready var _with_audio: CheckBox = $Panel/Margin/VBox/AudioRow/WithAudio
@onready var _start_button: Button = $Panel/Margin/VBox/ButtonRow/StartButton
@onready var _close_button: Button = $Panel/Margin/VBox/ButtonRow/CloseButton
@onready var _progress: ProgressBar = $Panel/Margin/VBox/Progress
@onready var _hint: Label = $Panel/Margin/VBox/Hint
@onready var _save_dialog: FileDialog = $SaveDialog

const MODE_OFFLINE := 0
const MODE_REALTIME := 1

const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(3840, 2160),
]
const RESOLUTION_LABELS: Array[String] = ["1280 x 720", "1600 x 900", "1920 x 1080", "3840 x 2160"]
const FPS_OPTIONS: Array[int] = [24, 30, 60]
const FORMAT_IDS: Array[String] = ["mp4", "webm", "gif"]
const FORMAT_LABELS: Array[String] = ["MP4 (H.264)", "WebM (VP9)", "GIF"]
const QUALITY_IDS: Array[String] = ["high", "medium", "low"]
const QUALITY_LABELS: Array[String] = ["高", "中", "低"]

var _busy := false

func _ready() -> void:
	_setup_options()
	_connect_signals()
	EventBus.export_progress.connect(_on_progress)
	EventBus.export_finished.connect(_on_finished)
	_progress.value = 0.0
	_hint.text = "离线模式质量稳定；实时模式耗时等于视频时长。"

func _setup_options() -> void:
	_mode_option.clear()
	_mode_option.add_item("离线逐帧渲染")
	_mode_option.add_item("实时帧捕获")
	_resolution_option.clear()
	for label in RESOLUTION_LABELS:
		_resolution_option.add_item(label)
	_resolution_option.add_item("自定义")
	_resolution_option.select(2)
	_custom_width.min_value = 320
	_custom_width.max_value = 7680
	_custom_height.min_value = 240
	_custom_height.max_value = 4320
	_custom_width.value = 1920
	_custom_height.value = 1080
	_fps_option.clear()
	for fps in FPS_OPTIONS:
		_fps_option.add_item("%d fps" % fps)
	_fps_option.select(1)
	_format_option.clear()
	for label in FORMAT_LABELS:
		_format_option.add_item(label)
	_format_option.select(0)
	_quality_option.clear()
	for label in QUALITY_LABELS:
		_quality_option.add_item(label)
	_quality_option.select(1)
	_save_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_save_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_save_dialog.use_native_dialog = true

func _connect_signals() -> void:
	_resolution_option.item_selected.connect(_on_resolution_selected)
	_custom_width.value_changed.connect(_on_custom_size_changed)
	_custom_height.value_changed.connect(_on_custom_size_changed)
	_browse_button.pressed.connect(_on_browse_pressed)
	_save_dialog.file_selected.connect(_on_path_selected)
	_start_button.pressed.connect(_on_start_pressed)
	_close_button.pressed.connect(hide)

func _on_resolution_selected(_index: int) -> void:
	var idx := _resolution_option.selected
	if idx >= 0 and idx < RESOLUTIONS.size():
		_custom_width.value = RESOLUTIONS[idx].x
		_custom_height.value = RESOLUTIONS[idx].y

func _on_custom_size_changed(_value: float) -> void:
	_resolution_option.select(RESOLUTIONS.size())

func _on_browse_pressed() -> void:
	_save_dialog.popup_centered(Vector2i(900, 600))

func _on_path_selected(path: String) -> void:
	_path_edit.text = path

func _collect_config() -> Dictionary:
	var size := Vector2i(int(_custom_width.value), int(_custom_height.value))
	var format_idx: int = _format_option.selected
	var quality_idx: int = _quality_option.selected
	var fps_idx: int = _fps_option.selected
	return {
		"mode": MODE_REALTIME if _mode_option.selected == MODE_REALTIME else MODE_OFFLINE,
		"width": size.x,
		"height": size.y,
		"fps": FPS_OPTIONS[fps_idx],
		"format": FORMAT_IDS[format_idx],
		"quality": QUALITY_IDS[quality_idx],
		"output_path": _path_edit.text,
		"with_audio": _with_audio.button_pressed,
	}

func _on_start_pressed() -> void:
	if _busy:
		return
	var config := _collect_config()
	if config["output_path"].strip_edges() == "":
		_hint.text = "请先指定输出文件路径。"
		return
	_busy = true
	_start_button.disabled = true
	_progress.value = 0.0
	_hint.text = "渲染中，请稍候……"
	EventBus.export_started.emit(config)

func _on_progress(phase: String, ratio: float) -> void:
	if not _busy:
		return
	_progress.value = clampf(ratio, 0.0, 1.0) * 100.0
	_hint.text = "%s · %d%%" % [phase, int(ratio * 100)]

func _on_finished(_path: String, ok: bool, message: String) -> void:
	if not _busy:
		return
	_busy = false
	_start_button.disabled = false
	_progress.value = 100.0 if ok else _progress.value
	_hint.text = ("完成 · " if ok else "失败 · ") + message
