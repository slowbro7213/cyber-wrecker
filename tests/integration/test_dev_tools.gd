extends GutTest
## ESC 일시정지 메뉴 → 개발자 도구: 자원·철거 경험치 지급.

var _saved: Dictionary


func before_each() -> void:
	_saved = GameState.to_dict()


func after_each() -> void:
	GameState.from_dict(_saved)
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func test_pause_menu_opens_dev_tools_and_returns() -> void:
	var menu := PauseMenu.new()
	add_child_autofree(menu)
	menu.open()
	var entry := _find_button(menu, "UI_DEV_TITLE")
	assert_not_null(entry, "디버그 빌드의 일시정지 메뉴에 개발자 도구가 있다")
	if entry == null:
		return
	entry.pressed.emit()
	assert_true(menu.is_dev_tools_open())
	assert_true(get_tree().paused, "개발자 도구 중에도 일시정지 유지")

	var back := _find_button(menu, "UI_SETTINGS_BACK")
	assert_not_null(back)
	if back == null:
		return
	back.pressed.emit()
	assert_false(menu.is_dev_tools_open())
	assert_true(menu.is_open())
	assert_true(entry.has_focus())


func test_grant_buttons_add_resources_and_xp() -> void:
	var menu := PauseMenu.new()
	add_child_autofree(menu)
	menu.open()
	menu.show_dev_tools()
	var before := {}
	for id: String in Res.ALL:
		before[id] = GameState.get_res(id)
	var xp := GameState.demolition_xp
	var total := GameState.demolition_total

	_find_button(menu, "UI_DEV_GRANT_RESOURCES").pressed.emit()
	for id: String in Res.ALL:
		assert_eq(GameState.get_res(id), int(before[id]) + DevToolsPanel.RESOURCE_GRANT, id)

	_find_button(menu, "UI_DEV_GRANT_XP").pressed.emit()
	assert_almost_eq(GameState.demolition_xp, xp + DevToolsPanel.XP_GRANT, 0.001)
	assert_almost_eq(GameState.demolition_total, total, 0.001, "누적 철거량(영감 카드)은 그대로")


func _find_button(root: Node, key: String) -> Button:
	for child in root.find_children("*", "Button", true, false):
		var button := child as Button
		if button.text == key and button.is_visible_in_tree():
			return button
	return null
