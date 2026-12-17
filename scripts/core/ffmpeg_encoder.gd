extends RefCounted
class_name FFmpegEncoder

## ffmpeg 编码器封装：将 PNG 帧序列编码为视频文件。
## 支持 MP4/H.264、WebM/VP9、GIF 三种格式。
## 所有命令经 OS.execute 参数数组传递，规避 shell 引号与中文路径问题。

const FORMAT_MP4 := "mp4"
const FORMAT_WEBM := "webm"
const FORMAT_GIF := "gif"

const QUALITY_HIGH := "high"
const QUALITY_MEDIUM := "medium"
const QUALITY_LOW := "low"

## 编码一帧序列。
## frames_dir: 含 frame_%04d.png 的目录；output_path: 目标视频路径。
## fps: 帧率；format: 格式标识；quality: 质量档位。
## audio_path: 可选音轨 WAV 路径；为空或 GIF 时输出无声视频。
## 返回 {ok: bool, message: String}。
func encode(frames_dir: String, output_path: String, fps: int, format: String, quality: String, audio_path: String = "") -> Dictionary:
	if not DirAccess.dir_exists_absolute(frames_dir):
		return {"ok": false, "message": "帧目录不存在: %s" % frames_dir}
	var pattern: String = frames_dir.path_join("frame_%04d.png")
	var out_dir := output_path.get_base_dir()
	if not DirAccess.dir_exists_absolute(out_dir):
		DirAccess.make_dir_recursive_absolute(out_dir)

	var has_audio := audio_path != "" and FileAccess.file_exists(audio_path) and format != FORMAT_GIF
	var args: Array[String] = ["-y", "-v", "error", "-framerate", str(fps), "-i", pattern]
	if has_audio:
		args.append_array(["-i", audio_path])
	match format:
		FORMAT_MP4:
			args.append_array(_mp4_args(quality, output_path, has_audio))
		FORMAT_WEBM:
			args.append_array(_webm_args(quality, output_path, has_audio))
		FORMAT_GIF:
			return _encode_gif(pattern, fps, output_path)
		_:
			return {"ok": false, "message": "不支持的格式: %s" % format}

	return _run(args, output_path)

func _mp4_args(quality: String, output_path: String, has_audio: bool = false) -> Array[String]:
	var crf := "23"
	match quality:
		QUALITY_HIGH:
			crf = "18"
		QUALITY_LOW:
			crf = "28"
	var out: Array[String] = [
		"-c:v", "libx264", "-crf", crf, "-pix_fmt", "yuv420p",
	]
	if has_audio:
		out.append_array(["-c:a", "aac", "-b:a", "192k", "-shortest"])
	out.append_array(["-movflags", "+faststart", output_path])
	return out

func _webm_args(quality: String, output_path: String, has_audio: bool = false) -> Array[String]:
	var crf := "32"
	match quality:
		QUALITY_HIGH:
			crf = "24"
		QUALITY_LOW:
			crf = "40"
	var out: Array[String] = [
		"-c:v", "libvpx-vp9", "-crf", crf, "-b:v", "0",
	]
	if has_audio:
		out.append_array(["-c:a", "libopus", "-b:a", "128k", "-shortest"])
	out.append(output_path)
	return out

## GIF 需双通道：先生成调色板，再应用调色板编码。
func _encode_gif(pattern: String, fps: int, output_path: String) -> Dictionary:
	var palette_path := output_path.get_base_dir().path_join(".rd_palette.png")
	var gen: Array[String] = [
		"-y", "-v", "error", "-framerate", str(fps), "-i", pattern,
		"-vf", "palettegen=stats_mode=diff", palette_path,
	]
	var result := _run(gen, palette_path)
	if not result["ok"]:
		return result
	var use: Array[String] = [
		"-y", "-v", "error", "-framerate", str(fps), "-i", pattern,
		"-i", palette_path, "-filter_complex", "paletteuse=dither=bayer", output_path,
	]
	result = _run(use, output_path)
	DirAccess.remove_absolute(palette_path)
	return result

## 调用 ffmpeg 进程并等待完成。
func _run(args: Array[String], output_path: String) -> Dictionary:
	var output: Array = []
	var exit := OS.execute("ffmpeg", args, output, true)
	if exit != 0:
		var msg := ""
		for line in output:
			msg += str(line)
		return {"ok": false, "message": "ffmpeg 失败(码 %d): %s" % [exit, msg.substr(0, 300)]}
	if not FileAccess.file_exists(output_path):
		return {"ok": false, "message": "未生成输出文件: %s" % output_path}
	var size_kb := FileAccess.get_size(output_path) / 1024.0
	return {"ok": true, "message": "已生成 %.1f KB" % size_kb}

## 删除帧序列目录内的所有 PNG。
func cleanup_frames(frames_dir: String) -> void:
	if not DirAccess.dir_exists_absolute(frames_dir):
		return
	var dir := DirAccess.open(frames_dir)
	if dir == null:
		return
	dir.list_dir_begin()
	var file := dir.get_next()
	while file != "":
		if not dir.current_is_dir() and file.get_extension().to_lower() == "png":
			DirAccess.remove_absolute(frames_dir.path_join(file))
		file = dir.get_next()
	dir.list_dir_end()
