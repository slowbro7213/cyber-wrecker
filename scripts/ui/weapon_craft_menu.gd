class_name WeaponCraftMenu
extends CanvasLayer
## 무기 제조 메뉴 (캠프 제조기 좌클릭 시 열림). 무기를 자원으로 제조하고, 가진 무기를 장착한다.
## 무기는 WeaponDB.ORDER 순서로 행렬(ItemCard)에 놓는다. 카드에는 미리보기 + 이름표 + [장착 중 / 장착 / 제조(비용)] 버튼만,
## 설명·효과·채취 자원은 카드에 마우스를 올리면 설명창(SkillTooltip)에 뜬다.
## 해금(스킬 '제조술') 확인은 여는 쪽(main)이 한다. 상태 변경은 GameState API(craft_weapon, equip_weapon)만 쓴다.

signal closed

const COLUMNS := 3
## 미리보기 모델 기울기: 무기 모델 규약(손잡이 = +Y, 머리 긴 축 = X, WeaponView)을 비스듬히 눕혀 카드 칸에 맞춘다.
const PREVIEW_TILT := Vector3(0.0, 0.0, -1.15)  # 라디안 (약 -66°)

var _grid: GridContainer
var _cards := {}   # 무기 id → ItemCard
var _res_label: Label
var _tooltip: SkillTooltip
var _hover_id := ""


func _ready() -> void:
	layer = 5
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.55)
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var p := UiKit.panel()
	center.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)

	v.add_child(UiKit.label("UI_CRAFT_TITLE", 26, Color(1, 0.8, 0.4)))
	v.add_child(UiKit.label("UI_CRAFT_GUIDE", 14, Color(0.7, 0.7, 0.7)))
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	v.add_child(_grid)
	for id: String in WeaponDB.ORDER:
		var card := ItemCard.new(id, true)
		card.set_preview_color(WeaponDB.get_weapon(id)["color"])
		_set_card_model(card, WeaponDB.get_weapon(id))
		card.hovered.connect(_on_card_hovered)
		card.unhovered.connect(_on_card_unhovered)
		_grid.add_child(card)
		_cards[id] = card

	var bottom := HBoxContainer.new()
	v.add_child(bottom)
	_res_label = UiKit.label("", 15)
	_res_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(_res_label)
	var close_btn := UiKit.button("UI_CLOSE_ESC", close)
	close_btn.custom_minimum_size = Vector2(160, 40)
	bottom.add_child(close_btn)

	_tooltip = SkillTooltip.new()
	add_child(_tooltip)

	EventBus.resources_changed.connect(_refresh_if_visible)
	EventBus.progression_changed.connect(_refresh_if_visible)
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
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
	_hide_tooltip()
	closed.emit()


func refresh() -> void:
	var res_parts: PackedStringArray = []
	for id in Res.ALL:
		res_parts.append("%s %d" % [Res.res_name(id), GameState.get_res(id)])
	_res_label.text = "  ".join(res_parts)
	for id: String in WeaponDB.ORDER:
		_update_card(id)
	if not _hover_id.is_empty():
		_show_tooltip(_cards[_hover_id])


## 카드 버튼: [장착 중 / 장착 / 제조(비용)]
func _update_card(id: String) -> void:
	var card: ItemCard = _cards[id]
	var w := WeaponDB.get_weapon(id)
	card.set_title(WeaponDB.weapon_name(id))   # 언어가 바뀌었을 수 있어 열 때마다
	if GameState.equipped_weapon == id:
		card.set_action(tr("UI_CRAFT_EQUIPPED"), Callable(), true)
	elif GameState.owns_weapon(id):
		card.set_action(tr("UI_CRAFT_EQUIP"), func() -> void: GameState.equip_weapon(id), false)
	else:
		card.set_action(tr("UI_CRAFT_BUILD") % Res.format_cost(w["cost"]), _on_craft_pressed.bind(id),
			not GameState.can_craft_weapon(id))


## 무기 카드의 버튼 문구 (테스트용)
func weapon_button_text(id: String) -> String:
	var card: ItemCard = _cards.get(id)
	return card.action_text() if card != null else ""


## 무기 카드 (테스트용)
func weapon_card(id: String) -> ItemCard:
	return _cards.get(id)


## 설명창 (테스트용)
func tooltip() -> SkillTooltip:
	return _tooltip


## WeaponDB "model"이 있는 무기는 카드 미리보기에 그 모델을 띄운다 (없으면 색 사각형만).
func _set_card_model(card: ItemCard, w: Dictionary) -> void:
	var path: String = w.get("model", "")
	if path.is_empty():
		return
	var scene := load(path) as PackedScene
	if scene != null:
		card.set_preview_model(scene, Basis.from_euler(PREVIEW_TILT))


func _on_craft_pressed(id: String) -> void:
	var ok := GameState.craft_weapon(id)
	EventBus.adjutant_message.emit(AdjutantLines.pick("crafted" if ok else "craft_cannot_afford", GameState.rng))


func _on_card_hovered(card: ItemCard) -> void:
	_hover_id = card.item_id
	_show_tooltip(card)


func _on_card_unhovered(card: ItemCard) -> void:
	if _hover_id == card.item_id:
		_hide_tooltip()


func _show_tooltip(card: ItemCard) -> void:
	var id := card.item_id
	var w := WeaponDB.get_weapon(id)
	var harvest := ", ".join(PackedStringArray((w["harvest"] as Array).map(
		func(r: String) -> String: return Res.res_name(r))))
	var sub := tr("UI_CRAFT_TIER") % [int(w["tier"]), tr("UI_CRAFT_SIDE") if bool(w.get("side", false)) else ""]
	var effects := tr("UI_CRAFT_EFFECTS") % [UiKit.format_mods(w["mods"]), harvest]
	var cost := ""
	var hint := ""
	var hint_color := Color(0.5, 1.0, 0.6)
	if GameState.equipped_weapon == id:
		hint = tr("UI_CRAFT_EQUIPPED")
	elif GameState.owns_weapon(id):
		hint = tr("UI_CRAFT_OWNED")
	else:
		cost = tr("UI_CRAFT_COST") % Res.format_cost(w["cost"])
		if GameState.can_craft_weapon(id):
			hint = tr("UI_CRAFT_CLICK")
		else:
			hint = tr("UI_NOT_ENOUGH_RES")
			hint_color = Color(1.0, 0.5, 0.45)
	_tooltip.show_at(card.get_global_rect(), WeaponDB.weapon_name(id), sub, WeaponDB.weapon_desc(id), effects, cost, hint, hint_color)


func _hide_tooltip() -> void:
	_hover_id = ""
	_tooltip.visible = false


func _refresh_if_visible() -> void:
	if visible:
		refresh()
