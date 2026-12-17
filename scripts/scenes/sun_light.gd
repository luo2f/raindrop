extends DirectionalLight2D

## 场景太阳光（真实 2D 光照）。DirectionalLight2D 只照 light_mask 含第 2 层的画布项
## （WaterfallArea 玻璃雨滴层 / WaterSurface 水面层）；雨滴与水面 shader 通过 NORMAL_MAP + light()
## 接收这盏灯的光，高光方向 / 颜色 / 能量由引擎 2D 光照管线实时计算。
## 按曲目时间进度（day_p = playhead / duration）平滑调整：晨光 / 正午 / 午后金黄 / 黄昏 / 夜晚。
## 与 shaders/day_cycle.gdshaderinc 使用同一套五段节点，保证环境色调与光照方向一致。

const LIGHT_LAYER_MASK := 2

var _duration := 60.0
var _playhead := 0.0

func _ready() -> void:
	range_item_cull_mask = LIGHT_LAYER_MASK
	shadow_enabled = false
	_apply()
	EventBus.song_loaded.connect(_on_song_loaded)
	EventBus.playback_tick.connect(_on_playback_tick)

func _on_song_loaded(song: SongData) -> void:
	_duration = maxf(song.duration_sec, 1.0)
	_playhead = 0.0
	_apply()

func _on_playback_tick(time_sec: float) -> void:
	_playhead = time_sec
	_apply()

func _apply() -> void:
	var p := clampf(_playhead / _duration, 0.0, 1.0)
	var t1 := smoothstep(0.0, 0.22, p)
	var t2 := smoothstep(0.22, 0.50, p)
	var t3 := smoothstep(0.50, 0.72, p)
	var t4 := smoothstep(0.72, 0.92, p)
	# 光色（与 day_cycle 的色调节点一致，但更亮以产生高光）
	var col := Color(1.0, 0.96, 0.90).lerp(Color(1.0, 0.99, 0.96), t1)
	col = col.lerp(Color(1.16, 0.93, 0.68), t2)
	col = col.lerp(Color(1.0, 0.58, 0.36), t3)
	col = col.lerp(Color(0.56, 0.68, 1.0), t4)
	# 光强
	var nrg := lerpf(1.25, 1.50, t1)
	nrg = lerpf(nrg, 1.75, t2)
	nrg = lerpf(nrg, 1.10, t3)
	nrg = lerpf(nrg, 0.55, t4)
	# 2D 方向光旋转：0 = 自正上方射下；正值光源偏右上，负值光源偏左上。
	var rot := lerpf(0.55, 0.12, t1)     # 晨：右上 → 正午：正上
	rot = lerpf(rot, -0.78, t2)          # 午后：左上低角度金色逆光
	rot = lerpf(rot, -1.02, t3)          # 黄昏：左侧更低
	rot = lerpf(rot, -0.35, t4)          # 夜晚：左上偏冷月光
	color = col
	energy = nrg
	rotation = rot
