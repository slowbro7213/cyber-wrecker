class_name PauseMenu
extends CanvasLayer
## ESC 일시정지 메뉴. 열려 있는 동안 SceneTree 전체 일시정지(에너지 소모·이동·공격 모두 정지).
## 화면은 어둡게 덮고 중앙 팝업으로 표시한다. [설정]은 같은 팝업 안에서 SettingsPanel 로 전환.
## [개발자 도구](디버그 빌드에서만)도 같은 팝업 안에서 DevToolsPanel 로 전환.
## 팝업 바깥(어둡게 덮인 게임 화면)을 좌/우클릭하면 메뉴를 닫고 게임으로 돌아간다 (설정 화면에서도 같음, 미적용 설정은 버림).

signal resumed
signal quit_requested

const LICENSES_SCREEN := preload("res://scenes/open_source_licenses_screen.tscn")

var _main_panel: PanelContainer
var _settings_panel: SettingsPanel
var _dev_panel: DevToolsPanel
var _resume_btn: Button
var _settings_btn: Button
var _licenses_btn: Button
var _dev_btn: Button
var _licenses_screen: OpenSourceLicensesScreen


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(_on_dim_gui_input)

	# 가운데 정렬 컨테이너는 클릭을 통과시켜 팝업 바깥 클릭이 dim 에 닿게 한다
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_main_panel = UiKit.panel()
	_main_panel.custom_minimum_size = Vector2(320, 0)
	_main_panel.mouse_filter = Control.MOUSE_FILTER_STOP   # 팝업 안 빈 곳 클릭은 닫지 않음
	center.add_child(_main_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_main_panel.add_child(v)

	var title := UiKit.label("UI_PAUSE_TITLE", 26, Color(1, 0.85, 0.3))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	_resume_btn = _menu_button("UI_PAUSE_RESUME", close)
	v.add_child(_resume_btn)
	_settings_btn = _menu_button("UI_SETTINGS", show_settings)
	v.add_child(_settings_btn)
	_licenses_btn = _menu_button("UI_OPEN_SOURCE_LICENSES", _show_licenses)
	v.add_child(_licenses_btn)
	if OS.is_debug_build():
		_dev_btn = _menu_button("UI_DEV_TITLE", show_dev_tools)
		v.add_child(_dev_btn)
	v.add_child(_menu_button("UI_PAUSE_QUIT", func() -> void: quit_requested.emit()))

	_settings_panel = SettingsPanel.new()
	_settings_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(_settings_panel)
	_settings_panel.back_requested.connect(show_main)
	_settings_panel.visible = false

	_dev_panel = DevToolsPanel.new()
	_dev_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(_dev_panel)
	_dev_panel.back_requested.connect(show_main)
	_dev_panel.visible = false

	_licenses_screen = LICENSES_SCREEN.instantiate() as OpenSourceLicensesScreen
	add_child(_licenses_screen)
	_licenses_screen.closed.connect(_on_licenses_screen_closed)

	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _licenses_screen.visible or not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if _settings_panel.visible or _dev_panel.visible:
		show_main()
	else:
		close()


func open() -> void:
	if visible:
		return
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	show_main()


func is_open() -> bool:
	return visible


func is_settings_open() -> bool:
	return visible and _settings_panel.visible


func close() -> void:
	if not visible:
		return
	_licenses_screen.close()
	visible = false
	get_tree().paused = false
	resumed.emit()


func show_settings() -> void:
	_main_panel.visible = false
	_settings_panel.visible = true
	_settings_panel.sync_from_settings()


func is_dev_tools_open() -> bool:
	return visible and _dev_panel.visible


## 개발자 도구 화면 (디버그 빌드에서만 버튼이 있다)
func show_dev_tools() -> void:
	_main_panel.visible = false
	_dev_panel.visible = true
	_dev_panel.focus_default()


func show_main() -> void:
	var back_to := _resume_btn
	if _settings_panel.visible:
		back_to = _settings_btn
	elif _dev_panel.visible and _dev_btn != null:
		back_to = _dev_btn
	_settings_panel.visible = false
	_dev_panel.visible = false
	_main_panel.visible = true
	back_to.grab_focus()


func _show_licenses() -> void:
	_main_panel.hide()
	_licenses_screen.open()


func _on_licenses_screen_closed() -> void:
	_main_panel.show()
	_licenses_btn.grab_focus()


## 팝업 바깥(dim) 좌/우클릭 → 이어하기
func _on_dim_gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
		get_viewport().set_input_as_handled()
		close()


static func _menu_button(text: String, on_pressed: Callable) -> Button:
	var b := UiKit.button(text, on_pressed)
	b.custom_minimum_size.y = 44
	return b
