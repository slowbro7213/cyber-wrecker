class_name UiKit
extends RefCounted
## 코드 기반 UI 생성 헬퍼 + 공용 테마/포맷터.

static var _font: SystemFont
static var _theme: Theme


static func font() -> Font:
	if _font == null:
		_font = SystemFont.new()
		_font.font_names = PackedStringArray(["Malgun Gothic", "Apple SD Gothic Neo", "Noto Sans CJK KR", "Noto Sans KR", "sans-serif"])
	return _font


static func theme() -> Theme:
	if _theme == null:
		_theme = Theme.new()
		_theme.default_font = font()
		_theme.default_font_size = 16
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


static func panel(bg := Color(0.06, 0.07, 0.09, 0.92)) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(14)
	p.add_theme_stylebox_override("panel", sb)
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
		var v := float(adds[k])
		if is_zero_approx(v):   # 자리만 잡아 둔 0 모디파이어(예: 무기 miss_chance)는 표시하지 않음
			continue
		var s := ("%+.1f%%" % (v * 100.0)) if Balance.PERCENT_STATS.has(k) else signed_num(v)
		parts.append("%s %s" % [Balance.STAT_LABELS.get(k, k), s])
	var muls: Dictionary = mods.get("mul", {})
	for k in muls:
		if is_zero_approx(float(muls[k])):
			continue
		parts.append("%s %+d%%" % [Balance.STAT_LABELS.get(k, k), int(round(float(muls[k]) * 100.0))])
	return ", ".join(parts)
