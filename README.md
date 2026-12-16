# Raindrop — MIDI 雨滴可视化软件

## 一、项目定位

Raindrop 是一款桌面可视化软件，将 MIDI 文件转译为「瀑布流式音符落入水面」的动态画面：乐谱位于上方，音符自顶部坠下，触水瞬间代表该音符演奏发生，水面产生涟漪，底部琴键同步高亮。视觉基调参考雨滴题材：景深背景、半透明水滴、水面折射与后处理氛围。

技术选型为 Godot Engine 4.8（GDScript，GL Compatibility 渲染），目标产物为 Windows 可执行程序，并预留安装程式制作流程。

当前版本状态：**可运行骨架（首个里程碑）**。已实现工程结构、四区布局、文件导入入口与扩展接口；音符下落动画、水面涟漪、琴键高亮、音频播放尚未实现，列于第七节待办。

## 二、环境依赖

| 项目 | 版本 / 说明 |
| --- | --- |
| 引擎 | Godot Engine 4.8.stable.steam |
| 引擎路径 | `C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe` |
| 渲染方法 | GL Compatibility |
| 版本控制 | Git（仓库根即本目录） |
| 目标平台 | Windows 桌面，最终导出 exe 并制作安装程序 |

## 三、目录结构

```
raindrop/
├── project.godot              引擎配置与 autoload 注册
├── scenes/
│   ├── main.tscn               主场景：装配四区与顶栏
│   ├── score_panel.tscn        顶部乐谱区
│   ├── waterfall_area.tscn     中部瀑布音符承载区
│   ├── water_surface.tscn      水面区
│   ├── piano_keys.tscn         底部钢琴键区
│   └── visualizers/
│       └── waterfall_visualizer.tscn   瀑布流可视化形式
├── scripts/
│   ├── main.gd                 主控制器：装配、导入、播放分发
│   ├── core/
│   │   ├── event_bus.gd        全局信号总线
│   │   ├── note_event.gd       音符数据模型与键位映射
│   │   ├── song_data.gd        曲目数据契约
│   │   ├── import_registry.gd  文件类型注册中心（autoload）
│   │   ├── visualizer_registry.gd  可视化形式注册中心（autoload）
│   │   └── visualizer_base.gd  可视化形式抽象基类
│   ├── importers/
│   │   ├── importer_base.gd    导入器抽象基类
│   │   └── midi_importer.gd    MIDI 导入器
│   ├── visualizers/
│   │   └── waterfall_visualizer.gd
│   └── scenes/
│       ├── score_panel.gd
│       ├── waterfall_area.gd
│       ├── water_surface.gd
│       └── piano_keys.gd
├── assets/
│   ├── backgrounds/            用户提供的背景图放置处（暂空）
│   └── icons/                  应用图标
└── README.md                   本文档（项目唯一方向大纲）
```

## 四、场景关系

主场景 `main.tscn` 通过 `Layout`（VBoxContainer）自上而下装配四个功能区，各区仅经信号总线通信，互不直接持有引用，便于单独替换与维护。

| 场景 | 职责 | 输入信号 | 输出信号 |
| --- | --- | --- | --- |
| `main.tscn` | 顶层装配、文件选择、导入调度、播放控制、可视化形式切换 | `song_loaded` | `import_requested` / `visualizer_changed` |
| `score_panel.tscn` | 顶部乐谱显示：曲名、来源、音符数、时长、速度 | `song_loaded` / `import_failed` | — |
| `waterfall_area.tscn` | 承载可视化形式场景，动态安装与切换 | `song_loaded` / `visualizer_changed` | — |
| `water_surface.tscn` | 水面与涟漪容器，音符触水反馈 | `note_triggered` | — |
| `piano_keys.tscn` | 钢琴键布局与高亮 | `note_triggered` | — |
| `waterfall_visualizer.tscn` | 瀑布流音符渲染（首版骨架） | `note_triggered` | `note_triggered` |

数据流：`main` 读取文件 → `ImportRegistry` 选择导入器 → 导入器产出 `SongData` → `EventBus.song_loaded` 广播 → 乐谱区显示、瀑布区加载可视化并注入数据 → 后续播放时可视化形式逐音符发出 `EventBus.note_triggered` → 水面与琴键响应。

## 五、扩展点

### 5.1 新增可视化形式

1. 继承 `VisualizerBase`，实现 `on_song_loaded()` 与 `on_note_triggered()` 等钩子。
2. 建立根节点挂载该脚本的 `.tscn` 场景。
3. 在 `VisualizerRegistry._ready()` 中调用 `register(id, 名称, 场景路径)`。
4. 无需修改 `waterfall_area.gd`、`main.gd` 或任何已有场景。

### 5.2 新增长文件类型

1. 继承 `ImporterBase`，实现 `id()` / `extensions()` / `parse()`。
2. 在 `ImportRegistry._ready()` 中调用 `register(实例)`。
3. 文件对话框过滤器与导入调度自动生效，无需修改场景层。

### 5.3 背景图配置

将默认背景图放入 `assets/backgrounds/`，并在主场景 `Background` 节点设置纹理，或于后续迭代接入配置项动态加载。该功能待用户提供默认图后启用。

## 六、迭代路线

1. **v0.1（当前）**：仓库、工程骨架、四区静态布局、MIDI 导入入口、注册中心与场景联系、本文档。
2. **v0.2**：MIDI 时间轴播放；音符按 `start_sec` 自上而下坠落至水面线。
3. **v0.3**：水面涟漪 shader、雨滴样式（参考雨滴资料）、琴键按音高高亮。
4. **v0.4**：背景图 / 上方乐谱的实际渲染与同步滚动。
5. **v1.0**：导出 Windows 可执行文件，制作安装程式。

## 七、当前限制（如实记录）

1. 首版为静态骨架：导入 MIDI 后仅解析并在乐谱区显示信息，尚无音符下落动画、涟漪与琴键高亮，播放按钮暂仅切换状态文本。
2. MIDI 解析器对多轨道 tempo 变化的时值换算采用全局 tempo 近似，非逐事件精确换算，长时值变速曲目可能有偏差。
3. 背景图尚缺默认素材，`assets/backgrounds/` 暂空。
4. 导出模板与 Inno Setup 尚未安装，安装程式未制作。

## 八、维护约定

1. 每轮完善均提交 Git commit，提交信息概述本轮变更。
2. 系统级待办、缺陷与发展方向统一记录于本文档第七节及迭代路线，不另散落文档。
3. 场景之间只经 `EventBus` 通信；新增跨模块能力优先在注册中心登记，避免节点间直接引用。
