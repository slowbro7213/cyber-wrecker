class_name SkillTooltip
extends PanelContainer
## 스킬 노드 마우스오버 설명창. 기본 툴팁보다 큰 팝업 크기로, 마우스를 올리는 즉시 노드 옆에 뜬다.
## 내용(제목·상태·설명·효과·비용·안내)은 호출부가 채운다. 마우스 입력은 받지 않는다.

const WIDTH := 380.0
const GAP := 14.0

var _title: Label
var _sub: Label
var _desc: Label
var _effects: Label
var _cost: Label
var _hint: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.08, 1.0)
	sb.border_color = Color(1, 0.85, 0.3, 0.8)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(16)
	add_theme_stylebox_override("panel", sb)
	custom_minimum_size.x = WIDTH
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	_title = _line(v, 22, Color(1, 0.85, 0.3))
	_sub = _line(v, 14, Color(0.65, 0.68, 0.72))
	_desc = _line(v, 16, Color(0.92, 0.92, 0.9))
	var sep := HSeparator.new()
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(sep)
	_effects = _line(v, 16, Color(0.6, 0.9, 1.0))
	_cost = _line(v, 15, Color(0.85, 0.85, 0.85))
	_hint = _line(v, 15, Color(0.5, 1.0, 0.6))
	visible = false


## anchor = 설명할 노드의 화면 사각형. 오른쪽에 띄우고, 화면을 넘으면 왼쪽으로 옮긴다.
func show_at(anchor: Rect2, title: String, sub: String, desc: String, effects: String, cost: String,
		hint: String, hint_color: Color) -> void:
	_title.text = title
	_sub.text = sub
	_desc.text = desc
	_effects.text = effects
	_effects.visible = not effects.is_empty()
	_cost.text = cost
	_cost.visible = not cost.is_empty()
	_hint.text = hint
	_hint.add_theme_color_override("font_color", hint_color)
	visible = true
	reset_size()
	var view := get_viewport().get_visible_rect().size
	var s := get_combined_minimum_size()
	var x := anchor.end.x + GAP
	if x + s.x > view.x - 8.0:
		x = anchor.position.x - GAP - s.x
	var y := clampf(anchor.position.y + (anchor.size.y - s.y) * 0.5, 8.0, maxf(8.0, view.y - s.y - 8.0))
	position = Vector2(maxf(8.0, x), y)


func title_text() -> String:
	return _title.text


func body_text() -> String:
	return "\n".join([_sub.text, _desc.text, _effects.text, _cost.text, _hint.text])


static func _line(parent: Control, font_size: int, color: Color) -> Label:
	var l := UiKit.label("", font_size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = WIDTH - 32.0
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l
