# Raindrop — MIDI 雨滴可视化软件

## 一、项目定位

Raindrop 是一款桌面可视化软件，将 MIDI 文件转译为「瀑布流式音符落入水面」的动态画面：全屏沉浸式界面参考图一，背景整幅透出，顶部横贯大号双行五线谱，音符自顶部坠下，触水瞬间代表该音符演奏发生，水面细线泛起涟漪，底部时间 / 进度条与右侧和弦名实时更新，其余信息元素可自定义新增、删除、排序与拖拽定位。

技术选型为 Godot Engine 4.8（GDScript，GL Compatibility 渲染），目标产物为 Windows 可执行程序，并预留安装程式制作流程。

当前版本状态：**v0.6.4**。已实现全屏沉浸式界面、隐藏式下滑顶栏、可关闭设置面板、钢琴键显示开关、动态信息元素系统（新增 / 删除 / 图层顺序 / 拖拽定位 / 图片 / 符号 / 效果）、实时和弦识别、五线谱自动分页（单页显示、播放自动翻页）；**雨效 / 水面 / 光照为 v0.6.4 版（平视水面 + 原视频亮滴风格雨滴 + 加强 2D 光照）**：雨滴即音符（每颗音符 = 沿玻璃下流的水迹长条（长度 = 音符时值）+ 前端泪滴形水珠头，抵水面整条消失；无环境雨 / 无下落白点；每滴由种子派生多重随机小参数：头大小 / 宽扁 / 纵长 / 倾斜、水迹宽窄 / 摆动 / 透明度和 / 亮度 / 折射强度 / 残珠有无与位置，参照原视频亮滴风格——主体通透偏亮、暗边轻、暖色高光、外圈柔光，水迹为细而半透明的流水痕带 1–2 颗随机残珠），玻璃上有静止的自然水痕小点；**摄像机与水平面平行（与水面同高的 eye-level 平视，不是俯视也不是仰视）**：水平面退化到视线高度的一条水平水线，水面波场（128×64 浅水波方程：波动 + 恢复力 + 阻尼，冲量由音符落点注入）以 `h/z` 投影为水线小幅起伏（波峰高出水线、波谷沉到线下，涟漪沿水线左右扩散而非圆环 / 椭圆）；水线不是描线，而是水面掠射反光的断续碎亮光带（镜像背景 + 不规则明灭亮点）；水线以下为干净的水下透视（背景 + 水色吸收 + 深度变暗，无扭曲 / 无焦散 / 无水下花纹）；落水处只在落点出现短促的几颗细小水珠与碎亮（不画水冠 / 水柱造型）；采用 Godot 真实 **2D 光照管线**（场景 `SunLight` 仅照第 2 层 → 雨滴 / 水面 shader 写 `NORMAL_MAP` 并在 `light()` 中算镜面高光 / 菲涅尔 / 漫射，光照方向、颜色、能量随一天时间变化）；时间色调（晨→午→午后金黄→黄昏→夜）、激活音符青色高亮与柔光；画面 / 玻璃设置（毛玻璃 / 高斯模糊 / 背景暗化，默认 35% / 35% / 15%）；沿用 MIDI 导入、视频导出双模式（可选混入音轨）、播放时钟、乐谱双模式、后处理调色与 SoundFont 音频播放。安装程式尚未实现，列于第七节。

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
├── REffectGuide.md            信息元素编辑操作与效果参数串语法指南
├── scenes/
│   ├── main.tscn               主场景：全屏叠加式装配、隐藏式顶栏、弹层
│   ├── score_panel.tscn        顶部透明乐谱叠加层（五线谱 / 钢琴卷帘双模式）
│   ├── waterfall_area.tscn     全屏瀑布音符承载区（透明）
│   ├── water_surface.tscn      水面叠加层：平视水线（波高轮廓起伏 + 水面反光）+ 水下透视与落水小水珠
│   ├── info_overlay.tscn       信息叠加层：真实时间 / 进度 / 和弦 + 自定义元素
│   ├── element_editor.tscn     元素编辑浮窗（元素管理 + 详情）
│   ├── piano_keys.tscn         底部钢琴键区（默认关闭，可在设置开启）
│   ├── settings_panel.tscn     设置面板（可关闭：关闭键 / 点暗区 / ESC）
│   ├── export_dialog.tscn      视频导出对话框
│   ├── postprocess_layer.tscn  全屏后处理层（暗角 + 调色）
│   └── visualizers/
│       └── waterfall_visualizer.tscn   雨滴可视化形式（音符 → 雨滴）
├── scripts/
│   ├── main.gd                 主控制器：装配、导入、播放时钟、顶栏显隐、弹层调度
│   ├── core/
│   │   ├── event_bus.gd        全局信号总线（autoload）
│   │   ├── settings_store.gd   设置存储中心（autoload）：基础设置 + 信息元素动态列表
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
│   │   └── waterfall_visualizer.gd
│   └── scenes/
│       ├── score_panel.gd
│       ├── waterfall_area.gd
│       ├── water_surface.gd
│       ├── info_overlay.gd
│       ├── element_editor.gd
│       ├── piano_keys.gd
│       ├── settings_panel.gd
│       ├── export_dialog.gd
│       ├── background_layer.gd  背景层控制（玻璃参数 + 时间色调 day_p，按曲目进度注入）
│       ├── sun_light.gd        场景太阳光（PointLight2D 置画面外远处，light_mask 第 2 层；随 day_p 调方位 / 光色 / 光强）
│       └── postprocess_layer.gd
├── shaders/
│   ├── glass_bg.gdshaderinc   背景玻璃处理公共 include（COVER 映射 + 高斯模糊 + 毛玻璃 + 暗化）
│   ├── day_cycle.gdshaderinc  时间色调公共 include（晨→午→午后金黄→黄昏→夜的 tint / 饱和 / 亮度 / 受光水色）
│   ├── background_glass.gdshader 背景层 shader（引用 glass_bg + day_cycle）
│   ├── raindrop_notes.gdshader 玻璃雨滴 shader（音符 = 水迹长条 + 泪滴水珠头 + 残珠；每滴多重随机小参数；静止自然水痕（随机扁长 / 倾斜 / 亮度）；折射 + 色散 + 暗边 / 焦散 + 外圈柔光 + NORMAL_MAP / light() 加强 2D 光照）
│   ├── water_surface.gdshader 水面 shader（平视水线轮廓 h/z、水线碎亮反光（非描线）、干净水下透视、落水细小水珠；NORMAL_MAP / light() 2D 光照）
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

主场景 `main.tscn` 采用全屏叠加式装配（替代旧的纵向四区 VBox）：`Background` 满铺背景 → `WaterfallArea` 全屏透明瀑布 → `ScorePanel` 顶部透明乐谱（占高 44%）→ `WaterSurface` 全屏水面叠加（细线位于高度 78%）→ `PianoKeys` 锚定底部（默认隐藏）→ `InfoOverlay` 全屏信息叠加 → `PostProcessLayer` 后处理 → `TopBar` 隐藏式顶栏 → 弹层（`SettingsPanel` / `ExportDialog` / `ElementEditor`）。各区仅经信号总线通信，互不直接持有引用。

| 场景 | 职责 | 输入信号 | 输出信号 |
| --- | --- | --- | --- |
| `main.tscn` | 顶层装配、文件选择、导入调度、播放时钟、顶栏下滑 / 上滑与固定、弹层调度 | `song_loaded` / `export_progress` / `export_finished` / `element_editor_requested` / `layout_edit_mode_changed` / `piano_keys_visible_changed` | `import_requested` / `visualizer_changed` / `playback_tick` / `note_triggered` |
| `score_panel.tscn` | 顶部透明乐谱（大号双行五线谱 / 钢琴卷帘），按发音组自动分页（单页显示、播放翻页、页码提示）、当前音符高亮 | `song_loaded` / `playback_tick` / `score_mode_changed` | — |
| `waterfall_area.tscn` | 全屏承载可视化形式场景，动态安装与切换 | `song_loaded` / `visualizer_changed` | — |
| `water_surface.tscn` | 平视水面叠加层（摄像机与水平面平行，水线在 78% 高）：128×64 浅水波场模拟；水线轮廓 = 各深度 `h/z` 最大值（小幅起伏，涟漪沿水线扩散）；水线为水面掠射反光（镜像背景碎亮带 + 不规则闪烁亮点，非描线）；水下为干净透视（背景 + 水色吸收 + 深度变暗，无扭曲 / 无焦散）；落水处短促细小水珠 + 碎亮（`NORMAL_MAP` + `light()` 2D 光照高光） | `note_triggered` / `song_loaded` / `playback_tick` / `glass_settings_changed` | — |
| `info_overlay.tscn` | 真实时间 / 进度条 / 实时和弦名；按图层绘制自定义元素并实现白名单效果；拖拽定位 | `song_loaded` / `playback_tick` / `info_elements_changed` / `layout_edit_mode_changed` | `layout_edit_mode_changed` |
| `element_editor.tscn` | 元素管理浮窗：新增（空 / 模板）、删除、上下移层、启用、详情（图片 / 符号 / 文字 / 坐标 / 效果） | `info_elements_changed` / `layout_edit_mode_changed` | `element_editor_requested` / `layout_edit_mode_changed` |
| `piano_keys.tscn` | 程序化白键 / 黑键，按音域重建，触键高亮与渐隐尾光（默认关闭） | `note_triggered` / `pitch_range_changed` / `piano_keys_visible_changed` | — |
| `postprocess_layer.tscn` | 全屏暗角 + 对比 / 饱和调色，强度可调 | `postprocess_changed` | — |
| `settings_panel.tscn` | 分辨率、显示模式、音域、乐谱模式、调色强度、画面 / 玻璃（毛玻璃 / 高斯模糊 / 背景暗化）、钢琴键显示、音频开关与音量；信息元素入口 | `info_elements_changed` | 经 `SettingsStore` 持久化并广播（含 `glass_settings_changed`）；`element_editor_requested` |
| `export_dialog.tscn` | 视频导出参数收集（含「混入音轨」开关）与进度显示 | `export_progress` / `export_finished` | `export_started` |
| `waterfall_visualizer.tscn` | 玻璃雨滴层（雨滴即音符，无环境雨）：每音符 = 沿玻璃下流的细水迹长条（长度 = 时值）+ 泪滴水珠头 + 沿线 1–2 颗残珠，每滴带多重随机小参数（头大小 / 扁长 / 倾斜 / 水迹宽窄摆动透明度 / 亮度折射 / 残珠）；参考原视频亮滴风格（通透偏亮、暖高光、柔光晕）；折射背景 + 色散 + NORMAL_MAP / `light()` 加强 2D 光照；另绘静止自然水痕（随机扁长 / 倾斜）；所有雨滴落点都在水平水线（78% 高），抵达即整条消失；按音高对齐，支持 `seek(time)` | `playback_tick` / `glass_settings_changed` | — |
| `main.tscn` 的 `SunLight` | `PointLight2D` 置于画面外远处近似太阳平行光（`range_item_cull_mask = 2`，因 DirectionalLight2D 在 Godot 4.8 兼容渲染器下无视 cull mask），`sun_light.gd` 按 `day_p` 调整方位 / 颜色 / 能量，为雨滴与水面提供引擎 2D 光照 | `song_loaded` / `playback_tick` | — |

数据流：`main` 读取文件 → `ImportRegistry` 选择导入器 → 导入器产出 `SongData` → `EventBus.song_loaded` 广播 → 乐谱区绘制、瀑布区加载可视化并注入数据、信息层重置和弦 / 时间、背景 / 水滴 / 水面重置时间色调进度。播放时 `main` 按帧推进 `playback_tick`，并对越过 `start_sec` 的音符发 `note_triggered` → 雨滴抵达水面消失、水面在落点注册涟漪、琴键高亮、音频发声；`playback_tick` 同时按 `time / duration` 注入 `day_p` 到背景、水滴与水面（晨→夜色调）。导出流：`export_dialog` 收集参数 → `EventBus.export_started` → `VideoRenderer` 逐帧渲染或捕获 → `FFmpegEncoder` 编码 → `EventBus.export_finished`。

信息元素流：`settings_panel`「编辑元素设置…」→ `EventBus.element_editor_requested` → `main` 关闭设置并打开 `ElementEditor` → 编辑操作经 `SettingsStore` 动态数组方法写盘并广播 `EventBus.info_elements_changed` → `InfoOverlay` 重绘、设置面板更新计数。点「拖拽定位」→ `ElementEditor` 隐藏并广播 `layout_edit_mode_changed(true)` → `InfoOverlay` 进入拖拽模式，结束后广播 `false`，编辑器自动重新显示。

玻璃设置流：`settings_panel` 三个滑块 → `SettingsStore.set_glass_frost / set_glass_blur / set_bg_darken` 写盘并广播 `EventBus.glass_settings_changed` → `Background`（`background_layer.gd`）更新 `background_glass.gdshader` 的 `frosted / blur / darken`，同时 `WaterfallVisualizer` 更新水珠 shader 的 `bg_frost / bg_blur / bg_darken`，使水珠折射采样与背景层使用同一套处理（共用 `glass_bg.gdshaderinc`）。

音频链路：`AudioPlayer`（autoload）订阅 `note_triggered` / `playback_toggled` / `song_loaded` 与音频设置信号，驱动其子节点 `SoundFontPlayer`（soundfont-godot GDExtension）即时合成音符；音色库由 `.sf2` 原始字节经 `SoundFont.set_data()` 注入。视频导出时，`VideoRenderer` 先经 `AudioPlayer.record_song_to_wav()` 以独立总线 `RainExport` 实时录制音轨 WAV，再交给 ffmpeg 混入；GIF 不混音轨。

音高对齐约定：音符 `start_sec` 即触水 / 演奏时刻；瀑布雨滴提前 `FALL_SECONDS` 出现并持续下落，于 `start_sec` 触水。落点 X 与琴键共用 `NoteEvent.normalized_key_x()` 映射。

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

后处理层的暗角与调色基于 xpl-godot 的 `vignette.gdshader` 与 `color_adjust.gdshader`（MIT），存放于 `shaders/third_party/xpl/`，版权与许可见同目录 `LICENSE`。修改或替换时须保留 MIT 版权声明。水面为自研 `water_surface.gdshader`（平视水线轮廓 + 反射带 + 水下水体 / 焦散 + 水冠水花，与 `water_surface.gd` 的浅水波场模拟配套）；时间色调为自研 `day_cycle.gdshaderinc`（背景 / 水滴 / 水面共用）；雨滴为自研 `raindrop_notes.gdshader`（NORMAL_MAP + `light()` 接入 Godot 2D 光照）。

### 5.6 2D 光照（真实引擎光照管线）

1. `scenes/main.tscn` 增加 `SunLight`（`PointLight2D`，置于画面外远处 + 超大 `texture_scale` 形成均匀方向光；`range_item_cull_mask = 2` 只照第 2 层；实测 Godot 4.8 兼容渲染器下 `DirectionalLight2D` 无视 cull mask 会照亮全部 UI，故不用它），脚本 `scripts/scenes/sun_light.gd` 按 `day_p` 调整方位 / 颜色 / 能量（晨右上 → 正午上方 → 午后左上金黄 → 黄昏左侧 → 夜晚冷蓝弱光）。
2. 雨滴层（`waterfall_visualizer.gd` 根节点）与水面层（`water_surface.gd` 的 `_body`）设 `light_mask = 2`，只接受这盏灯；其余 UI / 背景层（默认 `light_mask = 1`）不受影响。
3. 两个 shader 在 `fragment()` 中把表面法线写入 `NORMAL_MAP`（水珠球面 / 水迹柱面 / 静止水痕 / 水线波面坡度；无水体处为平面法线），在 `light()` 中用引擎传入的 `NORMAL / LIGHT_POSITION / LIGHT_VERTEX / LIGHT_COLOR / LIGHT_ENERGY` 计算镜面高光与菲涅尔边缘光（光源在画面外，由 `LIGHT_POSITION - LIGHT_VERTEX` 得到屏幕空间指向光源的方向）；高光位置随光源方向真实变化、颜色随一天时间变化，无写死高光。

### 5.7 替换音色库

默认音色库为 `assets/soundfonts/giga_hq_gm.sf2`，路径常量见 `scripts/core/audio_player.gd` 的 `SF2_PATH`。支持 `.sf2/.sf3/.sfo`（插件原生支持）。当前发声统一使用预设索引 0（钢琴）；若需按 MIDI 通道 / 音色变更，在 `AudioPlayer` 内调用 `channel_set_presetindex` / `channel_set_presetnumber` 扩展即可，场景层无需改动。

### 5.8 新增信息元素模板 / 符号 / 效果

1. 模板与默认列表在 `scripts/core/info_elements.gd` 的 `templates()` 中登记，改后新装或点「恢复默认」生效；已保存配置不会被覆盖。
2. 内置矢量符号在 `scripts/scenes/info_overlay.gd` 的 `_draw_symbol()` 中增加分支，并在 `InfoElements.SYMBOLS` 追加名称。
3. 效果参数键在 `info_overlay.gd` 的 `_parse_effect()` 与 `_draw_text_with_effect()` 中扩展；界面预设登记在 `InfoElements.EFFECT_PRESETS`。操作与键值说明同步写入 `REffectGuide.md`。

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
12. **v0.6.3（当前）**：对照参考视频连续帧收口水线观感——不再描白线：水线改为水面掠射反光（镜像背景碎亮带 + 不规则明灭亮点）；去掉水下扭曲 / 焦散网 / 水下花纹，只留干净水下透视；水花去掉水冠 / 水柱造型，改为落点短促细小水珠 + 碎亮；水线起伏幅度调小（`sil_px = 18px`）。
13. **v0.7（规划）**：五线谱记谱规则补全（调号 / 小节线 / 8va 与 15ma 记号 / 符杠与连线 / 休止符）、背景素材可替换、视频导出纳入背景与信息层。
14. **v1.0（规划）**：导出 Windows 可执行文件，制作安装程式。

## 七、当前限制（如实记录）

1. 五线谱为自研实现，覆盖常用音域与时值（全 / 二分 / 四分 / 八分）与播放同步高亮；跨谱表分配、加线密集、临时升降号与复杂节奏组合等极端记谱场景未覆盖；谱号以字母 G / F 近似，未使用音乐字体。自动分页采用「发音组等间距」排布（非严格时长比例），同页相邻发音组间距不小于 44px，单页最多组数按窗口宽度自动计算；和弦（同组音符）纵向叠放于同一 x。
2. 雨滴即音符（无环境雨 / 无下落白点）：每帧最多同时绘 32 条音符水迹（超过按曲目顺序截断）。每滴由种子派生多重随机小参数：头半径 `(5.4 + 3.2 × 力度) × 0.78–1.22`（4.4–10.4px）、头宽扁 `0.80–1.22r` / 纵长 `0.95–1.50r`（平方偏斜）、泪滴形（朝水迹方向收窄）、倾斜 `±0.36rad`；水迹长度 `duration_sec × 130px × 0.74–1.24`（限 16–300px）、半宽 `0.30–0.54r` 向上收细到 52%、双频摆动、宽度波动、尾端圆角、透明度与渐隐随滴变化；沿途 1–2 颗随机残珠（约 30% 无第一颗）；折射强度 `amp 0.26–0.52`、亮度 `× 0.84–1.26`。着色参照原视频亮滴风格：暗边轻（`0.50→1.0`）、内侧聚光 `1.16`、暖色底部焦散亮弧、外圈柔光晕、轻微色散（`0.005`，水迹条几乎无色边）；`light()` 光照加强（`pow(ndh,130)×5.2 + pow(ndh,26)×0.82 + pow(ndh,8)×0.13`、菲涅尔 ×0.50、漫射 ×0.16）——仍全部来自引擎 2D 光照，高光色随一天时间变化。所有雨滴都落在水平水线（`WATER_RATIO = 0.78`），头部在 `start_sec` 抵达水线时整条消失，同时水面触发水花；下落 `FALL_SECONDS = 1.8s`、`FALL_CURVE = 1.45`。玻璃上另有静止自然水痕（网格 hash：约 42% 格子有水珠，半径 0.9–4.8px，随机扁长 / 倾斜 / 亮度 / 折射强度，约 32% 带随机短水痕），不参与运动、不随曲目消失。水珠只折射背景图（不折射乐谱 / 水面 / 信息层，它们绘于雨滴之上）；上述随机范围与强度为经验值，可在 `scripts/visualizers/waterfall_visualizer.gd` 与 `shaders/raindrop_notes.gdshader` 调整。
3. 背景玻璃设置（毛玻璃 / 高斯模糊 / 背景暗化）：默认 35% / 35% / 15%，可在设置面板「画面 / 玻璃」调整；模糊为 3 环 × 8 向 25 次采样的高斯近似（每像素），100% 时半径约 21.6px（@720p 高度）+ 毛玻璃附带的雾化磨砂；毛玻璃 = 去饱和 + 雾白 + 细颗粒。背景图 `modulate`（0.90, 0.94, 0.98）以 `BG_TINT` 常量在雨滴 shader 中复现，换背景或改 modulate 时须同步 `shaders/raindrop_notes.gdshader` 的 `BG_TINT` 与 `scripts/visualizers/waterfall_visualizer.gd` 的 `BG_TEXTURE`。时间色调（`day_cycle.gdshaderinc`）：`day_p = 曲目时间 / 曲目总时长`（无曲目为 0），5 段平滑插值 晨(0)→午(0.22)→午后金黄(0.50)→黄昏(0.72)→夜(0.92+)，作用于背景整幅画面、雨滴折射 / 水色与水面；乐谱 / 信息层不参与着色。参考视频的逆光光斑、镜头光晕与实拍背景随时间的真实昼夜变化未实现（仅色调与光向插值）；时间进度用曲目总时长近似。
4. 平视水面（`water_surface.gd` + `water_surface.gdshader`）：摄像机与水平面同高平行 —— 水线位于 78% 高，波场为 128×64 网格浅水波方程（`C2 = 0.30` + 恢复力 `RESTORE = 0.004` + 速度阻尼 `0.996`，固定边界），`note_triggered` 在音高 x 与落点深度 `NoteEvent.landing_depth` 注入冲量；轮廓按每个 x 取各深度 `max(h/z)`（近大远小，`sil_px = 18px` 投影，小幅起伏），涟漪表现为沿水线左右扩散的起伏，而非圆环 / 椭圆。水线**不是描线**：是水面掠射反光——镜像采样水线上方背景的碎亮光带（厚度约 ±3px、随波高峰略厚）+ 单元 hash 不规则分布、随机明灭的细小亮点（`cell = 14px`）。水线下方 22%（节点上沿留到 70% 给波峰 / 水珠）为干净水下透视：背景 + 水色吸收 + 深度变暗，**不做水下扭曲、焦散网或其他水下花纹**（参照视频连续帧）；不读取屏幕纹理，避免与后处理层 `hint_screen_texture` 在兼容渲染器下冲突。落水水花不画水冠 / 水柱造型：落点短促碎亮 + 3 颗细小水珠轻弹起落，寿命 `SPLASH_LIFE = 0.34s`，最多 24 朵（`splashes` uniform）。反光带厚度 / 亮点密度 / 水下吸收 / 水珠尺寸为经验参数，可在 `water_surface.gdshader` 顶部 uniform 与 `water_surface.gd` 常量调整。
5. 2D 光照：仅 `WaterfallArea` 雨滴层与 `WaterSurface` 水面层接受 `SunLight`（`PointLight2D`，`range_item_cull_mask = 2`；`DirectionalLight2D` 在 4.8 兼容渲染器下无视 cull mask 会照亮所有 UI，故改用画面外远处的 PointLight2D + 超大 `texture_scale`）；背景 / 乐谱 / 信息层不参与光照（背景色调由 `day_apply` 负责）。高光由 `light()` 计算（由 `LIGHT_POSITION - LIGHT_VERTEX` 得光向），夜景能量降低、高光偏蓝；高光指数 / 强度为经验参数，可在两个 shader 的 `light()` 调整。水面按需求只有水线 + 水体，没有额外的反射面 / 折射面网格。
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

## 八、维护约定

1. 每轮完善均提交 Git commit，提交信息概述本轮变更。
2. 系统级待办、缺陷与发展方向统一记录于本文档第七节及迭代路线，不另散落文档（`REffectGuide.md` 为用户操作与效果语法指南，属独立文档）。
3. 场景之间只经 `EventBus` 通信；新增跨模块能力优先在注册中心或 `EventBus` 登记，避免节点间直接引用。
4. 设置持久化于 `user://settings.cfg`，不纳入版本控制。
5. 第三方着色器保留原始 MIT 许可与版权声明，不改写其授权条款。
6. `addons/soundfont/` 为本地源码构建的 GDExtension（DLL 已入库，`compatibility_minimum = 4.1`），三方许可见 `addons/soundfont/NOTICE`；音色库 `assets/soundfonts/giga_hq_gm.sf2` 为 CC 4.0，来源 `smpldsnds/soundfonts`。
