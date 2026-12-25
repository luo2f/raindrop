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

## 播放时钟推进：time_sec 为当前曲目时间（秒）。由主场景驱动，各视图订阅。
signal playback_tick(time_sec: float)

## 乐谱显示模式变更：mode 取 ScorePanel.ScoreMode 枚举值。
signal score_mode_changed(mode: int)

## 后处理强度变更：amount 为 0.0-1.0。
signal postprocess_changed(amount: float)

## 可视化形式切换：mode_id 为注册中心内的模式标识。
signal visualizer_changed(mode_id: String)

## 可视化模式列表发生变更。
signal visualizer_registry_changed()

## ---- 设置相关信号 ----

## 窗口分辨率变更：Vector2i 宽高。
signal resolution_changed(size: Vector2i)

## 显示模式变更：mode 取 SettingsStore.DisplayMode 枚举值。
signal display_mode_changed(mode: int)

## 显示音域变更：Vector2i 最低/最高 MIDI 音高。
signal pitch_range_changed(pitch_range: Vector2i)

## 单组设置写盘完成，键为设置分组名。
signal settings_saved(group: String)

## 音频启用开关与音量，驱动 SoundFont 播放即时生效。
signal audio_enabled_changed(enabled: bool)
signal audio_volume_changed(volume: float)

## 钢琴键显示开关（默认关闭）。
signal piano_keys_visible_changed(visible: bool)

## 背景玻璃设置变更（高斯模糊 / 毛玻璃 / 背景暗化），Background 与水珠层同步刷新。
signal glass_settings_changed()

## 雨滴头部样式变更：style 取 SettingsStore.DROP_STYLE_* 枚举。
signal drop_style_changed(style: int)

## 雨滴整体速度乘数变更：mult 为 0.25-3.0 的全局倍率（仅乘在各滴最终速度结果上）。
signal drop_speed_changed(mult: float)

## 梦幻光效（后处理泛光 + 光束）强度变更：amount 为 0.0-1.0。
signal dream_glow_changed(amount: float)

## 玻璃材质切换（清玻璃 / 夹丝压花磨砂玻璃）。
signal glass_style_changed()

## 夹丝压花磨砂玻璃参数（密度 / 压花折射 / 丝网 / 高光 / 雾度）变更。
signal wire_glass_changed()

## 场景太阳光状态广播：屏幕空间指向光源的单位方向 dir、光色 color、能量 energy、时间进度 day_p。
signal sun_light_changed(dir: Vector2, color: Color, energy: float, day_p: float)

## 时段设置变更（自动 / 手动模式切换或手动时段调整），各层重新解析 day_p 并刷新。
signal day_cycle_changed()

## 信息元素列表发生任何变化（增删 / 排序 / 文案 / 坐标 / 效果 / 开关）。
signal info_elements_changed()

## 用户请求打开信息元素编辑浮窗。
signal element_editor_requested()

## 元素布局编辑（拖拽定位）模式开关：由元素编辑器进入，由叠加层完成退出。
signal layout_edit_mode_changed(active: bool)

## ---- 视频导出相关信号 ----

## 用户请求打开视频导出对话框。
signal export_requested()

## 请求开始导出：包含导出配置字典。
signal export_started(config: Dictionary)

## 导出进度：phase 阶段名，ratio 为 0.0-1.0。
signal export_progress(phase: String, ratio: float)

## 导出完成：path 为输出文件路径。
signal export_finished(path: String, ok: bool, message: String)
