class_name WeaponCraftMenu
extends CanvasLayer
## 무기 제조 메뉴 (캠프 제조기 좌클릭 시 열림). 무기를 자원으로 제조하고, 가진 무기를 장착한다.
## 해금(스킬 '제조술') 확인은 여는 쪽(main)이 한다. 상태 변경은 GameState API(craft_weapon, equip_weapon)만 쓴다.

signal closed

var _list: VBoxContainer
var _res_label: Label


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
	p.custom_minimum_size = Vector2(760, 0)
	center.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)

	v.add_child(UiKit.label("제조기 — 무기 제조", 26, Color(1, 0.8, 0.4)))
	v.add_child(UiKit.label("현장 회수 자원으로 철거 장비를 제조합니다. 제조한 무기는 바로 장착됩니다.", 14, Color(0.7, 0.7, 0.7)))
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 10)
	v.add_child(_list)

	var bottom := HBoxContainer.new()
	v.add_child(bottom)
	_res_label = UiKit.label("", 15)
	_res_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(_res_label)
	var close_btn := UiKit.button("닫기 (Esc)", close)
	close_btn.custom_minimum_size = Vector2(160, 40)
	bottom.add_child(close_btn)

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
	closed.emit()


func refresh() -> void:
	var res_parts: PackedStringArray = []
	for id in Res.ALL:
		res_parts.append("%s %d" % [Res.NAMES[id], GameState.get_res(id)])
	_res_label.text = "  ".join(res_parts)
	UiKit.clear(_list)
	for id in WeaponDB.ORDER:
		_list.add_child(_weapon_row(id))


## 무기 한 줄: 이름·설명·효과·채취 자원 + [장착 중 / 장착 / 제조(비용)] 버튼
func _weapon_row(id: String) -> Control:
	var w := WeaponDB.get_weapon(id)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var harvest := ", ".join(PackedStringArray((w["harvest"] as Array).map(func(r: String) -> String: return Res.NAMES[r])))
	var info := UiKit.label("%s — %s\n  %s | 채취: %s" % [w["name"], w["desc"], UiKit.format_mods(w["mods"]), harvest], 15)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	var b: Button
	if GameState.equipped_weapon == id:
		b = UiKit.button("장착 중", func() -> void: pass, true)
	elif GameState.owns_weapon(id):
		b = UiKit.button("장착", func() -> void: GameState.equip_weapon(id))
	else:
		b = UiKit.button("제조 (%s)" % Res.format_cost(w["cost"]), _on_craft_pressed.bind(id),
			not GameState.can_craft_weapon(id))
	b.custom_minimum_size = Vector2(220, 44)
	row.add_child(b)
	return row


func weapon_button_text(id: String) -> String:
	var i := WeaponDB.ORDER.find(id)
	if i < 0 or i >= _list.get_child_count():
		return ""
	var row := _list.get_child(i)
	return (row.get_child(row.get_child_count() - 1) as Button).text


func _on_craft_pressed(id: String) -> void:
	var ok := GameState.craft_weapon(id)
	EventBus.adjutant_message.emit(AdjutantLines.pick("crafted" if ok else "craft_cannot_afford", GameState.rng))


func _refresh_if_visible() -> void:
	if visible:
		refresh()
