extends VisualizerBase

## 瀑布流可视化形式。音符自顶部按时间下落，start_sec 时刻抵达水面（演奏发生）。
## 雨滴为程序化绘制：水滴轮廓 + 高光 + 渐隐拖尾；落点 X 与琴键区共用归一化映射。
## 实时播放订阅 playback_tick；离线导出经 seek(time) 定位，二者共用 _draw()。

const FALL_SECONDS := 1.8      ## 音符从顶部到水面的下落时长。
const WATER_RATIO := 0.82      ## 水面线在画布高度的比例。
const DROP_RADIUS := 9.0       ## 雨滴主体半径。

@onready var _status: Label = $Status

var _playhead := 0.0
var _pitch_lo := 0
var _pitch_hi := 127

func _ready() -> void:
	EventBus.note_triggered.connect(_on_note_triggered)
	EventBus.playback_tick.connect(_on_playback_tick)

func supports_seek() -> bool:
	return true

func _on_playback_tick(time_sec: float) -> void:
	_playhead = time_sec
	queue_redraw()

## 离线渲染逐帧定位。
func seek(time_sec: float) -> void:
	_playhead = time_sec
	queue_redraw()

func on_song_loaded(data: SongData) -> void:
	_playhead = 0.0
	var rng := data.get_pitch_range()
	_pitch_lo = rng.x
	_pitch_hi = rng.y
	queue_redraw()

func _draw() -> void:
	var size := get_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var water_y := size.y * WATER_RATIO
	# 背景与水面。
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.09, 0.16, 1.0))
	draw_rect(Rect2(0, water_y, size.x, size.y - water_y), Color(0.06, 0.22, 0.34, 1.0))
	draw_line(Vector2(0, water_y), Vector2(size.x, water_y), Color(0.55, 0.85, 1.0, 1.0), 2.0)

	if song == null:
		return
	for note in song.notes:
		# 音符在 start_sec 落水，故从 start_sec - FALL_SECONDS 起可见。
		var age := _playhead - (note.start_sec - FALL_SECONDS)
		if age < 0.0 or age > FALL_SECONDS:
			continue
		var progress := clampf(age / FALL_SECONDS, 0.0, 1.0)
		var y := lerpf(0.0, water_y, progress)
		var x := size.x * NoteEvent.normalized_key_x(note.pitch, _pitch_lo, _pitch_hi)
		var intensity := clampf(float(note.velocity) / 127.0, 0.25, 1.0)
		_draw_raindrop(Vector2(x, y), intensity, progress)

func _draw_raindrop(pos: Vector2, intensity: float, progress: float) -> void:
	var r := DROP_RADIUS * (0.7 + 0.3 * intensity)
	var body := Color(0.45, 0.82, 1.0, 0.75 + 0.25 * intensity)
	var tip_up := pos - Vector2(0, r * 1.6)  # 水滴尖端朝上，圆底朝下。

	# 渐隐拖尾：自水滴上方延伸数段递减透明度的短线。
	for i in range(4):
		var t := float(i) / 4.0
		var tail_y := tip_up.y - t * 26.0
		var tail_col := Color(0.5, 0.85, 1.0, (0.35 - t * 0.3) * intensity)
		draw_line(Vector2(pos.x, tip_up.y - t * 26.0), Vector2(pos.x, tail_y - 7.0), tail_col, 2.0 * (1.0 - t))

	# 水滴主体：填充圆 + 顶部收尖的三角，构成水滴轮廓。
	draw_circle(pos, r, body)
	draw_colored_polygon(PackedVector2Array([tip_up, Vector2(pos.x - r * 0.85, pos.y - r * 0.3), Vector2(pos.x + r * 0.85, pos.y - r * 0.3)]), body)

	# 高光：左上偏心的小亮斑。
	var hi := pos + Vector2(-r * 0.3, -r * 0.35)
	draw_circle(hi, r * 0.28, Color(1.0, 1.0, 1.0, 0.75 * intensity))

	# 接近水面时轻微横向抖动，强化“将落”动势（可选视觉细节）。
	if progress > 0.9 and intensity > 0.6:
		draw_line(pos + Vector2(-r, r * 0.7), pos + Vector2(r, r * 0.7), Color(0.7, 0.92, 1.0, 0.5), 1.0)

func _on_note_triggered(note: NoteEvent) -> void:
	if _status != null:
		_status.text = "落水 · 音高 %d · 力度 %d" % [note.pitch, note.velocity]
