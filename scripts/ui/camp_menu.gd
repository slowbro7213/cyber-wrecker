class_name CampMenu
extends CanvasLayer
## 캠프 메뉴 (AI 부관 좌클릭 시 열림): 최근 보고 + 탭 3개 — 스킬트리(노드 그래프), 청구(아이템 구매), 상태(플레이어).
## 무기는 여기서 다루지 않는다 (캠프 제조기의 WeaponCraftMenu).
## 작업 개시는 메뉴가 아니라 로비 엘리베이터 앞 진입으로 한다.

signal closed
signal reset_requested

var _summary: Label
var _xp_label: Label
var _skill_graph: SkillTreeGraph
var _skill_tooltip: SkillTooltip
var _skill_view: SkillTreeView
var _shop_box: VBoxContainer
var _status_label: Label         # 왼쪽 열: 로봇 스탯
var _status_side_label: Label    # 오른쪽 열: 궤도 파쇄 드론 + 진행
var _close_btn: Button


func _ready() -> void:
	layer = 5
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.55)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	add_child(margin)

	var p := UiKit.panel()
	margin.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)

	v.add_child(UiKit.label("AI 부관 — 정비 / 청구", 26, Color(1, 0.85, 0.3)))
	_summary = UiKit.label("", 15, Color(0.75, 0.9, 1.0))
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_summary)

	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(tabs)

	# 스킬트리: 스크롤 대신 휠/오른쪽 막대로 확대·축소, 확대 상태에서 드래그로 이동 (SkillTreeView).
	# Level 1 이 맨 아래 → 안내 문구도 아래에 두고, 열 때는 최대 축소(트리 전체)로 보여 준다.
	var skill_box := VBoxContainer.new()
	skill_box.name = "스킬트리"
	skill_box.add_theme_constant_override("separation", 8)
	tabs.add_child(skill_box)
	_skill_view = SkillTreeView.new()
	_skill_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	skill_box.add_child(_skill_view)
	_skill_graph = _skill_view.graph
	skill_box.add_child(UiKit.label("선행 스킬을 습득하면 이어진 다음 스킬이 열립니다. 노드에 마우스를 올리면 설명, 좌클릭하면 습득. "
		+ "휠(또는 오른쪽 막대)로 확대/축소, 확대 상태에서는 드래그로 이동.", 14, Color(0.7, 0.7, 0.7)))
	# 탭 전환 시 노드가 마우스 아래에서 사라지므로 설명창을 닫는다
	tabs.tab_changed.connect(func(_t: int) -> void: _skill_graph.hide_tooltip())

	var shop_scroll := ScrollContainer.new()
	shop_scroll.name = "청구"
	tabs.add_child(shop_scroll)
	_shop_box = VBoxContainer.new()
	_shop_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_scroll.add_child(_shop_box)

	var status_scroll := ScrollContainer.new()
	status_scroll.name = "상태"
	tabs.add_child(status_scroll)
	var status_cols := HBoxContainer.new()
	status_cols.add_theme_constant_override("separation", 64)
	status_scroll.add_child(status_cols)
	_status_label = UiKit.label("", 15)
	status_cols.add_child(_status_label)
	_status_side_label = UiKit.label("", 15)
	status_cols.add_child(_status_side_label)
	_status_side_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN

	var bottom := HBoxContainer.new()
	v.add_child(bottom)
	_xp_label = UiKit.label("", 16)
	_xp_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(_xp_label)
	bottom.add_child(UiKit.button("세이브 초기화", func() -> void: reset_requested.emit()))
	_close_btn = UiKit.button("닫기 (Esc)", close)
	_close_btn.custom_minimum_size = Vector2(180, 40)
	bottom.add_child(_close_btn)

	# 설명창은 스크롤 영역에 잘리지 않도록 메뉴 맨 위에 둔다
	_skill_tooltip = SkillTooltip.new()
	add_child(_skill_tooltip)
	_skill_graph.setup(_skill_tooltip)

	EventBus.resources_changed.connect(_refresh_if_visible)
	EventBus.progression_changed.connect(_refresh_if_visible)
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


## 메뉴 상단에 표시할 최근 보고(하루 결산 등)
func set_summary(summary_text: String) -> void:
	_summary.text = summary_text


func open() -> void:
	visible = true
	refresh()
	_reset_skill_view()


## 스킬트리 보기를 처음 상태(최대 축소, 트리 전체)로. 보이게 된 뒤 레이아웃이 잡힌 다음 프레임에 맞춘다.
func _reset_skill_view() -> void:
	await get_tree().process_frame
	if not is_instance_valid(_skill_view):
		return
	_skill_view.reset_view()


## 스킬트리 보기 창 (테스트용)
func skill_view() -> SkillTreeView:
	return _skill_view


func is_open() -> bool:
	return visible


func close() -> void:
	if not visible:
		return
	visible = false
	_skill_graph.hide_tooltip()
	closed.emit()


func _refresh_if_visible() -> void:
	if visible:
		refresh()


func refresh() -> void:
	var res_parts: PackedStringArray = []
	for id in Res.ALL:
		res_parts.append("%s %d" % [Res.NAMES[id], GameState.get_res(id)])
	_xp_label.text = "철거 경험치 %.1f   |   %s" % [GameState.demolition_xp, "  ".join(res_parts)]
	_skill_graph.refresh()
	_build_shop()
	_build_status()


# ---------------------------------------------------------------- 상점
func _build_shop() -> void:
	UiKit.clear(_shop_box)
	_shop_box.add_child(UiKit.label("장비 / 모듈", 18, Color(1, 0.85, 0.3)))
	for id in ShopDB.ORDER:
		var item := ShopDB.get_item(id)
		var lvl := GameState.item_level(id)
		var row := HBoxContainer.new()
		var info := UiKit.label("%s  Lv.%d/%d  [%s]\n  %s" % [item["name"], lvl, item["max_level"], item["category"], item["desc"]], 14)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var b: Button
		if GameState.is_item_maxed(id):
			b = UiKit.button("최대", func() -> void: pass, true)
		else:
			var cost := GameState.item_next_cost(id)
			b = UiKit.button("청구 (%s)" % Res.format_cost(cost), func() -> void: _purchase(GameState.buy_item(id)),
				not GameState.can_afford(cost))
		b.custom_minimum_size.x = 220
		row.add_child(b)
		_shop_box.add_child(row)


func _purchase(ok: bool) -> void:
	EventBus.adjutant_message.emit(AdjutantLines.pick("purchase" if ok else "cannot_afford", GameState.rng))


# ---------------------------------------------------------------- 상태
## 상태 탭의 [궤도 파쇄 드론] 묶음. 드론 스탯 + 1타 피해·주기·작업 반경·에너지 (드론이 없어도 성능은 보여 준다).
static func drone_status_lines(stats: StatBlock) -> PackedStringArray:
	var count := int(round(stats.get_value("drone_count")))
	var lines: PackedStringArray = ["[궤도 파쇄 드론]"]
	var cutters := int(round(stats.get_value("cutter_drone_count")))
	lines.append("  보유: 궤도 파쇄 %d기 + 커터 %d기%s" % [count, cutters,
		"  (청구 탭에서 배치)" if count + cutters == 0 else ""])
	lines.append("  커터 드론이 부순 조각: 철근 드랍 +%s" % UiKit.format_stat("cutter_drone_rebar_bonus",
		stats.get_value("cutter_drone_rebar_bonus")))
	lines.append("  1타 피해: %d  (피해량 × %s)" % [
		Combat.hit_amount(stats, stats.get_value("drone_damage_ratio")),
		UiKit.format_stat("drone_damage_ratio", stats.get_value("drone_damage_ratio"))])
	lines.append("  %s: %s" % [Balance.STAT_LABELS["drone_miss_chance"],
		UiKit.format_stat("drone_miss_chance", stats.get_value("drone_miss_chance"))])
	lines.append("  타격 주기: 1기당 %.1f초" % Balance.DRONE_INTERVAL)
	lines.append("  %s: %.1fm" % [Balance.STAT_LABELS["drone_range"], stats.get_value("drone_range")])
	lines.append("  타격당 에너지: %.1f" % Balance.DRONE_ENERGY_PER_HIT)
	return lines


## 상태 탭의 [충격파] 묶음. 충격파를 여는 스킬을 배우기 전(확률 0)에는 미습득으로 표시.
static func shockwave_status_lines(stats: StatBlock) -> PackedStringArray:
	var lines: PackedStringArray = ["[충격파]"]
	var chance := stats.get_value("shockwave_chance")
	lines.append("  발동: 치명타 시 %s%s" % [UiKit.format_stat("shockwave_chance", chance),
		"  (스킬 '%s' 필요)" % SkillTreeDB.get_node_def("shockwave")["name"] if chance <= 0.0 else ""])
	lines.append("  범위: 반지름 %.1fm  (공격 반경 × %.1f)" % [Combat.shockwave_radius(stats),
		stats.get_value("shockwave_radius_mult")])
	lines.append("  피해: %d  (피해량 × %s)" % [Combat.shockwave_damage(stats),
		UiKit.format_stat("shockwave_damage_ratio", stats.get_value("shockwave_damage_ratio"))])
	return lines


## 상태 탭 [약점] 묶음
static func weak_status_lines(stats: StatBlock) -> PackedStringArray:
	var lines: PackedStringArray = ["[약점]"]
	lines.append("  발생 확률: %s  (약점 적중 = 확정 치명타, 빗맞을 확률 절반)" % UiKit.format_stat(
		"weak_spot_chance", stats.get_value("weak_spot_chance")))
	var bonus := stats.get_value("weak_hit_radius_bonus")
	if bonus > 0.0:
		lines.append("  적중 시 공격 반경: +%.2fm" % bonus)
	if Combat.weak_chain_enabled(stats):
		lines.append("  연쇄: 반경 %.1fm 안의 약점 최대 %d개에 %d 피해  (피해량 × %s)" % [
			stats.get_value("weak_chain_radius"), int(stats.get_value("weak_chain_count")),
			Combat.weak_chain_damage(stats),
			UiKit.format_stat("weak_chain_damage_ratio", stats.get_value("weak_chain_damage_ratio"))])
	else:
		lines.append("  연쇄: 스킬 '%s' 필요" % SkillTreeDB.get_node_def("weak_chain")["name"])
	return lines


## 상태 탭 [오버클럭] 묶음
static func overclock_status_lines(stats: StatBlock) -> PackedStringArray:
	var lines: PackedStringArray = ["[오버클럭]"]
	var chance := stats.get_value("overclock_chance")
	if chance <= 0.0:
		lines.append("  (스킬 '%s' 필요)" % SkillTreeDB.get_node_def("overclock")["name"])
		return lines
	lines.append("  발동: %d번째 공격부터 %s, %d타마다 %s 증가" % [Balance.OVERCLOCK_MIN_HITS,
		UiKit.format_stat("overclock_chance", chance), Balance.OVERCLOCK_RAMP_HITS,
		UiKit.format_stat("overclock_chance_ramp", stats.get_value("overclock_chance_ramp"))])
	lines.append("  지속: %.1f초" % stats.get_value("overclock_duration"))
	lines.append("  효과: 공격 속도 +%s, 공격 반경 +%.2fm, 공격당 에너지 +%.1f" % [
		UiKit.format_stat("overclock_attack_speed", stats.get_value("overclock_attack_speed")),
		stats.get_value("overclock_attack_radius"), stats.get_value("overclock_energy_per_attack")])
	return lines


func _build_status() -> void:
	var lines: PackedStringArray = ["[로봇 스탯]", "  장착 무기: %s" % WeaponDB.get_weapon(GameState.equipped_weapon)["name"]]
	for k in Balance.BASE_STATS:
		if Balance.DRONE_STATS.has(k) or Balance.SHOCKWAVE_STATS.has(k) or Balance.OVERCLOCK_STATS.has(k) \
				or Balance.WEAK_STATS.has(k):
			continue
		# 드랍 확률 가산은 스킬로 얻었을 때만 보인다
		if Balance.DROP_CHANCE_STATS.values().has(k) and GameState.stat(k) <= 0.0:
			continue
		if (k == "miss_damage_ratio" or k == "execute_chance") and GameState.stat(k) <= 0.0:   # 스킬로 얻었을 때만
			continue
		# 행운은 개방(확률 > 0) 후에만 보인다
		if Balance.LUCK_STATS.has(k) and GameState.stat("luck_chance") <= 0.0:
			continue
		lines.append("  %s: %s" % [Balance.STAT_LABELS.get(k, k), UiKit.format_stat(k, GameState.stat(k))])
	_status_label.text = "\n".join(lines)
	lines = weak_status_lines(GameState.stats)
	lines.append("")
	lines.append_array(shockwave_status_lines(GameState.stats))
	lines.append("")
	lines.append_array(overclock_status_lines(GameState.stats))
	lines.append("")
	lines.append_array(drone_status_lines(GameState.stats))
	lines.append("")
	lines.append("[진행]")
	lines.append("  현재 층: %s" % ("완료" if GameState.current_floor < 0 else "%dF / %dF" % [GameState.current_floor + 1, Balance.FLOOR_COUNT]))
	lines.append("  누적 철거량: %.1f (다음 영감 %.1f)" % [GameState.demolition_total, GameState.next_card_threshold()])
	var card_names: PackedStringArray = []
	for c in GameState.cards_taken:
		card_names.append(CardDB.get_card(c)["name"])
	lines.append("  영감 카드: %s" % (", ".join(card_names) if not card_names.is_empty() else "없음"))
	lines.append("  자동화 %.0f%% | 무기강화 %.0f%% | 기록물 열람 %d/%d" % [
		GameState.automation_ratio() * 100.0, GameState.weapon_ratio() * 100.0, GameState.lore_read.size(), LoreDB.ENTRIES.size()])
	_status_side_label.text = "\n".join(lines)
