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
	v.add_child(UiKit.label("UI_STATUS_TITLE", 26, Color(1, 0.85, 0.3)))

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
	var close_btn := UiKit.button("UI_CLOSE_ESC_TAB", close)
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
	var lines: PackedStringArray = [Loc.t("UI_STATUS_DRONE_HEADER")]
	var cutters := int(round(stats.get_value("cutter_drone_count")))
	lines.append(Loc.t("UI_STATUS_DRONE_OWNED") % [count, cutters,
		Loc.t("UI_STATUS_DEPLOY_HINT") if count + cutters == 0 else ""])
	lines.append(Loc.t("UI_STATUS_CUTTER_BONUS") % UiKit.format_stat("cutter_drone_rebar_bonus",
		stats.get_value("cutter_drone_rebar_bonus")))
	lines.append(Loc.t("UI_STATUS_HIT_DAMAGE") % [
		Combat.hit_amount(stats, stats.get_value("drone_damage_ratio")),
		UiKit.format_stat("drone_damage_ratio", stats.get_value("drone_damage_ratio"))])
	lines.append("  %s: %s" % [Balance.stat_label("drone_miss_chance"),
		UiKit.format_stat("drone_miss_chance", stats.get_value("drone_miss_chance"))])
	lines.append(Loc.t("UI_STATUS_DRONE_INTERVAL") % Balance.DRONE_INTERVAL)
	lines.append("  %s: %.1fm" % [Balance.stat_label("drone_range"), stats.get_value("drone_range")])
	lines.append(Loc.t("UI_STATUS_ENERGY_PER_HIT") % Balance.DRONE_ENERGY_PER_HIT)
	lines.append(Loc.t("UI_STATUS_RADAR") % (Loc.t("UI_STATUS_RADAR_ON") if stats.get_value("radar_drone") > 0.0
		else Loc.t("UI_STATUS_RADAR_OFF") % Balance.LEFTOVER_REVEAL_DELAY))
	return lines


## [로봇개] 묶음. 보유 여부 + 1타 피해·주기·이동 속도·사거리·에너지
static func robot_dog_status_lines(stats: StatBlock) -> PackedStringArray:
	var lines: PackedStringArray = [Loc.t("UI_STATUS_DOG_HEADER")]
	lines.append(Loc.t("UI_STATUS_DOG_OWNED") % (Loc.t("UI_STATUS_DEPLOYED")
		if stats.get_value("robot_dog_count") > 0.0 else Loc.t("UI_STATUS_NOT_DEPLOYED")))
	lines.append(Loc.t("UI_STATUS_HIT_DAMAGE") % [
		Combat.hit_amount(stats, stats.get_value("robot_dog_damage_ratio")),
		UiKit.format_stat("robot_dog_damage_ratio", stats.get_value("robot_dog_damage_ratio"))])
	lines.append(Loc.t("UI_STATUS_DOG_INTERVAL") % Balance.ROBOT_DOG_INTERVAL)
	lines.append("  %s: %.1fm/s" % [Balance.stat_label("robot_dog_speed"), stats.get_value("robot_dog_speed")])
	lines.append("  %s: %.1fm" % [Balance.stat_label("robot_dog_range"), stats.get_value("robot_dog_range")])
	lines.append(Loc.t("UI_STATUS_ENERGY_PER_HIT") % Balance.ROBOT_DOG_ENERGY_PER_HIT)
	return lines


## [충격파] 묶음. 충격파를 여는 스킬을 배우기 전(확률 0)에는 미습득으로 표시.
static func shockwave_status_lines(stats: StatBlock) -> PackedStringArray:
	var lines: PackedStringArray = [Loc.t("UI_STATUS_SHOCKWAVE_HEADER")]
	var chance := stats.get_value("shockwave_chance")
	lines.append(Loc.t("UI_STATUS_SHOCKWAVE_TRIGGER") % [UiKit.format_stat("shockwave_chance", chance),
		Loc.t("UI_STATUS_NEEDS_SKILL") % SkillTreeDB.skill_name("shockwave") if chance <= 0.0 else ""])
	lines.append(Loc.t("UI_STATUS_SHOCKWAVE_RANGE") % [Combat.shockwave_radius(stats),
		stats.get_value("shockwave_radius_mult")])
	lines.append(Loc.t("UI_STATUS_SHOCKWAVE_DAMAGE") % [Combat.shockwave_damage(stats),
		UiKit.format_stat("shockwave_damage_ratio", stats.get_value("shockwave_damage_ratio"))])
	var pierce := stats.get_value("shockwave_pierce_ratio")
	if pierce > 0.0:
		lines.append(Loc.t("UI_STATUS_SHOCKWAVE_PIERCE") % [Combat.shockwave_pierce_damage(stats),
			UiKit.format_stat("shockwave_pierce_ratio", pierce)])
	return lines


## [약점] 묶음
static func weak_status_lines(stats: StatBlock) -> PackedStringArray:
	var lines: PackedStringArray = [Loc.t("UI_STATUS_WEAK_HEADER")]
	lines.append(Loc.t("UI_STATUS_WEAK_CHANCE") % UiKit.format_stat(
		"weak_spot_chance", stats.get_value("weak_spot_chance")))
	var bonus := stats.get_value("weak_hit_radius_bonus")
	if bonus > 0.0:
		lines.append(Loc.t("UI_STATUS_WEAK_RADIUS") % bonus)
	if Combat.weak_chain_enabled(stats):
		lines.append(Loc.t("UI_STATUS_WEAK_CHAIN") % [
			stats.get_value("weak_chain_radius"), int(stats.get_value("weak_chain_count")),
			Combat.weak_chain_damage(stats),
			UiKit.format_stat("weak_chain_damage_ratio", stats.get_value("weak_chain_damage_ratio"))])
	else:
		lines.append(Loc.t("UI_STATUS_WEAK_CHAIN_LOCKED") % SkillTreeDB.skill_name("weak_chain"))
	return lines


## [오버클럭] 묶음
static func overclock_status_lines(stats: StatBlock) -> PackedStringArray:
	var lines: PackedStringArray = [Loc.t("UI_STATUS_OVERCLOCK_HEADER")]
	var chance := stats.get_value("overclock_chance")
	if chance <= 0.0:
		lines.append(Loc.t("UI_STATUS_NEEDS_SKILL") % SkillTreeDB.skill_name("overclock"))
		return lines
	lines.append(Loc.t("UI_STATUS_OVERCLOCK_TRIGGER") % [Balance.OVERCLOCK_MIN_HITS,
		UiKit.format_stat("overclock_chance", chance), Balance.OVERCLOCK_RAMP_HITS,
		UiKit.format_stat("overclock_chance_ramp", stats.get_value("overclock_chance_ramp"))])
	lines.append(Loc.t("UI_STATUS_OVERCLOCK_DURATION") % stats.get_value("overclock_duration"))
	lines.append(Loc.t("UI_STATUS_OVERCLOCK_EFFECT") % [
		UiKit.format_stat("overclock_attack_speed", stats.get_value("overclock_attack_speed")),
		stats.get_value("overclock_attack_radius") * float(Balance.STAT_SCALE["attack_radius"]),
		stats.get_value("overclock_energy_per_attack")])
	return lines


func _build_status() -> void:
	var lines: PackedStringArray = [tr("UI_STATUS_ROBOT_HEADER"),
		tr("UI_STATUS_PLAYER_ID") % GameState.player_id(),
		tr("UI_STATUS_WEAPON") % WeaponDB.weapon_name(GameState.equipped_weapon)]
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
		lines.append("  %s: %s" % [Balance.stat_label(k), UiKit.format_stat(k, GameState.stat(k))])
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
	lines.append(tr("UI_STATUS_PROGRESS_HEADER"))
	lines.append(tr("UI_STATUS_FLOOR") % (tr("UI_STATUS_DONE") if GameState.current_floor < 0 else "%dF / %dF" % [GameState.current_floor + 1, Balance.FLOOR_COUNT]))
	lines.append(tr("UI_STATUS_DEMOLITION") % [GameState.demolition_total, GameState.next_card_threshold()])
	var card_names: PackedStringArray = []
	for c in GameState.cards_taken:
		card_names.append(CardDB.card_name(c))
	lines.append(tr("UI_STATUS_CARDS") % (", ".join(card_names) if not card_names.is_empty() else tr("UI_NONE")))
	lines.append(tr("UI_STATUS_ENDING_AXES") % [
		GameState.automation_ratio() * 100.0, GameState.weapon_ratio() * 100.0, GameState.lore_read.size(), LoreDB.ENTRIES.size()])
	_status_side_label.text = "\n".join(lines)


func _refresh_if_visible() -> void:
	if visible:
		refresh()
