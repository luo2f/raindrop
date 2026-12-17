extends Node

## 设置存储中心（autoload 单例名 SettingsStore）。
## 采用 ConfigFile 持久化于 user://settings.cfg，启动加载、变更即写盘并广播。
## 设置项：窗口分辨率、显示模式、显示音域（仅决定琴键显示区间）、
## 音频、钢琴键显示开关、信息元素动态列表。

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

## 钢琴键区默认关闭（参考图一画面不含钢琴键，可在设置中开启）。
const DEFAULT_PIANO_KEYS_VISIBLE := false

## 背景玻璃设置（0.0-1.0）：毛玻璃（雾化磨砂）/ 高斯模糊 / 背景暗化。
## 默认全 0：保持背景清晰，贴近参考视频《水没都市》的画面；需要磨砂玻璃感时在设置面板拉高。
const DEFAULT_GLASS_FROST := 0.0
const DEFAULT_GLASS_BLUR := 0.0
const DEFAULT_BG_DARKEN := 0.0

var resolution: Vector2i = Vector2i(1280, 720)
var display_mode: DisplayMode = DisplayMode.WINDOWED
var pitch_low: int = DEFAULT_PITCH_LOW
var pitch_high: int = DEFAULT_PITCH_HIGH
var score_mode: int = SCORE_MODE_STAFF
var postprocess_amount: float = DEFAULT_POSTPROCESS
var audio_enabled: bool = DEFAULT_AUDIO_ENABLED
var audio_volume: float = DEFAULT_AUDIO_VOLUME
var piano_keys_visible: bool = DEFAULT_PIANO_KEYS_VISIBLE
var glass_frost: float = DEFAULT_GLASS_FROST
var glass_blur: float = DEFAULT_GLASS_BLUR
var bg_darken: float = DEFAULT_BG_DARKEN
## 信息元素动态列表：索引 0 为最顶层；每项结构见 InfoElements。
var info_elements: Array[Dictionary] = []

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
		glass_frost = clampf(_config.get_value("glass", "frost", glass_frost), 0.0, 1.0)
		glass_blur = clampf(_config.get_value("glass", "blur", glass_blur), 0.0, 1.0)
		bg_darken = clampf(_config.get_value("glass", "darken", bg_darken), 0.0, 1.0)
		audio_enabled = _config.get_value("audio", "enabled", audio_enabled)
		audio_volume = _config.get_value("audio", "volume", audio_volume)
		if _config.has_section_key("keyboard", "piano_keys_visible"):
			piano_keys_visible = bool(_config.get_value("keyboard", "piano_keys_visible", piano_keys_visible))
	if _config.has_section_key("info", "elements"):
		var raw = _config.get_value("info", "elements", [])
		info_elements = _normalize_elements(raw if raw is Array else [])
	else:
		info_elements = InfoElements.default_elements()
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

## 设置背景毛玻璃强度（雾化磨砂）并写盘、广播。
func set_glass_frost(amount: float) -> void:
	glass_frost = clampf(amount, 0.0, 1.0)
	_config.set_value("glass", "frost", glass_frost)
	_save()
	EventBus.glass_settings_changed.emit()

## 设置背景高斯模糊强度并写盘、广播。
func set_glass_blur(amount: float) -> void:
	glass_blur = clampf(amount, 0.0, 1.0)
	_config.set_value("glass", "blur", glass_blur)
	_save()
	EventBus.glass_settings_changed.emit()

## 设置背景暗化强度并写盘、广播。
func set_bg_darken(amount: float) -> void:
	bg_darken = clampf(amount, 0.0, 1.0)
	_config.set_value("glass", "darken", bg_darken)
	_save()
	EventBus.glass_settings_changed.emit()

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

## 设置钢琴键显示开关并写盘、广播。
func set_piano_keys_visible(visible_flag: bool) -> void:
	piano_keys_visible = visible_flag
	_config.set_value("keyboard", "piano_keys_visible", piano_keys_visible)
	_save()
	EventBus.piano_keys_visible_changed.emit(piano_keys_visible)

## ---- 信息元素动态列表 ----

## 新增元素：template_id 为空或 "custom" 表示空新增，否则按模板新增。
## 新元素置于列表顶部（顶层）。返回新元素字典。
func add_info_element(template_id: String) -> Dictionary:
	var el: Dictionary
	if template_id == "" or template_id == "custom":
		el = InfoElements.new_empty(info_elements.size())
	else:
		el = InfoElements.new_from_template(template_id, info_elements.size())
	info_elements.push_front(el)
	_save_info_elements()
	return el

## 删除指定 id 的元素。
func remove_info_element(id: String) -> void:
	for i in range(info_elements.size()):
		if str(info_elements[i].get("id", "")) == id:
			info_elements.remove_at(i)
			_save_info_elements()
			return

## 调整图层顺序：delta=-1 上移（更顶层），delta=+1 下移。
func move_info_element(id: String, delta: int) -> void:
	for i in range(info_elements.size()):
		if str(info_elements[i].get("id", "")) != id:
			continue
		var target := clampi(i + delta, 0, info_elements.size() - 1)
		if target == i:
			return
		var el: Dictionary = info_elements[i]
		info_elements.remove_at(i)
		info_elements.insert(target, el)
		_save_info_elements()
		return

## 修改单个字段并写盘、广播。value 类型随字段而定。
func update_info_element(id: String, field: String, value: Variant) -> void:
	for el in info_elements:
		if str(el.get("id", "")) == id:
			el[field] = value
			_save_info_elements()
			return

## 设置元素归一化坐标（0-1）。
func set_info_position(id: String, pos: Vector2) -> void:
	var norm := Vector2(clampf(pos.x, 0.0, 1.0), clampf(pos.y, 0.0, 1.0))
	for el in info_elements:
		if str(el.get("id", "")) == id:
			el["pos"] = norm
			_save_info_elements()
			return

## 恢复默认信息元素列表（内置模板全集）。
func reset_info_elements() -> void:
	info_elements = InfoElements.default_elements()
	_save_info_elements()

func get_info_element(id: String) -> Dictionary:
	for el in info_elements:
		if str(el.get("id", "")) == id:
			return el
	return {}

func _normalize_elements(raw: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in raw:
		if not (item is Dictionary):
			continue
		var d: Dictionary = item
		var pos: Vector2 = Vector2(0.05, 0.1)
		var pv = d.get("pos", pos)
		if pv is Vector2:
			pos = pv
		out.append({
			"id": str(d.get("id", InfoElements.make_id())),
			"template": str(d.get("template", "custom")),
			"name": str(d.get("name", "元素")),
			"enabled": bool(d.get("enabled", true)),
			"text": str(d.get("text", "")),
			"symbol": str(d.get("symbol", "无")),
			"image": str(d.get("image", "")),
			"has_image": bool(d.get("has_image", false)),
			"pos": pos,
			"effect": str(d.get("effect", "type=none")),
		})
	return out

func _save_info_elements() -> void:
	_config.set_value("info", "elements", info_elements)
	_save()
	EventBus.info_elements_changed.emit()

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
