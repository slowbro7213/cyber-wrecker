extends GutTest
## Combat: 피해 판정과 드랍.

var _rng: RandomNumberGenerator


func before_each() -> void:
	_rng = RandomNumberGenerator.new()
	_rng.seed = 1


func test_zero_damage_deals_nothing() -> void:
	var s := StatBlock.new()
	assert_eq(int(Combat.roll_hit(s, _rng)["amount"]), 0, "피해량 0이면 0 피해")


func test_weak_spot_is_guaranteed_crit() -> void:
	var s := _stats_with_damage(5)
	var hit := Combat.roll_hit(s, _rng, true)
	assert_true(hit["crit"], "약점 = 확정 치명타")
	assert_eq(int(hit["amount"]), 10, "5 × 치명타 배수 2.0")


func test_derived_hit_minimum_one() -> void:
	var s := _stats_with_damage(5)
	assert_eq(int(Combat.roll_hit(s, _rng, false, 0.01)["amount"]), 1, "파생 공격 최소 1 피해")


func test_drops_respect_harvest_list() -> void:
	var drops := Combat.roll_drops("wall", ["aggregate"], 1.0, _rng)
	assert_has(drops, "aggregate")
	assert_does_not_have(drops, "rebar", "채취 불가 자원은 드랍 안 됨")


func test_drop_chance_bonus_adds_to_unharvestable_resource() -> void:
	var rebar := {"res": "rebar", "min": 1, "max": 1, "chance": 0.5}
	assert_almost_eq(Combat.drop_chance(rebar, ["aggregate"]), 0.0, 0.0001, "오함마: 철근 0%")
	assert_almost_eq(Combat.drop_chance(rebar, ["aggregate"], {"rebar": 0.15}), 0.15, 0.0001, "가산 → 0% + 15%")
	assert_almost_eq(Combat.drop_chance(rebar, ["aggregate", "rebar"], {"rebar": 0.15}), 0.65, 0.0001, "채취 가능 → 50% + 15%")
	assert_almost_eq(Combat.drop_chance(rebar, ["rebar"], {"rebar": 0.9}), 1.0, 0.0001, "최대 100%")
	var n := 0
	for i in 2000:
		if Combat.roll_drops("ceiling", ["aggregate"], 1.0, _rng, {"rebar": 0.15}).has("rebar"):
			n += 1
	assert_between(n, 220, 380, "오함마 + 가산 15%%: 2000회 중 약 300회 (%d회)" % n)
	assert_does_not_have(Combat.roll_drops("ceiling", ["aggregate"], 1.0, _rng, {"glass": 1.0}), "glass",
		"드랍 표에 없는 재질에는 가산이 적용되지 않음")


func test_drop_bonuses_from_stats() -> void:
	var s := StatBlock.new()
	assert_true(Combat.drop_bonuses(s).is_empty(), "기본은 가산 없음")
	s.add_modifiers(SkillTreeDB.get_node_def("rebar_resonance")["mods"])
	s.recompute()
	assert_eq(Combat.drop_bonuses(s), {"rebar": 0.15}, "자기 공명 탐지 → 철근 +15%p")


func test_luck_multiplies_yield() -> void:
	var s := StatBlock.new()
	assert_eq(Combat.roll_luck(s, _rng), 1.0, "기본은 행운 없음 (확률 0)")
	assert_almost_eq(Combat.expected_luck_mult(s), 1.0, 0.0001)
	s.add_modifiers(SkillTreeDB.get_node_def("quark_luck")["mods"])
	s.recompute()
	assert_almost_eq(s.get_value("luck_chance"), 0.005, 0.00001, "쿼크의 행운 0.5%")
	var n := 0
	for i in 40000:
		var m := Combat.roll_luck(s, _rng)
		if m > 1.0:
			assert_eq(m, 2.0, "행운 = 자원 2배")
			n += 1
	assert_between(n, 130, 280, "40000회 중 약 200회 (%d회)" % n)
	assert_almost_eq(Combat.expected_luck_mult(s), 1.005, 0.00001, "평균 배율 1 + 0.5% × 1")
	for id in ["uncertainty_amplifier", "many_worlds_harvest"]:
		s.add_modifiers(SkillTreeDB.get_node_def(id)["mods"])
	s.recompute()
	assert_almost_eq(s.get_value("luck_yield_mult"), 5.0, 0.0001, "행운 배율 2 → 3 → 5")
	s.add_modifiers({"add": {"luck_chance": 1.0}})
	s.recompute()
	assert_eq(Combat.roll_luck(s, _rng), 5.0)


func test_execute_roll() -> void:
	var s := StatBlock.new()
	for i in 200:
		assert_false(Combat.roll_execute(s, _rng), "기본은 일격 없음")
	s.add_modifiers(SkillTreeDB.get_node_def("singularity_strike")["mods"])
	s.recompute()
	var n := 0
	for i in 10000:
		if Combat.roll_execute(s, _rng):
			n += 1
	assert_between(n, 230, 370, "10000회 중 약 3%% (%d회)" % n)


func test_miss_damage() -> void:
	var s := _stats_with_damage(20)
	assert_eq(Combat.miss_damage(s), 0, "기본은 빗나가면 피해 없음")
	s.add_modifiers(SkillTreeDB.get_node_def("glancing_transfer")["mods"])
	s.recompute()
	assert_eq(Combat.miss_damage(s), 2, "피해량 20 × 10%")
	s.add_modifiers(SkillTreeDB.get_node_def("residual_impact")["mods"])
	s.recompute()
	assert_eq(Combat.miss_damage(s), 4, "20 × 20%")
	var weak := _stats_with_damage(1)
	weak.add_modifiers({"add": {"miss_damage_ratio": 0.1}})
	weak.recompute()
	assert_eq(Combat.miss_damage(weak), 1, "최소 1")


func test_cutter_drone_rebar_bonus() -> void:
	var s := StatBlock.new()
	assert_eq(Combat.cutter_drop_bonus(s), {"rebar": 0.3}, "커터 드론 기본 철근 가산 30%p")
	assert_eq(Combat.drop_bonuses(s, Combat.cutter_drop_bonus(s)), {"rebar": 0.3}, "스킬 없이도 커터 몫만 가산")
	s.add_modifiers(SkillTreeDB.get_node_def("rebar_resonance")["mods"])
	s.add_modifiers(ShopDB.get_item("cutter_drone")["mods"])
	s.recompute()
	assert_almost_eq(float(Combat.drop_bonuses(s, Combat.cutter_drop_bonus(s))["rebar"]), 0.45, 0.0001,
		"스킬 15%p + 커터 30%p")
	assert_almost_eq(float(Combat.drop_bonuses(s)["rebar"]), 0.15, 0.0001, "궤도 파쇄 드론·로봇 타격은 스킬 가산만")
	assert_eq(int(s.get_value("cutter_drone_count")), 1, "커터 드론 +1")
	assert_eq(int(s.get_value("drone_count")), 0, "궤도 파쇄 드론과 따로 센다")
	var item := ShopDB.get_item("cutter_drone")
	assert_eq(item["category"], "automation")
	assert_has(ShopDB.ORDER, "cutter_drone", "청구 탭 목록에 있음")


func test_weak_chain_rules() -> void:
	var s := StatBlock.new()
	assert_false(Combat.weak_chain_enabled(s), "기본은 연쇄 없음 (반경 0)")
	assert_eq(int(s.get_value("weak_chain_count")), 2, "최대 연쇄 기본 2곳")
	s.add_modifiers({"add": {"damage": 20, "weak_chain_radius": 3.0}})
	s.recompute()
	assert_true(Combat.weak_chain_enabled(s))
	assert_eq(Combat.weak_chain_damage(s), 10, "피해량 20 × 50%")
	var pts: Array[Vector3] = [Vector3(2.5, 0, 0), Vector3(0.5, 0, 0), Vector3(5, 0, 0), Vector3(0, 1, 0)]
	assert_eq(Combat.pick_chain_targets(Vector3.ZERO, pts, 3.0, 2), [1, 3] as Array[int], "반경 안에서 가까운 순 2곳")
	assert_eq(Combat.pick_chain_targets(Vector3.ZERO, pts, 3.0, 6), [1, 3, 0] as Array[int], "반경 밖(5m)은 제외")
	assert_true(Combat.pick_chain_targets(Vector3.ZERO, pts, 0.1, 2).is_empty(), "반경 안에 없으면 없음")


func test_weak_hit_radius_bonus() -> void:
	var s := StatBlock.new()
	s.add_modifiers({"add": {"weak_hit_radius_bonus": 0.3}})
	s.recompute()
	var r := s.get_value("attack_radius")
	assert_almost_eq(Combat.attack_radius(s, false), r, 0.0001, "약점 적중 아니면 그대로")
	assert_almost_eq(Combat.attack_radius(s, true), r + 0.3, 0.0001, "약점 적중 성공 → +0.3m")


func test_weak_spot_chance_default_and_roll() -> void:
	var s := StatBlock.new()
	assert_almost_eq(s.get_value("weak_spot_chance"), 0.05, 0.0001, "약점 발생 기본 확률 5%")
	var n := 0
	for i in 2000:
		if Combat.roll_weak_spot(s, _rng):
			n += 1
	assert_between(n, 60, 140, "2000회 중 약 5%% (%d회)" % n)
	s.add_modifiers({"add": {"weak_spot_chance": -1.0}})
	s.recompute()
	assert_false(Combat.roll_weak_spot(s, _rng), "확률 0 이면 생기지 않음 (하한 0)")
	s.add_modifiers({"add": {"weak_spot_chance": 2.0}})
	s.recompute()
	assert_true(Combat.roll_weak_spot(s, _rng), "확률 1 이상이면 항상 생김")


func test_miss_chance_base_and_weak_spot_half() -> void:
	var s := StatBlock.new()
	assert_almost_eq(Combat.miss_chance(s), 0.10, 0.0001, "기본 빗맞을 확률 10%")
	assert_almost_eq(Combat.miss_chance(s, true), 0.05, 0.0001, "약점 적중 → 절반 5%")
	s.add_modifiers({"add": {"miss_chance": 0.1}})
	s.recompute()
	assert_almost_eq(Combat.miss_chance(s), 0.20, 0.0001, "다른 효과 합산 20%")
	assert_almost_eq(Combat.miss_chance(s, true), 0.10, 0.0001, "합산값의 절반")
	s.add_modifiers({"add": {"miss_chance": 1.3}})
	s.recompute()
	assert_almost_eq(Combat.miss_chance(s), 1.0, 0.0001, "150% → 100% 로 자름")
	assert_almost_eq(Combat.miss_chance(s, true), 0.75, 0.0001, "약점은 자르기 전 합산 150% 의 절반")


func test_weapon_can_change_miss_chance() -> void:
	for id in WeaponDB.ORDER:
		var mods: Dictionary = WeaponDB.get_weapon(id)["mods"]
		assert_true((mods["add"] as Dictionary).has("miss_chance"), "무기마다 빗맞을 확률 증감 칸: " + id)
	var s := StatBlock.new()
	s.add_modifiers({"add": {"miss_chance": -0.04}})   # 명중이 좋은 장비 가정
	s.recompute()
	assert_almost_eq(Combat.miss_chance(s), 0.06, 0.0001)
	s.add_modifiers({"add": {"miss_chance": -1.0}})
	s.recompute()
	assert_almost_eq(Combat.miss_chance(s), 0.0, 0.0001, "하한 0")


func test_roll_miss_rate() -> void:
	var s := StatBlock.new()
	var n := 0
	var w := 0
	for i in 4000:
		if Combat.roll_miss(s, _rng):
			n += 1
		if Combat.roll_miss(s, _rng, true):
			w += 1
	assert_between(n, 320, 480, "4000회 중 약 10%% (%d회)" % n)
	assert_between(w, 130, 270, "약점 적중 4000회 중 약 5%% (%d회)" % w)
	s.add_modifiers({"add": {"miss_chance": -1.0}})
	s.recompute()
	assert_false(Combat.roll_miss(s, _rng), "확률 0 이면 빗나가지 않음")


func test_drone_miss_chance_separate_from_player() -> void:
	var s := StatBlock.new()
	assert_almost_eq(Combat.drone_miss_chance(s), 0.15, 0.0001, "드론 기본 빗맞을 확률 15%")
	s.add_modifiers({"add": {"miss_chance": 0.2}})
	s.recompute()
	assert_almost_eq(Combat.drone_miss_chance(s), 0.15, 0.0001, "플레이어 빗맞음 증감은 드론과 무관")
	var n := 0
	for i in 4000:
		if Combat.roll_drone_miss(s, _rng):
			n += 1
	assert_between(n, 500, 700, "4000회 중 약 15%% (%d회)" % n)


func test_drone_status_lines() -> void:
	var s := _stats_with_damage(4)
	var text := "\n".join(StatusPopup.drone_status_lines(s))
	assert_string_contains(text, "[궤도 파쇄 드론]")
	assert_string_contains(text, "궤도 파쇄 0기 + 커터 0기")
	assert_string_contains(text, "철근 드랍 +30.0%")
	assert_string_contains(text, "1타 피해: 2", "피해량 4 × 0.5")
	assert_string_contains(text, "드론 빗맞을 확률: 15.0%")
	assert_string_contains(text, "타격 주기")
	assert_string_contains(text, "드론 작업 반경: 8.0m")


func test_shockwave_defaults_and_roll() -> void:
	var s := _stats_with_damage(20)
	assert_false(Combat.roll_shockwave(s, _rng), "스킬 없으면 충격파 없음 (확률 0)")
	assert_almost_eq(Combat.shockwave_radius(s), Balance.BASE_STATS["attack_radius"] * 10.0, 0.0001, "반경 × 10")
	assert_eq(Combat.shockwave_damage(s), 1, "피해량 20 × 5% = 1")
	s.add_modifiers({"add": {"damage": 20, "shockwave_chance": 0.15}})
	s.recompute()
	assert_eq(Combat.shockwave_damage(s), 2, "피해량 40 × 5% = 2")
	var n := 0
	for i in 4000:
		if Combat.roll_shockwave(s, _rng):
			n += 1
	assert_between(n, 500, 700, "4000회 중 약 15%% (%d회)" % n)
	assert_eq(Combat.shockwave_damage(StatBlock.new()), 0, "피해량 0 이면 충격파 피해도 0")


func test_shockwave_status_lines() -> void:
	var s := _stats_with_damage(4)
	var text := "
".join(StatusPopup.shockwave_status_lines(s))
	assert_string_contains(text, "[충격파]")
	assert_string_contains(text, SkillTreeDB.get_node_def("shockwave")["name"], "미습득 안내 (충격파 스킬 이름)")
	assert_string_contains(text, "반지름 4.0m")


func test_pierce_ratio_and_amount() -> void:
	var s := _stats_with_damage(20)
	assert_eq(Combat.pierce_ratio(s, 0), 0.0, "기본은 관통 없음")
	assert_eq(Combat.pierce_amount(20, Combat.pierce_ratio(s, 0)), 0)
	s.add_modifiers({"add": {"pierce_ratio": 0.10}})
	s.recompute()
	assert_almost_eq(Combat.pierce_ratio(s, 0), 0.10, 0.0001, "바로 뒤 겹 10%")
	assert_eq(Combat.pierce_ratio(s, 1), 0.0, "pierce_ratio 는 바로 뒤 겹만")
	s.add_modifiers(WeaponDB.get_weapon("massive_breaker")["mods"])
	s.recompute()
	assert_almost_eq(Combat.pierce_ratio(s, 0), 0.30, 0.0001, "매시브 브레이커 + 스킬: 바로 뒤 = 20% + 10%")
	assert_almost_eq(Combat.pierce_ratio(s, 1), 0.15, 0.0001, "스킬 비율도 뒤 겹에 적용, 한 겹마다 × 0.5")
	assert_almost_eq(Combat.pierce_ratio(s, 2), 0.075, 0.0001, "멀수록 낮다")
	assert_eq(Combat.pierce_amount(20, 0.15), 3, "20 × 15% = 3")
	assert_eq(Combat.pierce_amount(2, 0.10), 1, "최소 1")
	assert_eq(Combat.pierce_amount(0, 0.5), 0, "앞 겹 피해 0 이면 관통도 0")


func test_weapon_pierce_traits() -> void:
	var drill: Dictionary = WeaponDB.get_weapon("hammer_drill")["mods"]["add"]
	assert_almost_eq(float(drill["pierce_ratio"]), 0.15, 0.0001, "해머드릴: 바로 뒤 겹 15%")
	var breaker: Dictionary = WeaponDB.get_weapon("massive_breaker")["mods"]["add"]
	assert_almost_eq(float(breaker["pierce_ratio"]), 0.20, 0.0001, "매시브 브레이커: 바로 뒤 20%")
	assert_between(float(breaker["pierce_falloff"]), 0.01, 0.99, "매시브 브레이커: 뒤 모든 겹, 멀수록 낮다")
	assert_false(drill.has("pierce_falloff"), "해머드릴: 바로 뒤 겹만")


func test_shockwave_pierce() -> void:
	var s := _stats_with_damage(100)
	assert_eq(Combat.shockwave_pierce_damage(s), 0, "스킬 없으면 충격파 관통 없음")
	s.add_modifiers(SkillTreeDB.get_node_def("piercing_shockwave")["mods"])
	s.recompute()
	assert_eq(Combat.shockwave_damage(s), 5, "100 × 5%")
	assert_eq(Combat.shockwave_pierce_damage(s), 1, "5 × 15% → 최소 1")
	var text := "
".join(StatusPopup.shockwave_status_lines(s))
	assert_string_contains(text, "관통")


func _stats_with_damage(amount: int) -> StatBlock:
	var s := StatBlock.new()
	s.add_modifiers({"add": {"damage": amount}})
	s.recompute()
	return s
