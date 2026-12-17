extends RefCounted
class_name Notation

## 五线谱记谱纯逻辑（无渲染依赖，便于审查与测试）。
## 依据 MIDI 音高与时值计算谱表归属、线间位置、符头样式与加线。
## 范围：C 大调无临时记号；音符时值映射至常见类别（全/二分/四分/八分/十六分及以下）。
## 已知限制：不含调号推导、临时记号、连音线与跨小节连线；极端音域加线数量线性增长。

const Clef: int = 0            ## 谱号占位，供外部枚举对齐。
const TREBLE := 0              ## 高音谱号。
const BASS := 1                ## 低音谱号。

## MIDI 音高到音名：0=C, 1=C#, ..., 11=B。
static func pitch_class(p_pitch: int) -> int:
	return p_pitch % 12

## MIDI 音高所在八度（中央 C=60 记为 C4）。
static func octave(p_pitch: int) -> int:
	return int(floor(float(p_pitch) / 12.0)) - 1

## 谱表归属：高音谱号下限 B3(59)；低于此用低音谱号。
## 分界线取 C4(60) 属高音谱号，bass 用_ERR 避免歧义。
static func clef_for_pitch(p_pitch: int) -> int:
	return TREBLE if p_pitch >= 60 else BASS

## 音高在五线谱上的纵向位置（以“线间步”为单位，0=第一线，偶数=线，奇数=间）。
## 高音谱号：E4(64)=第一线(step 0)，逐级向上；低音谱号：G2(43)=第一线(step 0)。
## 返回 step 为相对该谱号第一线的半步数（可负，表示向下加线）。
static func staff_step(p_pitch: int, p_clef: int) -> int:
	var reference := 64 if p_clef == TREBLE else 43  # E4 / G2
	# diatonic 音级序号：C=0,D=1,E=2,F=3,G=4,A=5,B=6。
	# 末位 B=6（原 NoteEvent 白键表末位为 5，属既有缺陷；记谱须用正确音级）。
	const DIATONIC: Array[int] = [0, 0, 1, 1, 2, 3, 3, 4, 4, 5, 5, 6]
	var ref_dia := DIATONIC[reference % 12]
	var ref_dia_abs := octave(reference) * 7 + ref_dia
	var dia := DIATONIC[pitch_class(p_pitch)]
	var dia_abs := octave(p_pitch) * 7 + dia
	return dia_abs - ref_dia_abs

## 是否为黑键音（需升号记号；C 大调下以 # 显示）。
static func needs_accidental(p_pitch: int) -> bool:
	return NoteEvent.is_black_key(p_pitch)

## 升号文字。C 大调下黑键一律以升号表述（理论简化，已在限制中登记）。
static func accidental_text(p_pitch: int) -> String:
	return "#" if needs_accidental(p_pitch) else ""

## 音符时值分类枚举。
enum DurationClass {
	WHOLE = 0,      ## 全音符：空心符头，无符干。
	HALF = 1,       ## 二分：空心符头，有符干。
	QUARTER = 2,    ## 四分：实心符头，有符干。
	EIGHTH = 3,     ## 八分：实心符头 + 单符尾。
	SIXTEENTH = 4,  ## 十六分及以下：实心 + 双符尾（更低时值按双符尾近似）。
}

## 依据持续秒数与基准 BPM 映射时值类别。
## 一拍 = 60/BPM 秒；whole=4拍, half=2, quarter=1, eighth=0.5。
static func duration_class(p_duration_sec: float, p_bpm: float) -> DurationClass:
	var beat := 60.0 / maxf(p_bpm, 1.0)
	var beats := p_duration_sec / beat
	if beats >= 3.5:
		return DurationClass.WHOLE
	elif beats >= 1.75:
		return DurationClass.HALF
	elif beats >= 0.75:
		return DurationClass.QUARTER
	elif beats >= 0.3:
		return DurationClass.EIGHTH
	return DurationClass.SIXTEENTH

## 时值类别是否为空心符头。
static func is_hollow(p_class: DurationClass) -> bool:
	return p_class == DurationClass.WHOLE or p_class == DurationClass.HALF

## 时值类别的符尾数量（0/1/2）。
static func flag_count(p_class: DurationClass) -> int:
	match p_class:
		DurationClass.EIGHTH:
			return 1
		DurationClass.SIXTEENTH:
			return 2
		_:
			return 0

## 计算某谱号第一线到 step 所需的加线 step 列表（正为线上方加线，负为下方）。
## 五线谱五条线为 step 0..8（偶数），超出范围的偶数为加线。
static func ledger_steps(p_step: int) -> Array[int]:
	var result: Array[int] = []
	if p_step >= 10:
		var s := 10
		while s <= p_step:
			result.append(s)
			s += 2
	elif p_step <= -2:
		var s := -2
		while s >= p_step:
			result.append(s)
			s -= 2
	return result
