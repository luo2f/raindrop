extends TextureRect

## 背景层：对背景图施加玻璃处理 shader（高斯模糊 / 毛玻璃 / 背景暗化）与时间色调（晨→夜）。
## 玻璃参数来自 SettingsStore（glass_blur / glass_frost / bg_darken），
## 经 EventBus.glass_settings_changed 即时刷新；时间色调经 SettingsStore.get_day_p() 解析
## （自动 = playhead / duration，手动 = 固定时段），经 EventBus.day_cycle_changed 即时刷新。
## 材质同时登记到 WireGlass（夹丝压花磨砂玻璃参数由该 autoload 推送 wg_* uniform）。

const GLASS_SHADER := preload("res://shaders/background_glass.gdshader")

var _mat: ShaderMaterial = null
var _duration := 60.0
var _playhead := 0.0

func _ready() -> void:
	_setup_material()
	resized.connect(_on_resized)
	EventBus.glass_settings_changed.connect(_apply)
	EventBus.day_cycle_changed.connect(_apply_day)
	EventBus.song_loaded.connect(_on_song_loaded)
	EventBus.playback_tick.connect(_on_playback_tick)
	_apply()

func _setup_material() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = GLASS_SHADER
	material = _mat
	if texture != null:
		_mat.set_shader_parameter("bg_tex", texture)
		_mat.set_shader_parameter("bg_size", Vector2(texture.get_size()))
	_mat.set_shader_parameter("canvas_size", size)
	WireGlass.register(_mat)

func _on_resized() -> void:
	if _mat != null:
		_mat.set_shader_parameter("canvas_size", size)

func _on_song_loaded(song: SongData) -> void:
	_duration = maxf(song.duration_sec, 1.0)
	_playhead = 0.0
	_apply_day()

func _on_playback_tick(time_sec: float) -> void:
	_playhead = time_sec
	_apply_day()

func _apply_day() -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter("day_p", SettingsStore.get_day_p(_playhead, _duration))

func _apply() -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter("blur", SettingsStore.glass_blur)
	_mat.set_shader_parameter("frosted", SettingsStore.glass_frost)
	_mat.set_shader_parameter("darken", SettingsStore.bg_darken)
