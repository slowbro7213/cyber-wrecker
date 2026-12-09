class_name DevToolsPanel
extends PanelContainer
## 개발자 도구 패널 (ESC 일시정지 메뉴 안). 자원·경험치를 즉시 지급한다. 디버그 빌드에서만 노출.
## [뒤로] 시 back_requested 발신.

signal back_requested

## 한 번에 지급하는 양 (개발용, 밸런스 수치 아님)
const RESOURCE_GRANT := 10000
const XP_GRANT := 10000.0

var _back_btn: Button


func _ready() -> void:
	add_theme_stylebox_override("panel", UiKit.terminal_box(Color.BLACK, 14))
	custom_minimum_size = Vector2(320, 0)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	add_child(v)

	var title := UiKit.label("UI_DEV_TITLE", 26, Color(1, 0.85, 0.3))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	v.add_child(_menu_button("UI_DEV_GRANT_RESOURCES", grant_resources))
	v.add_child(_menu_button("UI_DEV_GRANT_XP", grant_xp))
	_back_btn = _menu_button("UI_SETTINGS_BACK", func() -> void: back_requested.emit())
	v.add_child(_back_btn)


## 모든 자원 RESOURCE_GRANT 개씩 지급
func grant_resources() -> void:
	for id: String in Res.ALL:
		GameState.add_resource(id, RESOURCE_GRANT)


## 철거 경험치 XP_GRANT 지급
func grant_xp() -> void:
	GameState.grant_xp(XP_GRANT)


func focus_default() -> void:
	_back_btn.grab_focus()


static func _menu_button(text: String, on_pressed: Callable) -> Button:
	var b := UiKit.button(text, on_pressed)
	b.custom_minimum_size.y = 44
	return b
