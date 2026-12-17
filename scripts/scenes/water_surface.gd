extends Control

## 水面叠加层：宏观只有一条细亮水平线（不变形、不铺面）。
## 只有音符雨滴落水（note_triggered）时，在落点按音高 X 注册一圈向外扩散的波纹；
## 由 shader 按时间扩散衰减，并经真实 2D 光照（SunLight）产生镜面高光；颜色随时间色调变化。
## 与瀑布区共用 NoteEvent.normalized_key_x 确保落点对齐。

const MAX_RIPPLES := 24
const PITCH_LO_DEFAULT := 36
const PITCH_HI_DEFAULT := 96

@onready var _body: ColorRect = $WaterBody

var _material: ShaderMaterial = null
var _now := 0.0
var _ripples: Array[Dictionary] = []  # 每项 {x, born, strength, seed}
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
	_setup_material()
	resized.connect(_update_band_aspect)
	call_deferred("_update_band_aspect")

func _setup_material() -> void:
	var shader := load("res://shaders/water_ripples.gdshader") as Shader
	if shader == null:
		push_error("水面 shader 加载失败")
		return
	_material = ShaderMaterial.new()
	_material.shader = shader
	_body.material = _material
	var arr: Array[Vector4] = []
	for i in range(MAX_RIPPLES):
		arr.append(Vector4.ZERO)
	_material.set_shader_parameter("ripples", arr)
	_material.set_shader_parameter("ripple_count", 0)
	_material.set_shader_parameter("now", 0.0)
	_material.set_shader_parameter("band_aspect", 9.14)
	_material.set_shader_parameter("day_p", 0.0)

func _update_band_aspect() -> void:
	if _material == null:
		return
	var bs := _body.size
	if bs.y > 0.0 and bs.x > 0.0:
		_material.set_shader_parameter("band_aspect", bs.x / bs.y)
		_material.set_shader_parameter("band_h_px", bs.y)

func _on_song_loaded(song: SongData) -> void:
	var rng := song.get_pitch_range()
	_pitch_lo = rng.x
	_pitch_hi = rng.y
	_ripples.clear()
	_now = 0.0
	_duration = maxf(song.duration_sec, 1.0)
	_playhead = 0.0
	_flush()

func _on_playback_tick(time_sec: float) -> void:
	_playhead = time_sec
	_flush()

func _process(delta: float) -> void:
	# 水面时间独立单调推进：水波物理不受播放/暂停影响，暂停后残留涟漪自然衰减。
	_now += delta
	_flush()

func _on_note_triggered(note: NoteEvent) -> void:
	var x := NoteEvent.normalized_key_x(note.pitch, _pitch_lo, _pitch_hi)
	var strength := clampf(float(note.velocity) / 127.0, 0.3, 1.0)
	var seed := fposmod(sin(float(note.pitch) * 12.9898 + note.start_sec * 78.233) * 43758.5453, 1.0)
	_ripples.append({"x": x, "born": _now, "strength": strength, "seed": seed})
	if _ripples.size() > MAX_RIPPLES:
		_ripples.pop_front()
	_flush()

func _flush() -> void:
	if _material == null:
		return
	# 清理过期涟漪（衰减时长约 1.8s）。
	var expired: Array[int] = []
	for i in range(_ripples.size()):
		if _now - float(_ripples[i]["born"]) > 1.9:
			expired.append(i)
	for i in range(expired.size() - 1, -1, -1):
		_ripples.remove_at(expired[i])
	# 写入 uniform 数组。
	var arr: Array[Vector4] = []
	for r in _ripples:
		arr.append(Vector4(float(r["x"]), float(r["born"]), float(r["strength"]), float(r["seed"])))
	while arr.size() < MAX_RIPPLES:
		arr.append(Vector4.ZERO)
	_material.set_shader_parameter("ripples", arr)
	_material.set_shader_parameter("ripple_count", _ripples.size())
	_material.set_shader_parameter("now", _now)
	_material.set_shader_parameter("day_p", clampf(_playhead / maxf(_duration, 1.0), 0.0, 1.0))
