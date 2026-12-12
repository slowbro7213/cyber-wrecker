extends GutTest
## GameState 구매 규칙: 무기, 부관 청구 아이템, 스킬트리 개방.


func before_each() -> void:
	GameState.reset_new_game()


func after_all() -> void:
	GameState.reset_new_game()   # 드론 등 청구 상태가 뒤 테스트(통합 흐름)로 새지 않게


func test_weapon_crafting_requires_fabrication_skill() -> void:
	GameState.add_resource(Res.AGGREGATE, 1000)
	assert_false(GameState.has_feature(SkillTreeDB.FEATURE_WEAPON_CRAFTING), "처음엔 무기 제조 잠김")
	assert_false(GameState.craft_weapon("morningstar"), "제조술 없이 무기 제조 불가")
	GameState.add_demolition(15.0)
	assert_true(GameState.buy_skill("actuator_stability"), "Level 1 습득")
	assert_true(GameState.buy_skill("fabrication"), "Level 2 제조술 습득")
	assert_true(GameState.has_feature(SkillTreeDB.FEATURE_WEAPON_CRAFTING), "제조술 → 무기 제조 해금")


func test_massive_breaker_is_resource_side_weapon() -> void:
	var mb := WeaponDB.get_weapon("massive_breaker")
	var drill := WeaponDB.get_weapon("hammer_drill")
	assert_eq(WeaponDB.weapon_name("massive_breaker"), "브레이커")
	assert_eq(int(mb["tier"]), int(drill["tier"]), "해머드릴과 같은 티어 (곁가지)")
	assert_true(WeaponDB.ORDER.has("massive_breaker"), "제조 목록에 있음")
	assert_false(WeaponDB.upgrade_path().has("massive_breaker"), "주 진행 경로에는 없음")
	assert_eq((mb["cost"] as Dictionary).keys(), ["aggregate", "rebar"], "요구 자원: 골재, 철근")
	var add: Dictionary = mb["mods"]["add"]
	assert_gt(float(add["energy_per_attack"]), float(drill["mods"]["add"]["energy_per_attack"]), "에너지를 많이 소모")
	assert_lt(float(add["attack_speed"]), 0.0, "공격 속도 감소")
	assert_gt(float(mb["mods"]["mul"]["resource_yield"]), 0.0, "자원 드랍양 증가")
	assert_gt(float(add["drop_chance_rebar"]), 0.0, "철근 드랍율 증가")
	assert_true((mb["harvest"] as Array).has("rebar"), "철근 채취")


func test_equipped_weapons_have_halved_radius_range_and_longer_swing_cycle() -> void:
	GameState.skills.assign(["actuator_stability", "fabrication"])
	GameState.add_resource(Res.AGGREGATE, 10000)
	GameState.add_resource(Res.REBAR, 100)
	var original_speeds := {
		"sledgehammer": 1.2, "morningstar": 1.1, "warhammer": 1.4,
		"hammer_drill": 1.4, "massive_breaker": 1.05,
	}
	var radii := {
		"sledgehammer": 0.1, "morningstar": 0.1, "warhammer": 0.15,
		"hammer_drill": 0.15, "massive_breaker": 0.15,
	}
	var ranges := {
		"sledgehammer": 1.5, "morningstar": 1.5, "warhammer": 3.0,
		"hammer_drill": 3.0, "massive_breaker": 3.0,
	}
	for id: String in WeaponDB.ORDER:
		if id != WeaponDB.DEFAULT_WEAPON:
			assert_true(GameState.craft_weapon(id), id)
		assert_eq(GameState.equipped_weapon, id)
		assert_almost_eq(Combat.attack_radius(GameState.stats, false), float(radii[id]), 0.0001, id)
		assert_almost_eq(GameState.stat("attack_range"), float(ranges[id]), 0.0001, id)
		var cycle := Balance.swing_cycle(GameState.stat("attack_speed"))
		assert_almost_eq(cycle, 1.5 / float(original_speeds[id]), 0.0001, id)


func test_weapon_crafting() -> void:
	GameState.skills.assign(["actuator_stability", "fabrication"])
	GameState.recalc_stats()
	assert_false(GameState.craft_weapon("morningstar"), "자원 부족 시 무기 제조 실패")
	GameState.add_resource(Res.AGGREGATE, 1000)
	assert_true(GameState.craft_weapon("morningstar"), "무기 제조 성공")
	assert_false(GameState.craft_weapon("morningstar"), "이미 가진 무기는 다시 제조하지 않음")
	assert_eq(GameState.equipped_weapon, "morningstar", "제조 시 자동 장착")
	assert_almost_eq(GameState.stat("damage"), 5.0, 0.0001, "모닝스타 피해량 4 + 액츄에이터 안정성 강화 1")
	assert_eq(GameState.get_res(Res.AGGREGATE), 850, "비용 차감")


func test_item_level_up_raises_cost() -> void:
	GameState.add_resource(Res.AGGREGATE, 1000)
	assert_true(GameState.buy_item("weapon_reinforce"), "아이템 구매")
	assert_eq(GameState.item_level("weapon_reinforce"), 1, "아이템 레벨업")
	assert_gt(int(GameState.item_next_cost("weapon_reinforce")["aggregate"]),
		int(ShopDB.cost_for("weapon_reinforce", 0)["aggregate"]), "비용 증가")


func test_skill_unlocks_by_parent() -> void:
	assert_true(GameState.is_skill_unlocked("actuator_stability"), "루트(Level 1)는 처음부터 개방")
	assert_false(GameState.is_skill_unlocked("battery_cell"), "부모 미습득 → 배터리 셀 잠김")
	GameState.add_demolition(500.0)
	var dmg0 := GameState.stat("damage")   # 기본 무기(오함마) 포함
	assert_false(GameState.buy_skill("battery_cell"), "잠긴 스킬은 습득 불가")
	assert_true(GameState.buy_skill("actuator_stability"), "Level 1 습득")
	assert_almost_eq(GameState.stat("damage") - dmg0, 1.0, 0.0001, "액츄에이터 안정성 강화 = 피해 +1")
	assert_true(GameState.is_skill_unlocked("battery_cell"), "부모 습득 → 배터리 셀 개방")
	assert_false(GameState.is_skill_unlocked("wide_impact"), "다른 가지(스윙 리듬 아래)는 아직 잠김")
	var energy_before := GameState.stat("energy_max")
	assert_true(GameState.buy_skill("battery_cell"), "배터리 셀 습득")
	assert_almost_eq(GameState.stat("energy_max") - energy_before, 20.0, 0.0001, "배터리 셀은 최대 에너지 +20 만")
	assert_almost_eq(GameState.stat("damage") - dmg0, 1.0, 0.0001, "피해는 부모 효과(+1)만, 중복 없음")
	assert_false(GameState.buy_skill("battery_cell"), "같은 스킬 재습득 불가")


func test_old_skill_id_migrates() -> void:
	var dmg0 := GameState.stat("damage")
	GameState.from_dict({"skills": ["grip", "battery_cell", "unknown_skill"]})
	assert_eq(GameState.skills, ["actuator_stability", "battery_cell"] as Array[String], "grip → 액츄에이터 안정성 강화, 없는 id 는 버림")
	assert_almost_eq(GameState.stat("damage") - dmg0, 1.0, 0.0001, "옮긴 스킬 효과 적용")


func test_item_level_caps() -> void:
	assert_eq(int(ShopDB.get_item("demolition_drone")["max_level"]), 1, "궤도 파쇄 드론 최대 1기")
	assert_eq(int(ShopDB.get_item("cutter_drone")["max_level"]), 1, "커터 드론 최대 1기")
	assert_eq(int(ShopDB.get_item("battery_pack")["max_level"]), 3, "배터리 팩 최대 Lv.3")
	assert_eq(int(ShopDB.get_item("weapon_reinforce")["max_level"]), 3, "무기 강화 최대 Lv.3")
	GameState.add_resource(Res.AGGREGATE, 100000)
	assert_true(GameState.buy_item("demolition_drone"), "드론 1기 청구")
	assert_false(GameState.buy_item("demolition_drone"), "2기째는 청구 불가")


func test_old_save_item_levels_clamped() -> void:
	GameState.from_dict({"item_levels": {"demolition_drone": 5, "weapon_reinforce": 10, "unknown_item": 2}})
	assert_eq(GameState.item_level("demolition_drone"), 1, "옛 세이브 드론 5기 → 1기")
	assert_eq(GameState.item_level("weapon_reinforce"), 3, "옛 세이브 Lv.10 → Lv.3")
	assert_eq(int(GameState.stat("drone_count")), 1, "스탯도 상한 기준")


func test_shop_items_belong_to_sub_tabs() -> void:
	var total := 0
	for tab: String in ShopDB.TABS:
		total += ShopDB.items_in_tab(tab).size()
	assert_eq(total, ShopDB.ORDER.size(), "모든 청구 항목이 서브탭 하나에 속함")
	for id: String in ShopDB.ORDER:
		assert_true(ShopDB.TABS.has(ShopDB.get_item(id)["tab"]), "%s 의 tab 이 TABS 에 있음" % id)
	assert_eq(ShopDB.items_in_tab("equipment"), ["auto_collector", "demolition_drone", "cutter_drone", "radar_drone",
		"robot_dog", "robot_dog_damage", "robot_dog_speed", "robot_dog_range"] as Array[String])
	assert_eq(ShopDB.items_in_tab("module"), ["battery_pack", "weapon_reinforce", "magnet_module"] as Array[String])
	assert_true(ShopDB.items_in_tab("device").is_empty(), "장치 탭은 아직 비어 있음")


func test_robot_dog_upgrades_require_robot_dog() -> void:
	GameState.add_resource(Res.AGGREGATE, 100000)
	for id: String in ["robot_dog_damage", "robot_dog_speed", "robot_dog_range"]:
		assert_eq(ShopDB.required_item(id), "robot_dog", "%s 선행 = 로봇개" % id)
		assert_false(GameState.is_item_unlocked(id), "로봇개 없으면 잠김")
		assert_false(GameState.buy_item(id), "로봇개 없이 강화 청구 불가")
	assert_true(GameState.is_item_unlocked("robot_dog"), "선행이 없으면 열려 있음")
	assert_true(GameState.buy_item("robot_dog"))
	assert_eq(GameState.stat("robot_dog_count"), 1.0)
	var dmg := GameState.stat("robot_dog_damage_ratio")
	var speed := GameState.stat("robot_dog_speed")
	var reach := GameState.stat("robot_dog_range")
	assert_true(GameState.buy_item("robot_dog_damage"), "로봇개 청구 후 강화 가능")
	assert_true(GameState.buy_item("robot_dog_speed"))
	assert_true(GameState.buy_item("robot_dog_range"))
	assert_gt(GameState.stat("robot_dog_damage_ratio"), dmg, "피해 강화")
	assert_gt(GameState.stat("robot_dog_speed"), speed, "이동 속도 강화")
	assert_gt(GameState.stat("robot_dog_range"), reach, "사거리 강화")


func test_shop_requires_points_to_real_items() -> void:
	for id: String in ShopDB.ORDER:
		var req := ShopDB.required_item(id)
		if not req.is_empty():
			assert_true(ShopDB.ITEMS.has(req), "%s.requires = %s 유효" % [id, req])
			assert_ne(req, id, "자기 자신을 요구하지 않음")


func test_robot_dog_base_range_reaches_ceiling() -> void:
	# 바닥에 선 로봇개 머리에서 천장 아랫면까지 닿아야 천장도 때린다
	var ceiling_bottom := Balance.CEILING_HEIGHT - Balance.SLAB_THICKNESS * 0.5
	assert_gte(Balance.BASE_STATS["robot_dog_range"] + RobotDog.EYE_HEIGHT, ceiling_bottom, "기본 사거리로 천장에 닿음")
