class_name CardPicker
extends CanvasLayer
## 영감 카드 선택. 3장 중 반드시 1장 선택, 자원으로 리롤 가능. 열려 있는 동안 게임 일시정지.

signal closed

var _cards_box: HBoxContainer
var _reroll_btn: Button
var _offer: Array[String] = []


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.6)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var p := UiKit.panel()
	center.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	v.add_child(UiKit.label(tr("UI_CARD_PICKER_TITLE"), 24, Color(1, 0.85, 0.3)))
	_cards_box = HBoxContainer.new()
	_cards_box.add_theme_constant_override("separation", 12)
	v.add_child(_cards_box)
	_reroll_btn = UiKit.button("", _on_reroll)
	v.add_child(_reroll_btn)
	visible = false


func open() -> void:
	_offer = GameState.roll_card_offer()
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_rebuild()


func is_open() -> bool:
	return visible


func _rebuild() -> void:
	UiKit.clear(_cards_box)
	for id in _offer:
		var card := CardDB.get_card(id)
		var b := UiKit.button("%s\n\n%s" % [CardDB.card_name(id), UiKit.format_mods(card["mods"])], _on_pick.bind(id))
		b.custom_minimum_size = Vector2(220, 160)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_cards_box.add_child(b)
	var cost := GameState.current_reroll_cost()
	_reroll_btn.text = tr("UI_CARD_REROLL") % Res.format_cost(cost)
	_reroll_btn.disabled = not GameState.can_afford(cost)


func _on_reroll() -> void:
	if GameState.try_reroll():
		_offer = GameState.roll_card_offer()
		_rebuild()


func _on_pick(id: String) -> void:
	GameState.take_card(id)
	EventBus.adjutant_message.emit(AdjutantLines.pick("card", GameState.rng))
	visible = false
	get_tree().paused = false
	closed.emit()
