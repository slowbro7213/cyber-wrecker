class_name CampMenu
extends CanvasLayer
## 캠프 메뉴 (AI 부관 좌클릭 시 열림): 최근 보고, 스킬트리(층 구조), AI 부관 청구(무기/아이템), 상태.
## 작업 개시는 메뉴가 아니라 현관 진입으로 한다.

signal closed
signal reset_requested

var _summary: Label
var _xp_label: Label
var _skill_box: VBoxContainer
var _shop_box: VBoxContainer
var _status_label: Label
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

	var skill_scroll := ScrollContainer.new()
	skill_scroll.name = "스킬트리"
	tabs.add_child(skill_scroll)
	_skill_box = VBoxContainer.new()
	_skill_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skill_scroll.add_child(_skill_box)

	var shop_scroll := ScrollContainer.new()
	shop_scroll.name = "AI 부관 청구"
	tabs.add_child(shop_scroll)
	_shop_box = VBoxContainer.new()
	_shop_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_scroll.add_child(_shop_box)

	var status_scroll := ScrollContainer.new()
	status_scroll.name = "상태"
	tabs.add_child(status_scroll)
	_status_label = UiKit.label("", 15)
	status_scroll.add_child(_status_label)

	var bottom := HBoxContainer.new()
	v.add_child(bottom)
	_xp_label = UiKit.label("", 16)
	_xp_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(_xp_label)
	bottom.add_child(UiKit.button("세이브 초기화", func() -> void: reset_requested.emit()))
	_close_btn = UiKit.button("닫기 (Esc)", close)
	_close_btn.custom_minimum_size = Vector2(180, 40)
	bottom.add_child(_close_btn)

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


func is_open() -> bool:
	return visible


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func _refresh_if_visible() -> void:
	if visible:
		refresh()


func refresh() -> void:
	var res_parts: PackedStringArray = []
	for id in Res.ALL:
		res_parts.append("%s %d" % [Res.NAMES[id], GameState.get_res(id)])
	_xp_label.text = "철거 경험치 %.1f   |   %s" % [GameState.demolition_xp, "  ".join(res_parts)]
	_build_skills()
	_build_shop()
	_build_status()


# ---------------------------------------------------------------- 스킬트리 (위층이 위에 오도록 역순)
func _build_skills() -> void:
	UiKit.clear(_skill_box)
	_skill_box.add_child(UiKit.label("층을 올라가며 습득합니다. 아래층 노드를 하나 이상 습득하면 위층이 개방됩니다.", 14, Color(0.7, 0.7, 0.7)))
	for ti in range(SkillTreeDB.TIERS.size() - 1, -1, -1):
		var tier: Dictionary = SkillTreeDB.TIERS[ti]
		var unlocked := GameState.is_tier_unlocked(ti)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var tl := UiKit.label(tier["label"] + ("" if unlocked else "  🔒"), 16, Color(1, 0.85, 0.3) if unlocked else Color(0.5, 0.5, 0.5))
		tl.custom_minimum_size.x = 140
		row.add_child(tl)
		for node in tier["nodes"]:
			var id: String = node["id"]
			var owned := GameState.has_skill(id)
			var text := "%s\n%s\n%s" % [node["name"], UiKit.format_mods(node["mods"]),
				"습득 완료" if owned else "XP %d" % int(node["cost"])]
			var b := UiKit.button(text, func() -> void: GameState.buy_skill(id), owned or not GameState.can_buy_skill(id))
			b.custom_minimum_size = Vector2(220, 70)
			row.add_child(b)
		_skill_box.add_child(row)


# ---------------------------------------------------------------- 상점
func _build_shop() -> void:
	UiKit.clear(_shop_box)
	_shop_box.add_child(UiKit.label("무기", 18, Color(1, 0.85, 0.3)))
	for id in WeaponDB.ORDER:
		var w := WeaponDB.get_weapon(id)
		var row := HBoxContainer.new()
		var info := UiKit.label("%s — %s\n  %s | 채취: %s" % [w["name"], w["desc"], UiKit.format_mods(w["mods"]),
			", ".join(PackedStringArray((w["harvest"] as Array).map(func(r: String) -> String: return Res.NAMES[r])))], 14)
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var b: Button
		if GameState.equipped_weapon == id:
			b = UiKit.button("장착 중", func() -> void: pass, true)
		elif GameState.owns_weapon(id):
			b = UiKit.button("장착", func() -> void: GameState.equip_weapon(id))
		else:
			b = UiKit.button("청구 (%s)" % Res.format_cost(w["cost"]), func() -> void: _purchase(GameState.buy_weapon(id)),
				not GameState.can_afford(w["cost"]))
		b.custom_minimum_size.x = 220
		row.add_child(b)
		_shop_box.add_child(row)

	_shop_box.add_child(HSeparator.new())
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
func _build_status() -> void:
	var lines: PackedStringArray = ["[로봇 스탯]"]
	for k in Balance.BASE_STATS:
		lines.append("  %s: %s" % [Balance.STAT_LABELS.get(k, k), UiKit.format_stat(k, GameState.stat(k))])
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
	_status_label.text = "\n".join(lines)
