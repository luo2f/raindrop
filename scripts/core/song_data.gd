extends Resource
class_name SongData

## 曲目统一数据契约。任意文件类型的导入器均输出本结构，
## 可视化层只依赖本结构，与具体文件格式解耦。

@export var title: String = ""              ## 曲目名称。
@export var source_path: String = ""        ## 源文件路径。
@export var source_format: String = ""      ## 源格式标识（如 "midi"）。
@export var ppq: int = 480                  ## 每四分音符的 tick 数。
@export var tempo_bpm: float = 120.0        ## 基准速度。
@export var duration_sec: float = 0.0       ## 总时长（秒）。
@export var notes: Array[NoteEvent] = []    ## 音符事件列表，按起始时间升序。

func get_note_count() -> int:
	return notes.size()

func get_pitch_range() -> Vector2i:
	if notes.is_empty():
		return Vector2i(0, 0)
	var lo := 127
	var hi := 0
	for note in notes:
		if note.pitch < lo:
			lo = note.pitch
		if note.pitch > hi:
			hi = note.pitch
	return Vector2i(lo, hi)
