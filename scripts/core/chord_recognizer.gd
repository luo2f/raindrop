extends RefCounted
class_name ChordRecognizer

## 和弦识别（纯逻辑）：依据当前发声的音级集合与最低音，匹配常见和弦。
## 命名采用降号记法（与参考图 Bbmaj9 一致）；识别不到时返回 "—" 并列出音名。
## 属于启发式近似：不区分转位低音（仅用最低音作为根音平局加权），不识别变化音和弦。

const NAMES: Array[String] = ["C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B"]

## 和弦性质表：按匹配优先级（复杂和弦在前，避免三和弦抢先匹配）。
const QUALITIES: Array[Dictionary] = [
	{"suffix": "maj9", "intervals": [0, 4, 7, 11, 2]},
	{"suffix": "m9", "intervals": [0, 3, 7, 10, 2]},
	{"suffix": "9", "intervals": [0, 4, 7, 10, 2]},
	{"suffix": "maj7", "intervals": [0, 4, 7, 11]},
	{"suffix": "m7", "intervals": [0, 3, 7, 10]},
	{"suffix": "7", "intervals": [0, 4, 7, 10]},
	{"suffix": "m7b5", "intervals": [0, 3, 6, 10]},
	{"suffix": "dim7", "intervals": [0, 3, 6, 9]},
	{"suffix": "add9", "intervals": [0, 4, 7, 2]},
	{"suffix": "6", "intervals": [0, 4, 7, 9]},
	{"suffix": "m6", "intervals": [0, 3, 7, 9]},
	{"suffix": "", "intervals": [0, 4, 7]},
	{"suffix": "m", "intervals": [0, 3, 7]},
	{"suffix": "dim", "intervals": [0, 3, 6]},
	{"suffix": "aug", "intervals": [0, 4, 8]},
	{"suffix": "sus2", "intervals": [0, 2, 7]},
	{"suffix": "sus4", "intervals": [0, 5, 7]},
]

## 识别入口。pitch_classes 为 0-11 的集合（可含重复，内部去重）；bass_pc 为最低音音级。
## 返回 {name: String, tones: String}。
static func recognize(pitch_classes: Array[int], bass_pc: int) -> Dictionary:
	var present: Array[bool] = []
	present.resize(12)
	present.fill(false)
	for pc in pitch_classes:
		present[posmod(pc, 12)] = true
	var count := 0
	for i in range(12):
		if present[i]:
			count += 1
	if count == 0:
		return {"name": "—", "tones": ""}

	var best_score := -1000.0
	var best_root := -1
	var best_quality: Dictionary = {}
	for root in range(12):
		for quality in QUALITIES:
			var intervals: Array = quality["intervals"]
			var ok := true
			for iv in intervals:
				if not present[posmod(root + int(iv), 12)]:
					ok = false
					break
			if not ok:
				continue
			var extra := count - intervals.size()
			var score := float(intervals.size()) * 2.0 - float(extra) * 1.5
			if root == posmod(bass_pc, 12):
				score += 0.5
			if score > best_score:
				best_score = score
				best_root = root
				best_quality = quality

	if best_root < 0:
		return {"name": "—", "tones": _join_tones(pitch_classes, 0)}

	var intervals: Array = best_quality["intervals"]
	var root_name := NAMES[best_root]
	var tones: Array[String] = []
	for iv in intervals:
		tones.append(NAMES[posmod(best_root + int(iv), 12)])
	return {
		"name": root_name + str(best_quality["suffix"]),
		"tones": "·".join(tones),
	}

static func _join_tones(pitch_classes: Array[int], _root: int) -> String:
	var seen: Array[bool] = []
	seen.resize(12)
	seen.fill(false)
	var out: Array[String] = []
	for pc in pitch_classes:
		var p := posmod(pc, 12)
		if not seen[p]:
			seen[p] = true
	for i in range(12):
		if seen[i]:
			out.append(NAMES[i])
	return "·".join(out)

static func posmod(a: int, b: int) -> int:
	return ((a % b) + b) % b
