extends Control

## 水面层（平视水缸式水面：摄像机与水平面平行，物理波高场模拟 + 真实 2D 光照）。
## 摄像机高度 = 水面高度、水平望向水面 → 水面退化为视线高度上的一条水平水线（water_top）：
##   - 物理模拟：128×64 网格上的二维波动方程（高度 h / 速度 v，显式积分 + 阻尼 + 固定边界），
##     音符落水（note_triggered）在对应音高 X 与落点深度（NoteEvent.landing_depth）注入冲量；
##   - 平视轮廓：水线 = 各深度 h/z 的最大值（近大远小），波峰高出水线、波谷沉到线下；
##     涟漪在平面内扩散 → 投影为沿水线左右扩散的起伏（不是圆环 / 椭圆）；
##   - 水线以下：透过水体的干净背景（水色吸收 + 深度变暗，无扭曲 / 无焦散 / 无水下花纹）；
##   - 水线为整条贯通的发光水线（连续亮芯 + 柔光晕，随波峰起伏强弱变化）+ 少量闪烁亮点（非描线）+ 落水细小水珠；
##   - 落水冲量 v0.6.6 回调（IMPULSE_GAIN = 0.40、sil_px = 17px），水线起伏清晰可见而不过度；
##   - 2D 光照：NORMAL_MAP 输出水线轮廓坡度法线，由场景 SunLight（light_mask 第 2 层）在 light() 计镜面高光；
##     并在 light() 中给水线整条叠加随光源颜色 / 能量变化的受光（整线发光，随时间色调变暖 / 变冷）；
##   - 时间色调 day_p 与背景 / 雨滴一致；玻璃设置（模糊 / 毛玻璃 / 暗化）与背景层共用同一套处理；
##     材质登记 WireGlass，启用夹丝压花磨砂玻璃时背景采样走 wire_glass.gdshaderinc（与背景 / 雨滴一致）。
## 与瀑布区共用 NoteEvent.normalized_key_x / landing_depth 确保雨滴落点与水花位置一致。

const GX := 128                    ## 波场网格宽（列，横向）
const GY := 64                     ## 波场网格高（行，深度：0=远端 .. 1=近端）
const SIM_STEP := 1.0 / 60.0       ## 物理固定步长（秒）
const C2 := 0.30                   ## 波动方程系数（稳定性上限 0.5）
const RESTORE := 0.004             ## 恢复力（重力：把水面拉回水平视线平衡位，波峰波谷对称振荡，不留永久凹坑）
const VEL_DAMP := 0.996            ## 速度阻尼（波能衰减）
const H_DAMP := 0.9995             ## 高度阻尼
const IMPULSE_RADIUS := 4          ## 冲量高斯半径（格）
const IMPULSE_SIGMA := 1.5         ## 冲量高斯标准差（格）
const IMPULSE_GAIN := 0.40         ## 冲量强度（落水波动幅度：v0.6.6 回调 0.20→0.40，介于过大与过小之间）
const SIL_PX := 17.0               ## 波高 → 屏幕竖向像素投影系数（与 shader 的 sil_px 同步）
const SPLASH_LIFE := 0.34          ## 落水小水珠寿命（秒，短促）
const MAX_SPLASHES := 24
const PITCH_LO_DEFAULT := 36
const PITCH_HI_DEFAULT := 96
const WATER_TOP := 0.78            ## 水线高度比例（摄像机水平视线高度，与瀑布落点一致）
const BG_TEXTURE: Texture2D = preload("res://assets/backgrounds/forest_steps.png")

@onready var _body: ColorRect = $WaterBody

var _material: ShaderMaterial = null
var _h := PackedFloat32Array()     ## 波高场（格）
var _v := PackedFloat32Array()     ## 垂直速度场（格）
var _img: Image = null
var _tex: ImageTexture = null
var _sim_acc := 0.0
var _now := 0.0
var _splashes: Array[Dictionary] = []  # 每项 {x, v, born, strength}
var _pitch_lo := PITCH_LO_DEFAULT
var _pitch_hi := PITCH_HI_DEFAULT
var _duration := 60.0
var _playhead := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 仅接受 light_mask 第 2 层的光（SunLight DirectionalLight2D，cull mask=2）。
	_body.light_mask = 2
	EventBus.note_triggered.connect(_on_note_triggered)
	EventBus.song_loaded.connect(_on_song_loaded)
	EventBus.playback_tick.connect(_on_playback_tick)
	EventBus.glass_settings_changed.connect(_apply_glass)
	_init_sim()
	_setup_material()
	resized.connect(_update_geometry)
	call_deferred("_update_geometry")

func _init_sim() -> void:
	_h.resize(GX * GY)
	_v.resize(GX * GY)
	_h.fill(0.0)
	_v.fill(0.0)
	_img = Image.create_from_data(GX, GY, false, Image.FORMAT_RF, _h.to_byte_array())
	_tex = ImageTexture.create_from_image(_img)

func _setup_material() -> void:
	var shader := load("res://shaders/water_surface.gdshader") as Shader
	if shader == null:
		push_error("水面 shader 加载失败")
		return
	_material = ShaderMaterial.new()
	_material.shader = shader
	_body.material = _material
	_material.set_shader_parameter("height_tex", _tex)
	_material.set_shader_parameter("tex_size", Vector2(GX, GY))
	_material.set_shader_parameter("water_top", WATER_TOP)
	_material.set_shader_parameter("sil_px", SIL_PX)
	_material.set_shader_parameter("day_p", 0.0)
	_material.set_shader_parameter("now", 0.0)
	_material.set_shader_parameter("canvas_size", Vector2(1280, 720))
	_material.set_shader_parameter("node_top", 0.70)
	if BG_TEXTURE != null:
		_material.set_shader_parameter("bg_tex", BG_TEXTURE)
		_material.set_shader_parameter("bg_size", Vector2(BG_TEXTURE.get_size()))
	var arr: Array[Vector4] = []
	for i in range(MAX_SPLASHES):
		arr.append(Vector4.ZERO)
	_material.set_shader_parameter("splashes", arr)
	_material.set_shader_parameter("splash_count", 0)
	WireGlass.register(_material)
	_apply_glass()

func _apply_glass() -> void:
	if _material == null:
		return
	_material.set_shader_parameter("bg_blur", SettingsStore.glass_blur)
	_material.set_shader_parameter("bg_frost", SettingsStore.glass_frost)
	_material.set_shader_parameter("bg_darken", SettingsStore.bg_darken)

func _update_geometry() -> void:
	if _material == null:
		return
	var s := size
	if s.x > 0.0 and s.y > 0.0:
		_material.set_shader_parameter("canvas_size", s)
		# 本节点上边缘（WaterBody 顶）在屏幕中的归一化高度：给水线以上波峰 / 水花留出空间。
		var vp_h := maxf(get_viewport_rect().size.y, 1.0)
		_material.set_shader_parameter("node_top", clampf(_body.get_global_rect().position.y / vp_h, 0.0, 0.98))

func _on_song_loaded(song: SongData) -> void:
	var rng := song.get_pitch_range()
	_pitch_lo = rng.x
	_pitch_hi = rng.y
	_duration = maxf(song.duration_sec, 1.0)
	_playhead = 0.0
	_h.fill(0.0)
	_v.fill(0.0)
	_splashes.clear()
	_now = 0.0
	_upload_height()
	_flush()

func _on_playback_tick(time_sec: float) -> void:
	_playhead = time_sec

func _on_note_triggered(note: NoteEvent) -> void:
	var x := NoteEvent.normalized_key_x(note.pitch, _pitch_lo, _pitch_hi)
	var depth := NoteEvent.landing_depth(note.pitch, note.start_sec)
	var strength := clampf(float(note.velocity) / 127.0, 0.3, 1.0)
	_add_impulse(x, depth, strength)
	_splashes.append({"x": x, "depth": depth, "born": _now, "strength": strength})
	if _splashes.size() > MAX_SPLASHES:
		_splashes.pop_front()
	_flush()

func _process(delta: float) -> void:
	_now += delta
	_sim_acc += minf(delta, 0.05)
	var steps := 0
	while _sim_acc >= SIM_STEP and steps < 4:
		_sim_acc -= SIM_STEP
		_sim_step()
		steps += 1
	if steps > 0:
		_upload_height()
	# 清理过期水花（寿命结束后）。
	var expired: Array[int] = []
	for i in range(_splashes.size()):
		if _now - float(_splashes[i]["born"]) > SPLASH_LIFE + 0.3:
			expired.append(i)
	for i in range(expired.size() - 1, -1, -1):
		_splashes.remove_at(expired[i])
	_flush()

func _add_impulse(x_norm: float, depth: float, strength: float) -> void:
	var cx := clampi(roundi(x_norm * float(GX - 1)), 1, GX - 2)
	var cy := clampi(roundi(depth * float(GY - 1)), 1, GY - 2)
	for dy in range(-IMPULSE_RADIUS, IMPULSE_RADIUS + 1):
		var gy := cy + dy
		if gy < 1 or gy >= GY - 1:
			continue
		for dx in range(-IMPULSE_RADIUS, IMPULSE_RADIUS + 1):
			var gx := cx + dx
			if gx < 1 or gx >= GX - 1:
				continue
			var w := exp(-float(dx * dx + dy * dy) / (2.0 * IMPULSE_SIGMA * IMPULSE_SIGMA))
			_v[gy * GX + gx] -= IMPULSE_GAIN * strength * w

func _sim_step() -> void:
	# 固定边界（h=v=0）。
	for x in range(GX):
		_h[x] = 0.0
		_v[x] = 0.0
		_h[(GY - 1) * GX + x] = 0.0
		_v[(GY - 1) * GX + x] = 0.0
	for y in range(GY):
		_h[y * GX] = 0.0
		_v[y * GX] = 0.0
		_h[y * GX + GX - 1] = 0.0
		_v[y * GX + GX - 1] = 0.0
	var n := GX * GY
	# 波动方程：v += c² · (avg(四邻) - h) - 阻尼；h += v。
	for y in range(1, GY - 1):
		var row := y * GX
		for x in range(1, GX - 1):
			var i := row + x
			var lap := (_h[i - 1] + _h[i + 1] + _h[i - GX] + _h[i + GX]) * 0.25 - _h[i]
			_v[i] = (_v[i] + lap * C2 - RESTORE * _h[i]) * VEL_DAMP
	for i in range(n):
		_h[i] = (_h[i] + _v[i]) * H_DAMP

func _upload_height() -> void:
	if _img == null or _tex == null:
		return
	_img.set_data(GX, GY, false, Image.FORMAT_RF, _h.to_byte_array())
	_tex.update(_img)

func _flush() -> void:
	if _material == null:
		return
	var arr: Array[Vector4] = []
	for s in _splashes:
		arr.append(Vector4(float(s["x"]), float(s["born"]), float(s["strength"]), float(s["depth"])))
	while arr.size() < MAX_SPLASHES:
		arr.append(Vector4.ZERO)
	_material.set_shader_parameter("splashes", arr)
	_material.set_shader_parameter("splash_count", _splashes.size())
	_material.set_shader_parameter("now", _now)
	_material.set_shader_parameter("day_p", clampf(_playhead / maxf(_duration, 1.0), 0.0, 1.0))
