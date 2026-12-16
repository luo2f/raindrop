extends Node

## 全局信号总线（autoload 单例名 EventBus，不声明 class_name 以避免冲突）。。
## 各场景与系统经此通信，避免直接节点引用，降低耦合。
## 扩展新功能时，优先在此登记信号而非跨场景持有引用。

## MIDI 文件已成功解析，song 为统一曲目数据。
signal song_loaded(song: SongData)

## MIDI 文件导入失败：path 为路径，reason 为原因描述。
signal import_failed(path: String, reason: String)

## 用户请求打开文件选择对话框。
signal import_requested()

## 单个音符触发（抵达水面），供可视化器订阅。
signal note_triggered(note: NoteEvent)

## 播放状态切换：playing 为真表示播放中。
signal playback_toggled(playing: bool)

## 可视化形式切换：mode_id 为注册中心内的模式标识。
signal visualizer_changed(mode_id: String)

## 可视化模式列表发生变更。
signal visualizer_registry_changed()
