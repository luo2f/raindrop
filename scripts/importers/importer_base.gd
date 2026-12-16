extends RefCounted
class_name ImporterBase

## 导入器抽象契约。新增文件类型支持时继承本类，实现 id/extensions/parse 三项，
## 并在 ImportRegistry 注册即可，无需改动场景与可视化层。

func id() -> String:
	push_error("ImporterBase.id() 为抽象方法，子类必须实现")
	return ""

func display_name() -> String:
	return id()

## 该文件扩展名列表，不含前导点，小写。
func extensions() -> Array[String]:
	push_error("ImporterBase.extensions() 为抽象方法，子类必须实现")
	return []

## 将文件解析为 SongData；失败返回 null。
func parse(_path: String) -> SongData:
	push_error("ImporterBase.parse() 为抽象方法，子类必须实现")
	return null
