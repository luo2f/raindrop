extends Control

## 全屏后处理层。基于 xpl-godot（MIT）的 vignette 与 color_adjust shader。
## 采样 hint_screen_texture 对已绘制画面叠加暗角与对比/饱和调色，统一氛围。
## 强度 0.0 表示关闭；经 EventBus.postprocess_changed 即时调节。
## 版权与许可见 shaders/third_party/xpl/LICENSE。

@onready var _vignette: ColorRect = $VignetteRect
@onready var _color: ColorRect = $ColorRect

var _vignette_mat: ShaderMaterial = null
var _color_mat: ShaderMaterial = null

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_setup_shaders()
	_apply(SettingsStore.postprocess_amount)
	EventBus.postprocess_changed.connect(_apply)

func _setup_shaders() -> void:
	var vignette_shader := load("res://shaders/third_party/xpl/vignette.gdshader") as Shader
	var color_shader := load("res://shaders/third_party/xpl/color_adjust.gdshader") as Shader
	if vignette_shader == null or color_shader == null:
		push_error("后处理 shader 加载失败")
		return
	_vignette_mat = ShaderMaterial.new()
	_vignette_mat.shader = vignette_shader
	_vignette.material = _vignette_mat
	_color_mat = ShaderMaterial.new()
	_color_mat.shader = color_shader
	_color.material = _color_mat

func _apply(amount: float) -> void:
	var a := clampf(amount, 0.0, 1.0)
	visible = a > 0.0
	if not visible:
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
