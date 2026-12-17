extends Control

## 全屏后处理层：三层叠加。
##   1. VignetteRect：xpl-godot（MIT）暗角；
##   2. ColorRect：xpl-godot（MIT）对比 / 饱和调色；两者强度由「调色强度」控制（0 关闭）。
##   3. DreamRect：自研 dream_glow.gdshader（泛光 Bloom + 体积光束 + 暖雾光柱），
##      强度来自「梦幻光效」（独立开关），光向 / 光色 / 时段跟随 EventBus.sun_light_changed。
## 版权与许可见 shaders/third_party/xpl/LICENSE。

@onready var _vignette: ColorRect = $VignetteRect
@onready var _color: ColorRect = $ColorRect
@onready var _dream: ColorRect = $DreamRect

var _vignette_mat: ShaderMaterial = null
var _color_mat: ShaderMaterial = null
var _dream_mat: ShaderMaterial = null
var _sun_dir := Vector2(-0.55, -0.83)
var _sun_col := Color(1.0, 0.96, 0.90)
var _day_p := 0.0
var _now := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_setup_shaders()
	_apply(SettingsStore.postprocess_amount)
	_apply_dream()
	EventBus.postprocess_changed.connect(_apply)
	EventBus.dream_glow_changed.connect(_on_dream_glow_changed)
	EventBus.sun_light_changed.connect(_on_sun_light_changed)
	EventBus.playback_tick.connect(_on_playback_tick)
	EventBus.song_loaded.connect(_on_song_loaded)

func _setup_shaders() -> void:
	var vignette_shader := load("res://shaders/third_party/xpl/vignette.gdshader") as Shader
	var color_shader := load("res://shaders/third_party/xpl/color_adjust.gdshader") as Shader
	var dream_shader := load("res://shaders/dream_glow.gdshader") as Shader
	if vignette_shader == null or color_shader == null or dream_shader == null:
		push_error("后处理 shader 加载失败")
		return
	_vignette_mat = ShaderMaterial.new()
	_vignette_mat.shader = vignette_shader
	_vignette.material = _vignette_mat
	_color_mat = ShaderMaterial.new()
	_color_mat.shader = color_shader
	_color.material = _color_mat
	_dream_mat = ShaderMaterial.new()
	_dream_mat.shader = dream_shader
	_dream.material = _dream_mat
	_dream_mat.set_shader_parameter("canvas_size", size)
	resized.connect(_on_resized)

func _on_resized() -> void:
	if _dream_mat != null:
		_dream_mat.set_shader_parameter("canvas_size", size)

func _apply(amount: float) -> void:
	var a := clampf(amount, 0.0, 1.0)
	_vignette.visible = a > 0.0
	_color.visible = a > 0.0
	if not _vignette.visible:
		return
	if _vignette_mat != null:
		_vignette_mat.set_shader_parameter("amount", a * 0.7)
		_vignette_mat.set_shader_parameter("softness", 0.5)
		_vignette_mat.set_shader_parameter("tint", true)
	if _color_mat != null:
		_color_mat.set_shader_parameter("contrast", a * 0.25)
		_color_mat.set_shader_parameter("saturation", 1.0 + a * 0.35)
		_color_mat.set_shader_parameter("brightness", 0.0)
		_color_mat.set_shader_parameter("blend_opacity", 0.0)

func _on_sun_light_changed(dir: Vector2, color: Color, _energy: float, day_p: float) -> void:
	_sun_dir = dir.normalized()
	_sun_col = color
	_day_p = day_p
	_apply_dream()

func _on_playback_tick(time_sec: float) -> void:
	_now = time_sec
	if _dream_mat != null and _dream.visible:
		_dream_mat.set_shader_parameter("time", _now)

func _on_song_loaded(song: SongData) -> void:
	_now = 0.0
	# 载入新曲后时间归零：自动模式回到晨，手动模式保持所选时段。
	_day_p = SettingsStore.get_day_p(0.0, maxf(song.duration_sec, 1.0))
	_apply_dream()

func _on_dream_glow_changed(_amount: float) -> void:
	_apply_dream()

## 梦幻光效强度：设置值 × 时段包络（晨 / 午后金黄最强，深夜减弱保留冷色雾光）。
func _apply_dream() -> void:
	var amt := clampf(SettingsStore.dream_glow, 0.0, 1.0)
	_dream.visible = amt > 0.001
	if not _dream.visible or _dream_mat == null:
		return
	var golden := smoothstep(0.16, 0.34, _day_p) * (1.0 - smoothstep(0.68, 0.86, _day_p))
	var night := smoothstep(0.74, 0.94, _day_p)
	var env := 0.80 + 0.22 * golden - 0.36 * night
	_dream_mat.set_shader_parameter("intensity", amt * env)
	_dream_mat.set_shader_parameter("sun_dir", _sun_dir)
	_dream_mat.set_shader_parameter("sun_col", Vector3(_sun_col.r, _sun_col.g, _sun_col.b))
	_dream_mat.set_shader_parameter("day_p", _day_p)
	_dream_mat.set_shader_parameter("time", _now)
