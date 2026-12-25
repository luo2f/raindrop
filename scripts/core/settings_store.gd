extends Node

## 设置存储中心（autoload 单例名 SettingsStore）。
## 采用 ConfigFile 持久化于 user://settings.cfg，启动加载、变更即写盘并广播。
## 设置项：窗口分辨率、显示模式、显示音域（仅决定琴键显示区间）、乐谱 / 后处理调色、梦幻光效、
## 时段（自动随曲目进度 / 手动固定时段）、
## 画面 / 玻璃（毛玻璃 / 高斯模糊 / 背景暗化）、雨滴样式、玻璃材质与夹丝压花磨砂玻璃参数、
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
## 默认 35% / 35% / 15%：保持玻璃水感；全部拉 0 可恢复清晰背景。
const DEFAULT_GLASS_FROST := 0.35
const DEFAULT_GLASS_BLUR := 0.35
const DEFAULT_BG_DARKEN := 0.15

## 雨滴头部样式：0=泪滴亮珠（高光通透），1=原视频复刻（仿真透镜折射）。
const DROP_STYLE_TEARDROP := 0
const DROP_STYLE_LENS := 1
const DEFAULT_DROP_STYLE := DROP_STYLE_LENS
const DROP_STYLE_LABELS: Array[String] = ["泪滴亮珠", "原视频复刻（仿真透镜）"]

## 雨滴整体速度乘数（全局变量）：只乘在每滴最终速度结果上（不进入各随机参数公式），
## 0.25-3.0，1.0 为基准；越大整体下滑越快、越小越慢，相对差异（0.6-1.2 倍率 / 10 倍初速差）不变。
const DROP_SPEED_MIN := 0.25
const DROP_SPEED_MAX := 3.0
const DEFAULT_DROP_SPEED := 1.0

## 梦幻光效（后处理泛光 + 光束）强度 0.0-1.0。
const DEFAULT_DREAM_GLOW := 0.65

## 时段（时间色调 day_p，0..1 对应 晨→午→午后金黄→黄昏→夜）：
## 自动 = 随曲目播放进度推进（playhead / duration）；手动 = 固定所选时段（不随曲目变化）。
const TIME_MODE_AUTO := 0
const TIME_MODE_MANUAL := 1
const TIME_MODE_LABELS: Array[String] = ["自动（随曲目进度）", "手动（固定时段）"]
## 手动时段预设：取 day_cycle.gdshaderinc 的插值节点，并附夜晚取值 0.95。
const TIME_PRESET_LABELS: Array[String] = ["清晨", "正午", "午后金黄", "黄昏", "夜晚"]
const TIME_PRESET_VALUES: Array[float] = [0.0, 0.22, 0.50, 0.72, 0.95]
const DEFAULT_TIME_MODE := TIME_MODE_AUTO
const DEFAULT_DAY_PRESET := 0.50

## 玻璃材质：0=清玻璃，1=夹丝压花磨砂玻璃（wire glass，参照热门 Shader 解析 01）。
const GLASS_STYLE_CLEAR := 0
const GLASS_STYLE_WIRE := 1
const DEFAULT_GLASS_STYLE := GLASS_STYLE_CLEAR
const GLASS_STYLE_LABELS: Array[String] = ["清玻璃", "夹丝压花磨砂玻璃"]
## 夹丝压花磨砂玻璃参数：沿画面高度的丝网格数 / 压花折射 / 丝网可见度 / 流光高光 / 磨砂雾度。
const WG_DENSITY_MIN := 14.0
const WG_DENSITY_MAX := 44.0
const DEFAULT_WG_DENSITY := 28.0
const DEFAULT_WG_EMBOSS := 0.55
const DEFAULT_WG_WIRE := 0.65
const DEFAULT_WG_GLINT := 0.80
const DEFAULT_WG_FROST := 0.55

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
var drop_style: int = DEFAULT_DROP_STYLE
var drop_speed: float = DEFAULT_DROP_SPEED
var dream_glow: float = DEFAULT_DREAM_GLOW
var time_mode: int = DEFAULT_TIME_MODE
var day_p_manual: float = DEFAULT_DAY_PRESET
var glass_style: int = DEFAULT_GLASS_STYLE
var wg_density: float = DEFAULT_WG_DENSITY
var wg_emboss: float = DEFAULT_WG_EMBOSS
var wg_wire: float = DEFAULT_WG_WIRE
var wg_glint: float = DEFAULT_WG_GLINT
var wg_frost: float = DEFAULT_WG_FROST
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
		glass_style = clampi(_config.get_value("glass", "style", glass_style), GLASS_STYLE_CLEAR, GLASS_STYLE_WIRE)
		wg_density = clampf(_config.get_value("wire_glass", "density", wg_density), WG_DENSITY_MIN, WG_DENSITY_MAX)
		wg_emboss = clampf(_config.get_value("wire_glass", "emboss", wg_emboss), 0.0, 1.0)
		wg_wire = clampf(_config.get_value("wire_glass", "wire", wg_wire), 0.0, 1.0)
		wg_glint = clampf(_config.get_value("wire_glass", "glint", wg_glint), 0.0, 1.0)
		wg_frost = clampf(_config.get_value("wire_glass", "frost", wg_frost), 0.0, 1.0)
		drop_style = clampi(_config.get_value("visual", "drop_style", drop_style), DROP_STYLE_TEARDROP, DROP_STYLE_LENS)
		drop_speed = clampf(_config.get_value("visual", "drop_speed", drop_speed), DROP_SPEED_MIN, DROP_SPEED_MAX)
		dream_glow = clampf(_config.get_value("visual", "dream_glow", dream_glow), 0.0, 1.0)
		time_mode = clampi(_config.get_value("visual", "time_mode", time_mode), TIME_MODE_AUTO, TIME_MODE_MANUAL)
		day_p_manual = clampf(_config.get_value("visual", "day_p_manual", day_p_manual), 0.0, 1.0)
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

## 设置雨滴头部样式（0=泪滴亮珠，1=原视频复刻仿真透镜）并写盘、广播。
func set_drop_style(style: int) -> void:
	drop_style = clampi(style, DROP_STYLE_TEARDROP, DROP_STYLE_LENS)
	_config.set_value("visual", "drop_style", drop_style)
	_save()
	EventBus.drop_style_changed.emit(drop_style)

## 设置雨滴整体速度乘数（0.25-3.0）并写盘、广播。只乘在各滴最终速度结果上。
func set_drop_speed(mult: float) -> void:
	drop_speed = clampf(mult, DROP_SPEED_MIN, DROP_SPEED_MAX)
	_config.set_value("visual", "drop_speed", drop_speed)
	_save()
	EventBus.drop_speed_changed.emit(drop_speed)

## 设置梦幻光效强度并写盘、广播。
func set_dream_glow(amount: float) -> void:
	dream_glow = clampf(amount, 0.0, 1.0)
	_config.set_value("visual", "dream_glow", dream_glow)
	_save()
	EventBus.dream_glow_changed.emit(dream_glow)

## 设置时段模式（0=自动随曲目进度，1=手动固定时段）并写盘、广播。
func set_time_mode(mode: int) -> void:
	time_mode = clampi(mode, TIME_MODE_AUTO, TIME_MODE_MANUAL)
	_config.set_value("visual", "time_mode", time_mode)
	_save()
	EventBus.day_cycle_changed.emit()

## 设置手动时段（day_p 0.0-1.0，对应 晨→夜）并写盘、广播。手动模式下立即生效。
func set_day_manual(day_p: float) -> void:
	day_p_manual = clampf(day_p, 0.0, 1.0)
	_config.set_value("visual", "day_p_manual", day_p_manual)
	_save()
	EventBus.day_cycle_changed.emit()

## 解析当前生效的时间色调进度 day_p：手动模式返回固定值，自动模式按 playhead / duration 计算。
## 背景 / 雨滴 / 水面 / 太阳光 / 后处理等所有层统一调用，保证时段一致。
func get_day_p(playhead: float, duration: float) -> float:
	if time_mode == TIME_MODE_MANUAL:
		return clampf(day_p_manual, 0.0, 1.0)
	return clampf(playhead / maxf(duration, 1.0), 0.0, 1.0)

## 手动时段最接近的预设索引（用于 UI 回显）。
func nearest_time_preset(day_p: float) -> int:
	var best := 0
	var best_d := 9.0
	for i in range(TIME_PRESET_VALUES.size()):
		var d := absf(TIME_PRESET_VALUES[i] - day_p)
		if d < best_d:
			best_d = d
			best = i
	return best

## 设置玻璃材质（0=清玻璃，1=夹丝压花磨砂玻璃）并写盘、广播。
func set_glass_style(style: int) -> void:
	glass_style = clampi(style, GLASS_STYLE_CLEAR, GLASS_STYLE_WIRE)
	_config.set_value("glass", "style", glass_style)
	_save()
	EventBus.glass_style_changed.emit()

## 设置夹丝压花磨砂玻璃：丝网密度（沿画面高度格数）并写盘、广播。
func set_wg_density(cells: float) -> void:
	wg_density = clampf(cells, WG_DENSITY_MIN, WG_DENSITY_MAX)
	_config.set_value("wire_glass", "density", wg_density)
	_save()
	EventBus.wire_glass_changed.emit()

## 设置夹丝压花磨砂玻璃：压花折射强度并写盘、广播。
func set_wg_emboss(amount: float) -> void:
	wg_emboss = clampf(amount, 0.0, 1.0)
	_config.set_value("wire_glass", "emboss", wg_emboss)
	_save()
	EventBus.wire_glass_changed.emit()

## 设置夹丝压花磨砂玻璃：丝网可见度并写盘、广播。
func set_wg_wire(amount: float) -> void:
	wg_wire = clampf(amount, 0.0, 1.0)
	_config.set_value("wire_glass", "wire", wg_wire)
	_save()
	EventBus.wire_glass_changed.emit()

## 设置夹丝压花磨砂玻璃：流光高光强度并写盘、广播。
func set_wg_glint(amount: float) -> void:
	wg_glint = clampf(amount, 0.0, 1.0)
	_config.set_value("wire_glass", "glint", wg_glint)
	_save()
	EventBus.wire_glass_changed.emit()

## 设置夹丝压花磨砂玻璃：磨砂雾度并写盘、广播。
func set_wg_frost(amount: float) -> void:
	wg_frost = clampf(amount, 0.0, 1.0)
	_config.set_value("wire_glass", "frost", wg_frost)
	_save()
	EventBus.wire_glass_changed.emit()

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
