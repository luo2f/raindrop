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

## 统计音域 [lo, hi] 内的白键数量。
static func white_key_count(p_lo: int, p_hi: int) -> int:
	var count := 0
	for pitch in range(p_lo, p_hi + 1):
		if not is_black_key(pitch):
			count += 1
	return count

## 音符落水点在「水面区域」深度方向的归一化坐标（0 = 远端水线，1 = 画面底部近端）。
## 由音符音高与起始时间确定性 hash 得出，瀑布雨滴落点与水面涟漪 / 水花共用，保证同一落点。
static func landing_depth(p_pitch: int, p_start_sec: float) -> float:
	var seed := fposmod(sin(float(p_pitch) * 12.9898 + p_start_sec * 78.233) * 43758.5453, 1.0)
	return 0.28 + 0.44 * seed

## 音高在音域内的归一化横向位置（0.0-1.0）。
## 白键取键中心，黑键取左右白键交界；瀑布落点与琴键区共用此函数以确保对齐。
static func normalized_key_x(p_pitch: int, p_lo: int, p_hi: int) -> float:
	var white_total := white_key_count(p_lo, p_hi)
	if white_total <= 0:
		return 0.5
	var whites_before := 0
	for pitch in range(p_lo, p_pitch + 1):
		if not is_black_key(pitch):
			whites_before += 1
	if is_black_key(p_pitch):
		return float(whites_before) / float(white_total)
	return (float(whites_before) - 0.5) / float(white_total)
