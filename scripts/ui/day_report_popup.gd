class_name DayReportPopup
extends CanvasLayer
## 하루(라운드) 결과 팝업. 에너지가 바닥나 작업이 끝나면 뜬다. 열려 있는 동안 게임 일시정지.
## 내용은 GameState.day_report() 형식의 Dictionary 로 받는다. [캠프 복귀]를 누르면 closed 발신 → main 이 캠프로 옮긴다.

signal closed

const LABEL_COLOR := Color(0.7, 0.72, 0.75)
const VALUE_COLOR := Color(1, 1, 1)
const GAIN_COLOR := Color(0.5, 1.0, 0.6)
const NONE_COLOR := Color(0.45, 0.47, 0.5)
const HEADER_COLOR := Color(1, 0.85, 0.3)

var _title: Label
var _left: GridContainer    # 철거 + 파괴한 조각
var _right: GridContainer   # 자원 | 습득 | 보유 (3열)
var _line: Label
var _button: Button
var _rows := {}   # 항목 키 -> 값 Label (테스트·확인용)


func _ready() -> void:
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.7)
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var p := UiKit.panel(Color(0.07, 0.08, 0.1, 0.98))
	p.custom_minimum_size = Vector2(820, 0)
	center.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	_title = UiKit.label("", 26, Color(1, 0.85, 0.3))
	v.add_child(_title)
	v.add_child(HSeparator.new())
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 48)
	v.add_child(cols)
	_left = _make_grid(cols, 2)
	cols.add_child(VSeparator.new())
	_right = _make_grid(cols, 3)
	v.add_child(HSeparator.new())
	_line = UiKit.label("", 15, Color(0.6, 0.9, 1.0))
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.custom_minimum_size.x = 788
	v.add_child(_line)
	_button = UiKit.button(tr("UI_REPORT_BACK_TO_CAMP"), close)
	_button.custom_minimum_size = Vector2(0, 48)
	_button.add_theme_font_size_override("font_size", 18)
	v.add_child(_button)
	visible = false


## report = GameState.day_report(), adjutant_line = 부관 한마디(없으면 숨김)
func open(report: Dictionary, adjutant_line := "") -> void:
	_title.text = tr("UI_REPORT_TITLE") % int(report["day"])
	UiKit.clear(_left)
	UiKit.clear(_right)
	_rows = {}
	_section(_left, tr("UI_REPORT_SECTION_DEMOLITION"))
	_row(_left, "demolition", tr("UI_REPORT_DEMOLITION"), "+%.1f" % float(report["demolition"]), GAIN_COLOR)
	_row(_left, "demolition_total", tr("UI_REPORT_DEMOLITION_TOTAL"), "%.1f" % float(report["demolition_total"]))
	_row(_left, "xp_gained", tr("UI_REPORT_XP_GAINED"), "+%.1f" % float(report["xp_gained"]), GAIN_COLOR)
	_row(_left, "xp_total", tr("UI_REPORT_XP_TOTAL"), "%.1f" % float(report["xp_total"]))
	_section(_left, tr("UI_REPORT_SECTION_PIECES") % int(report["pieces"]))
	var broken: Dictionary = report["broken"]
	for mat: String in Balance.MATERIAL_ORDER:
		_row(_left, "broken_" + mat, Balance.material_label(mat), tr("UI_REPORT_COUNT") % int(broken.get(mat, 0)))
	_section(_right, tr("UI_REPORT_SECTION_RES"))
	_right.add_child(_cell(tr("UI_REPORT_GAINED"), 17, HEADER_COLOR))
	_right.add_child(_cell(tr("UI_REPORT_HELD"), 17, HEADER_COLOR))
	var res: Dictionary = report["resources"]
	var held: Dictionary = report["resources_total"]
	for id in Res.ALL:
		var gained := int(res.get(id, 0))
		_row(_right, "res_" + id, Res.res_name(id), "+%d" % gained if gained > 0 else "-",
			GAIN_COLOR if gained > 0 else NONE_COLOR)
		_add_value(_right, "held_" + id, "%d" % int(held.get(id, 0)), VALUE_COLOR)
	_line.text = tr("UI_REPORT_ADJUTANT") % adjutant_line
	_line.visible = not adjutant_line.is_empty()
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_button.grab_focus()


func is_open() -> bool:
	return visible


func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false
	closed.emit()


## 항목 값 문자열 (없으면 ""). 예: value_text("broken_wall") → "3개"
func value_text(key: String) -> String:
	var l: Label = _rows.get(key)
	return l.text if l != null else ""


static func _make_grid(parent: Control, columns: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", 32)
	g.add_theme_constant_override("v_separation", 8)
	parent.add_child(g)
	return g


func _section(grid: GridContainer, text: String) -> void:
	grid.add_child(UiKit.label(text, 17, HEADER_COLOR))
	if grid.columns == 2:
		grid.add_child(Control.new())


func _row(grid: GridContainer, key: String, label: String, value: String, value_color := VALUE_COLOR) -> void:
	grid.add_child(UiKit.label("   " + label, 16, LABEL_COLOR))
	_add_value(grid, key, value, value_color)


func _add_value(grid: GridContainer, key: String, value: String, value_color: Color) -> void:
	var v := _cell(value, 16, value_color)
	grid.add_child(v)
	_rows[key] = v


static func _cell(text: String, font_size: int, color: Color) -> Label:
	var l := UiKit.label(text, font_size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l
