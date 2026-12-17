extends VisualizerBase

## 雨滴可视化（参照参考视频《水没都市》）：雨滴本身即音符，无环境雨；
## 和弦 = 多个音符同时 → 同一时刻多颗雨滴。
## 每颗音符在 start_sec 之前 FALL_SECONDS 自顶部出现，加速下落，start_sec 抵达水面（WATER_RATIO），
## 随后整颗消失，由 WaterSurface 在落点触发水花。
## 小水珠为白色亮珠（略纵长 + 极短拖影 + 柔光）；按 hash 与力度挑出部分音符画成近景大水珠（折射 / 高光 / 焦散）。
## 色调随曲目进度（day_p）与参考视频一致由晨到夜变化；背景玻璃设置变化时同步折射采样参数。
## 本可视化透明叠加在背景之上；水面与水花由 WaterSurface 负责。实时订阅 playback_tick；离线经 seek(time) 定位。

const FALL_SECONDS := 1.35    ## 音符从顶部到水面的下落时长（秒）。
const WATER_RATIO := 0.78     ## 水面线在画布高度的比例（与 WaterSurface 对齐）。
const MAX_DROPS := 64         ## 每帧最多同时可见的音符雨滴数量（和弦多时放宽）。
const FALL_CURVE := 1.30      ## 下落加速指数（>1 表示先慢后快，重力感）。
const BG_TEXTURE: Texture2D = preload("res://assets/backgrounds/forest_steps.png")

var _playhead := 0.0
var _duration := 60.0
var _pitch_lo := 0
var _pitch_hi := 127
var _material: ShaderMaterial = null

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	# 大水珠折射采样与背景一致的背景纹理与尺寸（与 Background 节点同图、同 COVER 映射）。
	if BG_TEXTURE != null:
		_material.set_shader_parameter("bg_tex", BG_TEXTURE)
		_material.set_shader_parameter("bg_size", Vector2(BG_TEXTURE.get_size()))
	_apply_glass()

## 同步背景玻璃设置（高斯模糊 / 毛玻璃 / 背景暗化）到大水珠折射采样。
func _apply_glass() -> void:
	if _material == null:
		return
	_material.set_shader_parameter("bg_blur", SettingsStore.glass_blur)
	_material.set_shader_parameter("bg_frost", SettingsStore.glass_frost)
	_material.set_shader_parameter("bg_darken", SettingsStore.bg_darken)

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
			# 音符在 start_sec 落水（头部抵达水面），提前 FALL_SECONDS 自顶部出现；
			# 抵达水面即消失，由水面层溅起水花（结束即无）。
			var age := _playhead - (note.start_sec - FALL_SECONDS)
			if age < 0.0 or age >= FALL_SECONDS:
				continue
			if count >= MAX_DROPS:
				break
			var progress := clampf(age / FALL_SECONDS, 0.0, 1.0)
			# 先慢后快地下落（重力感），抵达水面的时刻仍为 start_sec。
			var head_y := pow(progress, FALL_CURVE) * WATER_RATIO
			var strength := clampf(float(note.velocity) / 127.0, 0.2, 1.0)
			var seed := fposmod(sin(float(note.pitch) * 12.9898 + note.start_sec * 78.233) * 43758.5453, 1.0)
			# 部分音符（按 hash 与力度）画成近景大水珠，其余为白色小水珠。
			var seed2 := fposmod(seed * 37.719 + 0.137, 1.0)
			var is_big := seed2 < (0.04 + 0.09 * strength)
			var radius_px := (4.6 + 3.4 * strength) if is_big else (1.5 + 1.7 * strength)
			var elong := (1.08 + 0.22 * strength) if is_big else (1.05 + 0.35 * strength)
			var x_norm := NoteEvent.normalized_key_x(note.pitch, _pitch_lo, _pitch_hi)
			main_arr.append(Vector4(x_norm, head_y, radius_px / height, strength))
			extra_arr.append(Vector4(seed, 1.0 if is_big else 0.0, elong, 0.0))
			count += 1
	while main_arr.size() < MAX_DROPS:
		main_arr.append(Vector4.ZERO)
		extra_arr.append(Vector4.ZERO)
	_material.set_shader_parameter("drop_main", main_arr)
	_material.set_shader_parameter("drop_extra", extra_arr)
	_material.set_shader_parameter("drop_count", count)
	_material.set_shader_parameter("canvas_size", size if size.x > 0.0 and size.y > 0.0 else Vector2(1280, 720))

func _draw() -> void:
	# 全屏矩形仅作为 shader 载体，雨滴与背景由 raindrop_notes.gdshader 绘制。
	var size := get_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 1))
