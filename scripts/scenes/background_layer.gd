extends TextureRect

## 背景层：对背景图施加玻璃处理 shader（高斯模糊 / 毛玻璃 / 背景暗化）。
## 参数来自 SettingsStore（glass_blur / glass_frost / bg_darken），
## 经 EventBus.glass_settings_changed 即时刷新。
## 采样映射与 glass_bg.gdshaderinc 一致，水珠层使用同一套处理做折射。

const GLASS_SHADER := preload("res://shaders/background_glass.gdshader")

var _mat: ShaderMaterial = null

func _ready() -> void:
	_setup_material()
	resized.connect(_on_resized)
	EventBus.glass_settings_changed.connect(_apply)
	_apply()

func _setup_material() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = GLASS_SHADER
	material = _mat
	if texture != null:
		_mat.set_shader_parameter("bg_tex", texture)
		_mat.set_shader_parameter("bg_size", Vector2(texture.get_size()))
	_mat.set_shader_parameter("canvas_size", size)

func _on_resized() -> void:
	if _mat != null:
		_mat.set_shader_parameter("canvas_size", size)

func _apply() -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter("blur", SettingsStore.glass_blur)
	_mat.set_shader_parameter("frosted", SettingsStore.glass_frost)
	_mat.set_shader_parameter("darken", SettingsStore.bg_darken)
