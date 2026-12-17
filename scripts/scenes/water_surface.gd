extends Control

## 水面叠加层：波浪亮白水线 + 落水水花（参照参考视频《水没都市》）。
## note_triggered 时按音高 X 注册一朵水花（水冠 + 溅出小水珠），由 shader 随时间升起回落消散；
## 与瀑布区共用 NoteEvent.normalized_key_x 确保落点对齐。色调随时间色调 day_p 变化。

const MAX_SPLASHES := 24
const PITCH_LO_DEFAULT := 36
const PITCH_HI_DEFAULT := 96

@onready var _body: ColorRect = $WaterBody

var _material: ShaderMaterial = null
var _now := 0.0                       ## 水面动画时间（真实秒，独立单调推进，暂停不冻结残余水花）
var _splashes: Array[Dictionary] = [] # 每项 {x, born, strength, seed}
var _pitch_lo := PITCH_LO_DEFAULT
var _pitch_hi := PITCH_HI_DEFAULT
var _duration := 60.0
var _playhead := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	EventBus.note_triggered.connect(_on_note_triggered)
	EventBus.song_loaded.connect(_on_song_loaded)
	EventBus.playback_tick.connect(_on_playback_tick)
	_setup_material()
	resized.connect(_update_band_aspect)
	call_deferred("_update_band_aspect")

func _setup_material() -> void:
	var shader := load("res://shaders/water_line.gdshader") as Shader
	if shader == null:
		push_error("水面 shader 加载失败")
		return
	_material = ShaderMaterial.new()
	_material.shader = shader
	_body.material = _material
	var arr: Array[Vector4] = []
	for i in range(MAX_SPLASHES):
		arr.append(Vector4.ZERO)
	_material.set_shader_parameter("splashes", arr)
	_material.set_shader_parameter("splash_count", 0)
	_material.set_shader_parameter("now", 0.0)
	_material.set_shader_parameter("band_aspect", 9.14)
	_material.set_shader_parameter("day_p", 0.0)

func _update_band_aspect() -> void:
	if _material == null:
		return
	var bs := _body.size
	if bs.y > 0.0 and bs.x > 0.0:
		_material.set_shader_parameter("band_aspect", bs.x / bs.y)

func _on_song_loaded(song: SongData) -> void:
	var rng := song.get_pitch_range()
	_pitch_lo = rng.x
	_pitch_hi = rng.y
	_splashes.clear()
	_now = 0.0
	_duration = maxf(song.duration_sec, 1.0)
	_playhead = 0.0
	_apply_day()
	_flush()

func _on_playback_tick(time_sec: float) -> void:
	_playhead = time_sec
	_apply_day()

func _apply_day() -> void:
	if _material == null:
		return
	_material.set_shader_parameter("day_p", clampf(_playhead / maxf(_duration, 1.0), 0.0, 1.0))

func _process(delta: float) -> void:
	# 水面时间独立推进：不依赖播放状态，暂停后残余水花自然回落消散。
	_now += delta
	_flush()

func _on_note_triggered(note: NoteEvent) -> void:
	var x := NoteEvent.normalized_key_x(note.pitch, _pitch_lo, _pitch_hi)
	var strength := clampf(float(note.velocity) / 127.0, 0.3, 1.0)
	var seed := fposmod(sin(float(note.pitch) * 12.9898 + note.start_sec * 78.233) * 43758.5453, 1.0)
	_splashes.append({"x": x, "born": _now, "strength": strength, "seed": seed})
	if _splashes.size() > MAX_SPLASHES:
		_splashes.pop_front()
	_flush()

func _flush() -> void:
	if _material == null:
		return
	# 清理过期水花（最长寿命 0.55 + 0.35 = 0.90s）。
	var expired: Array[int] = []
	for i in range(_splashes.size()):
		if _now - float(_splashes[i]["born"]) > 1.0:
			expired.append(i)
	for i in range(expired.size() - 1, -1, -1):
		_splashes.remove_at(expired[i])
	# 写入 uniform 数组。
	var arr: Array[Vector4] = []
	for s in _splashes:
		arr.append(Vector4(float(s["x"]), float(s["born"]), float(s["strength"]), float(s["seed"])))
	while arr.size() < MAX_SPLASHES:
		arr.append(Vector4.ZERO)
	_material.set_shader_parameter("splashes", arr)
	_material.set_shader_parameter("splash_count", _splashes.size())
	_material.set_shader_parameter("now", _now)
