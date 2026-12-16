extends Resource
class_name NoteEvent

## 单个音符事件，导入器与可视化器共用的最小数据单元。
## 时间统一以秒存储，屏蔽不同文件格式的节拍差异。

@export var pitch: int = 60           ## MIDI 音高 0-127，60 为中央 C。
@export var velocity: int = 100       ## 力度 0-127。
@export var start_sec: float = 0.0    ## 起始时间（秒）。
@export var duration_sec: float = 0.0 ## 持续时长（秒）。
@export var channel: int = 0          ## MIDI 通道 0-15。
@export var track_index: int = 0      ## 所属轨道序号。

func _init(p_pitch: int = 60, p_velocity: int = 100, p_start: float = 0.0, p_duration: float = 0.0, p_channel: int = 0, p_track: int = 0) -> void:
	pitch = p_pitch
	velocity = p_velocity
	start_sec = p_start
	duration_sec = p_duration
	channel = p_channel
	track_index = p_track

## 白键音级映射：MIDI 音高到钢琴白键序号，用于键位对齐。
static func white_key_index(p_pitch: int) -> int:
	var semitone := p_pitch % 12
	var octave := p_pitch / 12
	var table: Array[int] = [0, 0, 1, 1, 2, 3, 3, 4, 4, 5, 5, 5]
	var white_before: int = table[semitone]
	return int(octave) * 7 + white_before

## 是否为黑键。
static func is_black_key(p_pitch: int) -> bool:
	return [1, 3, 6, 8, 10].has(p_pitch % 12)
