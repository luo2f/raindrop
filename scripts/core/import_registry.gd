extends Node

## 导入器注册中心（autoload 单例名 ImportRegistry）。
## 扩展新文件类型：实现 ImporterBase 子类，调用 register() 登记即可。
## 场景层仅依赖 get_importer()/get_all_extensions()，与具体格式解耦。

var _importers: Array[ImporterBase] = []
var _extension_map: Dictionary = {}  # 扩展名（小写） -> ImporterBase

func _ready() -> void:
	# 内置导入器；后续新格式在此追加一行即可。
	register(MidiImporter.new())

## 登记导入器；同扩展名后注册者覆盖前者。
func register(importer: ImporterBase) -> void:
	_importers.append(importer)
	for ext in importer.extensions():
		_extension_map[ext.to_lower()] = importer

## 按文件路径取得合适的导入器，无匹配返回 null。
func get_importer(path: String) -> ImporterBase:
	var ext := path.get_extension().to_lower()
	if _extension_map.has(ext):
		return _extension_map[ext]
	return null

func supports(path: String) -> bool:
	return get_importer(path) != null

## 汇总所有支持的扩展名，用于文件对话框过滤器。
## 返回形如 ["*.mid, *.midi", "*.xyz"] 的数组。
func get_filters() -> Array[String]:
	var result: Array[String] = []
	for importer in _importers:
		var patterns: Array[String] = []
		for ext in importer.extensions():
			patterns.append("*." + ext.to_lower())
		result.append(", ".join(patterns))
	return result

func get_importer_ids() -> Array[String]:
	var ids: Array[String] = []
	for importer in _importers:
		ids.append(importer.id())
	return ids
