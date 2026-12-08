extends GutTest
## 밸런스 목표 점검 (tools/balance_sim). 목표 정의는 SimSuite.TARGETS.
## 여기서 실패하면 `run_sim.gd -- --mode=summary` 로 원인을 보고, 카드 주기라면 `--mode=sweep` 으로 다시 맞춘다.

var _summaries := {}


func before_all() -> void:
	for id in SimProfiles.ids():
		_summaries[id] = SimSuite.run_profile(id, SimSuite.seeds(SimSuite.DEFAULT_SEEDS))


func test_target_profile_meets_targets() -> void:
	var s: Dictionary = _summaries[SimSuite.TARGET_PROFILE]
	assert_eq(s["violations"], [], "기준 유형(%s) 목표 위반 없음" % SimSuite.TARGET_PROFILE)
	gut.p("기준 유형: 완료 %s일, 카드 %s" % [s["finish_median"], str(s["sample_card_days"])])


func test_card_pacing_about_every_3_days() -> void:
	var s: Dictionary = _summaries[SimSuite.TARGET_PROFILE]
	var fc: Array = SimSuite.TARGETS["card_first_day"]
	var g: Array = SimSuite.TARGETS["card_gap"]
	assert_between(s["first_card_min"], fc[0], fc[1], "첫 카드 최소일")
	assert_between(s["first_card_max"], fc[0], fc[1], "첫 카드 최대일")
	assert_between(s["gap_min"], g[0], g[1], "카드 간격 최소")
	assert_between(s["gap_max"], g[0], g[1], "카드 간격 최대")


func test_all_required_profiles_finish() -> void:
	for id in _summaries:
		if not SimProfiles.get_profile(id)["must_finish"]:
			continue
		var s: Dictionary = _summaries[id]
		assert_eq(s["unfinished"], 0, "%s: 모든 시드가 끝까지 진행" % id)
		if s["unfinished"] == 0:
			assert_lte(s["finish_max"], SimSuite.TARGETS["max_days"], "%s: %d일 안에 완료" % [id, SimSuite.TARGETS["max_days"]])


func test_profiles_are_valid() -> void:
	var targets := ["weapon"] + ShopDB.ORDER
	for id in SimProfiles.ids():
		var p := SimProfiles.get_profile(id)
		for key in ["name", "work_efficiency", "skills", "shop", "shop_order", "cards", "card_order", "reads_lore", "must_finish"]:
			assert_true(p.has(key), "%s.%s 필드" % [id, key])
		for t in p["shop_order"]:
			assert_has(targets, t, "%s: 구매 대상 %s 유효" % [id, t])
		for c in p["card_order"]:
			assert_true(CardDB.CARDS.has(c), "%s: 카드 %s 유효" % [id, c])


func test_sim_uses_real_floor_model() -> void:
	var fm := ProgressionSim.floor_model()
	assert_eq(fm["pieces"], Building.ceiling_layout().size() + Building.wall_layout().size(), "조각 수 = 실제 평면")


func test_sim_models_pierce() -> void:
	var fm := ProgressionSim.floor_model()
	var behind: Array = fm["pierce_behind"]
	assert_eq(behind.size(), maxi(Balance.CEILING_LAYERS, Balance.EXTERIOR_WALL_LAYERS) - 1, "최대 뒤 겹 수")
	assert_between(float(behind[0]), 0.1, 1.0, "바로 뒤 겹이 있는 비율")
	assert_lt(float(behind[1]), float(behind[0]), "더 뒤 겹은 더 드물다")
	var s := StatBlock.new()
	s.add_modifiers({"add": {"damage": 20}})
	s.recompute()
	assert_eq(ProgressionSim._expected_pierce(s), 0.0, "관통 없으면 0")
	s.add_modifiers({"add": {"pierce_ratio": 0.15}})
	s.recompute()
	var near_only := ProgressionSim._expected_pierce(s)
	assert_gt(near_only, 0.0, "관통 피해가 진행 모델에 들어간다")
	s.add_modifiers({"add": {"pierce_falloff": 0.5}})
	s.recompute()
	assert_gt(ProgressionSim._expected_pierce(s), near_only, "감쇠 관통은 더 뒤 겹까지")
