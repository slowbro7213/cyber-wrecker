extends GutTest
## 오버클럭 발동 규칙(Overclock), 스탯 반영(GameState), 스킬트리 계열.

var _rng: RandomNumberGenerator


func before_each() -> void:
	_rng = RandomNumberGenerator.new()
	_rng.seed = 7
	GameState.reset_new_game()


func after_each() -> void:
	GameState.reset_new_game()


func _stats(adds: Dictionary) -> StatBlock:
	var s := StatBlock.new()
	s.add_modifiers({"add": adds})
	s.recompute()
	return s


func test_no_skill_never_triggers() -> void:
	var s := StatBlock.new()
	var oc := Overclock.new()
	for i in 200:
		assert_false(oc.register_attack(s, _rng))
	assert_eq(Overclock.trigger_chance(s, 50), 0.0, "스킬 없으면 확률 0")
	assert_true(is_inf(Overclock.expected_wait_attacks(s)), "발동 불가 → 대기 무한")


func test_trigger_chance_from_fifth_attack_with_ramp() -> void:
	var s := _stats({"overclock_chance": 0.05, "overclock_chance_ramp": 0.02})
	for n in range(1, 5):
		assert_eq(Overclock.trigger_chance(s, n), 0.0, "%d번째: 판정 없음" % n)
	for n in range(5, 10):
		assert_almost_eq(Overclock.trigger_chance(s, n), 0.05, 0.0001, "%d번째: 기본 5%%" % n)
	assert_almost_eq(Overclock.trigger_chance(s, 10), 0.07, 0.0001, "10번째: +2%p")
	assert_almost_eq(Overclock.trigger_chance(s, 15), 0.09, 0.0001, "15번째: +4%p")
	assert_almost_eq(Overclock.trigger_chance(s, 10000), 1.0, 0.0001, "최대 100%")


func test_activation_duration_and_recount() -> void:
	var s := _stats({"overclock_chance": 1.0})
	var oc := Overclock.new()
	for i in 4:
		assert_false(oc.register_attack(s, _rng), "4번째까지는 발동 안 함")
	assert_true(oc.register_attack(s, _rng), "5번째 공격에 발동 (확률 100%)")
	assert_true(oc.active)
	assert_almost_eq(oc.remaining, 5.0, 0.0001, "기본 지속시간 5초")
	assert_false(oc.register_attack(s, _rng), "지속 중에는 세지 않음")
	assert_eq(oc.hits, 5)
	assert_false(oc.tick(4.9), "아직 지속 중")
	assert_true(oc.tick(0.2), "5초 지나면 끝")
	assert_false(oc.active)
	assert_eq(oc.hits, 0, "끝나면 횟수 초기화")
	for i in 4:
		assert_false(oc.register_attack(s, _rng), "다음 타격부터 다시 셈")
	assert_true(oc.register_attack(s, _rng), "다시 5번째에 발동")


func test_expected_wait_attacks() -> void:
	assert_almost_eq(Overclock.expected_wait_attacks(_stats({"overclock_chance": 1.0})), 5.0, 0.001, "확률 100% → 5번째")
	var base := Overclock.expected_wait_attacks(_stats({"overclock_chance": 0.05}))
	assert_almost_eq(base, 4.0 + 20.0, 0.01, "5% → 4 + 1/0.05")
	var ramped := Overclock.expected_wait_attacks(_stats({"overclock_chance": 0.05, "overclock_chance_ramp": 0.02}))
	assert_lt(ramped, base, "확률 증가 스킬 → 대기 단축")


func test_skill_and_active_stats_in_game_state() -> void:
	GameState.skills.append("overclock")
	GameState.recalc_stats()
	var speed := GameState.stat("attack_speed")
	var radius := GameState.stat("attack_radius")
	var epa := GameState.stat("energy_per_attack")
	assert_almost_eq(GameState.stat("overclock_chance"), 0.05, 0.0001, "오버클럭 = 발동 확률 5%")
	GameState.set_overclock_active(true)
	assert_almost_eq(GameState.stat("attack_speed"), speed * 1.25, 0.0001, "발동 중 공격 속도 +25%")
	assert_almost_eq(GameState.stat("attack_radius"), radius, 0.0001, "반경 스킬 없으면 그대로")
	assert_almost_eq(GameState.stat("energy_per_attack"), epa + 0.5, 0.0001, "공격당 에너지 +0.5")
	GameState.set_overclock_active(false)
	assert_almost_eq(GameState.stat("attack_speed"), speed, 0.0001, "끝나면 원래대로")
	GameState.skills.append_array(["coolant_pump", "amp_head", "heat_sink_fins"])
	GameState.set_overclock_active(true)
	assert_almost_eq(GameState.stat("attack_speed"), speed * 1.35, 0.0001, "냉각 펌프 +10%p")
	assert_almost_eq(GameState.stat("attack_radius"), radius + 0.1, 0.0001, "출력 증폭 헤드 +0.1m")
	assert_almost_eq(GameState.stat("overclock_duration"), 6.0, 0.0001, "방열 핀 +1초")


func test_overclock_branches_level_6_to_9() -> void:
	assert_true(SkillTreeDB.get_node_def("overclock")["desc"].contains("5번째"), "설명에 발동 조건")
	var chains := {
		"overclock_chance_ramp": ["load_predictor", "clock_priming", "phase_lock_loop", "quantum_timing"],
		"overclock_attack_speed": ["coolant_pump", "superconduct_wiring", "servo_supercharger", "limiter_release"],
		"overclock_attack_radius": ["amp_head", "spread_impactor", "impact_matrix", "gravity_strike"],
		"overclock_duration": ["heat_sink_fins", "ln2_loop", "thermal_mass", "sustained_clock"],
	}
	for stat: String in chains:
		var chain: Array = chains[stat]
		for i in chain.size():
			var id: String = chain[i]
			assert_eq(SkillTreeDB.level_of(id), 6 + i, "%s 는 Level %d" % [id, 6 + i])
			var parent: String = "overclock" if i == 0 else chain[i - 1]
			assert_eq(SkillTreeDB.parents_of(id), [parent] as Array[String], "%s 의 선행 = %s" % [id, parent])
			assert_gt(float(SkillTreeDB.get_node_def(id)["mods"]["add"][stat]), 0.0, "%s: %s 증가" % [id, stat])


func test_uptime_grows_with_skills() -> void:
	var base := _stats({"overclock_chance": 0.05})
	var u0 := Overclock.uptime(base, 1.0)
	assert_almost_eq(u0, 5.0 / (5.0 + 24.0), 0.001, "지속 5초 / (5초 + 대기 24타 ÷ 1타/초)")
	assert_gt(Overclock.uptime(_stats({"overclock_chance": 0.05, "overclock_duration": 2.0}), 1.0), u0, "지속시간 ↑ → 가동률 ↑")
	assert_eq(Overclock.uptime(StatBlock.new(), 1.0), 0.0, "스킬 없으면 0")
