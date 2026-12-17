extends VisualizerBase

## 瀑布流可视化形式。音符自顶部按时间下落，start_sec 时刻抵达水面（演奏发生）。
## 雨滴按参考图《雨天》动态雨滴 shader 的落痕数学（见 shaders/raindrop_notes.gdshader）：
## 细长竖直落痕 + 亮头 + 弯曲尾迹 + 路径小水滴，长度随音符时值与力度变化。
## 本可视化透明叠加在背景之上；水面细线与涟漪由 WaterSurface 负责。
## 实时播放订阅 playback_tick；离线导出经 seek(time) 定位。

const FALL_SECONDS := 1.8      ## 音符从顶部到水面的下落时长。
const WATER_RATIO := 0.78      ## 水面线在画布高度的比例（与 WaterSurface 对齐）。
const MAX_DROPS := 32          ## 每帧最多同时可见的雨滴数量。

var _playhead := 0.0
var _pitch_lo := 0
var _pitch_hi := 127
var _material: ShaderMaterial = null

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	EventBus.playback_tick.connect(_on_playback_tick)
	_setup_material()
	resized.connect(_on_resized)
	call_deferred("_sync_canvas")

func supports_seek() -> bool:
	return true

func _setup_material() -> void:
	var shader := load("res://shaders/raindrop_notes.gdshader") as Shader
	if shader == null:
		push_error("雨滴 shader 加载失败")
		return
	_material = ShaderMaterial.new()
	_material.shader = shader
	material = _material
	_init_uniforms()

func _init_uniforms() -> void:
	if _material == null:
		return
	var main_arr: Array[Vector4] = []
	var extra_arr: Array[Vector4] = []
	for i in range(MAX_DROPS):
		main_arr.append(Vector4.ZERO)
		extra_arr.append(Vector4.ZERO)
	_material.set_shader_parameter("drop_main", main_arr)
	_material.set_shader_parameter("drop_extra", extra_arr)
	_material.set_shader_parameter("drop_count", 0)

func _on_resized() -> void:
	_sync_canvas()

func _sync_canvas() -> void:
	if _material == null:
		return
	var size := get_rect().size
	if size.x > 0.0 and size.y > 0.0:
		_material.set_shader_parameter("canvas_size", size)
	_upload_drops()
	queue_redraw()

func _on_playback_tick(time_sec: float) -> void:
	_playhead = time_sec
	_upload_drops()
	queue_redraw()

## 离线渲染逐帧定位。
func seek(time_sec: float) -> void:
	_playhead = time_sec
	_upload_drops()
	queue_redraw()

func on_song_loaded(data: SongData) -> void:
	_playhead = 0.0
	var rng := data.get_pitch_range()
	_pitch_lo = rng.x
	_pitch_hi = rng.y
	_upload_drops()
	queue_redraw()

## 将当前时刻可见的音符打包为 shader uniform 数组。
func _upload_drops() -> void:
	if _material == null:
		return
	var main_arr: Array[Vector4] = []
	var extra_arr: Array[Vector4] = []
	var count := 0
	var size := get_rect().size
	var height := size.y if size.y > 0.0 else 720.0
	if song != null and size.x > 0.0 and size.y > 0.0:
		for note in song.notes:
			# 音符在 start_sec 落水（亮头到水面），提前 FALL_SECONDS 自顶部出现。
			var age := _playhead - (note.start_sec - FALL_SECONDS)
			if age < 0.0 or age > FALL_SECONDS:
				continue
			if main_arr.size() >= MAX_DROPS:
				break
			var progress := clampf(age / FALL_SECONDS, 0.0, 1.0)
			var strength := clampf(float(note.velocity) / 127.0, 0.25, 1.0)
			var head_y := progress * WATER_RATIO
			# 落痕长度随音符时值与力度变化（对应雨丝长短不一）。
			var length_px := clampf(46.0 + float(note.duration_sec) * 78.0 + 18.0 * strength, 44.0, 130.0)
			var width_px := 1.1 + 1.3 * strength
			var seed := fposmod(sin(float(note.pitch) * 12.9898 + note.start_sec * 78.233) * 43758.5453, 1.0)
			var x_norm := NoteEvent.normalized_key_x(note.pitch, _pitch_lo, _pitch_hi)
			main_arr.append(Vector4(x_norm, head_y, length_px / height, strength))
			extra_arr.append(Vector4(seed, width_px / height, 1.0, 0.0))
		count = main_arr.size()
	while main_arr.size() < MAX_DROPS:
		main_arr.append(Vector4.ZERO)
		extra_arr.append(Vector4.ZERO)
	_material.set_shader_parameter("drop_main", main_arr)
	_material.set_shader_parameter("drop_extra", extra_arr)
	_material.set_shader_parameter("drop_count", count)
	_material.set_shader_parameter("canvas_size", size if size.x > 0.0 and size.y > 0.0 else Vector2(1280, 720))

func _draw() -> void:
	# 全屏矩形仅作为 shader 载体，实际雨滴由 raindrop_notes.gdshader 的 fragment 绘制。
	var size := get_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 1))
