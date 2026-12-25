extends VisualizerBase

## 玻璃雨滴可视化：雨滴本身即音符——每颗音符 = 一颗沿玻璃下落的雨滴头 + 沿路径「留下」的一串小水珠。
## 不再绘制流水痕长条：头经过后，固定留在玻璃上的小水珠构成尾迹（跨度 = 音符时值 × TAIL_PX_PER_SEC，限幅）；
## 音符在 start_sec 抵达水面时雨滴头消失，尾随小水珠留存 BEAD_LINGER 秒后渐隐。
## 头部样式由设置「雨滴样式」切换（drop_style：0 泪滴亮珠 / 1 原视频复刻仿真透镜）。
## 水珠对背景做玻璃折射（共用 glass_bg.gdshaderinc；启用夹丝压花磨砂玻璃时走 wire_glass.gdshaderinc）。
## 本可视化透明叠加在背景之上；水面与水花由 WaterSurface 负责。
## 实时播放订阅 playback_tick；离线导出经 seek(time) 定位。
## 每滴下落速度差异化（v0.6.10）：速度倍率 0.6–1.2（1 为标准速度，以 1 为中心截断正态分布），
## 下落历时 = FALL_SECONDS / 速度倍率；同时下落雨滴 > 3 颗时随机挑一颗定为 0.6 倍慢滴。
## 另有初速度 v0 与加速指数 curve 逐滴差异化（y = (a·p + (1−a)·p^curve) × WATER_RATIO，a = v0·fall_sec），
## 抵达水面的时刻（落点）仍严格等于音符 start_sec。
## 全局速度乘数（v0.6.11）：设置「雨滴速度」变量仅乘在每滴的最终速度结果上（最终速度 = 该滴速度倍率 × 乘数），
## 不进入各随机参数公式；范围 0.25–3.0、默认 1.0，相对差异不变。

const FALL_SECONDS := 0.30     ## 标准速度（倍率 1）的下落历时；实际历时 = FALL_SECONDS / 速度倍率。
const SPEED_STD := 1.0         ## 标准速度倍率（正态分布中心）。
const SPEED_MIN := 0.6         ## 速度倍率下限（最慢：0.50s 过屏）。
const SPEED_MAX := 1.2         ## 速度倍率上限（最快：0.25s 过屏）。
const SPEED_SIGMA := 0.16      ## 速度倍率正态分布标准差（截断到 0.6–1.2）。
const SLOW_FORCE_COUNT := 3    ## 同时下落雨滴数超过此值时必有一颗 0.6 倍慢滴。
const SLOW_FORCE_SPEED := 0.6  ## 强制慢滴速度倍率。
const V0_MIN := 0.20           ## 初速度下限（屏高/秒；屏幕初速 = v0 × WATER_RATIO ≈ 0.16 屏高/s ≈ 112px/s @720p）。
const V0_MAX := 2.00           ## 初速度上限：最大初速 = 最小初速 × 10（屏幕初速 ≈ 1.56 屏高/s ≈ 1123px/s @720p）。
const CURVE_JITTER := 0.28     ## 加速指数随机幅度（FALL_CURVE ± 0.28 → 1.17–1.73）。
const WATER_RATIO := 0.78      ## 水面线在画布高度的比例（与 WaterSurface 对齐）。
const MAX_DROPS := 32          ## 每帧最多同时可见的雨滴（含落水后留存渐隐的尾随小水珠）数量。
const FALL_CURVE := 1.45       ## 下落加速指数（>1 表示先慢后快，重力感）。
const TAIL_PX_PER_SEC := 130.0 ## 尾迹跨度换算：音符时值 1 秒对应 130px（小水珠带跨度 = 音符时间）。
const TAIL_MIN_PX := 16.0      ## 尾迹最短跨度。
const TAIL_MAX_PX := 300.0     ## 尾迹最长跨度。
const BEAD_LINGER := 1.1       ## 音符落水后尾随小水珠留存渐隐时长（秒）。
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
	EventBus.drop_style_changed.connect(_on_drop_style_changed)
	EventBus.drop_speed_changed.connect(_on_drop_speed_changed)
	EventBus.day_cycle_changed.connect(_apply_day)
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
	WireGlass.register(_material)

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
	_material.set_shader_parameter("drop_style", SettingsStore.drop_style)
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

## 雨滴头部样式切换（0 泪滴亮珠 / 1 原视频复刻仿真透镜），即时生效。
func _on_drop_style_changed(style: int) -> void:
	if _material == null:
		return
	_material.set_shader_parameter("drop_style", style)
	queue_redraw()

## 雨滴整体速度乘数变更（仅乘在最终速度结果上），立即按新历时重排当前雨滴。
func _on_drop_speed_changed(_mult: float) -> void:
	_upload_drops()
	queue_redraw()

## 全局速度乘数（设置项，范围 0.25–3.0，默认 1.0）。
func _speed_scale() -> float:
	return clampf(SettingsStore.drop_speed, SettingsStore.DROP_SPEED_MIN, SettingsStore.DROP_SPEED_MAX)

## 同步时间色调（晨→夜）到雨滴折射采样，与背景层 day_p 一致（自动 / 手动时段统一由 SettingsStore 解析）。
func _apply_day() -> void:
	if _material == null:
		return
	_material.set_shader_parameter("day_p", SettingsStore.get_day_p(_playhead, _duration))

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

## 速度倍率：以 1 为标准速度的正态分布 N(1, SPEED_SIGMA)，截断到 [SPEED_MIN, SPEED_MAX]（0.6–1.2）。
func _speed_factor(seed: float) -> float:
	var u1 := maxf(fposmod(sin(seed * 421.7 + 11.3) * 43758.5453, 1.0), 1e-5)
	var u2 := fposmod(sin(seed * 613.1 + 4.9) * 24634.6345, 1.0)
	var z := sqrt(-2.0 * log(u1)) * cos(6.2831853 * u2)
	return clampf(SPEED_STD + SPEED_SIGMA * z, SPEED_MIN, SPEED_MAX)

## 每滴固定随机键（「落雨 > 3 必有一颗 0.6」时用它随机挑一颗；与时间无关，保证 seek / 实时一致）。
func _rand_key(seed: float) -> float:
	return fposmod(sin(seed * 719.37 + 17.3) * 24634.6345, 1.0)

## 将当前时刻的音符雨滴打包为 shader uniform。
func _upload_drops() -> void:
	if _material == null:
		return
	var main_arr: Array[Vector4] = []
	var extra_arr: Array[Vector4] = []
	var size := get_rect().size
	var height := size.y if size.y > 0.0 else 720.0
	if song != null and size.x > 0.0 and size.y > 0.0:
		# 第一遍：按种子派生速度倍率，分出下落中（alive）与已落水（小水珠留存渐隐）两类。
		# 全局速度乘数只乘在该滴最终速度结果上（最终速度 = 速度倍率 × 乘数）。
		var speed_scale := _speed_scale()
		var alive: Array[Dictionary] = []
		var landed: Array[Dictionary] = []
		for note in song.notes:
			var seed := fposmod(sin(float(note.pitch) * 12.9898 + note.start_sec * 78.233) * 43758.5453, 1.0)
			var speed := _speed_factor(seed)
			var fall_sec := FALL_SECONDS / (speed * speed_scale)
			var age := _playhead - (note.start_sec - fall_sec)
			if age < 0.0 or age >= fall_sec + BEAD_LINGER:
				continue
			var item := {"note": note, "seed": seed, "speed": speed, "age": age, "key": _rand_key(seed)}
			if age < fall_sec:
				alive.append(item)
			else:
				landed.append(item)
		# 同时下落雨滴 > 3 颗：随机挑一颗（按固定随机键取最大）定为 0.6 倍慢滴，并按其新历时重算进度。
		if alive.size() > SLOW_FORCE_COUNT:
			var pick := 0
			var best := -1.0
			for i in range(alive.size()):
				var rk := float(alive[i]["key"])
				if rk > best:
					best = rk
					pick = i
			alive[pick]["speed"] = SLOW_FORCE_SPEED
			var pnote: NoteEvent = alive[pick]["note"]
			alive[pick]["age"] = _playhead - (pnote.start_sec - FALL_SECONDS / (SLOW_FORCE_SPEED * speed_scale))
		# 第二遍：先下落中的（保证名额），后落水留存的；每滴各自计算位置 / 头部 / 尾迹参数。
		for pass_landed in [false, true]:
			if main_arr.size() >= MAX_DROPS:
				break
			var items: Array = landed if pass_landed else alive
			for item in items:
				if main_arr.size() >= MAX_DROPS:
					break
				var note: NoteEvent = item["note"]
				var seed := float(item["seed"])
				var speed := float(item["speed"])
				var fall_sec := FALL_SECONDS / (speed * speed_scale)
				var age := float(item["age"])
				var strength := clampf(float(note.velocity) / 127.0, 0.25, 1.0)
				# 头部半径 5.4–8.6px（随力度）再乘随机大小系数（0.78–1.22）；尾迹跨度 = 音符时值 × TAIL_PX_PER_SEC。
				var ra := fposmod(sin(seed * 91.7 + 3.1) * 43758.5453, 1.0)
				var rb := fposmod(sin(seed * 57.3 + 8.6) * 24634.6345, 1.0)
				var rd := fposmod(sin(seed * 211.9 + 7.7) * 24634.6345, 1.0)
				var re := fposmod(sin(seed * 313.3 + 2.9) * 43758.5453, 1.0)
				var v0 := lerpf(V0_MIN, V0_MAX, rd)            # 初速度（屏高/秒）：最大 / 最小 = 10
				var curve := FALL_CURVE + (re - 0.5) * 2.0 * CURVE_JITTER
				var head_r_px := clampf((5.4 + 3.2 * strength) * (0.78 + 0.44 * ra), 4.4, 10.4)
				var tail_px := clampf(float(note.duration_sec) * TAIL_PX_PER_SEC, TAIL_MIN_PX, TAIL_MAX_PX)
				var x_norm := NoteEvent.normalized_key_x(note.pitch, _pitch_lo, _pitch_hi)
				# 音符在 start_sec 落水（头部抵达水线），提前 fall_sec 自顶部出现；
				# 落水后头部消失，尾随小水珠留存 BEAD_LINGER 秒渐隐（e.z = fade < 1 标记已落水）。
				var head_y := WATER_RATIO
				var fade := 1.0
				if pass_landed:
					var k := clampf((age - fall_sec) / BEAD_LINGER, 0.0, 1.0)
					fade = 0.998 * (1.0 - k)
				else:
					# 平视水平面（摄像机与水面同高）：所有雨滴落点在水平水线上（WATER_RATIO）；
					# 初速度 v0 决定起步速度（最大为最小的 10 倍），指数 curve 决定后程加速；
					# a = v0 × 历时（< 1，实际 0.042–0.75）为初速度占比，满足 y(0)=0、y(1)=1；
					# 不乘 WATER_RATIO 的 y'(0)=a/T=v0，乘 WATER_RATIO 后屏幕初速 = v0 × WATER_RATIO
					# （0.156–1.56 屏高/秒，@720p 约 112–1123px/s，最大 / 最小 = 10）。
					var progress := clampf(age / fall_sec, 0.0, 1.0)
					var a := clampf(v0 * fall_sec, 0.02, 0.92)
					head_y = (a * progress + (1.0 - a) * pow(progress, curve)) * WATER_RATIO
				main_arr.append(Vector4(x_norm, head_y, head_r_px / height, strength))
				extra_arr.append(Vector4(tail_px / height, seed, fade, rb))
	var count := main_arr.size()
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
