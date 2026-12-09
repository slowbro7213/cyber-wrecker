class_name SettingsPanel
extends PanelContainer
## 설정 화면 패널. 탭: 게임플레이(언어, 마우스 감도) / 비디오(화면 모드, 해상도, 밝기) / 오디오(마스터 볼륨).
## 다른 메뉴에 그대로 끼워 쓸 수 있는 재사용 컴포넌트.
## 모든 항목은 바꾸는 즉시 반영·저장한다 ([적용] 버튼 없음). 반영할 때마다 EventBus.settings_applied 발신.
## [뒤로] 시 back_requested 발신.
## 고정 문구는 번역 키를 그대로 넣어 Godot 자동 번역에 맡긴다 (언어를 바꾸면 바로 바뀐다).

signal back_requested

const TAB_GAMEPLAY := 0
const TAB_VIDEO := 1
const TAB_AUDIO := 2

var _tabs: TabContainer
var _locale_option: OptionButton
var _sens_slider: HSlider
var _mode_option: OptionButton
var _res_option: OptionButton
var _brightness_slider: HSlider
var _volume_slider: HSlider
var _note: Label
var _resolutions: Array[Vector2i] = []
var _syncing := false   # sync_from_settings 중에는 위젯 신호로 설정을 바꾸지 않는다


func _ready() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.09, 0.95)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(18)
	add_theme_stylebox_override("panel", sb)
	custom_minimum_size = Vector2(520, 0)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	add_child(v)

	var title := UiKit.label("UI_SETTINGS", 26, Color(1, 0.85, 0.3))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)

	_tabs = TabContainer.new()
	_tabs.use_hidden_tabs_for_min_size = true   # 탭을 바꿔도 패널 크기가 그대로
	v.add_child(_tabs)
	_build_gameplay_tab()
	_build_video_tab()
	_build_audio_tab()

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	v.add_child(buttons)
	var back_btn := UiKit.button("UI_SETTINGS_BACK", func() -> void: back_requested.emit())
	back_btn.custom_minimum_size = Vector2(140, 40)
	buttons.add_child(back_btn)


## 표시 직전 호출: 현재 GameSettings 값으로 위젯 동기화
func sync_from_settings() -> void:
	_syncing = true
	_locale_option.select(maxi(GameSettings.LOCALES.find(GameSettings.locale), 0))
	_sens_slider.value = GameSettings.mouse_sensitivity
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
	_brightness_slider.value = GameSettings.brightness
	_volume_slider.value = GameSettings.master_volume
	_syncing = false
	_update_enabled()
	_tabs.current_tab = TAB_GAMEPLAY
	_locale_option.grab_focus()


## 탭 (테스트용)
func tabs() -> TabContainer:
	return _tabs


func _build_gameplay_tab() -> void:
	var grid := _add_tab("UI_SETTINGS_TAB_GAMEPLAY")
	_locale_option = OptionButton.new()
	for i in GameSettings.LOCALES.size():
		_locale_option.add_item(GameSettings.LOCALE_NAMES[GameSettings.LOCALES[i]], i)
	_locale_option.item_selected.connect(_on_locale_selected)
	_add_row(grid, "UI_SETTINGS_LANGUAGE", _locale_option)
	_sens_slider = _add_slider_row(grid, "UI_SETTINGS_SENSITIVITY", GameSettings.SENSITIVITY_MIN,
		GameSettings.SENSITIVITY_MAX, GameSettings.SENSITIVITY_STEP, "%.2fx", 1.0)
	_sens_slider.value_changed.connect(_on_sensitivity_changed)


func _build_video_tab() -> void:
	var grid := _add_tab("UI_SETTINGS_TAB_VIDEO")
	_mode_option = OptionButton.new()
	for i in GameSettings.MODE_KEYS.size():
		_mode_option.add_item(GameSettings.MODE_KEYS[i], i)
	_mode_option.item_selected.connect(_on_mode_selected)
	_add_row(grid, "UI_SETTINGS_WINDOW_MODE", _mode_option)
	_res_option = OptionButton.new()
	_res_option.item_selected.connect(_on_resolution_selected)
	_add_row(grid, "UI_SETTINGS_RESOLUTION", _res_option)
	_brightness_slider = _add_slider_row(grid, "UI_SETTINGS_BRIGHTNESS", GameSettings.BRIGHTNESS_MIN,
		GameSettings.BRIGHTNESS_MAX, GameSettings.BRIGHTNESS_STEP, "%.0f%%", 100.0)
	_brightness_slider.value_changed.connect(_on_brightness_changed)
	_note = UiKit.label("", 13, Color(0.7, 0.7, 0.7))
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	(grid.get_parent() as Control).add_child(_note)


func _build_audio_tab() -> void:
	var grid := _add_tab("UI_SETTINGS_TAB_AUDIO")
	_volume_slider = _add_slider_row(grid, "UI_SETTINGS_MASTER_VOLUME", 0.0, 1.0, GameSettings.VOLUME_STEP,
		"%.0f%%", 100.0)
	_volume_slider.value_changed.connect(_on_volume_changed)


## 탭 하나 (제목 = 번역 키, TabContainer 가 자동 번역). 항목은 2열 격자 (이름 | 위젯).
func _add_tab(title_key: String) -> GridContainer:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_child(page)
	margin.name = title_key
	_tabs.add_child(margin)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 10)
	page.add_child(grid)
	return grid


func _add_row(grid: GridContainer, label_key: String, widget: Control) -> void:
	grid.add_child(UiKit.label(label_key, 16))
	widget.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(widget)


## 슬라이더 + 값 표시 줄. 값 표시는 value × display_scale 을 value_format(실수 하나) 으로.
func _add_slider_row(grid: GridContainer, label_key: String, min_value: float, max_value: float, step: float,
		value_format: String, display_scale: float) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var slider := HSlider.new()
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var track := StyleBoxFlat.new()  # 기본 트랙은 어두운 패널 위에서 거의 안 보임
	track.bg_color = Color(0.3, 0.32, 0.36)
	track.set_corner_radius_all(3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	slider.add_theme_stylebox_override("slider", track)
	row.add_child(slider)
	var value_label := UiKit.label("", 16)
	value_label.custom_minimum_size.x = 56
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)
	var show_value := func(x: float) -> void:
		value_label.text = value_format % (x * display_scale)
	slider.value_changed.connect(show_value)
	show_value.call(slider.value)
	_add_row(grid, label_key, row)
	return slider


func _update_enabled() -> void:
	var fullscreen := _mode_option.selected == GameSettings.MODE_FULLSCREEN
	_res_option.disabled = fullscreen
	var lines: PackedStringArray = []
	if fullscreen:
		lines.append(tr("UI_SETTINGS_FULLSCREEN_NOTE"))
	if Engine.is_embedded_in_editor():
		lines.append(tr("UI_SETTINGS_EMBEDDED_NOTE"))
	_note.text = "\n".join(lines)
	_note.visible = not lines.is_empty()


func _on_locale_selected(index: int) -> void:
	if _syncing or index < 0 or index >= GameSettings.LOCALES.size():
		return
	GameSettings.set_locale(GameSettings.LOCALES[index])
	GameSettings.apply_locale()
	_update_enabled()   # 안내 문구는 tr() 로 만든 글이라 언어가 바뀌면 다시 만든다
	_commit()


func _on_sensitivity_changed(value: float) -> void:
	if _syncing:
		return
	GameSettings.set_mouse_sensitivity(value)
	_commit()


func _on_volume_changed(value: float) -> void:
	if _syncing:
		return
	GameSettings.set_master_volume(value)
	GameSettings.apply_audio()
	_commit()


func _on_mode_selected(index: int) -> void:
	_update_enabled()
	if _syncing:
		return
	GameSettings.window_mode = index
	_commit(true)


func _on_resolution_selected(index: int) -> void:
	if _syncing or index < 0 or index >= _resolutions.size():
		return
	GameSettings.resolution = _resolutions[index]
	_commit(true)


func _on_brightness_changed(value: float) -> void:
	if _syncing:
		return
	GameSettings.set_brightness(value)
	_commit()


## 바뀐 값 저장 → (화면 모드·해상도면) 창에 적용 → 밝기 등을 읽는 노드에 알림.
## 창 적용은 창을 가운데로 옮기므로 화면 모드·해상도를 바꿀 때만 한다.
func _commit(apply_window := false) -> void:
	GameSettings.save_settings()
	if apply_window:
		GameSettings.apply(get_window())
	EventBus.settings_applied.emit()
