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


func _assert_cycle(poses: Array[AttackMotion.Pose], label: String) -> void:
	var impact := CYCLE * (Balance.SWING_WINDUP_RATIO + Balance.SWING_STRIKE_RATIO)
	var t := 0.0
	var impact_count := 0
	for pose in poses:
		t += pose.time
		if pose.is_impact:
			impact_count += 1
			assert_almost_eq(t, impact, 0.0001, label + " 피해 시점 = 치기 끝")
	assert_eq(impact_count, 1, label + " 피해 자세는 하나")
	assert_almost_eq(t, CYCLE, 0.0001, label + " 시간 합 = 공격 주기")


func test_every_motion_hits_at_impact_time_and_ends_at_rest() -> void:
	for path in _all_motion_paths():
		var motion := load(path) as AttackMotion
		_assert_cycle(motion.poses(CYCLE), path)
		_assert_cycle(motion.chain_poses(CYCLE), path + " (이어지는 공격)")
		var last: AttackMotion.Pose = motion.poses(CYCLE)[-1]
		var release := motion.release_poses()
		if not release.is_empty():
			last = release[-1]
		assert_eq(last.rotation, Vector3.ZERO, path + " 쉬는 자세로 끝")
		assert_eq(last.offset, Vector3.ZERO, path)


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
	assert_eq(poses[-1].offset, s.thrust_offset, "공격 1회가 끝나도 바로 빼지 않는다")
	var held := poses.filter(func(k: AttackMotion.Pose) -> bool: return k.offset.z < -0.2)
	assert_gt(held.size(), 2, "박힌 채 떤다")


func test_sustained_thrust_stays_in_and_vibrates_irregularly() -> void:
	var s := load(THRUST) as ThrustMotion
	var chain := s.chain_poses(CYCLE)
	assert_gt(chain.size(), 4, "주기 내내 떤다")
	var depths: Array[float] = []
	var times: Array[float] = []
	for i in chain.size():
		var pose := chain[i]
		assert_lt((pose.rotation - s.thrust_rotation).length(), 5.0, "이어지는 공격: 찌른 자세 그대로 (살짝 흔들릴 뿐)")
		assert_lt(pose.offset.z, -0.2, "이어지는 공격: 빼고 다시 찌르지 않는다")
		assert_lte(pose.offset.z - s.thrust_offset.z, s.chatter_amplitude + 0.0001, "튕기는 폭은 최대 폭 이하")
		if i % 2 == 1:
			assert_eq(pose.offset, s.thrust_offset, "튕긴 뒤에는 박힌 자리로 돌아온다")
		else:
			depths.append(pose.offset.z - s.thrust_offset.z)
		if not times.has(pose.time):
			times.append(pose.time)
	assert_gt(depths.max() - depths.min(), 0.002, "튕기는 폭이 불규칙하다")
	assert_gt(times.size(), 2, "튕기는 시간이 불규칙하다")
	assert_gt(depths.max(), 0.02, "떨림이 눈에 띌 만큼 크다")


func test_swing_has_no_release_and_never_chains() -> void:
	GameState.equipped_weapon = "sledgehammer"
	var view: WeaponView = autofree(WeaponView.new())
	add_child(view)
	assert_true(view.attack_motion().release_poses().is_empty())
	view.play_attack(0.2)
	await get_tree().create_timer(0.3).timeout
	assert_false(view.is_engaged(), "휘두르기는 매번 처음부터")


func test_drill_thrusts_once_then_vibrates_while_attacking_and_returns_when_stopped() -> void:
	GameState.equipped_weapon = "hammer_drill"
	var view: WeaponView = autofree(WeaponView.new())
	add_child(view)
	var rest := view.position
	var thrust_z := rest.z + (view.attack_motion() as ThrustMotion).thrust_offset.z
	view.play_attack(0.2)
	assert_false(view.is_engaged(), "첫 공격은 찌르기부터")
	await get_tree().create_timer(0.21).timeout
	assert_true(view.is_engaged(), "찌른 뒤 박힌 채")
	view.play_attack(0.2)   # 공격이 이어진다 (0.2초 + 끊긴 뒤 release_delay 0.1초 동안 박힌 채)
	for i in 9:
		await get_tree().create_timer(0.025).timeout
		assert_lt(view.position.z, thrust_z + 0.05, "이어지는 동안 뒤로 빼지 않는다")
	assert_true(view.is_engaged(), "공격이 끊기고 잠깐은 박힌 채")
	await get_tree().create_timer(0.4).timeout
	assert_false(view.is_engaged())
	assert_false(view.is_attacking(), "공격이 멈추면 찌르기 전으로")
	assert_almost_eq(view.position.distance_to(rest), 0.0, 0.001)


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
		await get_tree().create_timer(0.8).timeout
		assert_false(view.is_attacking(), id)
		assert_almost_eq(view.rotation_degrees.length(), 0.0, 0.01, id + " 평소에는 쉬는 자세")
		assert_almost_eq(view.position.distance_to(rest), 0.0, 0.001, id)


func test_reset_pose_snaps_to_rest_mid_thrust() -> void:
	GameState.equipped_weapon = "hammer_drill"
	var view: WeaponView = autofree(WeaponView.new())
	add_child(view)
	view.play_attack(0.2)
	await get_tree().create_timer(0.22).timeout
	assert_true(view.is_engaged(), "박힌 채")
	assert_false(view.is_at_rest())
	view.reset_pose()
	assert_true(view.is_at_rest(), "즉시 쉬는 자세 (트윈 없이)")
	assert_false(view.is_attacking())
	assert_false(view.is_engaged(), "다음 공격은 찌르기부터")


func test_crit_centers_weapon_during_contact() -> void:
	GameState.equipped_weapon = "hammer_drill"
	var view: WeaponView = autofree(WeaponView.new())
	add_child(view)
	view.play_attack(CYCLE, 0.1, 1.0)
	view.resolve_contact(true, 0.1, 1.0)
	assert_almost_eq(_projected_drill_tip(view), Vector2(0.15, 0.0), Vector2.ONE * 0.0001)
	view.reset_pose()
	assert_true(view.is_at_rest())


func test_normal_contact_varies_within_shifted_circle() -> void:
	GameState.equipped_weapon = "hammer_drill"
	var view: WeaponView = autofree(WeaponView.new())
	add_child(view)
	var points: Array[Vector2] = []
	for i in 20:
		view.play_attack(CYCLE, 0.1, 2.0)
		view.resolve_contact(false, 0.1, 2.0)
		var point := _projected_drill_tip(view)
		assert_lte(point.distance_to(Vector2(0.075, 0.0)), 0.0501)
		if not points.has(point):
			points.append(point)
	assert_gt(points.size(), 1)


func test_drill_keeps_contact_until_a_fresh_thrust() -> void:
	GameState.equipped_weapon = "hammer_drill"
	var view: WeaponView = autofree(WeaponView.new())
	add_child(view)
	var cycle := 0.2
	var epsilon := Vector2.ONE * 0.0001
	view.play_attack(cycle, 0.1, 1.0)
	view.resolve_contact(false, 0.1, 1.0)
	var first := _projected_drill_tip(view)
	await get_tree().create_timer(0.22).timeout
	assert_true(view.is_engaged(), "첫 찌르기 이후 박힌 상태")

	view.play_attack(cycle, 0.1, 2.0)
	view.resolve_contact(false, 0.1, 2.0)
	assert_almost_eq(_projected_drill_tip(view), first, epsilon, "연속 타격은 같은 지점")
	await get_tree().create_timer(0.22).timeout

	view.play_attack(cycle, 0.1, 2.0)
	view.resolve_contact(true, 0.1, 2.0)
	assert_almost_eq(_projected_drill_tip(view), Vector2(0.15, 0.0), epsilon,
		"연속 치명타는 처음 잡은 원의 중심")
	await get_tree().create_timer(0.22).timeout

	view.play_attack(cycle, 0.1, 2.0)
	view.resolve_contact(false, 0.1, 2.0)
	assert_almost_eq(_projected_drill_tip(view), first, epsilon, "일반 타격은 처음 지점으로")
	await get_tree().create_timer(0.55).timeout
	assert_true(view.is_at_rest(), "공격이 끊겨 무기를 뺀 상태")
	view.play_attack(cycle, 0.1, 1.0)
	view.resolve_contact(false, 0.1, 1.0)
	assert_ne(_projected_drill_tip(view), first, "새로 찌를 때는 다시 고른다")


func _projected_drill_tip(view: WeaponView) -> Vector2:
	# 드릴 끝은 길이 0.6m 중 그립(12%) 너머에 있고, 6°씩 들고 돌린다.
	var hold := Basis.from_euler(Vector3(6.0, 6.0, 0.0) * (PI / 180.0))
	var tip := view.transform * (hold * Vector3(0.0, 0.0, -0.528))
	return Vector2(tip.x, tip.y) / -tip.z
