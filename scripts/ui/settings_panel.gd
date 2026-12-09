class_name SettingsPanel
extends PanelContainer
## 설정 화면 패널 (화면 모드, 해상도, 마우스 감도). 다른 메뉴에 그대로 끼워 쓸 수 있는 재사용 컴포넌트.
## [적용] 시 GameSettings 에 반영·저장·창에 적용. [뒤로] 시 back_requested 발신.

signal back_requested

var _mode_option: OptionButton
var _res_option: OptionButton
var _sens_slider: HSlider
var _sens_label: Label
var _note: Label
var _resolutions: Array[Vector2i] = []


func _ready() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.09, 0.95)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(18)
	add_theme_stylebox_override("panel", sb)
	custom_minimum_size = Vector2(420, 0)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	add_child(v)

	var title := UiKit.label(tr("UI_SETTINGS"), 26, Color(1, 0.85, 0.3))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)

	grid.add_child(UiKit.label(tr("UI_SETTINGS_WINDOW_MODE"), 16))
	_mode_option = OptionButton.new()
	_mode_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in GameSettings.MODE_KEYS.size():
		_mode_option.add_item(tr(GameSettings.MODE_KEYS[i]), i)
	_mode_option.item_selected.connect(func(_i: int) -> void: _update_enabled())
	grid.add_child(_mode_option)

	grid.add_child(UiKit.label(tr("UI_SETTINGS_RESOLUTION"), 16))
	_res_option = OptionButton.new()
	_res_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(_res_option)

	grid.add_child(UiKit.label(tr("UI_SETTINGS_SENSITIVITY"), 16))
	var sens_row := HBoxContainer.new()
	sens_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sens_row.add_theme_constant_override("separation", 10)
	_sens_slider = HSlider.new()
	_sens_slider.min_value = GameSettings.SENSITIVITY_MIN
	_sens_slider.max_value = GameSettings.SENSITIVITY_MAX
	_sens_slider.step = GameSettings.SENSITIVITY_STEP
	_sens_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sens_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var track := StyleBoxFlat.new()  # 기본 트랙은 어두운 패널 위에서 거의 안 보임
	track.bg_color = Color(0.3, 0.32, 0.36)
	track.set_corner_radius_all(3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	_sens_slider.add_theme_stylebox_override("slider", track)
	_sens_slider.value_changed.connect(_on_sens_changed)
	sens_row.add_child(_sens_slider)
	_sens_label = UiKit.label("", 16)
	_sens_label.custom_minimum_size.x = 56
	_sens_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sens_row.add_child(_sens_label)
	grid.add_child(sens_row)

	_note = UiKit.label("", 13, Color(0.7, 0.7, 0.7))
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_note)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	v.add_child(buttons)
	var apply_btn := UiKit.button(tr("UI_SETTINGS_APPLY"), _on_apply)
	apply_btn.custom_minimum_size = Vector2(140, 40)
	buttons.add_child(apply_btn)
	var back_btn := UiKit.button(tr("UI_SETTINGS_BACK"), func() -> void: back_requested.emit())
	back_btn.custom_minimum_size = Vector2(140, 40)
	buttons.add_child(back_btn)


## 표시 직전 호출: 현재 GameSettings 값으로 위젯 동기화
func sync_from_settings() -> void:
	_mode_option.select(GameSettings.window_mode)
	_resolutions = GameSettings.available_resolutions()
	_res_option.clear()
	var selected := 0
	for i in _resolutions.size():
		var r := _resolutions[i]
		_res_option.add_item("%d × %d" % [r.x, r.y], i)
		if r == GameSettings.resolution:
			selected = i
	_res_option.select(selected)
	_sens_slider.value = GameSettings.mouse_sensitivity
	_on_sens_changed(_sens_slider.value)
	_update_enabled()
	_mode_option.grab_focus()


func _update_enabled() -> void:
	var fullscreen := _mode_option.selected == GameSettings.MODE_FULLSCREEN
	_res_option.disabled = fullscreen
	var lines: PackedStringArray = []
	if fullscreen:
		lines.append(tr("UI_SETTINGS_FULLSCREEN_NOTE"))
	if Engine.is_embedded_in_editor():
		lines.append(tr("UI_SETTINGS_EMBEDDED_NOTE"))
	_note.text = "\n".join(lines)


func _on_apply() -> void:
	GameSettings.window_mode = _mode_option.selected
	if _res_option.selected >= 0 and _res_option.selected < _resolutions.size():
		GameSettings.resolution = _resolutions[_res_option.selected]
	GameSettings.set_mouse_sensitivity(_sens_slider.value)
	GameSettings.save_settings()
	GameSettings.apply(get_window())


func _on_sens_changed(value: float) -> void:
	_sens_label.text = "%.2fx" % value
