extends GutTest
## 스킬트리 데이터(레벨·부모 구조) 무결성과 노드 그래프 UI(배치·상태·설명창).


func before_each() -> void:
	GameState.reset_new_game()


func test_level_structure() -> void:
	assert_eq(SkillTreeDB.LEVELS[0]["nodes"].size(), 1, "Level 1 은 스킬 1개")
	assert_eq(SkillTreeDB.LEVELS[0]["nodes"][0]["id"], "actuator_stability", "Level 1 = 액츄에이터 안정성 강화")
	assert_eq(SkillTreeDB.LEVELS[0]["nodes"][0]["name"], "액츄에이터 안정성 강화")
	assert_lte(SkillTreeDB.LEVELS.size(), SkillTreeDB.MAX_LEVEL, "레벨 수 ≤ 최대 레벨")
	assert_eq(SkillTreeDB.MAX_LEVEL, 12, "최대 레벨 12")
	assert_eq(SkillTreeDB.level_of("battery_cell"), 2, "보조 배터리 셀은 Level 2")
	assert_eq(SkillTreeDB.get_node_def("battery_cell")["parent"], "actuator_stability", "배터리 셀의 부모 = 액츄에이터")
	assert_eq(SkillTreeDB.level_of("fabrication"), 2, "제조술은 Level 2")
	assert_eq(SkillTreeDB.get_node_def("fabrication")["unlocks"], SkillTreeDB.FEATURE_WEAPON_CRAFTING, "제조술 = 무기 제조 해금")
	assert_eq(int(SkillTreeDB.get_node_def("fabrication")["cost"]), 10, "제조술 비용 10")


func test_energy_chain_level_3_to_6() -> void:
	var chain := ["battery_cell", "dense_cell_pack", "solid_state_cell", "supercap_bank", "fusion_microcell"]
	for i in range(1, chain.size()):
		var node := SkillTreeDB.get_node_def(chain[i])
		assert_eq(SkillTreeDB.level_of(chain[i]), i + 2, "%s 는 Level %d" % [chain[i], i + 2])
		assert_eq(node["parent"], chain[i - 1], "%s 의 선행 = %s" % [chain[i], chain[i - 1]])
		assert_gt(float(node["mods"]["add"]["energy_max"]), 0.0, "최대 에너지 증가")
		assert_gt(int(node["cost"]), int(SkillTreeDB.get_node_def(chain[i - 1])["cost"]), "비용은 레벨이 오를수록 증가")
	assert_false(SkillTreeDB.is_unlocked("dense_cell_pack", ["actuator_stability"]), "배터리 셀 없이는 잠김")
	assert_true(SkillTreeDB.is_unlocked("dense_cell_pack", ["actuator_stability", "battery_cell"]))


func test_power_saving_chain_level_3_to_5() -> void:
	var chain := ["battery_cell", "low_power", "heat_recovery", "adaptive_power"]
	for i in range(1, chain.size()):
		var node := SkillTreeDB.get_node_def(chain[i])
		assert_eq(SkillTreeDB.level_of(chain[i]), i + 2, "%s 는 Level %d" % [chain[i], i + 2])
		assert_eq(node["parent"], chain[i - 1], "%s 의 선행 = %s" % [chain[i], chain[i - 1]])
		assert_lt(float(node["mods"]["mul"]["energy_drain"]), 0.0, "초당 에너지 소모 감소")
	var s := StatBlock.new()
	for id in chain:
		s.add_modifiers(SkillTreeDB.get_node_def(id)["mods"])
	s.recompute()
	assert_almost_eq(s.get_value("energy_drain"), 2.0 * (1.0 - 0.35), 0.0001, "세 스킬 합산 -35%")


func test_every_node_has_valid_parent_and_desc() -> void:
	var ids: Array[String] = []
	var bad: Array[String] = []
	for node in SkillTreeDB.all_nodes():
		var id: String = node["id"]
		if ids.has(id):
			bad.append("중복 id %s" % id)
		ids.append(id)
		if str(node.get("desc", "")).is_empty():
			bad.append("%s: desc 없음" % id)
		var feature: String = node.get("unlocks", "")
		if not feature.is_empty() and not SkillTreeDB.FEATURE_LABELS.has(feature):
			bad.append("%s: 해금 기능 %s 표시 문구 없음" % [id, feature])
		if SkillTreeGraph.effect_text(node).is_empty():
			bad.append("%s: 효과 없음" % id)
		var parent: String = node["parent"]
		var lv := SkillTreeDB.level_of(id)
		if lv == 1:
			if not parent.is_empty():
				bad.append("%s: Level 1 은 부모 없음" % id)
		elif SkillTreeDB.level_of(parent) != lv - 1:
			bad.append("%s: 부모 %s 가 바로 아래 레벨이 아님" % [id, parent])
	assert_eq(bad, [] as Array[String], "모든 노드: id 고유, 설명 있음, 부모는 바로 아래 레벨")


func test_layout_has_no_overlap_and_parents_above_children() -> void:
	var slots := SkillTreeGraph.layout()
	assert_eq(slots.size(), SkillTreeDB.all_nodes().size(), "모든 노드 배치")
	var seen := {}
	for id: String in slots:
		var s: Vector2 = slots[id]
		assert_false(seen.has(s), "%s 자리 겹침 없음" % id)
		seen[s] = true
		var parent: String = SkillTreeDB.get_node_def(id)["parent"]
		if not parent.is_empty():
			assert_eq((slots[parent] as Vector2).y + 1.0, s.y, "%s 는 부모 바로 다음 행(레벨)" % id)


func test_graph_states_and_tooltip() -> void:
	var tip := SkillTooltip.new()
	add_child_autofree(tip)
	var g := SkillTreeGraph.new()
	g.setup(tip)
	add_child_autofree(g)
	assert_not_null(g.node_button("actuator_stability"), "스킬 노드 버튼 생성")
	assert_gt(g.node_rect("actuator_stability").position.y, g.node_rect("battery_cell").position.y, "Level 1 이 Level 2 보다 아래")
	assert_gt(g.node_rect("heavy_blow").position.y, g.node_rect("overclock").position.y, "레벨이 오를수록 위")
	assert_gt(g.node_rect("actuator_stability").position.y, g.placeholder_button(SkillTreeDB.MAX_LEVEL).position.y,
		"최대 레벨이 맨 위")
	assert_not_null(g.placeholder_button(SkillTreeDB.MAX_LEVEL), "빈 레벨(최대 레벨) 칸 생성")
	assert_null(g.placeholder_button(SkillTreeDB.LEVELS.size()), "스킬이 있는 레벨에는 빈 칸 없음")
	var usable := SkillTreeGraph.NODE_SIZE.x - SkillTreeGraph.PADDING * 2
	for node in SkillTreeDB.all_nodes():
		var fs := SkillTreeGraph.fit_font_size(node["name"], usable - 4)
		assert_lte(UiKit.font().get_string_size(node["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, usable,
			"%s 이름이 노드 한 줄에 들어감" % node["name"])

	g.node_button("battery_cell").mouse_entered.emit()
	assert_true(tip.visible, "마우스오버 → 설명창")
	assert_eq(tip.title_text(), "보조 배터리 셀")
	assert_string_contains(tip.body_text(), SkillTreeDB.get_node_def("battery_cell")["desc"], "간략 설명 포함")
	assert_string_contains(tip.body_text(), "최대 에너지", "상세 능력치 포함")
	assert_string_contains(tip.body_text(), "선행 스킬 '액츄에이터 안정성 강화' 습득 필요", "잠김 사유")
	assert_gte(tip.size.x, SkillTooltip.WIDTH, "팝업 크기 설명창")
	g.node_button("battery_cell").mouse_exited.emit()
	g.node_button("fabrication").mouse_entered.emit()
	assert_string_contains(tip.body_text(), "무기 제조", "제조술 설명창에 해금 기능 표시")
	g.node_button("fabrication").mouse_exited.emit()
	assert_false(tip.visible, "마우스가 나가면 닫힘")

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
