extends Node

## 设置存储中心（autoload 单例名 SettingsStore）。
## 采用 ConfigFile 持久化于 user://settings.cfg，启动加载、变更即写盘并广播。
## 设置项：窗口分辨率、显示模式、显示音域（仅决定琴键显示区间）。

const CONFIG_PATH := "user://settings.cfg"

enum DisplayMode {
	WINDOWED = 0,    ## 窗口模式
	FULLSCREEN = 1,  ## 全屏模式
	BORDERLESS = 2,  ## 无边框窗口
	MAXIMIZED = 3,   ## 最大化窗口
}

const RESOLUTION_PRESETS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
	Vector2i(3840, 2160),
]

const RESOLUTION_LABELS: Array[String] = [
	"1280 x 720",
	"1600 x 900",
	"1920 x 1080",
	"2560 x 1440",
	"3840 x 2160",
]

const DISPLAY_MODE_LABELS: Array[String] = [
	"窗口", "全屏", "无边框", "最大化",
]

## 默认音域：C2(36) - C7(96)。
const DEFAULT_PITCH_LOW := 36
const DEFAULT_PITCH_HIGH := 96

## 乐谱显示模式：0=五线谱，1=钢琴卷帘。
const SCORE_MODE_STAFF := 0
const SCORE_MODE_PIANO_ROLL := 1

## 后处理强度：0.0 关闭调色，1.0 最大。
const DEFAULT_POSTPROCESS := 0.75

## 音频：默认启用，音量 0.0-1.0。
const DEFAULT_AUDIO_ENABLED := true
const DEFAULT_AUDIO_VOLUME := 0.8

var resolution: Vector2i = Vector2i(1280, 720)
var display_mode: DisplayMode = DisplayMode.WINDOWED
var pitch_low: int = DEFAULT_PITCH_LOW
var pitch_high: int = DEFAULT_PITCH_HIGH
var score_mode: int = SCORE_MODE_STAFF
var postprocess_amount: float = DEFAULT_POSTPROCESS
var audio_enabled: bool = DEFAULT_AUDIO_ENABLED
var audio_volume: float = DEFAULT_AUDIO_VOLUME

var _config := ConfigFile.new()
var _loaded := false

func _ready() -> void:
	load_settings()

## 从磁盘加载设置；文件不存在或字段缺失时用默认值。
func load_settings() -> void:
	var err := _config.load(CONFIG_PATH)
	if err == OK:
		resolution = _config.get_value("display", "resolution", resolution)
		display_mode = _config.get_value("display", "mode", display_mode) as DisplayMode
		pitch_low = _config.get_value("keyboard", "pitch_low", pitch_low)
		pitch_high = _config.get_value("keyboard", "pitch_high", pitch_high)
		score_mode = _config.get_value("score", "mode", score_mode)
		postprocess_amount = _config.get_value("visual", "postprocess_amount", postprocess_amount)
		audio_enabled = _config.get_value("audio", "enabled", audio_enabled)
		audio_volume = _config.get_value("audio", "volume", audio_volume)
	_loaded = true
	apply_all(false)

## 应用全部设置到运行环境。broadcast 为 true 时广播信号。
func apply_all(broadcast: bool) -> void:
	_apply_resolution(broadcast)
	_apply_display_mode(broadcast)
	_apply_pitch_range(broadcast)

func _apply_resolution(broadcast: bool) -> void:
	DisplayServer.window_set_size(resolution)
	if broadcast:
		EventBus.resolution_changed.emit(resolution)

func _apply_display_mode(broadcast: bool) -> void:
	# 先清除无边框标志，避免从无边框切回其他模式时残留。
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
	match display_mode:
		DisplayMode.WINDOWED:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayMode.FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		DisplayMode.BORDERLESS:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
		DisplayMode.MAXIMIZED:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
	if broadcast:
		EventBus.display_mode_changed.emit(display_mode)

func _apply_pitch_range(broadcast: bool) -> void:
	if broadcast:
		EventBus.pitch_range_changed.emit(Vector2i(pitch_low, pitch_high))

## 设置分辨率并写盘、广播。
func set_resolution(size: Vector2i) -> void:
	resolution = size
	_config.set_value("display", "resolution", resolution)
	_save()
	_apply_resolution(true)

## 设置显示模式并写盘、广播。
func set_display_mode(mode: DisplayMode) -> void:
	display_mode = mode
	_config.set_value("display", "mode", display_mode)
	_save()
	_apply_display_mode(true)

## 设置显示音域并写盘、广播。自动纠正 lower/higher 关系与合法范围。
func set_pitch_range(low: int, high: int) -> void:
	var lo := clampi(low, 0, 127)
	var hi := clampi(high, 0, 127)
	if lo > hi:
		var tmp := lo
		lo = hi
		hi = tmp
	pitch_low = lo
	pitch_high = hi
	_config.set_value("keyboard", "pitch_low", pitch_low)
	_config.set_value("keyboard", "pitch_high", pitch_high)
	_save()
	_apply_pitch_range(true)

## 设置乐谱显示模式并写盘、广播。
func set_score_mode(mode: int) -> void:
	score_mode = clampi(mode, SCORE_MODE_STAFF, SCORE_MODE_PIANO_ROLL)
	_config.set_value("score", "mode", score_mode)
	_save()
	EventBus.score_mode_changed.emit(score_mode)

## 设置后处理强度并写盘、广播。
func set_postprocess_amount(amount: float) -> void:
	postprocess_amount = clampf(amount, 0.0, 1.0)
	_config.set_value("visual", "postprocess_amount", postprocess_amount)
	_save()
	EventBus.postprocess_changed.emit(postprocess_amount)

## 设置音频启用开关并写盘、广播。
func set_audio_enabled(enabled: bool) -> void:
	audio_enabled = enabled
	_config.set_value("audio", "enabled", audio_enabled)
	_save()
	EventBus.audio_enabled_changed.emit(audio_enabled)

## 设置音量并写盘、广播。
func set_audio_volume(volume: float) -> void:
	audio_volume = clampf(volume, 0.0, 1.0)
	_config.set_value("audio", "volume", audio_volume)
	_save()
	EventBus.audio_volume_changed.emit(audio_volume)

func get_pitch_range() -> Vector2i:
	return Vector2i(pitch_low, pitch_high)

func get_resolution_preset_labels() -> Array[String]:
	return RESOLUTION_LABELS

func get_display_mode_labels() -> Array[String]:
	return DISPLAY_MODE_LABELS

func _save() -> void:
	var err := _config.save(CONFIG_PATH)
	if err != OK:
		push_error("设置写盘失败: %s（错误码 %d）" % [CONFIG_PATH, err])
		return
	EventBus.settings_saved.emit("display")
