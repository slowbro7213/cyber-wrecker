class_name ChoicePopup
extends CanvasLayer
## 범용 선택 팝업: 제목·본문과 선택지 버튼들. 열려 있는 동안 게임 일시정지. 무엇을 고르는지는 모른다 —
## chosen(id) 를 받은 쪽이 결정한다. Esc 또는 [닫기]는 아무것도 고르지 않고 닫는다 (cancelled).

signal chosen(id: String)
signal cancelled

var _title: Label
var _body: Label
var _buttons: VBoxContainer
var _option_ids := PackedStringArray()


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.6)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var p := UiKit.panel()
	p.custom_minimum_size = Vector2(520, 0)
	center.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	_title = UiKit.label("", 22, UiKit.YELLOW)
	v.add_child(_title)
	_body = UiKit.label("", 16)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size.x = 490
	v.add_child(_body)
	_buttons = VBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 8)
	v.add_child(_buttons)
	v.add_child(UiKit.button("UI_CLOSE_ESC", cancel))
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancel()


## options: [{"id": 고른 값, "text": 버튼 글}] 순서대로 버튼을 만든다.
func open(title: String, body: String, options: Array[Dictionary]) -> void:
	_title.text = title
	_body.text = body
	for b in _buttons.get_children():
		b.queue_free()
	_option_ids.clear()
	for o in options:
		_option_ids.append(str(o["id"]))
		_buttons.add_child(UiKit.button(str(o["text"]), choose.bind(str(o["id"]))))
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func is_open() -> bool:
	return visible


## 선택지 버튼의 id 들 (테스트·확인용)
func option_ids() -> PackedStringArray:
	return _option_ids


func choose(id: String) -> void:
	if not visible:
		return
	_hide()
	chosen.emit(id)


func cancel() -> void:
	if not visible:
		return
	_hide()
	cancelled.emit()


func _hide() -> void:
	visible = false
	get_tree().paused = false
