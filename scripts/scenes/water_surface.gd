extends Control

## 水面区。首版绘制水面占位与涟漪容器；后续迭代接入水面 shader 与涟漪扩散。
## 位置处于瀑布区下方，音符触及此线代表演奏发生。

@onready var _surface_line: ColorRect = $SurfaceLine
@onready var _ripples: Node2D = $Ripples

func _ready() -> void:
	EventBus.note_triggered.connect(_on_note_triggered)

func _on_note_triggered(note: NoteEvent) -> void:
	# 后续迭代：在此按音高水平位置生成一圈扩散涟漪。
	pass
