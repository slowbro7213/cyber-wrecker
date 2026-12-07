extends GutTest
## 스킬트리 보기 창(SkillTreeView): 휠·막대 확대/축소, 최대 축소 = 전체 보기, 확대 상태 드래그 이동.

var _view: SkillTreeView


func before_each() -> void:
	GameState.reset_new_game()
	_view = SkillTreeView.new()
	add_child_autofree(_view)
	_view.position = Vector2.ZERO
	_view.size = Vector2(800, 400)   # 그래프보다 작은 창
	await wait_process_frames(2)
	_view.reset_view()


func _center() -> Vector2:
	return _view.get_global_rect().position + Vector2(390, 200)


func _wheel(up: bool, at: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	ev.pressed = true
	ev.position = at
	_view._input(ev)


func _left(pressed: bool, at: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = at
	_view._input(ev)


func _move(from: Vector2, to: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = to
	ev.relative = to - from
	_view._input(ev)


func test_starts_zoomed_out_showing_all() -> void:
	assert_almost_eq(_view.zoom, _view.fit_zoom(), 0.0001, "처음은 최대 축소")
	assert_lt(_view.zoom, 1.0, "창보다 큰 그래프 → 축소")
	assert_true(_view.is_showing_all(), "트리 전체가 보임")
	assert_true(_view.is_showing_bottom(), "맨 아래(Level 1) 포함")


func test_max_zoom_out_shows_whole_tree() -> void:
	_view.set_zoom(0.001)
	assert_almost_eq(_view.zoom, _view.fit_zoom(), 0.0001, "최대 축소 = 전체가 들어오는 배율")
	assert_true(_view.is_showing_all(), "최대 축소 → Level 1~12 전체가 창 안에")
	_view.set_zoom(99.0)
	assert_almost_eq(_view.zoom, SkillTreeView.ZOOM_MAX, 0.0001, "최대 확대 제한")


func test_wheel_zooms() -> void:
	_view.set_zoom(1.0)
	var z0 := _view.zoom
	_wheel(true, _center())
	assert_almost_eq(_view.zoom, z0 * SkillTreeView.WHEEL_STEP, 0.0001, "휠 위 = 확대")
	_wheel(false, _center())
	_wheel(false, _center())
	assert_almost_eq(_view.zoom, z0 / SkillTreeView.WHEEL_STEP, 0.0001, "휠 아래 = 축소")
	for i in 60:
		_wheel(false, _center())
	assert_true(_view.is_showing_all(), "계속 축소하면 전체 보기에서 멈춤")
	var z_min := _view.zoom
	_wheel(true, _view.get_global_rect().position + Vector2(-50, -50))
	assert_almost_eq(_view.zoom, z_min, 0.0001, "창 바깥 휠은 무시")


func test_bar_is_zoom_slider() -> void:
	var bar := _view.zoom_bar()
	bar.value = SkillTreeView.BAR_RANGE
	assert_almost_eq(_view.zoom, _view.fit_zoom(), 0.0001, "막대 맨 아래 = 최대 축소")
	bar.value = 0.0
	assert_almost_eq(_view.zoom, SkillTreeView.ZOOM_MAX, 0.0001, "막대 맨 위 = 최대 확대")
	_wheel(false, _center())
	assert_gt(bar.value, 0.0, "휠로 바꾼 배율이 막대에 반영")


func test_drag_pans_only_when_zoomed_and_blocks_click() -> void:
	_view.set_zoom(1.0)
	var p0 := _view.graph.position
	var a := _center()
	_left(true, a)
	_move(a, a + Vector2(3, 2))
	assert_eq(_view.graph.position, p0, "문턱 아래 움직임은 이동 아님")
	_move(a + Vector2(3, 2), a + Vector2(40, -60))
	assert_ne(_view.graph.position, p0, "확대 상태 드래그 → 이동")
	_left(false, a + Vector2(40, -60))
	assert_true(_view.graph.press_blocked, "드래그를 끝낸 놓기는 습득 클릭 아님")
	await wait_process_frames(2)
	assert_false(_view.graph.press_blocked, "다음 클릭은 다시 받음")
	# 최대 축소(전체 보기)에서는 드래그 이동 없음
	_view.set_zoom(0.001)
	var p1 := _view.graph.position
	_left(true, a)
	_move(a, a + Vector2(80, 80))
	_left(false, a + Vector2(80, 80))
	assert_eq(_view.graph.position, p1, "전체가 보이면 이동하지 않음")
