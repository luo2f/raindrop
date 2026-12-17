extends PointLight2D

## 场景太阳光（Godot 2D 光照管线，仅照第 2 层）。
## 说明：DirectionalLight2D 在当前 Godot 4.8 兼容渲染器下无视 range_item_cull_mask（会照亮全部 UI / 背景），
## 因此改用 PointLight2D：置于画面外远处 + 超大 texture_scale（均匀白光），
## 使其对画面内近似为方向光；range_item_cull_mask = 2 只照 light_mask 含第 2 层的雨滴层与水面层。
## 雨滴 / 水面 shader 写 NORMAL_MAP，在 light() 中用 LIGHT_POSITION / LIGHT_VERTEX / LIGHT_COLOR / LIGHT_ENERGY
## 实时计算镜面高光与菲涅尔，光照位置 / 颜色 / 能量随曲目时间（晨 / 午 / 午后金黄 / 黄昏 / 夜晚）平滑变化；
## 时段可在设置中切换为手动固定（经 EventBus.day_cycle_changed 立即重算并广播 sun_light_changed）。

const LIGHT_LAYER_MASK := 2

var _duration := 60.0
var _playhead := 0.0
var _tex: ImageTexture = null

func _ready() -> void:
	# 均匀白色光贴图（大尺寸平铺由 texture_scale 放大，覆盖整个视野）。
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 1))
	_tex = ImageTexture.create_from_image(img)
	texture = _tex
	shadow_enabled = false
	range_item_cull_mask = LIGHT_LAYER_MASK
	_apply()
	EventBus.song_loaded.connect(_on_song_loaded)
	EventBus.playback_tick.connect(_on_playback_tick)
	EventBus.day_cycle_changed.connect(_apply)
	get_viewport().size_changed.connect(_apply)

func _on_song_loaded(song: SongData) -> void:
	_duration = maxf(song.duration_sec, 1.0)
	_playhead = 0.0
	_apply()

func _on_playback_tick(time_sec: float) -> void:
	_playhead = time_sec
	_apply()

func _apply() -> void:
	# 时段由 SettingsStore 统一解析：自动 = playhead / duration，手动 = 固定时段。
	var p := SettingsStore.get_day_p(_playhead, _duration)
	var t1 := smoothstep(0.0, 0.22, p)
	var t2 := smoothstep(0.22, 0.50, p)
	var t3 := smoothstep(0.50, 0.72, p)
	var t4 := smoothstep(0.72, 0.92, p)
	# 光色（与 day_cycle 的色调节点一致）。
	var col := Color(1.0, 0.96, 0.90).lerp(Color(1.0, 0.99, 0.96), t1)
	col = col.lerp(Color(1.16, 0.93, 0.68), t2)
	col = col.lerp(Color(1.0, 0.58, 0.36), t3)
	col = col.lerp(Color(0.56, 0.68, 1.0), t4)
	# 光强（史诗梦幻加强：晨 / 午 / 午后金黄 / 黄昏 / 夜整体提高，黄金时段最强）。
	var nrg := lerpf(1.55, 1.90, t1)
	nrg = lerpf(nrg, 2.40, t2)
	nrg = lerpf(nrg, 1.50, t3)
	nrg = lerpf(nrg, 0.75, t4)
	# 光源在画面外的方位（从水面 / 水珠指向光源的单位方向，屏幕坐标 y 向下）：
	# 晨：右上；正午：正上；午后：左上低角；黄昏：左侧更低；夜：左上冷光。
	var dir := Vector2(0.55, -0.83).normalized().lerp(Vector2(0.10, -0.99).normalized(), t1)
	dir = dir.lerp(Vector2(-0.82, -0.57).normalized(), t2)
	dir = dir.lerp(Vector2(-0.94, -0.34).normalized(), t3)
	dir = dir.lerp(Vector2(-0.35, -0.94).normalized(), t4)
	var vp := get_viewport_rect().size
	var reach := maxf(maxf(vp.x, vp.y), 1.0)
	position = vp * 0.5 + dir.normalized() * reach * 2.4
	# 光贴图覆盖到画面另一侧：半径约 3.5 * reach → 直径 7 * reach；贴图 64px → scale = 7*reach/64。
	texture_scale = 7.0 * reach / 64.0
	color = col
	energy = nrg
	# 广播光向 / 光色 / 能量给夹丝玻璃与梦幻光效后处理（屏幕空间指向光源的单位方向）。
	EventBus.sun_light_changed.emit(dir.normalized(), col, nrg, p)
