extends Node

## 音频播放中心（autoload 单例名 AudioPlayer）。
## 基于 soundfont-godot GDExtension，将 NoteEvent 合成为 SoundFont 音色。
## 与可视化层共用播放时钟：音符抵达水面（note_triggered）时即时发声。
## 音频开关、音量取自 SettingsStore，经 EventBus 信号即时生效。

const SF2_PATH := "res://assets/soundfonts/giga_hq_gm.sf2"
const DEFAULT_PRESET := 0  ## General MIDI 0 = 钢琴。

var _synth: Object = null       ## SoundFontPlayer 实例，运行时由 ClassDB 创建。
var _enabled: bool = true
var _volume: float = 0.8
var _sf2_bytes: PackedByteArray = PackedByteArray()

func _ready() -> void:
	EventBus.song_loaded.connect(_on_song_loaded)
	EventBus.note_triggered.connect(_on_note_triggered)
	EventBus.playback_toggled.connect(_on_playback_toggled)
	EventBus.audio_enabled_changed.connect(_on_audio_enabled_changed)
	EventBus.audio_volume_changed.connect(_on_audio_volume_changed)
	_enabled = SettingsStore.audio_enabled
	_volume = SettingsStore.audio_volume
	_setup_synth()

## 创建 SoundFontPlayer 子节点并注入音色库字节。
## 用 ClassDB.instantiate 避免编辑器对扩展类的静态解析依赖。
func _setup_synth() -> void:
	if not ClassDB.class_exists("SoundFontPlayer"):
		push_warning("SoundFontPlayer 扩展未加载，音频播放不可用")
		return
	_synth = ClassDB.instantiate("SoundFontPlayer")
	_synth.name = "Synth"
	add_child(_synth)
	_sf2_bytes = FileAccess.get_file_as_bytes(SF2_PATH)
	if _sf2_bytes.is_empty():
		push_warning("音色库读取失败: %s" % SF2_PATH)
		return
	var sf: Object = ClassDB.instantiate("SoundFont")
	sf.set_data(_sf2_bytes)
	_synth.soundfont = sf
	_apply_gain()
	_setup_channel()

func _setup_channel() -> void:
	# 通道 0 绑定钢琴预设；程序化发声统一走通道 0。
	if _synth != null:
		_synth.channel_set_presetindex(0.0, 0, DEFAULT_PRESET)

func _apply_gain() -> void:
	if _synth == null:
		return
	var effective := _volume if _enabled else 0.0
	_synth.gain = _linear_to_db(effective)

func _linear_to_db(v: float) -> float:
	if v <= 0.001:
		return -60.0
	return 20.0 * log(v) / log(10.0)

func _on_song_loaded(_song: SongData) -> void:
	_all_notes_off()

func _on_note_triggered(note: NoteEvent) -> void:
	if _synth == null or not _enabled or _volume <= 0.001:
		return
	var now := float(_synth.get_time())
	var vel := clampf(float(note.velocity) / 127.0, 0.01, 1.0)
	# 即时发声，持续时长结束后关闭，保持音画同步。
	_synth.channel_note_on(now, 0, note.pitch, vel)
	_synth.channel_note_off(now + maxf(note.duration_sec, 0.02), 0, note.pitch)

func _on_playback_toggled(playing: bool) -> void:
	if not playing:
		_all_notes_off()

func _all_notes_off() -> void:
	if _synth != null:
		var now := float(_synth.get_time())
		_synth.note_off_all(now)

func _on_audio_enabled_changed(enabled: bool) -> void:
	_enabled = enabled
	_apply_gain()
	if not enabled:
		_all_notes_off()

func _on_audio_volume_changed(volume: float) -> void:
	_volume = clampf(volume, 0.0, 1.0)
	_apply_gain()

## 供导出音轨复用：按曲目时间轴一次性调度全部音符。
func schedule_song(song: SongData, start_at: float, preset: int = DEFAULT_PRESET) -> void:
	if _synth == null or song == null:
		return
	_all_notes_off()
	_synth.channel_set_presetindex(start_at, 0, preset)
	for note in song.notes:
		var t := start_at + note.start_sec
		var vel := clampf(float(note.velocity) / 127.0, 0.01, 1.0)
		_synth.channel_note_on(t, 0, note.pitch, vel)
		_synth.channel_note_off(t + maxf(note.duration_sec, 0.02), 0, note.pitch)

## ---- 视频导出音轨 ----
## 实时渲染（真实时间播放）整首曲目并录制为 WAV，供 ffmpeg 混入视频。
## 录制经独立总线「RainExport」，隔离其他声源。返回 {ok, message}。
const EXPORT_BUS_NAME := "RainExport"
const EXPORT_TAIL_SEC := 1.0

func record_song_to_wav(song: SongData, output_path: String) -> Dictionary:
	if _synth == null:
		return {"ok": false, "message": "音频合成器不可用"}
	if song == null:
		return {"ok": false, "message": "未加载曲目"}
	var bus_idx := _ensure_export_bus()
	_synth.bus = EXPORT_BUS_NAME
	var effect := AudioEffectRecord.new()
	AudioServer.add_bus_effect(bus_idx, effect)
	var effect_idx := AudioServer.get_bus_effect_count(bus_idx) - 1
	effect.set_recording_active(true)
	var start_at := float(_synth.get_time()) + 0.2
	schedule_song(song, start_at)
	await get_tree().create_timer(song.duration_sec + EXPORT_TAIL_SEC + 0.4).timeout
	effect.set_recording_active(false)
	var recording: AudioStreamWAV = effect.get_recording()
	AudioServer.remove_bus_effect(bus_idx, effect_idx)
	_all_notes_off()
	_synth.bus = "Master"
	if recording == null:
		return {"ok": false, "message": "未捕获到音频数据"}
	var err := recording.save_to_wav(output_path)
	if err != OK:
		return {"ok": false, "message": "WAV 写入失败（错误码 %d）" % err}
	return {"ok": true, "message": "音轨已生成"}

func _ensure_export_bus() -> int:
	var idx := AudioServer.get_bus_index(EXPORT_BUS_NAME)
	if idx >= 0:
		return idx
	idx = AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, EXPORT_BUS_NAME)
	AudioServer.set_bus_send(idx, "Master")
	return idx
