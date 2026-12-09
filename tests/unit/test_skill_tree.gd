extends GutTest
## 스킬트리 데이터(레벨·부모 구조) 무결성과 노드 그래프 UI(배치·상태·설명창).


func before_each() -> void:
	GameState.reset_new_game()


func test_level_structure() -> void:
	assert_eq(SkillTreeDB.LEVELS[0]["nodes"].size(), 1, "Level 1 은 스킬 1개")
	assert_eq(SkillTreeDB.LEVELS[0]["nodes"][0]["id"], "actuator_stability", "Level 1 = 액츄에이터 안정성 강화")
	assert_eq(SkillTreeDB.skill_name(SkillTreeDB.LEVELS[0]["nodes"][0]["id"]), "액츄에이터 안정성 강화")
	assert_lte(SkillTreeDB.LEVELS.size(), SkillTreeDB.MAX_LEVEL, "레벨 수 ≤ 최대 레벨")
	assert_eq(SkillTreeDB.MAX_LEVEL, 12, "최대 레벨 12")
	assert_eq(SkillTreeDB.level_of("battery_cell"), 2, "보조 배터리 셀은 Level 2")
	assert_eq(SkillTreeDB.parents_of("battery_cell"), ["actuator_stability"] as Array[String], "배터리 셀의 선행 = 액츄에이터")
	assert_eq(SkillTreeDB.level_of("fabrication"), 2, "제조술은 Level 2")
	assert_eq(SkillTreeDB.get_node_def("fabrication")["unlocks"], SkillTreeDB.FEATURE_WEAPON_CRAFTING, "제조술 = 무기 제조 해금")
	assert_eq(int(SkillTreeDB.get_node_def("fabrication")["cost"]), 10, "제조술 비용 10")


func test_energy_chain_level_3_to_6() -> void:
	var chain := ["battery_cell", "dense_cell_pack", "solid_state_cell", "supercap_bank", "fusion_microcell"]
	for i in range(1, chain.size()):
		var node := SkillTreeDB.get_node_def(chain[i])
		assert_eq(SkillTreeDB.level_of(chain[i]), i + 2, "%s 는 Level %d" % [chain[i], i + 2])
		assert_eq(SkillTreeDB.parents_of(chain[i]), [chain[i - 1]] as Array[String], "%s 의 선행 = %s" % [chain[i], chain[i - 1]])
		assert_gt(float(node["mods"]["add"]["energy_max"]), 0.0, "최대 에너지 증가")
		assert_gt(int(node["cost"]), int(SkillTreeDB.get_node_def(chain[i - 1])["cost"]), "비용은 레벨이 오를수록 증가")
	assert_false(SkillTreeDB.is_unlocked("dense_cell_pack", ["actuator_stability"]), "배터리 셀 없이는 잠김")
	assert_true(SkillTreeDB.is_unlocked("dense_cell_pack", ["actuator_stability", "battery_cell"]))


func test_power_saving_chain_level_3_to_5() -> void:
	var chain := ["battery_cell", "low_power", "heat_recovery", "adaptive_power"]
	for i in range(1, chain.size()):
		var node := SkillTreeDB.get_node_def(chain[i])
		assert_eq(SkillTreeDB.level_of(chain[i]), i + 2, "%s 는 Level %d" % [chain[i], i + 2])
		assert_eq(SkillTreeDB.parents_of(chain[i]), [chain[i - 1]] as Array[String], "%s 의 선행 = %s" % [chain[i], chain[i - 1]])
		assert_lt(float(node["mods"]["mul"]["energy_drain"]), 0.0, "초당 에너지 소모 감소")
	var s := StatBlock.new()
	for id in chain:
		s.add_modifiers(SkillTreeDB.get_node_def(id)["mods"])
	s.recompute()
	assert_almost_eq(s.get_value("energy_drain"), 2.0 * (1.0 - 0.35), 0.0001, "세 스킬 합산 -35%")


func test_multi_parent_nodes_need_all_parents() -> void:
	var cases := {
		"overclock": ["heavy_blow", "solid_state_cell"],
		"recoil_recovery": ["heat_recovery", "wide_impact"],
		"shockwave": ["heavy_blow", "precision"],
	}
	for id: String in cases:
		var need: Array = cases[id]
		assert_eq(SkillTreeDB.parents_of(id), Array(need, TYPE_STRING, "", null), "%s 선행" % id)
		assert_false(SkillTreeDB.is_unlocked(id, [need[0]]), "%s: 선행 하나만으로는 잠김" % id)
		assert_true(SkillTreeDB.is_unlocked(id, need), "%s: 선행 모두 → 개방" % id)


func test_attack_energy_and_shockwave_chains() -> void:
	var energy := ["recoil_recovery", "kinetic_buffer", "servo_tuning", "lossless_drive"]
	for i in energy.size():
		assert_eq(SkillTreeDB.level_of(energy[i]), 5 + i, "%s 는 Level %d" % [energy[i], 5 + i])
		assert_lt(float(SkillTreeDB.get_node_def(energy[i])["mods"]["mul"]["energy_per_attack"]), 0.0, "공격당 에너지 감소")
	assert_eq(SkillTreeDB.level_of("shockwave"), 5)
	assert_almost_eq(float(SkillTreeDB.get_node_def("shockwave")["mods"]["add"]["shockwave_chance"]), 0.15, 0.0001)
	assert_eq(SkillTreeDB.level_of("resonance_tuning"), 6)
	assert_eq(SkillTreeDB.parents_of("resonance_amplifier"), ["resonance_tuning"] as Array[String], "확률 L7")
	var radius := ["wave_spread", "long_wave", "seismic_wave"]
	var damage := ["wave_focus", "pressure_wave", "shatter_wave", "collapse_resonance"]
	for chain: Array in [radius, damage]:
		assert_eq(SkillTreeDB.parents_of(chain[0]), ["resonance_tuning"] as Array[String], "L6 확률 스킬에서 갈라짐")
		for i in chain.size():
			assert_eq(SkillTreeDB.level_of(chain[i]), 7 + i)
	assert_eq(SkillTreeDB.level_of("seismic_wave"), 9, "범위는 Level 9 까지")
	assert_eq(SkillTreeDB.level_of("collapse_resonance"), 10, "피해는 Level 10 까지")


func test_resource_yield_chain_level_4_to_8() -> void:
	var chain := ["recycler", "nano_crusher", "atomic_sieve", "plasma_refinery", "matter_resynth"]
	assert_eq(SkillTreeDB.skill_name("recycler"), "분광 선별 회수", "선별 재활용 → SF 이름")
	for i in chain.size():
		assert_eq(SkillTreeDB.level_of(chain[i]), 4 + i, "%s 는 Level %d" % [chain[i], 4 + i])
		assert_gt(float(SkillTreeDB.get_node_def(chain[i])["mods"]["mul"]["resource_yield"]), 0.0, "자원 획득 배율 증가")
		if i > 0:
			assert_eq(SkillTreeDB.parents_of(chain[i]), [chain[i - 1]] as Array[String], "%s 의 선행 = %s" % [chain[i], chain[i - 1]])


func test_drop_chance_chain_level_6_to_10() -> void:
	var chain := [["rebar_resonance", "rebar"], ["fiber_scan", "wood"], ["conductor_tracer", "copper"],
		["silicate_separator", "glass"], ["polymer_catalyst", "rubber"]]
	assert_eq(SkillTreeDB.parents_of("rebar_resonance"), ["nano_crusher"] as Array[String], "철근 = 회수 계열 L5 선행")
	for i in chain.size():
		var id: String = chain[i][0]
		var stat: String = Balance.DROP_CHANCE_STATS[chain[i][1]]
		assert_eq(SkillTreeDB.level_of(id), 6 + i, "%s 는 Level %d" % [id, 6 + i])
		assert_gt(float(SkillTreeDB.get_node_def(id)["mods"]["add"][stat]), 0.0, "%s 드랍 확률 증가" % chain[i][1])
		if i > 0:
			assert_eq(SkillTreeDB.parents_of(id), [chain[i - 1][0]] as Array[String], "%s 의 선행" % id)
			assert_lt(int(Res.VALUE[chain[i - 1][1]]), int(Res.VALUE[chain[i][1]]), "가치가 낮은 자원부터")


func test_weak_spot_branches_level_7_to_12() -> void:
	assert_eq(SkillTreeDB.parents_of("stress_mapping"),
		["kinetic_buffer", "swing_rhythm", "adaptive_power"] as Array[String], "L7 선행 3개 (첫 선행은 L6)")
	assert_false(SkillTreeDB.is_unlocked("stress_mapping", ["kinetic_buffer", "swing_rhythm"]), "선행 하나라도 없으면 잠김")
	var chance := ["stress_mapping", "fatigue_scanner", "ultrasonic_probe", "collapse_forecast"]
	for i in chance.size():
		assert_eq(SkillTreeDB.level_of(chance[i]), 7 + i)
		assert_gt(float(SkillTreeDB.get_node_def(chance[i])["mods"]["add"]["weak_spot_chance"]), 0.0, "약점 발생 확률 증가")
	for id in ["weak_chain", "weak_burst"]:
		assert_eq(SkillTreeDB.level_of(id), 10)
		assert_eq(SkillTreeDB.parents_of(id), ["ultrasonic_probe"] as Array[String], "%s 선행 = L9 초음파 탐상" % id)
	var branches := {
		"weak_chain_radius": ["chain_leap_coil", "chain_long_link"],
		"weak_chain_damage_ratio": ["resonant_conductor", "resonance_overload"],
		"weak_chain_count": ["multi_target_calc", "swarm_collapse"],
		"weak_hit_radius_bonus": ["burst_amplifier", "structural_rupture"],
	}
	for stat: String in branches:
		var chain: Array = branches[stat]
		var root: String = "weak_burst" if stat == "weak_hit_radius_bonus" else "weak_chain"
		assert_eq(SkillTreeDB.parents_of(chain[0]), [root] as Array[String])
		assert_eq(SkillTreeDB.parents_of(chain[1]), [chain[0]] as Array[String])
		assert_eq(SkillTreeDB.level_of(chain[0]), 11)
		assert_eq(SkillTreeDB.level_of(chain[1]), 12)
	var s := StatBlock.new()
	for id in ["weak_chain", "multi_target_calc", "swarm_collapse"]:
		s.add_modifiers(SkillTreeDB.get_node_def(id)["mods"])
	s.recompute()
	assert_eq(int(s.get_value("weak_chain_count")), 6, "최대 연쇄 2 → 4 → 6")


func test_orbital_drone_damage_and_range_chains() -> void:
	assert_eq(SkillTreeDB.level_of("drone_power_link"), 6)
	assert_eq(SkillTreeDB.parents_of("drone_power_link"), ["adaptive_power", "shockwave"] as Array[String],
		"L6 드론 피해 = 적응형 전력 관리 + 고압 충격파 선행")
	assert_false(SkillTreeDB.is_unlocked("drone_power_link", ["adaptive_power"]), "선행 하나라도 없으면 잠김")
	var damage := ["drone_power_link", "drone_impact_core", "drone_resonant_blade", "drone_molecular_cutter"]
	var s := StatBlock.new()
	for i in damage.size():
		assert_eq(SkillTreeDB.level_of(damage[i]), 6 + i)
		if i > 0:
			assert_eq(SkillTreeDB.parents_of(damage[i]), [damage[i - 1]] as Array[String])
		s.add_modifiers(SkillTreeDB.get_node_def(damage[i])["mods"])
	assert_eq(SkillTreeDB.parents_of("orbit_thrusters"), ["drone_impact_core", "resonance_tuning"] as Array[String],
		"L8 드론 반경 = L7 드론 충격 코어 + 충격파 위상 동기화 선행")
	var reach := ["orbit_thrusters", "orbit_radar", "swarm_orbit_control"]
	for i in reach.size():
		assert_eq(SkillTreeDB.level_of(reach[i]), 8 + i)
		if i > 0:
			assert_eq(SkillTreeDB.parents_of(reach[i]), [reach[i - 1]] as Array[String])
		s.add_modifiers(SkillTreeDB.get_node_def(reach[i])["mods"])
	s.recompute()
	assert_almost_eq(s.get_value("drone_damage_ratio"), 1.2, 0.0001, "드론 피해 50% → 75% → … → 120%")
	assert_almost_eq(s.get_value("drone_range"), 14.0, 0.0001, "드론 작업 반경 8 → 14m")


func test_level7_crit_speed_and_luck_chain() -> void:
	for id in ["impact_prediction", "joint_accelerator"]:
		assert_eq(SkillTreeDB.level_of(id), 7)
		assert_eq(SkillTreeDB.parents_of(id), ["kinetic_buffer", "heavy_blow"] as Array[String],
			"%s 선행 = 운동에너지 버퍼 + 중타격" % id)
	assert_gt(float(SkillTreeDB.get_node_def("impact_prediction")["mods"]["add"]["crit_chance"]), 0.0)
	assert_gt(float(SkillTreeDB.get_node_def("joint_accelerator")["mods"]["add"]["attack_speed"]), 0.0)
	assert_eq(SkillTreeDB.skill_name("quark_luck"), "쿼크의 행운")
	assert_eq(SkillTreeDB.level_of("quark_luck"), 10)
	assert_eq(SkillTreeDB.parents_of("quark_luck"), ["seismic_wave", "conductor_tracer"] as Array[String],
		"선행 = 인공 지진파 + 전도체 추적기")
	assert_string_contains(SkillTreeDB.skill_desc("quark_luck"), "설명 불가능한")
	var chain := ["quark_luck", "uncertainty_amplifier", "many_worlds_harvest"]
	var prev_mult := 0.0
	var s := StatBlock.new()
	for i in chain.size():
		assert_eq(SkillTreeDB.level_of(chain[i]), 10 + i)
		if i > 0:
			assert_eq(SkillTreeDB.parents_of(chain[i]), [chain[i - 1]] as Array[String])
		s.add_modifiers(SkillTreeDB.get_node_def(chain[i])["mods"])
		s.recompute()
		assert_gt(s.get_value("luck_yield_mult"), prev_mult, "상위 스킬일수록 행운 자원량 증가")
		prev_mult = s.get_value("luck_yield_mult")
	for id in ["quantum_fluctuation", "probability_bias"]:
		assert_eq(SkillTreeDB.level_of(id), 12)
		assert_eq(SkillTreeDB.parents_of(id), ["uncertainty_amplifier"] as Array[String])
		s.add_modifiers(SkillTreeDB.get_node_def(id)["mods"])
	s.recompute()
	assert_almost_eq(s.get_value("luck_chance"), 0.01, 0.00001, "행운 확률 0.5% + 0.25% + 0.25% = 1%")


func test_attack_speed_and_move_speed_nodes() -> void:
	var attack := {
		"tempo_governor": [4, ["low_power", "swing_rhythm"]],
		"strike_scheduler": [9, ["conductor_tracer", "impact_prediction"]],
		"collapse_cadence": [11, ["collapse_forecast", "joint_accelerator"]],
	}
	var move := {
		"fusion_leg_drive": [7, ["fusion_microcell"]],
		"stride_overdrive": [10, ["limiter_release", "plasma_refinery"]],
		"swarm_escort_vector": [11, ["swarm_orbit_control", "collapse_forecast"]],
	}
	var s := StatBlock.new()
	var speed0 := s.get_value("move_speed")
	for group in [attack, move]:
		for id: String in group:
			assert_eq(SkillTreeDB.level_of(id), int(group[id][0]), "%s 레벨" % id)
			var want: Array[String] = []
			want.assign(group[id][1])
			var got := SkillTreeDB.parents_of(id)
			got.sort()
			want.sort()
			assert_eq(got, want, "%s 선행" % id)
			s.add_modifiers(SkillTreeDB.get_node_def(id)["mods"])
	s.recompute()
	assert_almost_eq(s.get_value("attack_speed") - Balance.BASE_STATS["attack_speed"], 0.55, 0.0001, "공속 +0.1/+0.2/+0.25")
	assert_almost_eq(s.get_value("move_speed"), speed0 * 1.4, 0.0001, "이동 속도 +10/+15/+15%")


func test_miss_reduction_and_graze_damage_nodes() -> void:
	var nodes := {
		"servo_trajectory_fix": [9, ["servo_supercharger", "servo_tuning"]],
		"gravity_lock": [10, ["gravity_strike", "lossless_drive"]],
		"probability_aim": [11, ["quark_luck", "strike_scheduler"]],
		"glancing_transfer": [6, ["recoil_recovery", "tempo_governor"]],
		"residual_impact": [7, ["glancing_transfer"]],
		"graze_resonance": [9, ["long_wave", "residual_impact"]],
	}
	var s := StatBlock.new()
	for id: String in nodes:
		assert_eq(SkillTreeDB.level_of(id), int(nodes[id][0]), "%s 레벨" % id)
		var want: Array[String] = []
		want.assign(nodes[id][1])
		var got := SkillTreeDB.parents_of(id)
		got.sort()
		want.sort()
		assert_eq(got, want, "%s 선행" % id)
		s.add_modifiers(SkillTreeDB.get_node_def(id)["mods"])
	s.recompute()
	assert_almost_eq(s.get_value("miss_chance"), 0.03, 0.0001, "빗나감 10% - 2 - 2 - 3 = 3%")
	assert_almost_eq(s.get_value("miss_damage_ratio"), 0.3, 0.0001, "빗나감 시 피해 10% × 3")


func test_attack_radius_nodes() -> void:
	assert_eq(SkillTreeDB.level_of("load_path_strike"), 4)
	assert_eq(SkillTreeDB.parents_of("load_path_strike"), ["precision", "wide_impact"] as Array[String])
	assert_eq(SkillTreeDB.level_of("fusion_impact_field"), 10)
	assert_eq(SkillTreeDB.parents_of("fusion_impact_field"), ["ultrasonic_probe", "fusion_microcell"] as Array[String])
	assert_eq(SkillTreeDB.level_of("plasma_shock_shell"), 11)
	assert_eq(SkillTreeDB.parents_of("plasma_shock_shell"), ["fusion_impact_field"] as Array[String])
	var s := StatBlock.new()
	for id in ["load_path_strike", "fusion_impact_field", "plasma_shock_shell"]:
		s.add_modifiers(SkillTreeDB.get_node_def(id)["mods"])
	s.recompute()
	assert_almost_eq(s.get_value("attack_radius") - Balance.BASE_STATS["attack_radius"], 0.45, 0.0001,
		"공격 반경 +0.1 / +0.15 / +0.2")


func test_execute_chain_level_8_to_10() -> void:
	assert_eq(SkillTreeDB.parents_of("singularity_strike"), ["resonance_amplifier", "fusion_leg_drive"] as Array[String],
		"L8 일격 = 팔뚝 축압기 + 융합 각부 구동기 선행")
	var chain := ["singularity_strike", "critical_fracture_calc", "structural_erasure"]
	var s := StatBlock.new()
	var prev := 0.0
	for i in chain.size():
		assert_eq(SkillTreeDB.level_of(chain[i]), 8 + i)
		if i > 0:
			assert_eq(SkillTreeDB.parents_of(chain[i]), [chain[i - 1]] as Array[String])
		s.add_modifiers(SkillTreeDB.get_node_def(chain[i])["mods"])
		s.recompute()
		assert_gt(s.get_value("execute_chance"), prev, "레벨이 오를수록 일격 확률 상승")
		prev = s.get_value("execute_chance")
		if i == 0:
			assert_almost_eq(prev, 0.03, 0.0001, "초기 일격률 3%")
	assert_almost_eq(prev, 0.08, 0.0001, "3 + 2 + 3 = 8%")


func test_pierce_skills() -> void:
	assert_eq(SkillTreeDB.level_of("resonant_pierce"), 7)
	assert_eq(SkillTreeDB.parents_of("resonant_pierce"), ["amp_head", "rebar_resonance"] as Array[String],
		"L7 관통 = 출력 증폭 헤드 + 자기 공명 탐지 선행")
	assert_eq(SkillTreeDB.level_of("piercing_shockwave"), 9)
	assert_eq(SkillTreeDB.parents_of("piercing_shockwave"), ["singularity_strike"] as Array[String])
	var s := StatBlock.new()
	s.add_modifiers(SkillTreeDB.get_node_def("resonant_pierce")["mods"])
	s.add_modifiers(SkillTreeDB.get_node_def("piercing_shockwave")["mods"])
	s.recompute()
	assert_almost_eq(s.get_value("pierce_ratio"), 0.10, 0.0001, "바로 뒤 겹 +10%")
	assert_almost_eq(s.get_value("shockwave_pierce_ratio"), 0.15, 0.0001, "충격파 관통 +15%")


func test_pierce_upper_chains() -> void:
	var chains := [
		["pierce_ratio", 7, ["resonant_pierce", "harmonic_pierce", "deep_resonance_drive"], 0.25],
		["shockwave_pierce_ratio", 9, ["piercing_shockwave", "focused_pierce_wave", "singularity_pierce_wave"], 0.40],
	]
	for c: Array in chains:
		var stat: String = c[0]
		var ids: Array = c[2]
		var s := StatBlock.new()
		var prev := 0.0
		for i in ids.size():
			assert_eq(SkillTreeDB.level_of(ids[i]), int(c[1]) + i, "%s 레벨" % ids[i])
			if i > 0:
				assert_eq(SkillTreeDB.parents_of(ids[i]), [ids[i - 1]] as Array[String], "%s 선행" % ids[i])
			s.add_modifiers(SkillTreeDB.get_node_def(ids[i])["mods"])
			s.recompute()
			assert_gt(s.get_value(stat), prev, "레벨이 오를수록 %s 증가" % stat)
			prev = s.get_value(stat)
		assert_almost_eq(prev, float(c[3]), 0.0001, "%s 합계" % stat)


func test_omni_reclaim_raises_all_drop_chances() -> void:
	assert_eq(SkillTreeDB.level_of("omni_reclaim"), 12)
	assert_eq(SkillTreeDB.parents_of("omni_reclaim"), ["stride_overdrive", "polymer_catalyst"] as Array[String])
	var s := StatBlock.new()
	s.add_modifiers(SkillTreeDB.get_node_def("omni_reclaim")["mods"])
	s.recompute()
	for res_id: String in Balance.DROP_CHANCE_STATS:
		assert_almost_eq(s.get_value(Balance.DROP_CHANCE_STATS[res_id]), 0.05, 0.0001, "%s 드랍 +5%%p" % res_id)


func test_sweep_barrage_raises_speed_and_radius() -> void:
	assert_eq(SkillTreeDB.level_of("sweep_barrage"), 10)
	assert_eq(SkillTreeDB.parents_of("sweep_barrage"), ["strike_scheduler", "load_path_strike"] as Array[String])
	var add: Dictionary = SkillTreeDB.get_node_def("sweep_barrage")["mods"]["add"]
	assert_gt(float(add["attack_speed"]), 0.0, "공격 속도 증가")
	assert_gt(float(add["attack_radius"]), 0.0, "공격 반경 증가")


func test_signal_amplifier_widens_pickup_radius() -> void:
	assert_eq(SkillTreeDB.level_of("signal_amplifier"), 3)
	assert_eq(SkillTreeDB.parents_of("signal_amplifier"), ["scavenger"] as Array[String])
	assert_gt(float(SkillTreeDB.get_node_def("signal_amplifier")["mods"]["add"]["pickup_radius"]), 0.0, "습득 반경 증가")


func test_attack_range_nodes() -> void:
	assert_eq(SkillTreeDB.level_of("telescopic_arm"), 4)
	assert_eq(SkillTreeDB.parents_of("telescopic_arm"), ["signal_amplifier"] as Array[String])
	assert_eq(SkillTreeDB.level_of("lunge_predictor"), 10)
	assert_eq(SkillTreeDB.parents_of("lunge_predictor"), ["quantum_timing", "fusion_leg_drive"] as Array[String])
	assert_eq(SkillTreeDB.level_of("field_extended_head"), 11)
	assert_eq(SkillTreeDB.parents_of("field_extended_head"), ["sweep_barrage"] as Array[String])
	var s := StatBlock.new()
	for id in ["telescopic_arm", "lunge_predictor", "field_extended_head"]:
		s.add_modifiers(SkillTreeDB.get_node_def(id)["mods"])
	s.recompute()
	assert_almost_eq(s.get_value("attack_range") - Balance.BASE_STATS["attack_range"], 2.5, 0.0001,
		"사거리 +0.5 / +1 / +1")


func test_every_node_has_valid_parent_and_desc() -> void:
	var ids: Array[String] = []
	var bad: Array[String] = []
	for node in SkillTreeDB.all_nodes():
		var id: String = node["id"]
		if ids.has(id):
			bad.append("중복 id %s" % id)
		ids.append(id)
		# 이름·설명은 번역 파일에 있다 (없으면 translate 가 키를 그대로 돌려준다). 언어별 점검은 test_localization.gd
		if SkillTreeDB.skill_name(id) == SkillTreeDB.name_key(id):
			bad.append("%s: 이름 없음" % id)
		if SkillTreeDB.skill_desc(id) == SkillTreeDB.desc_key(id):
			bad.append("%s: 설명 없음" % id)
		var feature: String = node.get("unlocks", "")
		if not feature.is_empty() and SkillTreeDB.feature_label(feature) == SkillTreeDB.feature_key(feature):
			bad.append("%s: 해금 기능 %s 표시 문구 없음" % [id, feature])
		if SkillTreeGraph.effect_text(node).is_empty():
			bad.append("%s: 효과 없음" % id)
		var parents := SkillTreeDB.parents_of(id)
		var lv := SkillTreeDB.level_of(id)
		if lv == 1:
			if not parents.is_empty():
				bad.append("%s: Level 1 은 선행 없음" % id)
		elif parents.is_empty():
			bad.append("%s: 선행 없음" % id)
		else:
			for p in parents:
				if SkillTreeDB.level_of(p) > SkillTreeDB.level_of(parents[0]):
					bad.append("%s: 첫 선행 %s 가 선행 중 가장 높은 레벨이 아님" % [id, parents[0]])
			for p in parents:
				var plv := SkillTreeDB.level_of(p)
				if plv == 0 or plv >= lv:
					bad.append("%s: 선행 %s 가 없거나 더 아래 레벨이 아님" % [id, p])
	assert_eq(bad, [] as Array[String], "모든 노드: id 고유, 설명 있음, 첫 선행은 선행 중 가장 높은 레벨, 선행은 모두 더 아래")


func test_layout_has_no_overlap_and_parents_above_children() -> void:
	var slots := SkillTreeGraph.layout()
	assert_eq(slots.size(), SkillTreeDB.all_nodes().size(), "모든 노드 배치")
	var seen := {}
	for id: String in slots:
		var s: Vector2 = slots[id]
		assert_false(seen.has(s), "%s 자리 겹침 없음" % id)
		seen[s] = true
		var parents := SkillTreeDB.parents_of(id)
		if not parents.is_empty():
			assert_lt((slots[parents[0]] as Vector2).y, s.y, "%s 는 첫 선행보다 위 행(레벨)" % id)


func test_graph_states_and_tooltip() -> void:
	var tip := SkillTooltip.new()
	add_child_autofree(tip)
	var g := SkillTreeGraph.new()
	g.setup(tip)
	add_child_autofree(g)
	assert_not_null(g.node_button("actuator_stability"), "스킬 노드 버튼 생성")
	assert_gt(g.node_rect("actuator_stability").position.y, g.node_rect("battery_cell").position.y, "Level 1 이 Level 2 보다 아래")
	assert_gt(g.node_rect("heavy_blow").position.y, g.node_rect("overclock").position.y, "레벨이 오를수록 위")
	assert_gt(g.node_rect("actuator_stability").position.y, g.node_rect("swarm_collapse").position.y,
		"최대 레벨(Level 12)이 맨 위")
	# 모든 레벨에 스킬이 있으면 빈 칸이 없다. 빈 레벨이 생기면 그 칸은 글자 없이 만들어진다.
	for lv in range(1, SkillTreeDB.MAX_LEVEL + 1):
		if lv <= SkillTreeDB.LEVELS.size():
			assert_null(g.placeholder_button(lv), "스킬이 있는 Level %d 에는 빈 칸 없음" % lv)
		else:
			assert_not_null(g.placeholder_button(lv), "빈 Level %d 칸 생성" % lv)
			assert_eq(g.placeholder_button(lv).text, "", "미정 칸도 글자 없음")
	# 선행 연결선이 다른 노드를 가로지르지 않음 (여러 레벨을 건너는 선은 열 사이 통로로)
	for node in SkillTreeDB.all_nodes():
		var id: String = node["id"]
		for p: String in SkillTreeDB.parents_of(id):
			var pts := g.edge_points(p, id)
			for i in pts.size() - 1:
				var seg := Rect2(pts[i], Vector2.ZERO).expand(pts[i + 1])
				for other in SkillTreeDB.all_nodes():
					var oid: String = other["id"]
					if oid == id or oid == p:
						continue
					assert_false(g.node_rect(oid).grow(-1.0).intersects(seg, true),
						"선 %s → %s 가 노드 %s 를 가로지르지 않음" % [p, id, oid])
	for node in SkillTreeDB.all_nodes():
		assert_eq(g.node_button(node["id"]).text, "", "%s 노드에는 스킬명 글자 없음 (추후 아이콘)" % node["id"])

	g.node_button("battery_cell").mouse_entered.emit()
	assert_true(tip.visible, "마우스오버 → 설명창")
	assert_eq(tip.title_text(), "보조 배터리 셀")
	assert_string_contains(tip.body_text(), SkillTreeDB.skill_desc("battery_cell"), "간략 설명 포함")
	assert_string_contains(tip.body_text(), "최대 에너지", "상세 능력치 포함")
	assert_string_contains(tip.body_text(), "선행 스킬 '액츄에이터 안정성 강화' 습득 필요", "잠김 사유")
	assert_gte(tip.size.x, SkillTooltip.WIDTH, "팝업 크기 설명창")
	g.node_button("battery_cell").mouse_exited.emit()
	g.node_button("fabrication").mouse_entered.emit()
	assert_string_contains(tip.body_text(), "무기 제조", "제조술 설명창에 해금 기능 표시")
	g.node_button("fabrication").mouse_exited.emit()
	assert_false(tip.visible, "마우스가 나가면 닫힘")


	# 마우스를 올린 노드의 선행 노드들이 살짝 강조된다
	var plain := (g.node_button("kinetic_buffer").get_theme_stylebox("normal") as StyleBoxFlat).bg_color
	g.node_button("stress_mapping").mouse_entered.emit()
	assert_eq(g.highlighted_parents(), ["kinetic_buffer", "swing_rhythm", "adaptive_power"] as Array[String],
		"선행 3개 모두 강조")
	for p: String in g.highlighted_parents():
		var sb := g.node_button(p).get_theme_stylebox("normal") as StyleBoxFlat
		var base := SkillTreeGraph._box(g._state_colors(p)[0], g._state_colors(p)[1])
		assert_gt(sb.bg_color.v, base.bg_color.v, "%s 배경이 살짝 밝아짐" % p)
		assert_ne(sb.border_color, base.border_color, "%s 테두리 강조" % p)
	var other := g.node_button("battery_cell").get_theme_stylebox("normal") as StyleBoxFlat
	assert_eq(other.border_color, (g._state_colors("battery_cell")[1] as Color), "선행이 아닌 노드는 그대로")
	g.node_button("stress_mapping").mouse_exited.emit()
	assert_true(g.highlighted_parents().is_empty(), "마우스가 나가면 강조 해제")
	assert_eq((g.node_button("kinetic_buffer").get_theme_stylebox("normal") as StyleBoxFlat).bg_color, plain,
		"원래 색으로 복귀")
	g.node_button("actuator_stability").mouse_entered.emit()
	assert_true(g.highlighted_parents().is_empty(), "루트는 선행이 없어 강조 없음")
	g.node_button("actuator_stability").mouse_exited.emit()

	# 좌클릭 습득 → 자식 개방, 열린 설명창 내용 갱신
	GameState.add_demolition(10.0)
	g.node_button("actuator_stability").mouse_entered.emit()
	g.node_button("actuator_stability").pressed.emit()
	assert_true(GameState.has_skill("actuator_stability"), "노드 좌클릭 → 습득")
	g.refresh()
	assert_string_contains(tip.body_text(), "습득 완료", "설명창이 습득 상태로 갱신")
	assert_true(GameState.is_skill_unlocked("battery_cell"), "자식 개방")
	g.node_button("overclock").pressed.emit()
	assert_false(GameState.has_skill("overclock"), "잠긴 노드 클릭은 무시")
