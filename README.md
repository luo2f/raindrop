# Raindrop — MIDI 雨滴可视化软件

## 一、项目定位

Raindrop 是一款桌面可视化软件，将 MIDI 文件转译为「瀑布流式音符落入水面」的动态画面：乐谱位于上方，音符自顶部坠下，触水瞬间代表该音符演奏发生，水面产生涟漪，底部琴键同步高亮。视觉基调参考雨滴题材：景深背景、半透明水滴、水面折射与后处理氛围。

技术选型为 Godot Engine 4.8（GDScript，GL Compatibility 渲染），目标产物为 Windows 可执行程序，并预留安装程式制作流程。

当前版本状态：**v0.2**。已实现工程结构、四区布局、MIDI 导入、设置面板、背景图、视频导出双模式与扩展接口；水面涟漪、雨滴 shader、琴键高亮与音频播放尚未实现，列于第七节。

## 二、环境依赖

| 项目 | 版本 / 说明 |
| --- | --- |
| 引擎 | Godot Engine 4.8.stable.steam |
| 引擎路径 | `C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe` |
| 渲染方法 | GL Compatibility |
| 视频编码 | ffmpeg 8.1（libx264 / libvpx-vp9 / palettegen+paletteuse） |
| 版本控制 | Git（仓库根即本目录） |
| 目标平台 | Windows 桌面，最终导出 exe 并制作安装程序 |

## 三、目录结构

```
raindrop/
├── project.godot              引擎配置与 autoload 注册
├── scenes/
│   ├── main.tscn               主场景：装配四区、顶栏与弹层
│   ├── score_panel.tscn        顶部乐谱区
│   ├── waterfall_area.tscn     中部瀑布音符承载区
│   ├── water_surface.tscn      水面区
│   ├── piano_keys.tscn         底部钢琴键区
│   ├── settings_panel.tscn     设置面板
│   ├── export_dialog.tscn      视频导出对话框
│   └── visualizers/
│       └── waterfall_visualizer.tscn   瀑布流可视化形式
├── scripts/
│   ├── main.gd                 主控制器：装配、导入、播放、弹层调度
│   ├── core/
│   │   ├── event_bus.gd        全局信号总线（autoload）
│   │   ├── settings_store.gd   设置存储中心（autoload）
│   │   ├── import_registry.gd  文件类型注册中心（autoload）
│   │   ├── visualizer_registry.gd  可视化形式注册中心（autoload）
│   │   ├── video_renderer.gd   视频渲染器（autoload）
│   │   ├── note_event.gd       音符数据模型与键位映射
│   │   ├── song_data.gd        曲目数据契约
│   │   ├── visualizer_base.gd  可视化形式抽象基类
│   │   └── ffmpeg_encoder.gd   ffmpeg 编码封装
│   ├── importers/
│   │   ├── importer_base.gd    导入器抽象基类
│   │   └── midi_importer.gd    MIDI 导入器（大端解析）
│   ├── visualizers/
│   │   └── waterfall_visualizer.gd
│   └── scenes/
│       ├── score_panel.gd
│       ├── waterfall_area.gd
│       ├── water_surface.gd
│       ├── piano_keys.gd
│       ├── settings_panel.gd
│       └── export_dialog.gd
├── assets/
│   ├── backgrounds/
│   │   └── forest_steps.png    默认背景（林荫花阶，已裁黑边与水印）
│   └── icons/
│       └── icon.svg            应用图标
└── README.md                   本文档（项目唯一方向大纲）
```

## 四、场景关系

主场景 `main.tscn` 通过 `Layout`（VBoxContainer）自上而下装配四个功能区，另挂载设置面板与导出对话框两个弹层；各区仅经信号总线通信，互不直接持有引用，便于单独替换与维护。

| 场景 | 职责 | 输入信号 | 输出信号 |
| --- | --- | --- | --- |
| `main.tscn` | 顶层装配、文件选择、导入调度、播放控制、弹层调度 | `song_loaded` / `export_progress` / `export_finished` | `import_requested` / `visualizer_changed` |
| `score_panel.tscn` | 顶部乐谱显示：曲名、来源、音符数、时长、速度 | `song_loaded` / `import_failed` | — |
| `waterfall_area.tscn` | 承载可视化形式场景，动态安装与切换 | `song_loaded` / `visualizer_changed` | — |
| `water_surface.tscn` | 水面与涟漪容器，音符触水反馈 | `note_triggered` | — |
| `piano_keys.tscn` | 钢琴键布局与高亮，按音域重建 | `note_triggered` / `pitch_range_changed` | — |
| `settings_panel.tscn` | 分辨率、显示模式、音域配置 | — | 经 `SettingsStore` 持久化并广播 |
| `export_dialog.tscn` | 视频导出参数收集与进度显示 | `export_progress` / `export_finished` | `export_started` |
| `waterfall_visualizer.tscn` | 瀑布流音符渲染，支持 `seek(time)` 定位 | `note_triggered` | — |

数据流：`main` 读取文件 → `ImportRegistry` 选择导入器 → 导入器产出 `SongData` → `EventBus.song_loaded` 广播 → 乐谱区显示、瀑布区加载可视化并注入数据。导出流：`export_dialog` 收集参数 → `EventBus.export_started` → `VideoRenderer` 逐帧渲染或捕获 → `FFmpegEncoder` 编码 → `EventBus.export_finished`。

## 五、扩展点

### 5.1 新增可视化形式

1. 继承 `VisualizerBase`，实现 `on_song_loaded()`、`seek(time)` 与 `supports_seek()` 等钩子。
2. 建立根节点挂载该脚本的 `.tscn` 场景。
3. 在 `VisualizerRegistry._ready()` 中调用 `register(id, 名称, 场景路径)`。
4. 无需修改 `waterfall_area.gd`、`video_renderer.gd`、`main.gd` 或任何已有场景。

### 5.2 新增文件类型

1. 继承 `ImporterBase`，实现 `id()` / `extensions()` / `parse()`。
2. 在 `ImportRegistry._ready()` 中调用 `register(实例)`。
3. 文件对话框过滤器与导入调度自动生效，无需修改场景层。

### 5.3 新增视频编码格式

1. 在 `FFmpegEncoder` 增加格式标识常量与对应参数构造方法。
2. 在 `encode()` 的 `match` 分支登记该方法。
3. 在 `export_dialog.gd` 的 `FORMAT_IDS` / `FORMAT_LABELS` 追加选项。

### 5.4 背景图配置

默认背景为 `assets/backgrounds/forest_steps.png`，由主场景 `Background` 节点以 `KEEP_ASPECT_COVERED` 铺满。替换时放入同名文件或修改场景纹理引用。该图已用坐标法裁去上下黑边（上 61 行、下 22 行）与右下角水印（原图 y≥966）。

## 六、迭代路线

1. **v0.1**：仓库、工程骨架、四区静态布局、MIDI 导入入口、注册中心与场景联系。
2. **v0.2（当前）**：设置面板（分辨率 / 显示模式 / 音域）、默认背景图、可视化 `seek` 接口、视频导出双模式（离线逐帧 / 实时捕获）、MP4/WebM/GIF 编码。
3. **v0.3**：水面涟漪 shader、雨滴样式（参考雨滴资料）、琴键按音高高亮。
4. **v0.4**：上方乐谱的实际五线谱渲染与同步滚动。
5. **v1.0**：导出 Windows 可执行文件，制作安装程式。

## 七、当前限制（如实记录）

1. 导入 MIDI 后乐谱区显示元信息，音符下落以轻量几何绘制呈现；水面涟漪、雨滴 shader、琴键高亮尚未实现，播放按钮暂仅切换状态文本。
2. MIDI 解析器修正为大端读取；对多轨道 tempo 变化的时值换算采用全局 tempo 近似，非逐事件精确换算，长时值变速曲目可能有偏差。
3. 实时捕获模式在播放控件尚未驱动可视化时间轴前，仅按帧率节奏抓取主视窗；与可视化时间线的精确同步待后续迭代。
4. headless 无渲染环境离线导出以占位帧保证管线完整，真实画面需在 GUI 运行；三格式编码链路已实测通过。
5. 背景自定义路径未在设置面板开放，当前仅支持替换默认图文件。
6. 导出模板与 Inno Setup 尚未安装，安装程式未制作。

## 八、维护约定

1. 每轮完善均提交 Git commit，提交信息概述本轮变更。
2. 系统级待办、缺陷与发展方向统一记录于本文档第七节及迭代路线，不另散落文档。
3. 场景之间只经 `EventBus` 通信；新增跨模块能力优先在注册中心登记，避免节点间直接引用。
4. 设置持久化于 `user://settings.cfg`，不纳入版本控制。
