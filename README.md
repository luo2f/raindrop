# Raindrop — MIDI 雨滴可视化软件

## 一、项目定位

Raindrop 是一款桌面可视化软件，将 MIDI 文件转译为「瀑布流式音符落入水面」的动态画面：全屏沉浸式界面参考图一，背景整幅透出，顶部横贯大号双行五线谱，音符自顶部坠下，触水瞬间代表该音符演奏发生，水面细线泛起涟漪，底部时间 / 进度条与右侧和弦名实时更新，其余信息元素可自定义新增、删除、排序与拖拽定位。

技术选型为 Godot Engine 4.8（GDScript，GL Compatibility 渲染），目标产物为 Windows 可执行程序，并预留安装程式制作流程。

当前版本状态：**v0.6.11**。已实现全屏沉浸式界面、隐藏式下滑顶栏、可关闭设置面板、钢琴键显示开关、动态信息元素系统（新增 / 删除 / 图层顺序 / 拖拽定位 / 图片 / 符号 / 效果）、实时和弦识别、五线谱自动分页（单页显示、播放自动翻页）；**雨滴 / 水面 / 光影 / 玻璃为 v0.6.11 版**：雨滴即音符（每颗音符 = 沿玻璃下落的雨滴头 + 沿路径「留下」的一串小水珠；**不再绘制流水痕长条**；小水珠固定留在玻璃上，由路径格 hash 决定位置 / 大小 / 扁长 / 有无 / 横向抖动，跨度 = 音符时值，尾端渐隐，音符落水后留存 1.1s 渐隐；无环境雨 / 无下落白点；**下落速度为 0.6–1.2 倍速率的截断正态分布**（`1` 为标准速度 = 0.30s 过屏；`N(1, 0.16)` 截断到 `0.6–1.2`，即历时 `0.25–0.50s`，约 1123–2246px/s @720p；**同时下落 > 3 颗时随机挑一颗必为 0.6 倍慢滴**，0.50s 过屏）；初速度 `v0 = 0.20–2.00`（屏幕初速约 0.156–1.56 屏高/s、@720p 约 112–1123px/s，**最大初速为最小初速的 10 倍**），加速指数 `1.17–1.73`，位置 `y = (a·p + (1−a)·p^curve) × 0.78`（`a = v0 × fall_sec`），抵达水面的时刻仍严格等于音符 `start_sec`；**新增设置「雨滴速度」全局速度乘数**（0.25–3.0，默认 1.0，`×` 倍），**只乘在每滴最终速度结果上**（最终历时 = `FALL_SECONDS / (速度倍率 × 乘数)`），不进入各随机参数公式，实时生效并持久化）。**头部样式可在设置切换（雨滴样式）**：`泪滴亮珠`（保留 v0.6.4 泪滴高光样式）与 `原视频复刻（仿真透镜，默认）`（不规则圆润水珠 + 球形透镜点对称倒立倒影采样、对比 / 饱和增强、边缘色散、外缘亮白环、暖色焦散）；玻璃上另有静止自然水珠（已去短水痕）。**摄像机与水平面平行（eye-level 平视）**：水平面退化为高度 78% 的水平水线，128×64 浅水波场（波动 + 恢复力 + 阻尼）以 `h/z` 投影为水线起伏（落水冲量回调为 `IMPULSE_GAIN = 0.40`、`sil_px = 17px`，起伏清晰可见而不过度）；**水线为整条贯通的发光水线**（连续亮芯 + 柔光晕，波峰更亮、波谷不断开，随时间色调变暖 / 变冷，另叠少量波光碎点；非描线）；水下为干净透视（背景 + 水色吸收 + 深度变暗，无扭曲 / 焦散 / 花纹）；落水处短促细小水珠 + 碎亮。**2D 光照加强**：场景 `SunLight` 能量提高（午后金黄 2.4），雨滴 / 水面 shader 写 `NORMAL_MAP` 并在 `light()` 中强化镜面高光 / 菲涅尔 / 漫射；新增 **「梦幻光效」后处理**（`dream_glow.gdshader`：亮部多环泛光 + 沿光向体积光束 + 暖雾与流动光柱 + 柔焦反差，独立强度设置默认 65%，随时段加权）；**新增玻璃材质「夹丝压花磨砂玻璃」**（`wire_glass.gdshaderinc`，参照 B 站《热门 Shader 解析 01｜夹丝磨砂玻璃》与 Ranim Frosted Wire Glass 的 2D 复现：双尺度 37° 旋转平滑 Voronoi 压花法线、RGB 色散折射、夹层方格金属丝网、双波瓣 GGX + Schlick 菲涅尔、凹坑雾度、ACES 滚降；丝网密度 / 压花折射 / 丝网强度 / 流光高光 / 磨砂雾度 5 项可调；背景 / 雨滴 / 水面统一应用）。时间色调（晨→午→午后金黄→黄昏→夜；**时段可在设置手动固定**：自动随曲目进度 或 手动五档（清晨 / 正午 / 午后金黄 / 黄昏 / 夜晚），由 `SettingsStore.get_day_p()` 统一解析并即时刷新全部层）、激活音符青色高亮；画面 / 玻璃设置（毛玻璃 / 高斯模糊 / 背景暗化，默认 35% / 35% / 15%，另含雨滴样式、雨滴速度、梦幻光效、玻璃材质与 5 项夹丝玻璃参数）；沿用 MIDI 导入（文件对话框或**直接把 MIDI 拖入窗口**）、视频导出双模式（可选混入音轨）、播放时钟、乐谱双模式、后处理调色与 SoundFont 音频播放。安装程式尚未实现，列于第七节。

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
| 夹丝玻璃参考 | B 站《热门 Shader 解析 01｜夹丝磨砂玻璃》与 Ranim Frosted Wire Glass 的光学拆解，自研 2D 复现 `shaders/wire_glass.gdshaderinc`（无新增三方依赖） |
| 音频合成 | soundfont-godot GDExtension（MIT，本地源码构建，含 TinySoundFont / stb_vorbis MIT），见 `addons/soundfont/NOTICE` |
| 音色库 | `assets/soundfonts/giga_hq_gm.sf2`（General MIDI，CC 4.0，来源 `smpldsnds/soundfonts`） |

## 三、目录结构

```
raindrop/
├── project.godot              引擎配置与 autoload 注册
├── REffectGuide.md            信息元素编辑操作与效果参数串语法指南
├── scenes/
│   ├── main.tscn               主场景：全屏叠加式装配、隐藏式顶栏、弹层
│   ├── score_panel.tscn        顶部透明乐谱叠加层（五线谱 / 钢琴卷帘双模式）
│   ├── waterfall_area.tscn     全屏瀑布音符承载区（透明）
│   ├── water_surface.tscn      水面叠加层：平视水线（波高轮廓起伏 + 整条贯通发光水线）+ 水下透视与落水小水珠
│   ├── info_overlay.tscn       信息叠加层：真实时间 / 进度 / 和弦 + 自定义元素
│   ├── element_editor.tscn     元素编辑浮窗（元素管理 + 详情）
│   ├── piano_keys.tscn         底部钢琴键区（默认关闭，可在设置开启）
│   ├── settings_panel.tscn     设置面板（可关闭：关闭键 / 点暗区 / ESC）
│   ├── export_dialog.tscn      视频导出对话框
│   ├── postprocess_layer.tscn  全屏后处理层（暗角 + 调色 + 梦幻光效）
│   └── visualizers/
│       └── waterfall_visualizer.tscn   雨滴可视化形式（音符 → 雨滴）
├── scripts/
│   ├── main.gd                 主控制器：装配、导入、播放时钟、顶栏显隐、弹层调度
│   ├── core/
│   │   ├── event_bus.gd        全局信号总线（autoload）
│   │   ├── settings_store.gd   设置存储中心（autoload）：基础设置 + 画面 / 玻璃 + 雨滴样式 / 雨滴速度乘数 + 夹丝玻璃参数 + 信息元素动态列表
│   │   ├── wire_glass.gd       夹丝压花磨砂玻璃参数中枢（autoload WireGlass）：向背景 / 雨滴 / 水面材质推送 wg_* uniform
│   │   ├── audio_player.gd     音频播放中心（autoload）：SoundFont 合成与音轨录制
│   │   ├── info_elements.gd    信息元素模板 / 默认列表（纯数据）
│   │   ├── chord_recognizer.gd 实时和弦识别（音级集合 → 和弦名与构成音）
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
│   │   └── waterfall_visualizer.gd  雨滴可视化（雨滴头 + 尾随小水珠上载 / 头部样式 / 落水留存渐隐）
│   └── scenes/
│       ├── score_panel.gd
│       ├── waterfall_area.gd
│       ├── water_surface.gd
│       ├── info_overlay.gd
│       ├── element_editor.gd
│       ├── piano_keys.gd
│       ├── settings_panel.gd
│       ├── export_dialog.gd
│       ├── background_layer.gd  背景层控制（玻璃参数 + 时间色调 day_p，材质登记 WireGlass）
│       ├── sun_light.gd        场景太阳光（PointLight2D 置画面外远处，light_mask 第 2 层；随 day_p 调方位 / 光色 / 光强并广播 sun_light_changed）
│       └── postprocess_layer.gd 后处理（暗角 + 调色 + 梦幻光效 DreamRect）
├── shaders/
│   ├── glass_bg.gdshaderinc   背景玻璃处理公共 include（COVER 映射 + 高斯模糊 + 毛玻璃 + 暗化）
│   ├── day_cycle.gdshaderinc  时间色调公共 include（晨→午→午后金黄→黄昏→夜的 tint / 饱和 / 亮度 / 受光水色）
│   ├── wire_glass.gdshaderinc 夹丝压花磨砂玻璃公共 include（平滑 Voronoi 压花法线 / RGB 色散折射 / 夹层方格丝网 / 双波瓣 GGX / 雾度 / ACES）
│   ├── background_glass.gdshader 背景层 shader（清玻璃走 glass_bg + day_cycle；glass_style=1 时走 wire_glass）
│   ├── raindrop_notes.gdshader 玻璃雨滴 shader（音符 = 雨滴头 + 尾随小水珠；头部双样式（泪滴亮珠 / 原视频仿真透镜）；尾随小水珠 = 路径格 hash 固定留在玻璃上，落水后渐隐；静止自然水珠；NORMAL_MAP / light() 加强 2D 光照）
│   ├── water_surface.gdshader 水面 shader（平视水线轮廓 h/z、整条贯通的发光水线（连续亮芯 + 柔光晕，随波高起伏强弱与时段的色温）、干净水下透视、落水细小水珠；NORMAL_MAP / light() 2D 光照（含整条水线按波高加权受光）；背景采样接入 wire_glass）
│   ├── dream_glow.gdshader    梦幻光效后处理（亮部多环泛光 Bloom + 沿光向体积光束 + 暖雾 / 流动光柱 + 柔焦反差）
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
├── README.md                   本文档（项目唯一方向大纲）
└── REffectGuide.md             信息元素编辑与效果参数串指南
```

## 四、场景关系

主场景 `main.tscn` 采用全屏叠加式装配（替代旧的纵向四区 VBox）：`Background` 满铺背景 → `WaterfallArea` 全屏透明瀑布 → `ScorePanel` 顶部透明乐谱（占高 44%）→ `WaterSurface` 全屏水面叠加（水线位于高度 78%）→ `PianoKeys` 锚定底部（默认隐藏）→ `InfoOverlay` 全屏信息叠加 → `PostProcessLayer` 后处理（暗角 / 调色 / 梦幻光效）→ `TopBar` 隐藏式顶栏 → `SunLight` 太阳光 → 弹层（`SettingsPanel` / `ExportDialog` / `ElementEditor`）。各区仅经信号总线通信，互不直接持有引用。

| 场景 | 职责 | 输入信号 | 输出信号 |
| --- | --- | --- | --- |
| `main.tscn` | 顶层装配、文件选择、窗口拖入导入（`Window.files_dropped`）、导入调度、播放时钟、顶栏下滑 / 上滑与固定（拖入后短暂停驻显示结果）、弹层调度 | `song_loaded` / `export_progress` / `export_finished` / `element_editor_requested` / `layout_edit_mode_changed` / `piano_keys_visible_changed` | `import_requested` / `visualizer_changed` / `playback_tick` / `note_triggered` |
| `score_panel.tscn` | 顶部透明乐谱（大号双行五线谱 / 钢琴卷帘），按发音组自动分页（单页显示、播放翻页、页码提示）、当前音符高亮 | `song_loaded` / `playback_tick` / `score_mode_changed` | — |
| `waterfall_area.tscn` | 全屏承载可视化形式场景，动态安装与切换 | `song_loaded` / `visualizer_changed` | — |
| `water_surface.tscn` | 平视水面叠加层（摄像机与水平面平行，水线在 78% 高）：128×64 浅水波场模拟（落水冲量 `IMPULSE_GAIN = 0.40`，轮廓投影 `sil_px = 17px`）；水线轮廓 = 各深度 `h/z` 最大值（起伏可见，涟漪沿水线扩散）；**水线为整条贯通的发光水线**（连续亮芯 + 柔光晕，波峰更亮、波谷不断开，色温随时段变化，叠少量波光碎点，非描线）；水下为干净透视（背景 + 水色吸收 + 深度变暗，无扭曲 / 无焦散）；落水处短促细小水珠 + 碎亮（`NORMAL_MAP` + `light()` 加强 2D 光照，并对整条水线按波高加权受光）；背景采样接入 wire_glass | `note_triggered` / `song_loaded` / `playback_tick` / `glass_settings_changed` | — |
| `info_overlay.tscn` | 真实时间 / 进度条 / 实时和弦名；按图层绘制自定义元素并实现白名单效果；拖拽定位 | `song_loaded` / `playback_tick` / `info_elements_changed` / `layout_edit_mode_changed` | `layout_edit_mode_changed` |
| `element_editor.tscn` | 元素管理浮窗：新增（空 / 模板）、删除、上下移层、启用、详情（图片 / 符号 / 文字 / 坐标 / 效果） | `info_elements_changed` / `layout_edit_mode_changed` | `element_editor_requested` / `layout_edit_mode_changed` |
| `piano_keys.tscn` | 程序化白键 / 黑键，按音域重建，触键高亮与渐隐尾光（默认关闭） | `note_triggered` / `pitch_range_changed` / `piano_keys_visible_changed` | — |
| `postprocess_layer.tscn` | 全屏后处理三层：暗角 + 对比 / 饱和调色（调色强度）；梦幻光效 DreamRect（泛光 + 体积光束 + 暖雾 / 光柱 + 柔焦反差，独立强度） | `postprocess_changed` / `dream_glow_changed` / `sun_light_changed` / `playback_tick` / `song_loaded` | — |
| `settings_panel.tscn` | 分辨率、显示模式、音域、乐谱模式、调色强度、画面 / 玻璃（毛玻璃 / 高斯模糊 / 背景暗化 / 雨滴样式 / 雨滴速度（全局速度乘数 0.25–3.0）/ 时段（自动或手动清晨 / 正午 / 午后金黄 / 黄昏 / 夜晚）/ 梦幻光效 / 玻璃材质 / 丝网密度 / 压花折射 / 丝网强度 / 流光高光 / 磨砂雾度）、钢琴键显示、音频开关与音量；信息元素入口 | `info_elements_changed` | 经 `SettingsStore` 持久化并广播（含 `glass_settings_changed` / `drop_style_changed` / `drop_speed_changed` / `day_cycle_changed` / `dream_glow_changed` / `glass_style_changed` / `wire_glass_changed`）；`element_editor_requested` |
| `export_dialog.tscn` | 视频导出参数收集（含「混入音轨」开关）与进度显示 | `export_progress` / `export_finished` | `export_started` |
| `waterfall_visualizer.tscn` | 玻璃雨滴层（雨滴即音符，无环境雨）：每音符 = 雨滴头 + 沿路径「留下」的一串小水珠（固定留在玻璃上，路径格 hash 决定位置 / 大小 / 扁长 / 有无 / 横向抖动，跨度 = 时值，落水后头消失、小水珠留存 1.1s 渐隐）；**每滴下落速度差异化**（速度倍率 0.6–1.2 截断正态，1 为标准 0.30s 过屏 / 落雨 > 3 时随机挑一颗为 0.6 倍慢滴 / 初速 `v0` 0.20–2.00（最大 10 倍）/ 加速指数 1.17–1.73，抵达水面时刻仍 = `start_sec`；**全局速度乘数**（设置「雨滴速度」0.25–3.0）仅乘在最终速度结果上，最终历时 = `FALL_SECONDS / (速度倍率 × 乘数)`）；头部双样式（0 泪滴亮珠 / 1 原视频复刻仿真透镜）；折射背景 + 色散 + NORMAL_MAP / `light()` 加强 2D 光照（启用夹丝玻璃时折射采样走 wire_glass）；另绘静止自然水珠（已去短水痕）；落点都在水平水线（78% 高）；按音高对齐，支持 `seek(time)` | `playback_tick` / `glass_settings_changed` / `drop_style_changed` / `day_cycle_changed` | — |
| `main.tscn` 的 `SunLight` | `PointLight2D` 置于画面外远处近似太阳平行光（`range_item_cull_mask = 2`，因 DirectionalLight2D 在 Godot 4.8 兼容渲染器下无视 cull mask），`sun_light.gd` 按 `day_p` 调整方位 / 颜色 / 能量（晨 1.55 / 午 1.90 / 午后金黄 2.40 / 黄昏 1.50 / 夜 0.75），为雨滴与水面提供引擎 2D 光照，并广播 `sun_light_changed` 供夹丝玻璃与梦幻光效取光向 / 光色 | `song_loaded` / `playback_tick` | `sun_light_changed` |

数据流：`main` 读取文件（顶栏「导入 MIDI」对话框 `FileDialog.file_selected` 或窗口拖入 `Window.files_dropped`，两者共用 `_load_file(path)`） → `ImportRegistry` 选择导入器 → 导入器产出 `SongData` → `EventBus.song_loaded` 广播 → 乐谱区绘制、瀑布区加载可视化并注入数据、信息层重置和弦 / 时间、背景 / 水滴 / 水面重置时间色调进度。播放时 `main` 按帧推进 `playback_tick`，并对越过 `start_sec` 的音符发 `note_triggered` → 雨滴抵达水面消失、水面在落点注册涟漪、琴键高亮、音频发声；`playback_tick` 同时按 `time / duration` 注入 `day_p` 到背景、水滴与水面（晨→夜色调）。导出流：`export_dialog` 收集参数 → `EventBus.export_started` → `VideoRenderer` 逐帧渲染或捕获 → `FFmpegEncoder` 编码 → `EventBus.export_finished`。

信息元素流：`settings_panel`「编辑元素设置…」→ `EventBus.element_editor_requested` → `main` 关闭设置并打开 `ElementEditor` → 编辑操作经 `SettingsStore` 动态数组方法写盘并广播 `EventBus.info_elements_changed` → `InfoOverlay` 重绘、设置面板更新计数。点「拖拽定位」→ `ElementEditor` 隐藏并广播 `layout_edit_mode_changed(true)` → `InfoOverlay` 进入拖拽模式，结束后广播 `false`，编辑器自动重新显示。

玻璃设置流：`settings_panel` 三个滑块 → `SettingsStore.set_glass_frost / set_glass_blur / set_bg_darken` 写盘并广播 `EventBus.glass_settings_changed` → `Background`（`background_layer.gd`）更新 `background_glass.gdshader` 的 `frosted / blur / darken`，同时 `WaterfallVisualizer` 与 `WaterSurface` 更新各自 shader 的 `bg_frost / bg_blur / bg_darken`，使水珠 / 水面折射采样与背景层使用同一套处理（共用 `glass_bg.gdshaderinc`）。

雨滴样式流：`settings_panel` 的「雨滴样式」→ `SettingsStore.set_drop_style(index)` 写盘并广播 `EventBus.drop_style_changed(style)` → `WaterfallVisualizer` 更新 `drop_style` uniform 并重绘（0 泪滴亮珠 / 1 原视频复刻仿真透镜）。

雨滴速度流：`settings_panel` 的「雨滴速度」滑块（0.25–3.0，步进 0.05，显示 `×1.00`）→ `SettingsStore.set_drop_speed(mult)` 写盘并广播 `EventBus.drop_speed_changed(mult)` → `WaterfallVisualizer` 重新上载当前雨滴（`_upload_drops()` + 重绘，立即生效）；乘数仅乘在各滴最终速度结果上（最终历时 = `FALL_SECONDS / (速度倍率 × 乘数)`），`_speed_factor()` / `v0` / `curve` 等随机参数公式不变。

夹丝玻璃 / 梦幻光效流：`SettingsStore` 的 `glass_style` 与 `wg_density / wg_emboss / wg_wire / wg_glint / wg_frost` 变更分别广播 `glass_style_changed` / `wire_glass_changed`；autoload `WireGlass` 监听 `glass_style_changed / wire_glass_changed / sun_light_changed / playback_tick / song_loaded`，把 `wg_enable / wg_density / wg_emboss / wg_wire / wg_glint / wg_frost / wg_sun_dir / wg_sun_col / wg_time` 推送给已 `register()` 的 `Background` / `WaterfallVisualizer` / `WaterSurface` 材质。`SunLight._apply()` 广播 `sun_light_changed(dir, color, energy, day_p)`，`WireGlass`（法线高光方向）与 `PostProcessLayer`（DreamRect 光束方向 / 光色 / 时段包络）共用；`PostProcessLayer` 另订阅 `dream_glow_changed` 与 `playback_tick`（光柱流动相位）刷新 `dream_glow.gdshader` 的 `intensity / sun_dir / sun_col / day_p / time`。

音频链路：`AudioPlayer`（autoload）订阅 `note_triggered` / `playback_toggled` / `song_loaded` 与音频设置信号，驱动其子节点 `SoundFontPlayer`（soundfont-godot GDExtension）即时合成音符；音色库由 `.sf2` 原始字节经 `SoundFont.set_data()` 注入。视频导出时，`VideoRenderer` 先经 `AudioPlayer.record_song_to_wav()` 以独立总线 `RainExport` 实时录制音轨 WAV，再交给 ffmpeg 混入；GIF 不混音轨。

音高对齐约定：音符 `start_sec` 即触水 / 演奏时刻；瀑布雨滴提前各自随机历时 `fall_sec`（`FALL_SECONDS(0.30) / (速度倍率 0.6–1.2 × 全局速度乘数)` = 0.25–0.50s（乘数 1.0 时），> 3 颗同落时随机一颗必为 0.6 倍 = 0.50s）自顶部出现并下落，于 `start_sec` 触水。落点 X 与琴键共用 `NoteEvent.normalized_key_x()` 映射。

## 五、扩展点

### 5.1 新增可视化形式

1. 继承 `VisualizerBase`，实现 `on_song_loaded()`、`seek(time)` 与 `supports_seek()` 等钩子。
2. 建立根节点挂载该脚本的 `.tscn` 场景。
3. 在 `VisualizerRegistry._ready()` 中调用 `register(id, 名称, 场景路径)`。
4. 无需修改 `waterfall_area.gd`、`video_renderer.gd`、`main.gd` 或任何已有场景。

### 5.2 新增文件类型

1. 继承 `ImporterBase`，实现 `id()` / `extensions()` / `parse()`。
2. 在 `ImportRegistry._ready()` 中调用 `register(实例)`。
3. 文件对话框过滤器与导入调度自动生效，无需修改场景层；窗口拖入导入经 `main._on_files_dropped()` 用 `ImportRegistry.supports()` 自动识别已注册扩展名，同样无需改 `main`。

### 5.3 新增视频编码格式

1. 在 `FFmpegEncoder` 增加格式标识常量与对应参数构造方法。
2. 在 `encode()` 的 `match` 分支登记该方法。
3. 在 `export_dialog.gd` 的 `FORMAT_IDS` / `FORMAT_LABELS` 追加选项。

### 5.4 背景图配置

默认背景为 `assets/backgrounds/forest_steps.png`，由主场景 `Background` 节点以 `KEEP_ASPECT_COVERED` 铺满。替换时放入同名文件或修改场景纹理引用。该图已用坐标法裁去上下黑边（上 61 行、下 22 行）与右下角水印（原图 y≥966）。

### 5.5 复用第三方着色器

后处理层的暗角与调色基于 xpl-godot 的 `vignette.gdshader` 与 `color_adjust.gdshader`（MIT），存放于 `shaders/third_party/xpl/`，版权与许可见同目录 `LICENSE`。修改或替换时须保留 MIT 版权声明。其余为自研：`water_surface.gdshader`（平视水线轮廓 + 反射带 + 干净水下透视 + 落水细小水珠，与 `water_surface.gd` 的浅水波场模拟配套）；`day_cycle.gdshaderinc`（时间色调，背景 / 水滴 / 水面共用）；`raindrop_notes.gdshader`（雨滴头 + 尾随小水珠双样式 + NORMAL_MAP / `light()` 2D 光照）；`wire_glass.gdshaderinc`（夹丝压花磨砂玻璃 2D 复现，见 5.9）；`dream_glow.gdshader`（梦幻光效后处理，见 5.9）。

### 5.6 2D 光照（真实引擎光照管线）

1. `scenes/main.tscn` 增加 `SunLight`（`PointLight2D`，置于画面外远处 + 超大 `texture_scale` 形成均匀方向光；`range_item_cull_mask = 2` 只照第 2 层；实测 Godot 4.8 兼容渲染器下 `DirectionalLight2D` 无视 cull mask 会照亮全部 UI，故不用它），脚本 `scripts/scenes/sun_light.gd` 按 `day_p` 调整方位 / 颜色 / 能量（晨右上 1.55 → 正午上方 1.90 → 午后左上金黄 2.40 → 黄昏左侧 1.50 → 夜晚冷蓝弱光 0.75），并在 `_apply()` 末尾广播 `EventBus.sun_light_changed(dir, color, energy, day_p)`。
2. 雨滴层（`waterfall_visualizer.gd` 根节点）与水面层（`water_surface.gd` 的 `_body`）设 `light_mask = 2`，只接受这盏灯；其余 UI / 背景层（默认 `light_mask = 1`）不受影响。
3. 两个 shader 在 `fragment()` 中把表面法线写入 `NORMAL_MAP`（水珠球面 / 静止水珠 / 水线波面坡度；无水体处为平面法线），在 `light()` 中用引擎传入的 `NORMAL / LIGHT_POSITION / LIGHT_VERTEX / LIGHT_COLOR / LIGHT_ENERGY` 计算镜面高光、菲涅尔边缘光与漫射（光源在画面外，由 `LIGHT_POSITION - LIGHT_VERTEX` 得到屏幕空间指向光源的方向）；高光位置随光源方向真实变化、颜色随一天时间与光强变化，无写死高光。v0.6.5 加强：雨滴 `pow(ndh,170)×5.2 + pow(ndh,30)×0.78 + pow(ndh,8)×0.15`、菲涅尔 ×0.38、漫射 ×0.16（样式 1 额外 ×1.05）；水面 `pow(ndh,170)×2.2 + pow(ndh,26)×0.16`、菲涅尔 ×0.14。v0.6.6：水面 `light()` 取消「平坦法线直接归零」，改为对水线附近（`±3.4px` 高斯）叠加整线受光，强度按 `NORMAL_MAP.y` 携带的波高遮罩 `0.30–1.00` 加权，`spec / fres` 法线重建时忽略 `y` 分量（`y` 仅作遮罩通道）；整条水线因此随 `SunLight` 颜色 / 能量持续发光。

### 5.7 替换音色库

默认音色库为 `assets/soundfonts/giga_hq_gm.sf2`，路径常量见 `scripts/core/audio_player.gd` 的 `SF2_PATH`。支持 `.sf2/.sf3/.sfo`（插件原生支持）。当前发声统一使用预设索引 0（钢琴）；若需按 MIDI 通道 / 音色变更，在 `AudioPlayer` 内调用 `channel_set_presetindex` / `channel_set_presetnumber` 扩展即可，场景层无需改动。

### 5.8 新增信息元素模板 / 符号 / 效果

1. 模板与默认列表在 `scripts/core/info_elements.gd` 的 `templates()` 中登记，改后新装或点「恢复默认」生效；已保存配置不会被覆盖。
2. 内置矢量符号在 `scripts/scenes/info_overlay.gd` 的 `_draw_symbol()` 中增加分支，并在 `InfoElements.SYMBOLS` 追加名称。
3. 效果参数键在 `info_overlay.gd` 的 `_parse_effect()` 与 `_draw_text_with_effect()` 中扩展；界面预设登记在 `InfoElements.EFFECT_PRESETS`。操作与键值说明同步写入 `REffectGuide.md`。

### 5.9 新增雨滴头部样式 / 后处理光效 / 夹丝玻璃参数

1. 雨滴头部样式：在 `shaders/raindrop_notes.gdshader` 的 `layer_notes()` 中按 `drop_style` 增加分支与着色函数（参照 `shade_teardrop` / `shade_lens`）；在 `SettingsStore.DROP_STYLE_*` 与 `DROP_STYLE_LABELS` 追加枚举与标签，设置面板自动列出（`_setup_drop_style_options()`）；`waterfall_visualizer.gd` 仅透传 `drop_style` uniform。
2. 梦幻光效：在 `shaders/dream_glow.gdshader` 中扩展（泛光 / 光束 / 雾与光柱 / 色调）；强度由 `SettingsStore.dream_glow` 经 `PostProcessLayer._apply_dream()` 注入（含时段包络），光向 / 光色来自 `EventBus.sun_light_changed`。
3. 夹丝压花磨砂玻璃：新参数在 `SettingsStore`（`wire_glass` 分组 + setter）与 `WireGlass._apply()` 中增加推送项，`settings_panel.tscn / gd` 增加滑块并登记标签刷新；shader 内默认值同步写入 `shaders/wire_glass.gdshaderinc` 顶部 uniform。背景 / 雨滴 / 水面均通过 `sample_bg` 分支与 `WireGlass.register()` 接入，新层如需同一材质，只需 include `wire_glass.gdshaderinc` 并登记材质。

## 六、迭代路线

1. **v0.1**：仓库、工程骨架、四区静态布局、MIDI 导入入口、注册中心与场景联系。
2. **v0.2**：设置面板（分辨率 / 显示模式 / 音域）、默认背景图、可视化 `seek` 接口、视频导出双模式（离线逐帧 / 实时捕获）、MP4/WebM/GIF 编码。
3. **v0.3**：播放时钟与触水事件、乐谱双模式（五线谱 / 钢琴卷帘）、程序化雨滴、水面涟漪 shader、琴键高亮与尾光、后处理调色层（复用 MIT shader）。
4. **v0.4**：SoundFont 音频播放（soundfont-godot GDExtension + General MIDI 音色库）、设置面板音频开关与音量、视频导出混入音轨（MP4/AAC、WebM/Opus）。
5. **v0.5（当前基线）**：全屏沉浸式界面重做（图一风格）、隐藏式下滑顶栏与固定按钮、设置面板关闭修复（关闭键 / ESC / 点暗区）、钢琴键可关闭、动态信息元素（空新增 / 模板新增 / 删除 / 图层顺序 / 详情图片·符号·文字·坐标·效果 / 拖拽定位）、实时和弦识别、`REffectGuide.md`。
6. **v0.5.1**：五线谱与钢琴卷帘自动分页（按发音组与最小间距 `MIN_GROUP_GAP=44px` 计算每页组数，单页显示，播放越过下一页首音自动翻页并淡入，右上角 `PAGE i / N`）、雨滴改为参照参考图《雨天》动态雨滴算法的 shader 落痕（`shaders/raindrop_notes.gdshader`）。
7. **v0.5.2**：雨滴按教程《雨天》玻璃水珠方向重做——全屏静态微珠 + 带泪滴尾巴的下滑环境珠 + 音符驱动的大泪滴；不是单层白色落痕，而是对背景图（`COVER` 居中映射）做折射采样，叠加暗边、左上紧致高光与底部焦散；不读取屏幕纹理（避免与后处理层的 `hint_screen_texture` 在兼容渲染器下冲突），时间 `t` 由曲目时间轴驱动。
8. **v0.5.3**：雨滴收口为「雨滴即音符」——去掉全部环境珠 / 静态珠；每个音符 = 一条沿玻璃下流的水迹长条 + 前端水珠头；新增画面 / 玻璃设置：毛玻璃、高斯模糊、背景暗化。
9. **v0.6.0**：按参考视频《水没都市》尝试整片重做（白色小水珠 + 近景大水珠 / 波浪水线 / 落水水花）；经用户反馈识别为方向错误（视频里的小点是自然水痕不是雨滴、水线是水平直线不是波浪线），其改动仅在后续版本部分沿用：时间色调、青色音符高亮与柔光、青色播放头。
10. **v0.6.1**：恢复并强化玻璃水感——雨滴即音符（水迹长条 + 水珠头，无环境雨 / 无下落白点），新增静止自然水痕；接入真实 2D 光照（`SunLight` + `NORMAL_MAP` + `light()`，光照随一天时间变化）；恢复玻璃设置默认 35% / 35% / 15%；水面为底部 22% 的波场水面（俯视涟漪 + 反射 / 折射）。
11. **v0.6.2**：水面改为**与水平面平行的摄像机（eye-level 平视水缸）**——水线即水平视线（78% 高），波场经 `h/z` 投影为水线轮廓起伏（涟漪沿水线左右扩散，无圆环 / 椭圆）；所有雨滴落点统一到水平水线；2D 光照按水线波面坡度给高光。
12. **v0.6.3**：对照参考视频连续帧收口水线观感——不再描白线：水线改为水面掠射反光（镜像背景碎亮带 + 不规则明灭亮点）；去掉水下扭曲 / 焦散网 / 水下花纹，只留干净水下透视；水花去掉水冠 / 水柱造型，改为落点短促细小水珠 + 碎亮；水线起伏幅度调小（`sil_px = 18px`）。
13. **v0.6.4**：雨滴去同质化与仿真增强——每滴由种子派生多重随机小参数（头大小 / 宽扁 / 纵长 / 倾斜、水迹宽窄 / 摆动 / 透明度、亮度、折射强度、残珠有无与位置），参照原视频亮滴风格（主体通透偏亮、暗边轻、暖色高光、外圈柔光），加强 `light()` 2D 光照（`pow(ndh,130)×5.2` 等）。
14. **v0.6.5**：去流水痕长条，改为尾随小水珠（固定留在玻璃、路径格 hash、落水后留存渐隐）；头部双样式可切换（泪滴亮珠 / 原视频复刻仿真透镜，默认后者）；光影史诗梦幻加强（`SunLight` 能量提升、`light()` 强化、新增「梦幻光效」后处理 Bloom + 体积光束 + 暖雾光柱，独立强度设置）；落水波动减弱（`IMPULSE_GAIN 0.20` / `sil_px 13` / 碎亮 0.34）；新增玻璃材质「夹丝压花磨砂玻璃」及 5 项可调参数（丝网密度 / 压花折射 / 丝网强度 / 流光高光 / 磨砂雾度）；设置面板扩展对应控件。
15. **v0.6.6**：水线改为整条贯通的发光水线（连续亮芯 + 柔光晕，波峰明亮、波谷略暗但不断开，沿水线宽缓明暗与碎光；色温随时段：白昼暖白 / 黄昏金 / 夜冷青白，避免高亮时段过曝成均匀死白线）；`light()` 去掉平坦处直接归零的分支，改为水线附近整条按波高加权受光（波高遮罩经 `NORMAL_MAP.y` 传入 `light()`，光色 / 能量随 `SunLight` 变化）；落水波动回调增大（`IMPULSE_GAIN 0.20 → 0.40`、`sil_px 13 → 17`、落点碎亮 `0.34 → 0.42`）。
16. **v0.6.7**：时段可手动设置——`SettingsStore` 新增 `time_mode`（自动随曲目进度 / 手动固定时段）与 `day_p_manual`，`get_day_p(playhead, duration)` 统一解析，背景 / 雨滴 / 水面 / `SunLight` / 梦幻光效全部改为调用它；新增 `EventBus.day_cycle_changed` 使手动切换立即刷新所有层（设置面板新增「时段」「手动时段」两行，手动五档：清晨 / 正午 / 午后金黄 / 黄昏 / 夜晚，自动时手动档禁用）；雨滴下落速度差异化（历时 1.26–2.41s、初速 0.06–0.36 占比、加速指数 1.17–1.73，抵达时刻仍 = `start_sec`）。
17. **v0.6.8**：雨滴流速加快到原视频程度并加大初速差异——基准历时 `FALL_SECONDS 1.8 → 1.0`、随机倍数 `0.70–1.34 → 0.78–1.30`（0.78–1.30s）；初速度改为物理量 `v0 = 0.14–0.42` 屏高/秒（`V0_MAX / V0_MIN = 3`，最大初速为最小初速 3 倍；屏幕初速 `v0×WATER_RATIO` 0.11–0.33 屏高/s ≈ 79–236px/s @720p）、初速占比 `a = clamp(v0×fall_sec, 0.02, 0.92)`、位置 `y = (a·p + (1−a)·p^curve)×WATER_RATIO`，加速指数仍 1.17–1.73；新增**窗口拖入 MIDI 导入**：`main` 连接 `get_window().files_dropped`，取首个 `ImportRegistry.supports()` 的文件经 `_load_file()` 导入（与 FileDialog 同一导入流程），不支持时状态栏提示「拖入失败 · 仅支持 MIDI 文件（.mid / .midi）」并发 `import_failed`；拖入后顶栏短暂滑出停驻 2.6s 显示「已载入 · 标题 · n 音符」（未固定时到期恢复随鼠标隐藏）。
18. **v0.6.9**：雨滴提速到正常雨速并把初速度差距拉大到 10 倍——基准历时 `FALL_SECONDS 1.0 → 0.30`、随机倍数 `0.78–1.30 → 0.70–1.25`（下落 0.21–0.375s）；初速度 `v0 = 0.20–2.00` 屏高/秒（`V0_MAX / V0_MIN = 10`，最大初速 10 倍；屏幕初速 112–1123px/s @720p）；`a = clamp(v0×fall_sec, 0.02, 0.92)`、加速指数 1.17–1.73 不变，抵达水面时刻仍严格 = `start_sec`。
19. **v0.6.10**：下落历时改由速度倍率决定——`speed = clamp(1 + 0.16·z, 0.6, 1.2)`（`z ~ N(0,1)` 由种子 Box–Muller 派生；`1` 为标准速度），`fall_sec = FALL_SECONDS(0.30) / speed`（0.25–0.50s，约 1123–2246px/s @720p）；同时下落雨滴 `> 3` 颗时随机挑一颗（按每滴固定随机键 `_rand_key(seed)` 取最大）定为 `0.6` 倍慢滴（0.50s 过屏）并按其新历时重算进度，保证 `seek` / 实时一致；初速度 v0 10 倍差异与加速指数随机保持。
20. **v0.6.11（当前）**：新增设置「雨滴速度」全局速度乘数——`SettingsStore.drop_speed`（`DROP_SPEED_MIN 0.25` / `DROP_SPEED_MAX 3.0` / 默认 `1.0`，写盘 `visual/drop_speed`），setter 广播 `EventBus.drop_speed_changed(mult)`；`WaterfallVisualizer._speed_scale()` 读取并**仅乘在各滴最终速度结果上**：最终历时 `fall_sec = FALL_SECONDS / (速度倍率 × 乘数)`（强制 0.6 倍慢滴同样乘乘数，即 0.6 × 乘数），`_speed_factor()` / `v0` / `curve` 等随机参数公式不引入该变量；设置面板新增「雨滴速度」滑块行（0.25–3.0，步进 0.05，标签 `×1.00`），拖动即时重排当前雨滴并持久化；抵达水面时刻仍严格 = `start_sec`。
21. **v0.7（规划）**：五线谱记谱规则补全（调号 / 小节线 / 8va 与 15ma 记号 / 符杠与连线 / 休止符）、背景素材可替换、视频导出纳入背景与信息层。
22. **v1.0（规划）**：导出 Windows 可执行文件，制作安装程式。

## 七、当前限制（如实记录）

1. 五线谱为自研实现，覆盖常用音域与时值（全 / 二分 / 四分 / 八分）与播放同步高亮；跨谱表分配、加线密集、临时升降号与复杂节奏组合等极端记谱场景未覆盖；谱号以字母 G / F 近似，未使用音乐字体。自动分页采用「发音组等间距」排布（非严格时长比例），同页相邻发音组间距不小于 44px，单页最多组数按窗口宽度自动计算；和弦（同组音符）纵向叠放于同一 x。
2. 雨滴即音符（无环境雨 / 无下落白点）：每帧最多同时绘 32 条雨滴（两遍收集：先下落中的，再已落水后留存渐隐的；超出按曲目顺序截断）。每颗音符 = 雨滴头 + 尾随小水珠串（跨度 = `duration_sec × 130px`，限 16–300px，对应音符时值）：头半径 `(5.4 + 3.2 × 力度) × 0.78–1.22`（4.4–10.4px）、宽扁 `0.80–1.22r` / 纵长 `0.95–1.50r`（平方偏斜）、倾斜 `±0.36rad`；由种子派生 7 个独立随机量（宽扁 / 纵长 / 透镜偏移 / 形状相位 / 折射强度 / 亮度 / 倾斜）。**头部两种样式**（设置 → 雨滴样式，uniform `drop_style`）：`0 泪滴亮珠`（保留 v0.6.4 样式：泪滴形朝上收窄，暗边轻 `0.50→1.0`、内侧聚光 `1.16`、暖色底部焦散、外圈柔光晕、轻微色散 `0.005`）；`1 原视频复刻（仿真透镜，默认）`（不规则圆润水珠：低阶谐波轮廓扰动、轻微上收下坠；球形透镜以珠心点对称倒立采样，`lens 1.9–2.55×` 随边缘场曲 ×1.42，珠内对比 ×1.08 / 饱和 ×1.18，R / B 通道色散偏移 `0.11r×(0.30+d²)`，外缘亮白环 + 右下暗边、暖色焦散、宽暖柔光晕）。尾随小水珠：由路径格 hash 固定留在玻璃上，决定位置 / 大小 `0.19–0.40r` / 扁长 / 约 14% 缺珠 / 横向抖动 `±0.48r`；头经过后出现，尾端 30% 渐隐，音符落水（`start_sec`）后头消失、小水珠按 `BEAD_LINGER = 1.1s` 渐隐（`extra.z` 存淡出因子）；落水后的留存状态仅保留 1.1s。玻璃上另有静止自然水珠（网格 hash：约 42% 格子，半径 0.9–4.8px，随机扁长 / 倾斜 / 亮度 / 折射强度；已删除短水痕），不参与运动、不随曲目消失。水珠只折射背景图（不折射乐谱 / 水面 / 信息层，它们绘于雨滴之上），启用夹丝玻璃时折射采样改走 `wire_glass.gdshaderinc`；上述随机范围与强度为经验值，可在 `scripts/visualizers/waterfall_visualizer.gd` 与 `shaders/raindrop_notes.gdshader` 调整。所有雨滴落点都在水平水线（`WATER_RATIO = 0.78`）；**下落速度逐滴差异化**（v0.6.10，0.6–1.2 倍标准速度 + 10 倍初速差）：每滴速度倍率 `speed = clamp(1 + 0.16·z, 0.6, 1.2)`（`z ~ N(0, 1)` 由种子 Box–Muller 派生，`1` 为标准速度）、下落历时 `fall_sec = FALL_SECONDS(0.30) / (speed × 全局速度乘数)`（乘数 1.0 时 0.25–0.50s，约 1123–2246px/s @720p；全局速度乘数见设置「雨滴速度」，0.25–3.0 默认 1.0，仅乘在最终结果上）；同时下落雨滴 `> 3` 颗时随机挑一颗（每滴固定随机键 `_rand_key(seed) = fposmod(sin(seed·719.37+17.3)·24634.6345, 1)` 最大者）强制 `speed = 0.6`（最终 0.6 × 乘数）并按新历时重算进度，`seek` 与实时一致；初速度 `v0 = 0.20–2.00` 屏高/秒（`V0_MAX / V0_MIN = 10`，**最大初速为最小初速 10 倍**；屏幕初速 `v0 × WATER_RATIO ≈ 0.156–1.56` 屏高/s，@720p 约 112–1123px/s）、加速指数 `curve = FALL_CURVE(1.45) ± 0.28 = 1.17–1.73`；下落进度 `p = age / fall_sec`，初速占比 `a = clamp(v0 × fall_sec, 0.02, 0.92)`（最大 2.0×0.50=1.0 时截到 0.92），位置 `y = (a·p + (1−a)·p^curve) × WATER_RATIO`，提前 `fall_sec` 出现、抵达水面的时刻仍严格等于音符 `start_sec`（落水后小水珠留存渐隐窗口同步按 `fall_sec + BEAD_LINGER` 计算）；`light()` 光照：`pow(ndh,170)×5.2 + pow(ndh,30)×0.78 + pow(ndh,8)×0.15`、菲涅尔 ×0.38、漫射 ×0.16（样式 1 ×1.05）——全部来自引擎 2D 光照，高光色随一天时间变化。
3. 背景玻璃设置（毛玻璃 / 高斯模糊 / 背景暗化）：默认 35% / 35% / 15%，可在设置面板「画面 / 玻璃」调整；模糊为 3 环 × 8 向 25 次采样的高斯近似（每像素），100% 时半径约 21.6px（@720p 高度）+ 毛玻璃附带的雾化磨砂；毛玻璃 = 去饱和 + 雾白 + 细颗粒。背景图 `modulate`（0.90, 0.94, 0.98）以 `BG_TINT` 常量在雨滴 shader 中复现，换背景或改 modulate 时须同步 `shaders/raindrop_notes.gdshader` 的 `BG_TINT` 与 `scripts/visualizers/waterfall_visualizer.gd` 的 `BG_TEXTURE`。时间色调（`day_cycle.gdshaderinc`）：`day_p` 由 `SettingsStore.get_day_p(playhead, duration)` 统一解析——**自动模式** = 曲目时间 / 曲目总时长（无曲目为 0），**手动模式**（设置 → 时段）固定为所选时段 `day_p_manual`（五档：清晨 0.0 / 正午 0.22 / 午后金黄 0.50 / 黄昏 0.72 / 夜晚 0.95，接口可存任意 0–1），设置后经 `EventBus.day_cycle_changed` 立即刷新背景 / 雨滴 / 水面 / `SunLight`（并联动 `sun_light_changed` → 梦幻光效）；5 段平滑插值 晨(0)→午(0.22)→午后金黄(0.50)→黄昏(0.72)→夜(0.92+)，作用于背景整幅画面、雨滴折射 / 水色与水面；乐谱 / 信息层不参与着色。参考视频的逆光光斑、镜头光晕与实拍背景随时间的真实昼夜变化未实现（仅色调、光向与后处理梦幻光效近似）；时间进度用曲目总时长近似。玻璃材质另可选「夹丝压花磨砂玻璃」（见第 17 条），与上述毛玻璃 / 模糊 / 暗化为串联叠加关系。
4. 平视水面（`water_surface.gd` + `water_surface.gdshader`）：摄像机与水平面同高平行 —— 水线位于 78% 高，波场为 128×64 网格浅水波方程（`C2 = 0.30` + 恢复力 `RESTORE = 0.004` + 速度阻尼 `0.996`，固定边界），`note_triggered` 在音高 x 与落点深度 `NoteEvent.landing_depth` 注入冲量（v0.6.6 回调至 `IMPULSE_GAIN = 0.40`（v0.6.5 为 0.20、v0.6.4 为 0.55）、`IMPULSE_SIGMA = 1.5`）；轮廓按每个 x 取各深度 `max(h/z)`（近大远小，`sil_px = 17px` 投影（v0.6.5 为 13px、v0.6.4 为 18px），起伏可见），涟漪表现为沿水线左右扩散的起伏，而非圆环 / 椭圆。水线**是整条贯通的发光水线**（v0.6.6，不再是断续碎亮带）：亮芯高斯（半宽 `1.3–2.1px`）+ 柔光晕（`5–8px`）沿整条水线连续，亮度随该列波高 `wv` 明显起伏（波峰明亮、波谷变细变暗但不熄灭，`lum = 0.30 + 0.62·wv·(0.74+0.26·wob)`），沿线叠加宽缓明暗 `wob` 与细波动 `flick`，并叠少量单元 hash 波光碎点（`cell = 14px`，47% 保留）；线色随时段变化（白昼暖白 / 黄昏金 / 夜晚冷青白），避免高亮时段过曝成均匀死白线。水线下方 22%（节点上沿留到 70% 给波峰 / 水珠）为干净水下透视：背景 + 水色吸收 + 深度变暗，**不做水下扭曲、焦散网或其他水下花纹**（参照视频连续帧）；不读取屏幕纹理，避免与后处理层 `hint_screen_texture` 在兼容渲染器下冲突。落水水花不画水冠 / 水柱造型：落点短促碎亮（v0.6.6 为 0.42，原 0.55）+ 3 颗细小水珠轻弹起落，寿命 `SPLASH_LIFE = 0.34s`，最多 24 朵（`splashes` uniform）。反光带厚度 / 亮点密度 / 水下吸收 / 水珠尺寸为经验参数，可在 `water_surface.gdshader` 顶部 uniform 与 `water_surface.gd` 常量调整；背景采样经 `sample_bg()` 在夹丝玻璃启用时走 `wire_glass.gdshaderinc`。
5. 2D 光照：仅 `WaterfallArea` 雨滴层与 `WaterSurface` 水面层接受 `SunLight`（`PointLight2D`，`range_item_cull_mask = 2`；`DirectionalLight2D` 在 4.8 兼容渲染器下无视 cull mask 会照亮所有 UI，故改用画面外远处的 PointLight2D + 超大 `texture_scale`）；背景 / 乐谱 / 信息层不参与光照（背景色调由 `day_apply` 负责）。高光由 `light()` 计算（由 `LIGHT_POSITION - LIGHT_VERTEX` 得光向），光强随时段：晨 1.55 / 午 1.90 / 午后金黄 2.40 / 黄昏 1.50 / 夜 0.75，夜景高光偏蓝；v0.6.6 起水面 `light()` 不再对平坦法线直接归零，而是对水线附近 ±3.4px 整条水线叠加受光（`line_w = exp(-dl²/(2·3.4²))`，强度按波高遮罩 `0.30–1.00` 加权，遮罩由 fragment 写入 `NORMAL_MAP.y`），使整条水线随光源颜色 / 能量发光；高光指数 / 强度为经验参数，可在两个 shader 的 `light()` 调整。水面按需求只有水线 + 水体，没有额外的反射面 / 折射面网格。
6. 和弦识别为启发式近似：仅依据当前发声音符的音级集合与最低音匹配内置性质表（降号记法），不识别变化音和弦、转位低音与调性；无发声音符时保持上一和弦。
7. 音频音色统一使用预设索引 0（钢琴）；MIDI Program Change 未并入导入器，音色切换与鼓组通道未实现。
8. 音频合成在实时音频线程生成（SoundFontPlayer 依赖物理帧 60Hz 推流）；播放时音频与视觉共用 `note_triggered` 事件触发，同一帧对齐，但音画长期漂移未做补偿。
9. 视频导出音轨为实时录制（`record_song_to_wav` 以真实时间播放全曲并录 WAV），开启「混入音轨」时导出耗时增加约等于曲目时长；GIF 不混入音轨。
10. 离线视频导出当前仅渲染可视化器（瀑布雨滴）离屏画面，**未包含主场景的背景图、乐谱、水面线、信息叠加层**；完整画面导出列入 v0.6。
11. MIDI 解析器为大端读取；对多轨道 tempo 变化的时值换算采用全局 tempo 近似，非逐事件精确换算。
12. headless 无渲染环境以占位帧保证导出管线完整；后处理层依赖 `hint_screen_texture`，调色效果须 GUI 实机校准。
13. 打字机渐显与呼吸闪烁效果由叠加层全局时间（`_now`）驱动，编辑浮窗与设置面板打开期间仍会运动；拖拽命中以绘制包围盒为准，旋转 / 缩放变换未提供。
14. 背景自定义路径未在设置面板开放，当前仅支持替换默认图文件。
15. 导出模板与 Inno Setup 尚未安装，安装程式未制作。
16. 梦幻光效（`dream_glow.gdshader`，默认 65%，可在设置关闭）：全屏后处理，叠加于暗角 / 调色之后；泛光为 3 环 × 8 向亮部采样（阈值 0.64），体积光束为沿太阳屏幕方向 14 步径向亮部采样（阈值 0.66），加暖雾与随曲目时间缓慢流动的斜向光柱与柔焦反差；强度 = 设置值 × 时段包络（黄金时段 1.02 / 清晨 0.80 / 夜晚 0.44）。非真实体积光，未做遮挡 / 深度参与；阈值、增益与光柱频率为经验参数。
17. 夹丝压花磨砂玻璃（`wire_glass.gdshaderinc`，默认关闭，设置 → 玻璃材质选择「夹丝压花磨砂玻璃」后生效）：2D 近似复现《热门 Shader 解析 01｜夹丝磨砂玻璃》/ Ranim Frosted Wire Glass 的光学步骤——平滑 Voronoi 压花法线（44 / 74 格每画面高度双尺度 37° 旋转叠加、9 邻域指数平滑、有限差分）、压花位移折射（`0.013 × wg_emboss`）与 RGB 1.07 / 1.00 / 0.93 色散（三次背景采样）、丝网密度 `wg_density`（默认 28 格 / 高度，随法线弯折 `nxy × 1.15`，抗锯齿细线，遮光 22% + 银灰反射 44%）、压花磨砂雾度（凹坑更雾、凸包更清，`wg_frost × 0.50`）、双波瓣 GGX（roughness 0.30 / 0.125）+ Schlick 菲涅尔 + 次级天光、ACES 高光滚降；流体高光随曲目时间轻摆（「流光」）。**未实现**原参考的 3D 深度感知 4 级模糊金字塔（「近清远雾」依赖深度缓冲，2D 合成无深度，仅以设置面板的高斯模糊 + 压花雾度近似）；背景 / 雨滴 / 水面各自采样同一函数（背景全屏计算量大：每像素 3 次背景玻璃采样 + 压花 3 次有限差分 × 2 级 Voronoi，低端 GPU 可能掉帧；雨滴 / 水面仅在水体像素触发）。全部参数为经验值，可在设置面板 5 项滑块与 `wire_glass.gdshaderinc` 顶部 uniform 调整。

## 八、维护约定

1. 每轮完善均提交 Git commit，提交信息概述本轮变更。
2. 系统级待办、缺陷与发展方向统一记录于本文档第七节及迭代路线，不另散落文档（`REffectGuide.md` 为用户操作与效果语法指南，属独立文档）。
3. 场景之间只经 `EventBus` 通信；新增跨模块能力优先在注册中心或 `EventBus` 登记，避免节点间直接引用。
4. 设置持久化于 `user://settings.cfg`，不纳入版本控制。
5. 第三方着色器保留原始 MIT 许可与版权声明，不改写其授权条款。
6. `addons/soundfont/` 为本地源码构建的 GDExtension（DLL 已入库，`compatibility_minimum = 4.1`），三方许可见 `addons/soundfont/NOTICE`；音色库 `assets/soundfonts/giga_hq_gm.sf2` 为 CC 4.0，来源 `smpldsnds/soundfonts`。
