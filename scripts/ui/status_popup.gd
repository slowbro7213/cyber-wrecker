class_name StatusPopup
extends CanvasLayer
## 상태 팝업: 로봇 스탯 + 약점·충격파·오버클럭·궤도 파쇄 드론 묶음 + 진행.
## 캠프에서 HUD 좌상단 [상태] 버튼(또는 Tab)으로 연다. 작업(라운드) 중에는 열지 않는다 — 여는 조건은 main 이 정한다.
## 읽기 전용이며 GameState 를 바꾸지 않는다.

signal closed

var _status_label: Label         # 왼쪽 열: 로봇 스탯
var _status_side_label: Label    # 오른쪽 열: 약점·충격파·오버클럭·드론 + 진행


func _ready() -> void:
	layer = 5
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.55)
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var p := UiKit.panel()
	margin.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	v.add_child(UiKit.label("상태", 26, Color(1, 0.85, 0.3)))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 64)
	scroll.add_child(cols)
	_status_label = UiKit.label("", 15)
	cols.add_child(_status_label)
	_status_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_status_side_label = UiKit.label("", 15)
	cols.add_child(_status_side_label)
	_status_side_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN

	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(bottom)
	var close_btn := UiKit.button("닫기 (Esc / Tab)", close)
	close_btn.custom_minimum_size = Vector2(180, 40)
	bottom.add_child(close_btn)

	EventBus.resources_changed.connect(_refresh_if_visible)
	EventBus.progression_changed.connect(_refresh_if_visible)
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("toggle_status")):
		get_viewport().set_input_as_handled()
		close()


func open() -> void:
	visible = true
	refresh()


func is_open() -> bool:
	return visible


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func refresh() -> void:
	_build_status()


## 표시 중인 전체 문구 (테스트용)
func status_text() -> String:
	return _status_label.text + "
" + _status_side_label.text


## [궤도 파쇄 드론] 묶음. 드론 스탯 + 1타 피해·주기·작업 반경·에너지 (드론이 없어도 성능은 보여 준다).
static func drone_status_lines(stats: StatBlock) -> PackedStringArray:
	var count := int(round(stats.get_value("drone_count")))
	var lines: PackedStringArray = ["[궤도 파쇄 드론]"]
	var cutters := int(round(stats.get_value("cutter_drone_count")))
	lines.append("  보유: 궤도 파쇄 %d기 + 커터 %d기%s" % [count, cutters,
		"  (AI 부관 청구 → 장비 청구에서 배치)" if count + cutters == 0 else ""])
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
	lines.append("  레이더 드론: %s" % ("배치 (90% 철거 즉시 남은 잔해 표시)" if stats.get_value("radar_drone") > 0.0
		else "없음 (90%% 철거 %.0f초 뒤 남은 잔해 표시)" % Balance.LEFTOVER_REVEAL_DELAY))
	return lines


## [로봇개] 묶음. 보유 여부 + 1타 피해·주기·이동 속도·사거리·에너지
static func robot_dog_status_lines(stats: StatBlock) -> PackedStringArray:
	var lines: PackedStringArray = ["[로봇개]"]
	lines.append("  보유: %s" % ("배치" if stats.get_value("robot_dog_count") > 0.0
		else "없음  (AI 부관 청구 → 장비 청구에서 배치)"))
	lines.append("  1타 피해: %d  (피해량 × %s)" % [
		Combat.hit_amount(stats, stats.get_value("robot_dog_damage_ratio")),
		UiKit.format_stat("robot_dog_damage_ratio", stats.get_value("robot_dog_damage_ratio"))])
	lines.append("  타격 주기: %.1f초  (빗맞을 확률은 드론과 같음)" % Balance.ROBOT_DOG_INTERVAL)
	lines.append("  %s: %.1fm/s" % [Balance.STAT_LABELS["robot_dog_speed"], stats.get_value("robot_dog_speed")])
	lines.append("  %s: %.1fm" % [Balance.STAT_LABELS["robot_dog_range"], stats.get_value("robot_dog_range")])
	lines.append("  타격당 에너지: %.1f" % Balance.ROBOT_DOG_ENERGY_PER_HIT)
	return lines


## [충격파] 묶음. 충격파를 여는 스킬을 배우기 전(확률 0)에는 미습득으로 표시.
static func shockwave_status_lines(stats: StatBlock) -> PackedStringArray:
	var lines: PackedStringArray = ["[충격파]"]
	var chance := stats.get_value("shockwave_chance")
	lines.append("  발동: 치명타 시 %s%s" % [UiKit.format_stat("shockwave_chance", chance),
		"  (스킬 '%s' 필요)" % SkillTreeDB.get_node_def("shockwave")["name"] if chance <= 0.0 else ""])
	lines.append("  범위: 반지름 %.1fm  (공격 반경 × %.1f)" % [Combat.shockwave_radius(stats),
		stats.get_value("shockwave_radius_mult")])
	lines.append("  피해: %d  (피해량 × %s)" % [Combat.shockwave_damage(stats),
		UiKit.format_stat("shockwave_damage_ratio", stats.get_value("shockwave_damage_ratio"))])
	var pierce := stats.get_value("shockwave_pierce_ratio")
	if pierce > 0.0:
		lines.append("  관통: 바로 뒤 겹에 %d  (충격파 피해 × %s)" % [Combat.shockwave_pierce_damage(stats),
			UiKit.format_stat("shockwave_pierce_ratio", pierce)])
	return lines


## [약점] 묶음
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


## [오버클럭] 묶음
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
		if Balance.DRONE_STATS.has(k) or Balance.ROBOT_DOG_STATS.has(k) or Balance.SHOCKWAVE_STATS.has(k) or Balance.OVERCLOCK_STATS.has(k) \
				or Balance.WEAK_STATS.has(k):
			continue
		# 드랍 확률 가산은 스킬로 얻었을 때만 보인다
		if Balance.DROP_CHANCE_STATS.values().has(k) and GameState.stat(k) <= 0.0:
			continue
		if (k == "miss_damage_ratio" or k == "execute_chance" or Balance.PIERCE_STATS.has(k)) \
				and GameState.stat(k) <= 0.0:   # 스킬·장비로 얻었을 때만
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
	lines.append_array(robot_dog_status_lines(GameState.stats))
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


func _refresh_if_visible() -> void:
	if visible:
		refresh()
