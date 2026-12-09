class_name TextPopup
extends CanvasLayer
## 기록물 열람 / 엔딩 표시용 범용 텍스트 팝업. 열려 있는 동안 게임 일시정지.

signal closed

var _title: Label
var _body: Label
var _button: Button


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.7)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var p := UiKit.panel(Color(0.12, 0.11, 0.09, 0.97))
	p.custom_minimum_size = Vector2(620, 0)
	center.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	_title = UiKit.label("", 22, Color(1, 0.85, 0.3))
	v.add_child(_title)
	_body = UiKit.label("", 16)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size.x = 590
	v.add_child(_body)
	_button = UiKit.button(tr("UI_CLOSE"), _close)
	v.add_child(_button)
	visible = false


## button_text 가 비면 "닫기"
func open(title: String, body: String, button_text := "") -> void:
	_title.text = title
	_body.text = body
	_button.text = button_text if not button_text.is_empty() else tr("UI_CLOSE")
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func is_open() -> bool:
	return visible


func _close() -> void:
	visible = false
	get_tree().paused = false
	closed.emit()
