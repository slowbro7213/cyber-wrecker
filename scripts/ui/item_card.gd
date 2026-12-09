class_name ItemCard
extends PanelContainer
## 행렬(그리드)에 놓는 항목 카드: 위에 미리보기(이미지/모델 자리), 아래에 이름표 + 행동 버튼.
## 무기 제조(WeaponCraftMenu)와 부관 청구(CampMenu)가 같이 쓴다. 내용(이름·버튼 문구·설명)은 호출부가 넣는다.
## 상세 설명은 카드가 직접 그리지 않는다: 마우스를 올리면 hovered, 떠나면 unhovered 를 내고 호출부가 툴팁을 띄운다.
## 미리보기 바탕은 색 사각형이고, 모델이 있으면 set_preview_model 로 그 위에 3D 모델(ModelPreview)을 띄운다.
## TODO(기획): 모델이 없는 항목은 아직 임시 색 사각형만 보인다.

signal hovered(card: ItemCard)
signal unhovered(card: ItemCard)

const PREVIEW_HEIGHT := 130.0
## 카드 폭 (행렬 열 폭을 고르게). 이름표 옆에 버튼을 두면 비용 문구가 길어 더 넓게 잡는다.
const WIDTH_STACKED := 210.0
const WIDTH_SIDE_BY_SIDE := 360.0

## 호출부가 붙이는 항목 id (무기 id, 상점 아이템 id)
var item_id := ""

var _preview: ColorRect
var _model_preview: ModelPreview = null
var _name_label: Label
var _button: Button
var _on_pressed := Callable()


## side_by_side = true 면 이름표 옆에 버튼(무기 제조), false 면 이름표 아래에 버튼(청구).
func _init(id: String, side_by_side: bool) -> void:
	item_id = id
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.11, 0.14, 0.95)
	sb.border_color = Color(0.3, 0.33, 0.4)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(10)
	add_theme_stylebox_override("panel", sb)
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size.x = WIDTH_SIDE_BY_SIDE if side_by_side else WIDTH_STACKED

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	_preview = ColorRect.new()
	_preview.custom_minimum_size.y = PREVIEW_HEIGHT
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_preview)

	var footer: BoxContainer = HBoxContainer.new() if side_by_side else VBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(footer)
	_name_label = UiKit.label("", 16)
	_name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if side_by_side:
		_name_label.custom_minimum_size.x = 90
		_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_child(_name_label)
	_button = Button.new()
	_button.custom_minimum_size = Vector2(0, 36)
	_button.pressed.connect(func() -> void:
		if _on_pressed.is_valid():
			_on_pressed.call())
	footer.add_child(_button)

	# Godot 4.3+: mouse_entered/exited 는 자식(버튼) 위도 카드 안으로 친다
	mouse_entered.connect(func() -> void: hovered.emit(self))
	mouse_exited.connect(func() -> void: unhovered.emit(self))


func set_title(text: String) -> void:
	_name_label.text = text


func set_preview_color(color: Color) -> void:
	_preview.color = color


## 미리보기 칸에 3D 모델을 띄운다 (색 사각형은 바탕으로 남는다). tilt = 모델 기울기 (ModelPreview).
func set_preview_model(scene: PackedScene, tilt := Basis.IDENTITY) -> void:
	if _model_preview != null:
		_model_preview.queue_free()
	_model_preview = ModelPreview.new(scene, tilt)
	_preview.add_child(_model_preview)
	_model_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## 미리보기 모델 (없으면 null, 테스트용)
func preview_model() -> ModelPreview:
	return _model_preview


## 버튼 문구·동작·비활성. 비용은 문구에 넣는다 (예: "제조 (골재 150)").
func set_action(text: String, on_pressed: Callable, disabled: bool) -> void:
	_button.text = text
	_on_pressed = on_pressed
	_button.disabled = disabled


func title_text() -> String:
	return _name_label.text


func action_text() -> String:
	return _button.text


func is_action_disabled() -> bool:
	return _button.disabled


## 버튼 누르기 (테스트용, 비활성이면 무시)
func press_action() -> void:
	if not _button.disabled:
		_button.pressed.emit()
