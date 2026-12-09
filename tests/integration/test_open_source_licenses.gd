extends GutTest
## 라이선스 씬은 일시정지 메뉴와 독립 호출에서 같은 고지를 보여 준다.

const FONT_NOTICE := "res://assets/fonts/OFL-SarasaGothic.txt"
const SCREEN_PATH := "res://scenes/open_source_licenses_screen.tscn"


func after_each() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func test_pause_menu_shows_font_notice_and_returns_to_paused_menu() -> void:
	var menu := PauseMenu.new()
	add_child_autofree(menu)
	menu.open()
	var entry := _find_button(menu, "UI_OPEN_SOURCE_LICENSES")
	assert_not_null(entry, "일시정지 메뉴에서 라이선스에 접근할 수 있다")
	if entry == null:
		return
	entry.pressed.emit()
	var notice := FileAccess.get_file_as_string(FONT_NOTICE)
	assert_string_contains(notice, "Renzhi Li")
	var texts: Array[String] = []
	for child in menu.find_children("*", "Label", true, false):
		var label := child as Label
		if label.is_visible_in_tree():
			texts.append(label.text)
	assert_has(texts, "Sarasa Term K")
	assert_has(texts, notice)
	assert_true(get_tree().paused)

	var back := _find_button(menu, "UI_CLOSE_ESC")
	assert_not_null(back)
	if back == null:
		return
	back.pressed.emit()
	assert_false(back.is_visible_in_tree())
	assert_true(menu.is_open())
	assert_true(get_tree().paused)
	assert_true(entry.has_focus())


func test_standalone_scene_restores_unpaused_caller() -> void:
	assert_true(ResourceLoader.exists(SCREEN_PATH), "독립 라이선스 씬이 있다")
	if not ResourceLoader.exists(SCREEN_PATH):
		return
	var packed := load(SCREEN_PATH) as PackedScene
	var screen := packed.instantiate() as CanvasLayer
	add_child_autofree(screen)
	get_tree().paused = false
	screen.call("open")
	assert_true(screen.visible)
	assert_true(get_tree().paused)

	var escape := InputEventAction.new()
	escape.action = &"ui_cancel"
	escape.pressed = true
	screen.call("_unhandled_input", escape)
	assert_false(screen.visible)
	assert_false(get_tree().paused)


func _find_button(root: Node, key: String) -> Button:
	for child in root.find_children("*", "Button", true, false):
		var button := child as Button
		if button.text == key and button.is_visible_in_tree():
			return button
	return null
