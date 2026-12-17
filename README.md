# Raindrop — MIDI 雨滴可视化软件

## 一、项目定位

Raindrop 是一款桌面可视化软件，将 MIDI 文件转译为「瀑布流式音符落入水面」的动态画面：乐谱位于上方，音符自顶部坠下，触水瞬间代表该音符演奏发生，水面产生涟漪，底部琴键同步高亮。视觉基调参考雨滴题材：景深背景、半透明水滴、水面折射与后处理氛围。

技术选型为 Godot Engine 4.8（GDScript，GL Compatibility 渲染），目标产物为 Windows 可执行程序，并预留安装程式制作流程。

当前版本状态：**v0.4**。已实现工程结构、四区布局、MIDI 导入、设置面板、背景图、视频导出双模式（可选混入音轨）、播放时钟、乐谱双模式渲染、程序化雨滴、水面涟漪、琴键高亮、后处理调色与 SoundFont 音频播放。安装程式尚未实现，列于第七节。

## 二、环境依赖

| 项目 | 版本 / 说明 |
| --- | --- |
| 引擎 | Godot Engine 4.8.stable.steam |
| 引擎路径 | `C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe` |
| 渲染方法 | GL Compatibility |
| 视频编码 | ffmpeg 8.1（libx264 / libvpx-vp9 / palettegen+paletteuse） |
| 版本控制 | Git（仓库根即本目录） |
| 目标平台 | Windows 桌面，最终导出 exe 并制作安装程序 |
| 第三方着色器 | xpl-godot（MIT），见 `shaders/third_party/xpl/LICENSE` |
| 音频合成 | soundfont-godot GDExtension（MIT，本地源码构建，含 TinySoundFont / stb_vorbis MIT），见 `addons/soundfont/NOTICE` |
| 音色库 | `assets/soundfonts/giga_hq_gm.sf2`（General MIDI，CC 4.0，来源 `smpldsnds/soundfonts`） |

## 三、目录结构

```
raindrop/
├── project.godot              引擎配置与 autoload 注册
├── scenes/
│   ├── main.tscn               主场景：装配四区、顶栏、后处理层与弹层
│   ├── score_panel.tscn        顶部乐谱区（五线谱 / 钢琴卷帘双模式）
│   ├── waterfall_area.tscn     中部瀑布音符承载区
│   ├── water_surface.tscn      水面区（涟漪 shader）
│   ├── piano_keys.tscn         底部钢琴键区（程序化白键 / 黑键）
│   ├── settings_panel.tscn     设置面板
│   ├── export_dialog.tscn      视频导出对话框
│   ├── postprocess_layer.tscn  全屏后处理层（暗角 + 调色）
│   └── visualizers/
│       └── waterfall_visualizer.tscn   瀑布流可视化形式
├── scripts/
│   ├── main.gd                 主控制器：装配、导入、播放时钟、弹层调度
│   ├── core/
│   │   ├── event_bus.gd        全局信号总线（autoload）
│   │   ├── settings_store.gd   设置存储中心（autoload）
│   │   ├── audio_player.gd     音频播放中心（autoload）：SoundFont 合成与音轨录制
│   │   ├── import_registry.gd  文件类型注册中心（autoload）
│   │   ├── visualizer_registry.gd  可视化形式注册中心（autoload）
│   │   ├── video_renderer.gd   视频渲染器（autoload）
│   │   ├── note_event.gd       音符数据模型与键位映射
│   │   ├── song_data.gd        曲目数据契约
│   │   ├── visualizer_base.gd  可视化形式抽象基类
│   │   ├── notation.gd         记谱算法（音级 / 时值 / 加线）
│   │   └── ffmpeg_encoder.gd   ffmpeg 编码封装（可选混入音轨）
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
│       ├── export_dialog.gd
│       └── postprocess_layer.gd
├── shaders/
│   ├── water_ripples.gdshader  自研多涟漪叠加 shader
│   └── third_party/xpl/
│       ├── xpl_common.gdshaderinc
│       ├── vignette.gdshader
│       ├── color_adjust.gdshader
│       └── LICENSE             MIT 许可与版权声明
├── assets/
│   ├── backgrounds/
│   │   └── forest_steps.png    默认背景（林荫花阶，已裁黑边与水印）
│   ├── soundfonts/
│   │   └── giga_hq_gm.sf2      General MIDI 音色库（CC 4.0）
│   └── icons/
│       └── icon.svg            应用图标
├── addons/
│   └── soundfont/              soundfont-godot GDExtension（MIT）
│       ├── soundfont.gdextension
│       ├── lib/Windows-AMD64/libsoundfont.dll
│       ├── icons/piano.svg
│       └── NOTICE              三方许可声明（soundfont-godot / TinySoundFont / stb_vorbis）
└── README.md                   本文档（项目唯一方向大纲）
```

## 四、场景关系

主场景 `main.tscn` 通过 `Layout`（VBoxContainer）自上而下装配四个功能区，其后依次挂载后处理层与设置、导出两个弹层；后处理层采样屏幕纹理叠加氛围，不拦截鼠标。各区仅经信号总线通信，互不直接持有引用，便于单独替换与维护。

| 场景 | 职责 | 输入信号 | 输出信号 |
| --- | --- | --- | --- |
| `main.tscn` | 顶层装配、文件选择、导入调度、播放时钟、弹层调度 | `song_loaded` / `export_progress` / `export_finished` | `import_requested` / `visualizer_changed` / `playback_tick` / `note_triggered` |
| `score_panel.tscn` | 顶部乐谱：五线谱（符头符干、时值、加线、同步高亮）与钢琴卷帘（音高×时间、滚动播放线）双模式 | `song_loaded` / `playback_tick` / `score_mode_changed` | — |
| `waterfall_area.tscn` | 承载可视化形式场景，动态安装与切换 | `song_loaded` / `visualizer_changed` | — |
| `water_surface.tscn` | 水面涟漪：按落点注册波纹，多波纹叠加衰减 | `note_triggered` / `playback_tick` | — |
| `piano_keys.tscn` | 程序化白键 / 黑键，按音域重建，触键高亮与渐隐尾光 | `note_triggered` / `pitch_range_changed` | — |
| `postprocess_layer.tscn` | 全屏暗角 + 对比 / 饱和调色，强度可调 | `postprocess_changed` | — |
| `settings_panel.tscn` | 分辨率、显示模式、音域、乐谱模式、调色强度、音频开关与音量配置 | — | 经 `SettingsStore` 持久化并广播 |
| `export_dialog.tscn` | 视频导出参数收集（含「混入音轨」开关）与进度显示 | `export_progress` / `export_finished` | `export_started` |
| `waterfall_visualizer.tscn` | 程序化雨滴（轮廓 / 高光 / 拖尾），按键位映射对齐，支持 `seek(time)` | `note_triggered` / `playback_tick` | — |

数据流：`main` 读取文件 → `ImportRegistry` 选择导入器 → 导入器产出 `SongData` → `EventBus.song_loaded` 广播 → 乐谱区绘制、瀑布区加载可视化并注入数据。播放时 `main` 按帧推进 `playback_tick`，并对越过 `start_sec` 的音符发 `note_triggered` → 水面注册涟漪、琴键高亮。导出流：`export_dialog` 收集参数 → `EventBus.export_started` → `VideoRenderer` 逐帧渲染或捕获 → `FFmpegEncoder` 编码 → `EventBus.export_finished`。

音频链路：`AudioPlayer`（autoload）订阅 `note_triggered` / `playback_toggled` / `song_loaded` 与音频设置信号，驱动其子节点 `SoundFontPlayer`（soundfont-godot GDExtension）即时合成音符；音色库由 `.sf2` 原始字节经 `SoundFont.set_data()` 注入，不依赖编辑器导入器。音频与视觉共用同一 `EventBus` 事件，无直接节点引用。视频导出时，`VideoRenderer` 先经 `AudioPlayer.record_song_to_wav()` 以独立总线 `RainExport` 实时录制音轨 WAV，再作为第二输入交给 ffmpeg 混入；GIF 不混音轨。

音高对齐约定：音符 `start_sec` 即触水 / 演奏时刻；瀑布雨滴提前 `FALL_SECONDS` 出现并持续下落，于 `start_sec` 触水。落点 X 与琴键共用 `NoteEvent.normalized_key_x()` 映射，保证视觉对齐。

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

### 5.5 复用第三方着色器

后处理层的暗角与调色基于 xpl-godot 的 `vignette.gdshader` 与 `color_adjust.gdshader`（MIT），存放于 `shaders/third_party/xpl/`，版权与许可见同目录 `LICENSE`。修改或替换时须保留 MIT 版权声明。水面涟漪为自研轻量多波纹 shader（`shaders/water_ripples.gdshader`），未采用 ping-pong 双缓冲方案。

### 5.6 替换音色库

默认音色库为 `assets/soundfonts/giga_hq_gm.sf2`，路径常量见 `scripts/core/audio_player.gd` 的 `SF2_PATH`。支持 `.sf2/.sf3/.sfo`（插件原生支持）。当前发声统一使用预设索引 0（钢琴）；若需按 MIDI 通道 / 音色变更，在 `AudioPlayer` 内调用 `channel_set_presetindex` / `channel_set_presetnumber` 扩展即可，场景层无需改动。

## 六、迭代路线

1. **v0.1**：仓库、工程骨架、四区静态布局、MIDI 导入入口、注册中心与场景联系。
2. **v0.2**：设置面板（分辨率 / 显示模式 / 音域）、默认背景图、可视化 `seek` 接口、视频导出双模式（离线逐帧 / 实时捕获）、MP4/WebM/GIF 编码。
3. **v0.3**：播放时钟与触水事件、乐谱双模式（五线谱 / 钢琴卷帘）、程序化雨滴、水面涟漪 shader、琴键高亮与尾光、后处理调色层（复用 MIT shader）。
4. **v0.4（当前）**：SoundFont 音频播放（soundfont-godot GDExtension + General MIDI 音色库）、设置面板音频开关与音量、视频导出混入音轨（MP4/AAC、WebM/Opus）。
5. **v0.5（规划）**：五线谱记谱规则补全、闪电等氛围效果、背景自定义路径。
6. **v1.0（规划）**：导出 Windows 可执行文件，制作安装程式。

## 七、当前限制（如实记录）

1. 五线谱为自研实现，覆盖常用音域与时值（全 / 二分 / 四分 / 八分）与播放同步高亮；跨谱表分配、加线密集、临时升降号与复杂节奏组合等极端记谱场景未覆盖。
2. 音频音色统一使用预设索引 0（钢琴）；MIDI Program Change 未并入导入器，音色切换与鼓组通道未实现。
3. 音频合成在实时音频线程生成（SoundFontPlayer 依赖物理帧 60Hz 推流）；播放时音频与视觉共用 `note_triggered` 事件触发，同一帧对齐，但音画长期漂移未做补偿。
4. 视频导出音轨为**实时录制**（`record_song_to_wav` 以真实时间播放全曲并录 WAV），故开启「混入音轨」时导出耗时增加约等于曲目时长；GIF 不混入音轨。录制期间以系统实际播放速度进行，实时捕获模式下画面与音轨各按实时进行，二者起播时刻有毫秒级偏差。
5. headless 无音频设备时仍可生成音频数据（使用 dummy 音频驱动），音质听感须在 GUI 实机验证；本次验证仅确认 WAV 非静音、含流与时长正确。
6. MIDI 解析器修正为大端读取；对多轨道 tempo 变化的时值换算采用全局 tempo 近似，非逐事件精确换算，长时值变速曲目可能有偏差。
7. headless 无渲染环境离线导出以占位帧保证管线完整；后处理层依赖 `hint_screen_texture`，其调色效果须在 GUI 实机校准，headless 下不采样屏幕纹理。
8. 背景自定义路径未在设置面板开放，当前仅支持替换默认图文件。
9. 导出模板与 Inno Setup 尚未安装，安装程式未制作。

## 八、维护约定

1. 每轮完善均提交 Git commit，提交信息概述本轮变更。
2. 系统级待办、缺陷与发展方向统一记录于本文档第七节及迭代路线，不另散落文档。
3. 场景之间只经 `EventBus` 通信；新增跨模块能力优先在注册中心登记，避免节点间直接引用。
4. 设置持久化于 `user://settings.cfg`，不纳入版本控制。
5. 第三方着色器保留原始 MIT 许可与版权声明，不改写其授权条款。
6. `addons/soundfont/` 为本地源码构建的 GDExtension（DLL 已入库，`compatibility_minimum = 4.1`），三方许可见 `addons/soundfont/NOTICE`；音色库 `assets/soundfonts/giga_hq_gm.sf2` 为 CC 4.0，来源 `smpldsnds/soundfonts`。
