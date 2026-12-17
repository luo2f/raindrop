extends VisualizerBase

## 玻璃雨滴可视化：雨滴本身即音符——每颗音符是一条沿玻璃下流的水迹（长条）+ 前端水珠头。
## 水迹长度由音符时值决定（duration_sec × TAIL_PX_PER_SEC，限幅）；音符在 start_sec 抵达水面
## 时整条（水迹 + 头）一起消失，不留残余；无环境珠 / 静态珠。
## 水珠与水迹对背景做玻璃折射（与背景层共用 glass_bg.gdshaderinc 的模糊 / 毛玻璃 / 暗化处理）。
## 本可视化透明叠加在背景之上；水面细线与涟漪由 WaterSurface 负责。
## 实时播放订阅 playback_tick；离线导出经 seek(time) 定位。

const FALL_SECONDS := 1.8      ## 音符从顶部到水面的下落时长。
const WATER_RATIO := 0.78      ## 水面线在画布高度的比例（与 WaterSurface 对齐）。
const MAX_DROPS := 32          ## 每帧最多同时可见的音符雨滴数量。
const FALL_CURVE := 1.45       ## 下落加速指数（>1 表示先慢后快，重力感）。
const TAIL_PX_PER_SEC := 130.0 ## 水迹长度换算：音符时值 1 秒对应 130px（水迹长度 = 音符时间）。
const TAIL_MIN_PX := 16.0      ## 水迹最短长度。
const TAIL_MAX_PX := 300.0     ## 水迹最长长度。
const BG_TEXTURE: Texture2D = preload("res://assets/backgrounds/forest_steps.png")

var _playhead := 0.0
var _duration := 60.0
var _pitch_lo := 0
var _pitch_hi := 127
var _material: ShaderMaterial = null

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 参与 2D 光照：仅接受 light_mask 第 2 层的光（场景 SunLight DirectionalLight2D，cull mask=2）。
	light_mask = 2
	EventBus.playback_tick.connect(_on_playback_tick)
	EventBus.glass_settings_changed.connect(_apply_glass)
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
	_material.set_shader_parameter("day_p", 0.0)
	# 水珠折射采样所用的背景纹理与尺寸（与 Background 节点同图、同 COVER 映射）。
	if BG_TEXTURE != null:
		_material.set_shader_parameter("bg_tex", BG_TEXTURE)
		_material.set_shader_parameter("bg_size", Vector2(BG_TEXTURE.get_size()))
	_apply_glass()

## 同步背景玻璃设置（高斯模糊 / 毛玻璃 / 背景暗化）到水珠折射采样。
func _apply_glass() -> void:
	if _material == null:
		return
	_material.set_shader_parameter("bg_blur", SettingsStore.glass_blur)
	_material.set_shader_parameter("bg_frost", SettingsStore.glass_frost)
	_material.set_shader_parameter("bg_darken", SettingsStore.bg_darken)

## 同步时间色调（晨→夜）到雨滴折射采样，与背景层 day_p 一致。
func _apply_day() -> void:
	if _material == null:
		return
	_material.set_shader_parameter("day_p", clampf(_playhead / maxf(_duration, 1.0), 0.0, 1.0))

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
	_apply_day()
	_upload_drops()
	queue_redraw()

## 离线渲染逐帧定位。
func seek(time_sec: float) -> void:
	_playhead = time_sec
	_apply_day()
	_upload_drops()
	queue_redraw()

func on_song_loaded(data: SongData) -> void:
	_playhead = 0.0
	_duration = maxf(data.duration_sec, 1.0)
	var rng := data.get_pitch_range()
	_pitch_lo = rng.x
	_pitch_hi = rng.y
	_apply_day()
	_upload_drops()
	queue_redraw()

## 将当前时刻的音符雨滴打包为 shader uniform。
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
			# 音符在 start_sec 落水（水珠头抵达水面），提前 FALL_SECONDS 自顶部出现；
			# 抵达水面即整条消失（结束即无）。
			var age := _playhead - (note.start_sec - FALL_SECONDS)
			if age < 0.0 or age >= FALL_SECONDS:
				continue
			if count >= MAX_DROPS:
				break
			var progress := clampf(age / FALL_SECONDS, 0.0, 1.0)
			# 平视水平面（摄像机与水面同高）：所有雨滴落点在水平水线上（WATER_RATIO），
			# 落点深度只影响水面涟漪 / 水花的近大远小。先慢后快下落（重力感），抵达时刻仍为 start_sec。
			var head_y := pow(progress, FALL_CURVE) * WATER_RATIO
			var strength := clampf(float(note.velocity) / 127.0, 0.25, 1.0)
			# 头部半径 5.4–8.6px（随力度）再乘随机大小系数（0.78–1.22）避免同质；水迹长度 = 音符时值 × TAIL_PX_PER_SEC。
			var seed := fposmod(sin(float(note.pitch) * 12.9898 + note.start_sec * 78.233) * 43758.5453, 1.0)
			var ra := fposmod(sin(seed * 91.7 + 3.1) * 43758.5453, 1.0)
			var rb := fposmod(sin(seed * 57.3 + 8.6) * 24634.6345, 1.0)
			var head_r_px := clampf((5.4 + 3.2 * strength) * (0.78 + 0.44 * ra), 4.4, 10.4)
			var tail_px := clampf(float(note.duration_sec) * TAIL_PX_PER_SEC, TAIL_MIN_PX, TAIL_MAX_PX)
			var x_norm := NoteEvent.normalized_key_x(note.pitch, _pitch_lo, _pitch_hi)
			main_arr.append(Vector4(x_norm, head_y, head_r_px / height, strength))
			extra_arr.append(Vector4(tail_px / height, seed, ra, rb))
			count += 1
	while main_arr.size() < MAX_DROPS:
		main_arr.append(Vector4.ZERO)
		extra_arr.append(Vector4.ZERO)
	_material.set_shader_parameter("drop_main", main_arr)
	_material.set_shader_parameter("drop_extra", extra_arr)
	_material.set_shader_parameter("drop_count", count)
	_material.set_shader_parameter("canvas_size", size if size.x > 0.0 and size.y > 0.0 else Vector2(1280, 720))

func _draw() -> void:
	# 全屏矩形仅作为 shader 载体，雨滴与玻璃层由 raindrop_notes.gdshader 绘制。
	var size := get_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 1))
