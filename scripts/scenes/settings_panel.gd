extends Control

## 设置面板。经 SettingsStore 读写设置，变更即时生效并持久化。
## 关闭方式：右上角「关闭」按钮 / 点击面板外暗区 / ESC。
## 信息元素区为入口按钮，点击后经 EventBus.element_editor_requested 打开元素编辑浮窗。

@onready var _dim: ColorRect = $Dim
@onready var _close_button: Button = $Panel/Margin/VBox/HeaderRow/CloseButton
@onready var _scroll: ScrollContainer = $Panel/Margin/VBox/Scroll
@onready var _resolution_option: OptionButton = $Panel/Margin/VBox/Scroll/Content/ResolutionRow/ResolutionOption
@onready var _custom_width: SpinBox = $Panel/Margin/VBox/Scroll/Content/ResolutionRow/CustomWidth
@onready var _custom_height: SpinBox = $Panel/Margin/VBox/Scroll/Content/ResolutionRow/CustomHeight
@onready var _mode_option: OptionButton = $Panel/Margin/VBox/Scroll/Content/ModeRow/ModeOption
@onready var _pitch_low: SpinBox = $Panel/Margin/VBox/Scroll/Content/PitchRow/PitchLow
@onready var _pitch_high: SpinBox = $Panel/Margin/VBox/Scroll/Content/PitchRow/PitchHigh
@onready var _pitch_hint: Label = $Panel/Margin/VBox/Scroll/Content/PitchHint
@onready var _score_option: OptionButton = $Panel/Margin/VBox/Scroll/Content/ScoreRow/ScoreOption
@onready var _post_amount: HSlider = $Panel/Margin/VBox/Scroll/Content/PostRow/PostAmount
@onready var _frost_amount: HSlider = $Panel/Margin/VBox/Scroll/Content/FrostRow/FrostAmount
@onready var _frost_value: Label = $Panel/Margin/VBox/Scroll/Content/FrostRow/FrostValue
@onready var _blur_amount: HSlider = $Panel/Margin/VBox/Scroll/Content/BlurRow/BlurAmount
@onready var _blur_value: Label = $Panel/Margin/VBox/Scroll/Content/BlurRow/BlurValue
@onready var _darken_amount: HSlider = $Panel/Margin/VBox/Scroll/Content/DarkenRow/DarkenAmount
@onready var _darken_value: Label = $Panel/Margin/VBox/Scroll/Content/DarkenRow/DarkenValue
@onready var _piano_visible: CheckBox = $Panel/Margin/VBox/Scroll/Content/PianoRow/PianoVisible
@onready var _audio_enabled: CheckBox = $Panel/Margin/VBox/Scroll/Content/AudioRow/AudioEnabled
@onready var _audio_volume: HSlider = $Panel/Margin/VBox/Scroll/Content/AudioRow/AudioVolume
@onready var _edit_elements_button: Button = $Panel/Margin/VBox/Scroll/Content/InfoRow/EditElementsButton
@onready var _info_tally: Label = $Panel/Margin/VBox/Scroll/Content/InfoRow/InfoTally

const CUSTOM_INDEX_OFFSET := 0  ## 预设项之后的索引即为“自定义”。

var _loading := false

func _ready() -> void:
	_loading = true
	_setup_resolution_options()
	_setup_mode_options()
	_setup_pitch_spinboxes()
	_setup_score_options()
	_load_from_store()
	_loading = false
	_connect_signals()
	_refresh_pitch_hint()
	_refresh_info_tally()
	EventBus.info_elements_changed.connect(_refresh_info_tally)

func open() -> void:
	_loading = true
	_load_from_store()
	_loading = false
	_refresh_pitch_hint()
	_refresh_info_tally()
	visible = true

func close() -> void:
	visible = false

func _setup_resolution_options() -> void:
	_resolution_option.clear()
	for label in SettingsStore.get_resolution_preset_labels():
		_resolution_option.add_item(label)
	_resolution_option.add_item("自定义")
	_custom_width.min_value = 320
	_custom_width.max_value = 7680
	_custom_height.min_value = 240
	_custom_height.max_value = 4320

func _setup_mode_options() -> void:
	_mode_option.clear()
	for label in SettingsStore.get_display_mode_labels():
		_mode_option.add_item(label)

func _setup_pitch_spinboxes() -> void:
	for spin in [_pitch_low, _pitch_high]:
		spin.min_value = 0
		spin.max_value = 127
		spin.step = 1

func _setup_score_options() -> void:
	_score_option.clear()
	_score_option.add_item("五线谱")
	_score_option.add_item("钢琴卷帘")

func _load_from_store() -> void:
	var res: Vector2i = SettingsStore.resolution
	var labels := SettingsStore.get_resolution_preset_labels()
	var matched := -1
	for i in range(labels.size()):
		var parts := labels[i].split(" x ")
		if parts.size() == 2 and Vector2i(int(parts[0]), int(parts[1])) == res:
			matched = i
			break
	if matched >= 0:
		_resolution_option.select(matched)
	else:
		_resolution_option.select(labels.size())
	_custom_width.value = res.x
	_custom_height.value = res.y
	_mode_option.select(SettingsStore.display_mode as int)
	_pitch_low.value = SettingsStore.pitch_low
	_pitch_high.value = SettingsStore.pitch_high
	_score_option.select(SettingsStore.score_mode)
	_post_amount.value = SettingsStore.postprocess_amount
	_frost_amount.value = SettingsStore.glass_frost
	_blur_amount.value = SettingsStore.glass_blur
	_darken_amount.value = SettingsStore.bg_darken
	_refresh_glass_labels()
	_piano_visible.button_pressed = SettingsStore.piano_keys_visible
	_audio_enabled.button_pressed = SettingsStore.audio_enabled
	_audio_volume.value = SettingsStore.audio_volume

func _connect_signals() -> void:
	_resolution_option.item_selected.connect(_on_resolution_selected)
	_custom_width.value_changed.connect(_on_custom_size_changed)
	_custom_height.value_changed.connect(_on_custom_size_changed)
	_mode_option.item_selected.connect(_on_mode_selected)
	_pitch_low.value_changed.connect(_on_pitch_changed)
	_pitch_high.value_changed.connect(_on_pitch_changed)
	_score_option.item_selected.connect(_on_score_selected)
	_post_amount.value_changed.connect(_on_post_amount_changed)
	_frost_amount.value_changed.connect(_on_frost_changed)
	_blur_amount.value_changed.connect(_on_blur_changed)
	_darken_amount.value_changed.connect(_on_darken_changed)
	_piano_visible.toggled.connect(_on_piano_visible_toggled)
	_audio_enabled.toggled.connect(_on_audio_enabled_toggled)
	_audio_volume.value_changed.connect(_on_audio_volume_changed)
	_edit_elements_button.pressed.connect(_on_edit_elements_pressed)
	_close_button.pressed.connect(close)
	_dim.gui_input.connect(_on_dim_gui_input)

func _on_resolution_selected(_index: int) -> void:
	if _loading:
		return
	var labels := SettingsStore.get_resolution_preset_labels()
	var idx := _resolution_option.selected
	if idx >= 0 and idx < labels.size():
		var parts := labels[idx].split(" x ")
		if parts.size() == 2:
			var size := Vector2i(int(parts[0]), int(parts[1]))
			_custom_width.value = size.x
			_custom_height.value = size.y
			SettingsStore.set_resolution(size)

func _on_custom_size_changed(_value: float) -> void:
	if _loading:
		return
	# 自定义尺寸改变时，切换到“自定义”项并应用。
	var labels := SettingsStore.get_resolution_preset_labels()
	_resolution_option.select(labels.size())
	var size := Vector2i(int(_custom_width.value), int(_custom_height.value))
	SettingsStore.set_resolution(size)

func _on_mode_selected(index: int) -> void:
	if _loading:
		return
	SettingsStore.set_display_mode(index as SettingsStore.DisplayMode)

func _on_pitch_changed(_value: float) -> void:
	if _loading:
		return
	SettingsStore.set_pitch_range(int(_pitch_low.value), int(_pitch_high.value))
	_refresh_pitch_hint()

func _on_score_selected(index: int) -> void:
	if _loading:
		return
	SettingsStore.set_score_mode(index)

func _on_post_amount_changed(value: float) -> void:
	if _loading:
		return
	SettingsStore.set_postprocess_amount(value)

func _on_frost_changed(value: float) -> void:
	_refresh_glass_labels()
	if _loading:
		return
	SettingsStore.set_glass_frost(value)

func _on_blur_changed(value: float) -> void:
	_refresh_glass_labels()
	if _loading:
		return
	SettingsStore.set_glass_blur(value)

func _on_darken_changed(value: float) -> void:
	_refresh_glass_labels()
	if _loading:
		return
	SettingsStore.set_bg_darken(value)

func _refresh_glass_labels() -> void:
	_frost_value.text = "%d%%" % int(round(_frost_amount.value * 100.0))
	_blur_value.text = "%d%%" % int(round(_blur_amount.value * 100.0))
	_darken_value.text = "%d%%" % int(round(_darken_amount.value * 100.0))

func _on_piano_visible_toggled(pressed: bool) -> void:
	if _loading:
		return
	SettingsStore.set_piano_keys_visible(pressed)

func _on_audio_enabled_toggled(pressed: bool) -> void:
	if _loading:
		return
	SettingsStore.set_audio_enabled(pressed)

func _on_audio_volume_changed(value: float) -> void:
	if _loading:
		return
	SettingsStore.set_audio_volume(value)

func _on_edit_elements_pressed() -> void:
	close()
	EventBus.element_editor_requested.emit()

func _on_dim_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		close()

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

func _refresh_info_tally() -> void:
	_info_tally.text = "共 %d 项" % SettingsStore.info_elements.size()

func _refresh_pitch_hint() -> void:
	var lo := int(_pitch_low.value)
	var hi := int(_pitch_high.value)
	_pitch_hint.text = "白键数：%d　（音域仅决定琴键显示区间）" % _count_white_keys(lo, hi)

func _count_white_keys(lo: int, hi: int) -> int:
	var count := 0
	for pitch in range(lo, hi + 1):
		if not NoteEvent.is_black_key(pitch):
			count += 1
	return count
