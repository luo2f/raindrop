extends Node

## 夹丝压花磨砂玻璃参数中枢（autoload 单例名 WireGlass）。
## 统一把 SettingsStore（玻璃材质 / 5 项参数）与场景太阳光（屏幕空间光向 / 光色 / 曲目时间）
## 推送到背景、雨滴、水面三处 ShaderMaterial 的 wg_* uniform；各层只需 register(material)。
## 参数与公式见 shaders/wire_glass.gdshaderinc。

var _materials: Array[ShaderMaterial] = []
var _sun_dir := Vector2(-0.55, -0.83)
var _sun_col := Color(1.0, 0.96, 0.90)
var _playhead := 0.0
var _duration := 60.0

func _ready() -> void:
	EventBus.sun_light_changed.connect(_on_sun_light_changed)
	EventBus.playback_tick.connect(_on_playback_tick)
	EventBus.song_loaded.connect(_on_song_loaded)
	EventBus.glass_style_changed.connect(_push_all)
	EventBus.wire_glass_changed.connect(_push_all)

## 登记一个使用 wire glass include 的材质（背景 / 雨滴 / 水面）。
func register(mat: ShaderMaterial) -> void:
	if mat == null or _materials.has(mat):
		return
	_materials.append(mat)
	_apply(mat)

func unregister(mat: ShaderMaterial) -> void:
	_materials.erase(mat)

func _on_sun_light_changed(dir: Vector2, color: Color, _energy: float, _day_p: float) -> void:
	_sun_dir = dir.normalized()
	_sun_col = color
	_push_all()

func _on_playback_tick(time_sec: float) -> void:
	_playhead = time_sec
	for mat in _materials:
		if mat != null:
			mat.set_shader_parameter("wg_time", _playhead)

func _on_song_loaded(song: SongData) -> void:
	_duration = maxf(song.duration_sec, 1.0)
	_playhead = 0.0
	_push_all()

## 当前是否启用夹丝压花磨砂玻璃。
func is_wire_enabled() -> bool:
	return SettingsStore.glass_style == SettingsStore.GLASS_STYLE_WIRE

func _push_all() -> void:
	for mat in _materials:
		_apply(mat)

func _apply(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("wg_enable", 1.0 if is_wire_enabled() else 0.0)
	mat.set_shader_parameter("wg_emboss", SettingsStore.wg_emboss)
	mat.set_shader_parameter("wg_density", SettingsStore.wg_density)
	mat.set_shader_parameter("wg_wire", SettingsStore.wg_wire)
	mat.set_shader_parameter("wg_glint", SettingsStore.wg_glint)
	mat.set_shader_parameter("wg_frost", SettingsStore.wg_frost)
	mat.set_shader_parameter("wg_sun_dir", _sun_dir)
	mat.set_shader_parameter("wg_sun_col", Vector3(_sun_col.r, _sun_col.g, _sun_col.b))
	mat.set_shader_parameter("wg_time", _playhead)
