class_name OpenSourceLicensesScreen
extends CanvasLayer
## 여러 메뉴에서 열 수 있는 오픈소스 고지 화면. 닫으면 호출자의 입력 상태를 복원한다.

signal closed

var _scroll: ScrollContainer
var _close_button: Button
var _was_paused: bool
var _previous_mouse_mode: Input.MouseMode
var _previous_focus: Control


func _ready() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.75)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := UiKit.panel()
	panel.theme = UiKit.theme()
	add_child(panel)
	panel.anchor_left = 0.18
	panel.anchor_right = 0.82
	panel.anchor_top = 0.08
	panel.anchor_bottom = 0.92
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)
	content.add_child(UiKit.label("UI_OPEN_SOURCE_LICENSES", 26, UiKit.YELLOW))

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.focus_mode = Control.FOCUS_ALL
	content.add_child(_scroll)
	var entries := VBoxContainer.new()
	entries.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entries.add_theme_constant_override("separation", 14)
	_scroll.add_child(entries)
	for component: String in OpenSourceLicenseDB.ENTRIES:
		var path: String = OpenSourceLicenseDB.ENTRIES[component]
		var body := FileAccess.get_file_as_string(path)
		entries.add_child(UiKit.label(component, 20, UiKit.YELLOW))
		if body.is_empty():
			push_error("Missing open-source notice: %s" % path)
			entries.add_child(UiKit.label("UI_LICENSE_NOTICE_UNAVAILABLE"))
			continue
		var notice := UiKit.label(body)
		notice.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		entries.add_child(notice)

	_close_button = UiKit.button("UI_CLOSE_ESC", close)
	content.add_child(_close_button)


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


## 씬 트리에 추가한 뒤 연다. 스크롤은 처음부터 시작한다.
func open() -> void:
	if visible:
		return
	_was_paused = get_tree().paused
	_previous_mouse_mode = Input.mouse_mode
	_previous_focus = get_viewport().gui_get_focus_owner()
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_scroll.set_deferred("scroll_vertical", 0)
	_close_button.grab_focus()


## 화면을 닫고 호출자의 상태를 복원한다.
func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = _was_paused
	Input.mouse_mode = _previous_mouse_mode
	if is_instance_valid(_previous_focus) and _previous_focus.is_visible_in_tree():
		_previous_focus.grab_focus()
	closed.emit()
