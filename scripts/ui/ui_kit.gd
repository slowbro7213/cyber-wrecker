class_name UiKit
extends RefCounted
## 코드 기반 UI 생성 헬퍼 + 공용 테마/포맷터.

const WHITE := Color(0.95, 0.95, 0.95)
const YELLOW := Color(1.0, 0.85, 0.35)
const GREEN := Color(0.51, 1.0, 0.62)
const RED := Color(1.0, 0.45, 0.45)
const TERMINAL_FONT := preload("res://assets/fonts/unifont-18.0.02.otf")

static var _theme: Theme


## Returns the bundled Korean and Latin monospace font.
static func font() -> Font:
	return TERMINAL_FONT


## 공용 테마를 Godot 기본 테마에 합친다. 테마 상속은 CanvasLayer 에서 끊기므로
## Window.theme 대신 기본 테마에 넣어야 CanvasLayer 아래 HUD·메뉴·팝업까지 적용된다.
static func install_theme() -> void:
	ThemeDB.get_default_theme().merge_with(theme())


static func theme() -> Theme:
	if _theme == null:
		_theme = Theme.new()
		_theme.default_font = font()
		_theme.default_font_size = 16
		_theme.set_stylebox("panel", "PanelContainer", terminal_box())
		_theme.set_stylebox("normal", "Button", terminal_box(Color.BLACK, 6))
		var active := terminal_box(Color(0.15, 0.14, 0.08), 6)
		_theme.set_stylebox("hover", "Button", active)
		_theme.set_stylebox("pressed", "Button", active)
		_theme.set_stylebox("disabled", "Button", terminal_box(Color.BLACK, 6))
		_theme.set_color("font_color", "Button", WHITE)
		_theme.set_color("font_hover_color", "Button", YELLOW)
		_theme.set_color("font_pressed_color", "Button", GREEN)
		_theme.set_color("font_disabled_color", "Button", Color(0.62, 0.62, 0.62))
	return _theme


static func label(text: String, size := 16, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	return l


static func button(text: String, on_pressed: Callable, disabled := false) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.pressed.connect(on_pressed)
	return b


## Creates a square-cornered, borderless terminal background.
static func terminal_box(bg := Color.BLACK, margin := 14) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.set_content_margin_all(margin)
	return box


static func panel(bg := Color.BLACK, margin := 14) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", terminal_box(bg, margin))
	return p


static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


static func format_stat(key: String, value: float) -> String:
	if Balance.PERCENT_STATS.has(key):
		return "%.1f%%" % (value * 100.0)
	if key == "damage" or key == "drone_count" or key == "cutter_drone_count":
		return str(int(round(value)))
	if key == "luck_yield_mult":
		return "×" + signed_num(value).trim_prefix("+")
	return "%.2f" % value


## 4 → "+4", -0.1 → "-0.1", 0.25 → "+0.25"
static func signed_num(v: float) -> String:
	var s := str(snappedf(v, 0.01))
	if s.ends_with(".0"):
		s = s.substr(0, s.length() - 2)
	return ("+" + s) if v >= 0.0 else s


## 모디파이어 dict → "피해량 +4, 공격 속도 -0.1" 형식
static func format_mods(mods: Dictionary) -> String:
	var parts: PackedStringArray = []
	var adds: Dictionary = mods.get("add", {})
	for k in adds:
		var v := float(adds[k]) * float(Balance.STAT_SCALE.get(k, 1.0))
		if is_zero_approx(v):   # 자리만 잡아 둔 0 모디파이어(예: 무기 miss_chance)는 표시하지 않음
			continue
		var s := ("%+.1f%%" % (v * 100.0)) if Balance.PERCENT_STATS.has(k) else signed_num(v)
		parts.append("%s %s" % [Balance.stat_label(k), s])
	var muls: Dictionary = mods.get("mul", {})
	for k in muls:
		if is_zero_approx(float(muls[k])):
			continue
		parts.append("%s %+d%%" % [Balance.stat_label(k), int(round(float(muls[k]) * 100.0))])
	return ", ".join(parts)
