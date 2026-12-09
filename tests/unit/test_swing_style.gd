extends GutTest
## 무기별 공격 동작 (SwingStyle, WeaponDB "swing_style", WeaponView)

const HORIZONTAL := "res://resources/swing/swing_horizontal.tres"

var _saved_weapon := ""


func before_each() -> void:
	_saved_weapon = GameState.equipped_weapon


func after_each() -> void:
	GameState.equipped_weapon = _saved_weapon


func test_every_swing_style_path_loads() -> void:
	for id: String in WeaponDB.ORDER:
		var path: String = WeaponDB.get_weapon(id).get("swing_style", WeaponView.DEFAULT_SWING_STYLE)
		assert_true(load(path) is SwingStyle, "%s: %s" % [id, path])


func test_light_weapons_swing_horizontally_heavy_ones_vertically() -> void:
	for id: String in ["sledgehammer", "morningstar", "warhammer"]:
		assert_eq(WeaponDB.get_weapon(id).get("swing_style", ""), HORIZONTAL, id + " 가로 휘두르기")
	for id: String in ["hammer_drill", "massive_breaker"]:
		assert_false(WeaponDB.get_weapon(id).has("swing_style"), id + " 세로 내려치기 (기본)")


func test_horizontal_pulls_head_right_around_grip_then_swings_to_target() -> void:
	var s := load(HORIZONTAL) as SwingStyle
	assert_gt(s.hold_rotation.x, 60.0, "평소에는 손잡이를 세워 든다")
	assert_lt(s.raise_rotation.z, -45.0, "준비: 손잡이 쪽을 축으로 머리를 화면 오른쪽으로 눕힌다")
	assert_almost_eq(s.raise_rotation.y, 0.0, 15.0, "준비는 세로 축으로 거의 돌지 않는다")
	assert_gt(s.strike_rotation.y - s.raise_rotation.y, 60.0, "공격: 세로 축으로 크게 돌아 조준점으로 휘두른다")
	assert_almost_eq(s.strike_rotation.x, s.raise_rotation.x, 0.01, "휘두르는 동안 들기(x)는 바꾸지 않는다")
	assert_lt(s.follow_rotation.y - s.strike_rotation.y, 20.0, "화면을 가로지르지 않고 조금만 밀어 친다")


func test_weapon_does_not_spin_around_handle_while_swinging() -> void:
	GameState.equipped_weapon = "warhammer"
	var view: WeaponView = autofree(WeaponView.new())
	add_child(view)
	var roll := view.handle_roll()
	assert_almost_eq(roll, view.swing_style().hold_roll, 0.001)
	view.play_swing(0.3)
	for i in 12:
		await wait_process_frames(1)
		assert_eq(view.handle_roll(), roll, "치는 면 고정 (손잡이 축 회전 없음)")


func test_view_uses_equipped_weapon_style_and_rests_upright() -> void:
	GameState.equipped_weapon = "sledgehammer"
	var view: WeaponView = autofree(WeaponView.new())
	add_child(view)
	assert_eq(view.swing_style().resource_path, HORIZONTAL)
	GameState.equipped_weapon = "hammer_drill"
	view.refresh()
	assert_eq(view.swing_style().resource_path, WeaponView.DEFAULT_SWING_STYLE)


func test_swing_returns_to_rest_pose() -> void:
	GameState.equipped_weapon = "sledgehammer"
	var view: WeaponView = autofree(WeaponView.new())
	add_child(view)
	var rest := view.position
	view.play_swing(0.3)
	await wait_process_frames(3)
	assert_true(view.is_swinging())
	await get_tree().create_timer(0.5).timeout
	assert_false(view.is_swinging())
	assert_almost_eq(view.rotation_degrees.length(), 0.0, 0.01, "평소에는 원래(세로) 자세")
	assert_almost_eq(view.position.distance_to(rest), 0.0, 0.001)
