extends GutTest
## 무기별 공격 동작 (AttackMotion ← SwingMotion / ThrustMotion, WeaponDB "attack_motion", WeaponView)

const HORIZONTAL := "res://resources/attack_motion/swing_horizontal.tres"
const THRUST := "res://resources/attack_motion/thrust.tres"
const CYCLE := 0.8

var _saved_weapon := ""


func before_each() -> void:
	_saved_weapon = GameState.equipped_weapon


func after_each() -> void:
	GameState.equipped_weapon = _saved_weapon


func _all_motion_paths() -> Array[String]:
	var paths: Array[String] = [WeaponView.DEFAULT_MOTION]
	for id: String in WeaponDB.ORDER:
		var path: String = WeaponDB.get_weapon(id).get("attack_motion", WeaponView.DEFAULT_MOTION)
		if not paths.has(path):
			paths.append(path)
	return paths


func test_every_attack_motion_path_loads() -> void:
	for id: String in WeaponDB.ORDER:
		var path: String = WeaponDB.get_weapon(id).get("attack_motion", WeaponView.DEFAULT_MOTION)
		assert_true(load(path) is AttackMotion, "%s: %s" % [id, path])


func test_swing_and_thrust_are_siblings() -> void:
	var swing: Resource = SwingMotion.new()
	var thrust: Resource = ThrustMotion.new()
	assert_true(swing is AttackMotion)
	assert_true(thrust is AttackMotion)
	assert_false(swing is ThrustMotion, "휘두르기는 찌르기의 하위가 아니다")
	assert_false(thrust is SwingMotion, "찌르기는 휘두르기의 하위가 아니다")


func test_hammers_swing_horizontally_drills_thrust() -> void:
	for id: String in ["sledgehammer", "morningstar", "warhammer"]:
		assert_eq(WeaponDB.get_weapon(id).get("attack_motion", ""), HORIZONTAL, id + " 가로 휘두르기")
	for id: String in ["hammer_drill", "massive_breaker"]:
		assert_eq(WeaponDB.get_weapon(id).get("attack_motion", ""), THRUST, id + " 찌르기")
	assert_true(load(THRUST) is ThrustMotion)


func test_every_motion_hits_at_impact_time_and_ends_at_rest() -> void:
	var impact := CYCLE * (Balance.SWING_WINDUP_RATIO + Balance.SWING_STRIKE_RATIO)
	for path in _all_motion_paths():
		var poses := (load(path) as AttackMotion).poses(CYCLE)
		var t := 0.0
		var impact_count := 0
		for pose in poses:
			t += pose.time
			if pose.is_impact:
				impact_count += 1
				assert_almost_eq(t, impact, 0.0001, path + " 피해 시점 = 치기 끝")
		assert_eq(impact_count, 1, path + " 피해 자세는 하나")
		assert_almost_eq(t, CYCLE, 0.0001, path + " 시간 합 = 공격 주기")
		assert_eq(poses[-1].rotation, Vector3.ZERO, path + " 쉬는 자세로 끝")
		assert_eq(poses[-1].offset, Vector3.ZERO, path)


func test_horizontal_pulls_head_right_around_grip_then_swings_to_target() -> void:
	var s := load(HORIZONTAL) as SwingMotion
	assert_gt(s.hold_rotation.x, 60.0, "평소에는 손잡이를 세워 든다")
	assert_lt(s.raise_rotation.z, -45.0, "준비: 손잡이 쪽을 축으로 머리를 화면 오른쪽으로 눕힌다")
	assert_almost_eq(s.raise_rotation.y, 0.0, 15.0, "준비는 세로 축으로 거의 돌지 않는다")
	assert_gt(s.strike_rotation.y - s.raise_rotation.y, 60.0, "공격: 세로 축으로 크게 돌아 조준점으로 휘두른다")
	assert_almost_eq(s.strike_rotation.x, s.raise_rotation.x, 0.01, "휘두르는 동안 들기(x)는 바꾸지 않는다")
	assert_lt(s.follow_rotation.y - s.strike_rotation.y, 20.0, "화면을 가로지르지 않고 조금만 밀어 친다")


func test_thrust_draws_back_then_stabs_forward_toward_aim() -> void:
	var s := load(THRUST) as ThrustMotion
	assert_lt(absf(s.hold_rotation.x), 20.0, "평소에도 끝이 앞을 향한다 (세워 들지 않는다)")
	assert_gt(s.draw_offset.z, 0.0, "준비: 몸 쪽으로 당긴다")
	assert_lt(s.thrust_offset.z, -0.2, "공격: 앞으로 곧게 내지른다")
	assert_lt(s.thrust_offset.x, 0.0, "내지를 때 화면 중앙(조준점) 쪽으로")
	assert_gt(s.thrust_offset.y, 0.0, "내지를 때 화면 중앙(조준점) 쪽으로")
	for rot: Vector3 in [s.draw_rotation, s.thrust_rotation]:
		assert_lt(rot.length(), 15.0, "휘두르지 않는다 (회전은 조준 보정 정도만)")
	var poses := s.poses(CYCLE)
	var held := poses.filter(func(k: AttackMotion.Pose) -> bool: return k.offset.z < -0.2)
	assert_gt(held.size(), 2, "박힌 채 잠깐 떤다")


func test_weapon_does_not_spin_around_handle_while_attacking() -> void:
	for id: String in ["warhammer", "hammer_drill"]:
		GameState.equipped_weapon = id
		var view: WeaponView = autofree(WeaponView.new())
		add_child(view)
		var roll := view.handle_roll()
		assert_almost_eq(roll, view.attack_motion().hold_roll, 0.001)
		view.play_attack(0.3)
		for i in 12:
			await wait_process_frames(1)
			assert_eq(view.handle_roll(), roll, id + " 치는 면 고정 (손잡이 축 회전 없음)")


func test_view_uses_equipped_weapon_motion() -> void:
	GameState.equipped_weapon = "sledgehammer"
	var view: WeaponView = autofree(WeaponView.new())
	add_child(view)
	assert_eq(view.attack_motion().resource_path, HORIZONTAL)
	GameState.equipped_weapon = "hammer_drill"
	view.refresh()
	assert_eq(view.attack_motion().resource_path, THRUST)


func test_attack_returns_to_rest_pose() -> void:
	for id: String in ["sledgehammer", "hammer_drill"]:
		GameState.equipped_weapon = id
		var view: WeaponView = autofree(WeaponView.new())
		add_child(view)
		var rest := view.position
		view.play_attack(0.3)
		await wait_process_frames(3)
		assert_true(view.is_attacking(), id)
		await get_tree().create_timer(0.5).timeout
		assert_false(view.is_attacking(), id)
		assert_almost_eq(view.rotation_degrees.length(), 0.0, 0.01, id + " 평소에는 쉬는 자세")
		assert_almost_eq(view.position.distance_to(rest), 0.0, 0.001, id)
