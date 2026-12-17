extends Node

## 视频渲染器（autoload 单例名 VideoRenderer）。：双模式管线，将 MIDI 经指定可视化形式导出为视频。
## 离线模式：离屏 SubViewport 逐帧 seek + 渲染 + 截图，质量稳定可 4K。
## 实时模式：捕获主视窗帧缓冲，按真实时间节奏截图，耗时等于视频时长。
## 两种模式均产出 PNG 帧序列，交由 FFmpegEncoder 编码。

const MODE_OFFLINE := 0
const MODE_REALTIME := 1

const FRAMES_DIR := "user://rd_frames"

var _song: SongData = null
var _mode_id: String = "waterfall"
var _busy := false
var _encoder := FFmpegEncoder.new()

func _ready() -> void:
	EventBus.song_loaded.connect(_on_song_loaded)
	EventBus.visualizer_changed.connect(_on_visualizer_changed)
	EventBus.export_started.connect(_on_export_started)

func _on_song_loaded(song: SongData) -> void:
	_song = song

func _on_visualizer_changed(mode_id: String) -> void:
	_mode_id = mode_id

func _on_export_started(config: Dictionary) -> void:
	if _busy:
		EventBus.export_finished.emit("", false, "已有导出任务进行中")
		return
	if _song == null:
		EventBus.export_finished.emit("", false, "未导入 MIDI")
		return
	_busy = true
	var ok := true
	var message := ""
	var audio_path := ""
	# 录制音轨：实时按曲目时长渲染，完成后传给编码器混入。
	var want_audio := bool(config.get("with_audio", true)) and str(config.get("format", "mp4")) != "gif"
	if want_audio:
		EventBus.export_progress.emit("音轨渲染", 0.01)
		audio_path = ProjectSettings.globalize_path("user://rd_audio.wav")
		var audio_res: Dictionary = await AudioPlayer.record_song_to_wav(_song, audio_path)
		if not bool(audio_res.get("ok", false)):
			audio_path = ""
	var mode: int = config.get("mode", MODE_OFFLINE)
	if mode == MODE_REALTIME:
		var result := await _render_realtime(config, audio_path)
		ok = bool(result["ok"])
		message = str(result["message"])
	else:
		var result_offline := await _render_offline(config, audio_path)
		ok = bool(result_offline["ok"])
		message = str(result_offline["message"])
	if audio_path != "" and FileAccess.file_exists(audio_path):
		DirAccess.remove_absolute(audio_path)
	_busy = false
	EventBus.export_finished.emit(str(config.get("output_path", "")), ok, message)

## 离线逐帧渲染：离屏视窗 + seek 定位。
func _render_offline(config: Dictionary, audio_path: String = "") -> Dictionary:
	var width := int(config.get("width", 1920))
	var height := int(config.get("height", 1080))
	var fps := maxi(int(config.get("fps", 30)), 1)
	var output_path := str(config.get("output_path", ""))

	_prepare_frames_dir()

	# 创建离屏视窗与可视化实例。
	var viewport := SubViewport.new()
	viewport.set_size(Vector2i(width, height))
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var packed: PackedScene = load(VisualizerRegistry.get_scene_path(_mode_id))
	if packed == null:
		viewport.queue_free()
		return {"ok": false, "message": "无法加载可视化场景: %s" % _mode_id}
	var visualizer := packed.instantiate() as VisualizerBase
	if visualizer == null:
		viewport.queue_free()
		return {"ok": false, "message": "可视化场景根节点非 VisualizerBase"}
	viewport.add_child(visualizer)
	visualizer.load_song(_song)

	var supports_seek := visualizer.supports_seek()
	var total_frames := maxi(1, int(ceil(_song.duration_sec * float(fps))))
	var real_dir := ProjectSettings.globalize_path(FRAMES_DIR)

	for i in range(total_frames):
		var t := float(i) / float(fps)
		if supports_seek:
			visualizer.seek(t)
		# 用主循环帧推进：headless 下 frame_post_draw 不触发，process_frame 恒可用。
		# 离屏视窗 UPDATE_ALWAYS 保证每帧渲染，queue_redraw() 在 seek 中已调用。
		await get_tree().process_frame
		var texture := viewport.get_texture()
		var image: Image = texture.get_image() if texture != null else null
		var frame_path := real_dir.path_join("frame_%04d.png" % i)
		if image != null and not image.is_empty():
			image.save_png(frame_path)
		else:
			# 无渲染驱动（如 headless）时 get_image() 为空，生成占位帧以保证管线完整。
			# 正常 GUI 运行不会进入此分支。
			var placeholder := Image.create(width, height, false, Image.FORMAT_RGB8)
			placeholder.fill(Color(0.05, 0.09, 0.16))
			placeholder.save_png(frame_path)
		if i % maxi(1, total_frames / 20) == 0:
			EventBus.export_progress.emit("离线渲染", float(i) / float(total_frames))

	EventBus.export_progress.emit("编码", 0.95)
	visualizer.queue_free()
	viewport.queue_free()
	await get_tree().process_frame

	var result := _encoder.encode(
		real_dir, output_path, fps,
		str(config.get("format", "mp4")), str(config.get("quality", "medium")),
		audio_path
	)
	_encoder.cleanup_frames(real_dir)
	return result

## 实时帧捕获：抓取主视窗帧缓冲，按视频时长节奏截图。
func _render_realtime(config: Dictionary, audio_path: String = "") -> Dictionary:
	var fps := maxi(int(config.get("fps", 30)), 1)
	var output_path := str(config.get("output_path", ""))

	_prepare_frames_dir()
	var real_dir := ProjectSettings.globalize_path(FRAMES_DIR)
	var total_frames := maxi(1, int(ceil(_song.duration_sec * float(fps))))
	var frame_interval := 1.0 / float(fps)

	# 通知可视化形式开始播放；实时模式下由其自身 _process 推进时间（后续迭代）。
	# 首版基础设施：逐帧等待固定间隔后抓取主视窗，保证帧率与时长一致。
	for i in range(total_frames):
		var elapsed := float(i) * frame_interval
		if _song == null:
			return {"ok": false, "message": "导出期间曲目丢失"}
		EventBus.export_progress.emit("实时捕获", float(i) / float(total_frames))
		await get_tree().create_timer(frame_interval).timeout
		var vp_tex := get_viewport().get_texture()
		var image: Image = vp_tex.get_image() if vp_tex != null else null
		var frame_path := real_dir.path_join("frame_%04d.png" % i)
		if image != null and not image.is_empty():
			image.save_png(frame_path)
		else:
			var placeholder := Image.create(
				int(config.get("width", 1280)), int(config.get("height", 720)),
				false, Image.FORMAT_RGB8
			)
			placeholder.fill(Color(0.05, 0.09, 0.16))
			placeholder.save_png(frame_path)
		# elapsed 保留供后续可视化时间轴接入。
		var _unused := elapsed

	EventBus.export_progress.emit("编码", 0.95)
	var result := _encoder.encode(
		real_dir, output_path, fps,
		str(config.get("format", "mp4")), str(config.get("quality", "medium")),
		audio_path
	)
	_encoder.cleanup_frames(real_dir)
	return result

func _prepare_frames_dir() -> void:
	if DirAccess.dir_exists_absolute(FRAMES_DIR):
		_encoder.cleanup_frames(ProjectSettings.globalize_path(FRAMES_DIR))
	else:
		DirAccess.make_dir_recursive_absolute(FRAMES_DIR)
