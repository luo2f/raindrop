extends ImporterBase
class_name MidiImporter

## 标准 MIDI 文件（.mid / .midi）导入器。
## 解析 Header/Track chunk、Note On/Off、Tempo 元事件，输出 SongData。

func id() -> String:
	return "midi"

func display_name() -> String:
	return "MIDI 文件 (*.mid, *.midi)"

func extensions() -> Array[String]:
	return ["mid", "midi"]

func parse(path: String) -> SongData:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("无法打开文件: %s（错误码 %d）" % [path, FileAccess.get_open_error()])
		return null

	if file.get_length() < 14:
		file.close()
		push_error("MIDI 文件过短: %s" % path)
		return null

	# ---- Header chunk ----
	var header_tag := file.get_buffer(4).get_string_from_ascii()
	if header_tag != "MThd":
		file.close()
		push_error("非法 MIDI 头（期望 MThd，实得 %s）" % header_tag)
		return null

	var header_len := _read_be32(file)
	if header_len < 6:
		file.close()
		push_error("非法 MIDI 头长度: %d" % header_len)
		return null

	var _format := _read_be16(file)
	var track_count := _read_be16(file)
	var division := _read_be16(file)
	# 跳过 header 剩余字节（header_len 可能大于 6）
	if header_len > 6:
		file.seek(file.get_position() + (header_len - 6))

	# division 最高位为 0 表示 PPQ（ticks per quarter note）
	var ppq := 480
	if (division & 0x8000) == 0 and division > 0:
		ppq = division

	var song := SongData.new()
	song.source_path = path
	song.source_format = "midi"
	song.ppq = ppq
	song.title = path.get_file().get_basename()

	# ---- Track chunks ----
	# pending: 键为 "%d_%d"（channel_note），值为 {note, velocity, tick}
	var pending: Dictionary = {}
	var all_notes: Array[NoteEvent] = []
	var max_tick := 0
	var tempo_usec := 500000  # 默认 120 BPM

	for t in range(track_count):
		if file.get_position() + 8 > file.get_length():
			break
		var tag := file.get_buffer(4).get_string_from_ascii()
		if tag != "MTrk":
			break
		var track_len := _read_be32(file)
		var track_end := file.get_position() + track_len
		var tick := 0
		var running_status := 0

		while file.get_position() < track_end:
			tick += _read_vlq(file)
			if tick > max_tick:
				max_tick = tick

			var status := file.get_8()
			if status == 0xFF:
				# Meta event
				var meta_type := file.get_8()
				var meta_len := _read_vlq(file)
				var meta_data := file.get_buffer(meta_len)
				if meta_type == 0x51 and meta_data.size() >= 3:
					tempo_usec = (meta_data[0] << 16) | (meta_data[1] << 8) | meta_data[2]
				elif meta_type == 0x03 and meta_data.size() > 0:
					if t == 0:
						song.title = meta_data.get_string_from_ascii()
				elif meta_type == 0x2F:
					break  # End of track
				continue
			elif status == 0xF0 or status == 0xF7:
				# SysEx event
				var sysex_len := _read_vlq(file)
				file.seek(file.get_position() + sysex_len)
				continue

			if (status & 0x80) == 0:
				# Running status： data 字节复用上一条 status
				status = running_status
				file.seek(file.get_position() - 1)
			else:
				running_status = status

			var high := status & 0xF0
			var channel := status & 0x0F
			var data1 := file.get_8()

			if high == 0xC0 or high == 0xD0:
				# Program change / Channel pressure：单数据字节
				continue

			var data2 := file.get_8()
			var key := "%d_%d" % [channel, data1]

			if high == 0x90 and data2 > 0:
				# Note On
				pending[key] = {"note": data1, "velocity": data2, "tick": tick}
			elif high == 0x80 or (high == 0x90 and data2 == 0):
				# Note Off（或零力度 Note On）
				if pending.has(key):
					var ev_info: Dictionary = pending[key]
					var ev_start := _tick_to_sec(ev_info["tick"], ppq, tempo_usec)
					var ev_end := _tick_to_sec(tick, ppq, tempo_usec)
					var note := NoteEvent.new(
						ev_info["note"],
						ev_info["velocity"],
						ev_start,
						maxf(ev_end - ev_start, 0.01),
						channel,
						t
					)
					all_notes.append(note)
					pending.erase(key)

		file.seek(track_end)

	file.close()

	# 按起始时间升序排序
	all_notes.sort_custom(func(a: NoteEvent, b: NoteEvent) -> bool: return a.start_sec < b.start_sec)
	song.notes = all_notes
	song.duration_sec = _tick_to_sec(max_tick, ppq, tempo_usec)
	song.tempo_bpm = 60000000.0 / float(tempo_usec)
	return song

func _read_vlq(file: FileAccess) -> int:
	var value := 0
	for _i in range(4):
		var b := file.get_8()
		value = (value << 7) | (b & 0x7F)
		if (b & 0x80) == 0:
			break
	return value

func _tick_to_sec(tick: int, ppq: int, tempo_usec: int) -> float:
	return float(tick) / float(ppq) * float(tempo_usec) / 1000000.0

## MIDI 整数均为大端序；FileAccess.get_16/get_32 为小端，故手动读取。
func _read_be16(file: FileAccess) -> int:
	var b := file.get_buffer(2)
	if b.size() < 2:
		return 0
	return (int(b[0]) << 8) | int(b[1])

func _read_be32(file: FileAccess) -> int:
	var b := file.get_buffer(4)
	if b.size() < 4:
		return 0
	return (int(b[0]) << 24) | (int(b[1]) << 16) | (int(b[2]) << 8) | int(b[3])
