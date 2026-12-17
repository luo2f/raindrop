extends VisualizerBase

## 玻璃水珠可视化：按《Shader 解析与应用（一）：雨天》的动态雨滴做法，
## 全屏叠加玻璃水珠层（静态微珠 + 下滑泪滴环境珠 + 音符驱动的大泪滴），
## 每颗水珠对下方背景折射采样并带暗边、高光、尾部残珠。
## 本可视化透明叠加在背景之上；水面细线与涟漪由 WaterSurface 负责。
## 实时播放订阅 playback_tick；离线导出经 seek(time) 定位。

const FALL_SECONDS := 1.8      ## 音符从顶部到水面的下落时长。
const WATER_RATIO := 0.78      ## 水面线在画布高度的比例（与 WaterSurface 对齐）。
const MAX_DROPS := 32          ## 每帧最多同时可见的音符水珠数量。
const FALL_CURVE := 1.45       ## 下落加速指数（>1 表示先慢后快，重力感）。
const BG_TEXTURE: Texture2D = preload("res://assets/backgrounds/forest_steps.png")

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
	_material.set_shader_parameter("t", 0.0)
	# 玻璃水珠折射采样所用的背景纹理与尺寸（与 Background 节点同图、同 COVER 映射）。
	if BG_TEXTURE != null:
		_material.set_shader_parameter("bg_tex", BG_TEXTURE)
		_material.set_shader_parameter("bg_size", Vector2(BG_TEXTURE.get_size()))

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

## 将当前时刻的音符水珠与环境水珠时间打包为 shader uniform。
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
			# 音符在 start_sec 落水（头部抵达水面），提前 FALL_SECONDS 自顶部出现。
			var age := _playhead - (note.start_sec - FALL_SECONDS)
			if age < 0.0 or age >= FALL_SECONDS:
				continue
			if count >= MAX_DROPS:
				break
			var progress := clampf(age / FALL_SECONDS, 0.0, 1.0)
			# 先慢后快地下落（重力感），抵达水面的时刻仍为 start_sec。
			var head_y := pow(progress, FALL_CURVE) * WATER_RATIO
			var strength := clampf(float(note.velocity) / 127.0, 0.25, 1.0)
			# 头部半径 5–12px，尾巴长 30–120px：随时值、力度增大。
			var head_r_px := clampf(5.0 + 4.5 * strength + minf(note.duration_sec, 0.8) * 2.0, 5.0, 12.0)
			var tail_px := clampf(30.0 + 70.0 * strength + minf(note.duration_sec, 1.2) * 22.0, 30.0, 120.0)
			var seed := fposmod(sin(float(note.pitch) * 12.9898 + note.start_sec * 78.233) * 43758.5453, 1.0)
			var x_norm := NoteEvent.normalized_key_x(note.pitch, _pitch_lo, _pitch_hi)
			main_arr.append(Vector4(x_norm, head_y, head_r_px / height, strength))
			extra_arr.append(Vector4(tail_px / height, seed, 1.0 if strength > 0.5 else 0.0, 0.0))
			count += 1
	while main_arr.size() < MAX_DROPS:
		main_arr.append(Vector4.ZERO)
		extra_arr.append(Vector4.ZERO)
	_material.set_shader_parameter("drop_main", main_arr)
	_material.set_shader_parameter("drop_extra", extra_arr)
	_material.set_shader_parameter("drop_count", count)
	_material.set_shader_parameter("t", _playhead)
	_material.set_shader_parameter("canvas_size", size if size.x > 0.0 and size.y > 0.0 else Vector2(1280, 720))

func _draw() -> void:
	# 全屏矩形仅作为 shader 载体，水珠由 raindrop_notes.gdshader 的全屏折射绘制。
	var size := get_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 1))
