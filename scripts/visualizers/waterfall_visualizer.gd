extends VisualizerBase

## 瀑布流可视化形式。音符自顶部按 start_sec 下落，落点对齐水面线。
## 支持 seek(time) 以驱动离线逐帧渲染；实时播放时由外部按时间推进。
## 首版为轻量几何绘制（水滴 + 水面），后续可替换为 shader 雨滴样式。

const FALL_SECONDS := 2.0  ## 音符从顶部落到水面的时长。
const WATER_RATIO := 0.82  ## 水面线在画布高度的比例。

@onready var _status: Label = $Status

var _playhead := 0.0

func _ready() -> void:
	EventBus.note_triggered.connect(_on_note_triggered)

func supports_seek() -> bool:
	return true

## 定位画面到指定时间（离线渲染逐帧调用）。
func seek(time_sec: float) -> void:
	_playhead = time_sec
	queue_redraw()

func on_song_loaded(_data: SongData) -> void:
	_playhead = 0.0
	queue_redraw()

## 按时间绘制当前画面。离线渲染每帧 seek() 后由引擎触发本方法。
func _draw() -> void:
	var size := get_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var water_y := size.y * WATER_RATIO
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.09, 0.16, 1.0))
	draw_line(Vector2(0, water_y), Vector2(size.x, water_y), Color(0.55, 0.85, 1.0, 1.0), 2.0)
	draw_rect(Rect2(0, water_y, size.x, size.y - water_y), Color(0.06, 0.22, 0.34, 1.0))

	if song == null:
		return
	var pitch_range := song.get_pitch_range()
	var lo := pitch_range.x
	var hi := pitch_range.y
	var span := maxf(float(hi - lo), 1.0)

	for note in song.notes:
		var age := _playhead - note.start_sec
		if age < 0.0 or age > FALL_SECONDS + note.duration_sec:
			continue
		var progress := clampf(age / FALL_SECONDS, 0.0, 1.0)
		var y := lerpf(0.0, water_y, progress)
		var x := size.x * (float(note.pitch - lo) / span)
		var intensity := clampf(float(note.velocity) / 127.0, 0.2, 1.0)
		var color := Color(0.6, 0.85, 1.0, intensity)
		draw_circle(Vector2(x, y), 5.0 + 3.0 * intensity, color)
		draw_line(Vector2(x, y - 14.0), Vector2(x, y - 4.0), Color(0.7, 0.9, 1.0, intensity * 0.6), 2.0)

func _on_note_triggered(note: NoteEvent) -> void:
	if _status != null:
		_status.text = "音符触发 · 音高 %d · 力度 %d" % [note.pitch, note.velocity]
