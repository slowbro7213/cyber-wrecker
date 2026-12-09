class_name SkillTreeGraph
extends Control
## 스킬트리 노드 그래프 (캠프 메뉴 스킬트리 탭). Level 1 루트가 맨 아래, 위로 갈수록 레벨이 올라간다 (아래에서 위로 읽는다).
## - 노드는 모서리가 둥근 네모 버튼(글자 없음, 스킬명은 설명창에만). 상태(습득/습득 가능/경험치 부족/잠김)는 색으로 구분한다.
##   TODO(기획): 노드 안에 스킬 아이콘 표시 (아이콘 리소스 미정).
## - 선행 → 노드는 꺾은선으로 잇는다. 선행이 여러 개면 선도 여러 개다. 노드는 첫 선행(parents[0]) 위에 배치하고,
##   두 레벨 이상 아래의 선행에서 오는 선은 열 사이 빈 통로로 돌아 올라간다. 마우스를 올리면 SkillTooltip 에 설명·효과·비용을 띄운다.
## - 데이터는 SkillTreeDB, 상태 변경은 GameState API(buy_skill)만 쓴다.
## - 스킬이 없는 레벨(~ SkillTreeDB.MAX_LEVEL)은 잠긴 빈 칸("미정")으로 그린다.

const NODE_SIZE := Vector2(72, 72)   # 정사각형 (추후 아이콘)
const COL_W := 104.0
const ROW_H := 112.0
const LABEL_W := 76.0
const TOP := 12.0
const CORNER := 12
const PADDING := 8

const C_OWNED := [Color(0.14, 0.32, 0.2), Color(0.45, 0.9, 0.55), Color(0.85, 1.0, 0.88)]
const C_BUYABLE := [Color(0.27, 0.23, 0.07), Color(1.0, 0.85, 0.3), Color(1.0, 0.95, 0.8)]
const C_POOR := [Color(0.12, 0.14, 0.18), Color(0.5, 0.56, 0.66), Color(0.8, 0.83, 0.88)]
const C_LOCKED := [Color(0.08, 0.08, 0.09), Color(0.26, 0.26, 0.29), Color(0.45, 0.45, 0.48)]
const EDGE_ON := Color(0.45, 0.9, 0.55)
const EDGE_OPEN := Color(0.75, 0.75, 0.72)
const EDGE_OFF := Color(0.3, 0.3, 0.33)
## 마우스를 올린 노드의 선행 노드 강조: 배경을 살짝 밝히고 테두리를 흰색 쪽으로 당긴다. 이어지는 선도 살짝 밝힌다.
const PARENT_BG_LIGHTEN := 0.15
const PARENT_BORDER_TO_WHITE := 0.55
const PARENT_EDGE_LIGHTEN := 0.35

## true 면 노드 클릭(습득)을 무시한다. 보기 창(SkillTreeView)이 드래그를 끝낸 놓기에서 잠깐 켠다.
var press_blocked := false

var _tooltip: SkillTooltip
var _slots := {}            # id -> Vector2(열, 행)
var _buttons := {}          # id -> Button (스킬 노드)
var _placeholders := {}     # 레벨(int) -> Button (빈 레벨 칸)
var _level_labels: Array[Label] = []
var _hover := ""            # 마우스가 올라간 노드 id, 빈 레벨 칸은 "#<레벨>"
var _highlighted: Array[String] = []   # 강조 중인 선행 노드 id (마우스를 올린 노드의 parents)


func _ready() -> void:
	_slots = layout()
	var cols := columns()
	custom_minimum_size = Vector2(LABEL_W + cols * COL_W, TOP * 2.0 + SkillTreeDB.MAX_LEVEL * ROW_H - (ROW_H - NODE_SIZE.y))
	for lv in range(1, SkillTreeDB.MAX_LEVEL + 1):
		var l := UiKit.label("Level %d" % lv, 17)
		l.position = Vector2(4, _row_y(lv - 1) + NODE_SIZE.y * 0.5 - 12.0)
		add_child(l)
		_level_labels.append(l)
	for node in SkillTreeDB.all_nodes():
		var id: String = node["id"]
		var b := _make_button(_node_rect(_slots[id]))   # 글자 없음: 이름은 설명창에만 (노드는 추후 아이콘)
		b.pressed.connect(_on_node_pressed.bind(id))
		b.mouse_entered.connect(_on_node_hovered.bind(id))
		b.mouse_exited.connect(_on_node_unhovered.bind(id))
		_buttons[id] = b
	for lv in range(SkillTreeDB.LEVELS.size() + 1, SkillTreeDB.MAX_LEVEL + 1):
		var b := _make_button(_node_rect(Vector2((cols - 1) * 0.5, lv - 1)))
		var key := "#%d" % lv
		b.mouse_entered.connect(_on_node_hovered.bind(key))
		b.mouse_exited.connect(_on_node_unhovered.bind(key))
		_placeholders[lv] = b
	refresh()


func _draw() -> void:
	for node in SkillTreeDB.all_nodes():
		var id: String = node["id"]
		for parent: String in SkillTreeDB.parents_of(id):
			var col := EDGE_OFF
			if GameState.has_skill(id):
				col = EDGE_ON
			elif GameState.has_skill(parent):
				col = EDGE_OPEN
			if id == _hover:   # 마우스를 올린 노드로 들어오는 선
				draw_polyline(edge_points(parent, id), col.lightened(PARENT_EDGE_LIGHTEN), 4.0)
			else:
				draw_polyline(edge_points(parent, id), col, 3.0)


## 선행(아래) 윗변 → 노드(위) 아랫변 꺾은선. 바로 아래 레벨이 아니면 열 사이 통로로 돌아간다 (노드를 가로지르지 않게).
## 가로 구간 높이는 노드(자식) 열마다 다르게 해서, 선행이 여러 개여도 어느 선이 어느 노드로 가는지 구분된다.
func edge_points(parent: String, child: String) -> PackedVector2Array:
	var p := _node_rect(_slots[parent])
	var c := _node_rect(_slots[child])
	var gap := ROW_H - NODE_SIZE.y
	var off := gap * (0.2 + 0.2 * (int((_slots[child] as Vector2).x) % 4))   # 0.2 ~ 0.8 × 간격
	var px := p.get_center().x
	var cx := c.get_center().x
	var below_child := c.end.y + off
	if is_equal_approx(p.position.y - ROW_H, c.position.y):
		return PackedVector2Array([Vector2(px, p.position.y), Vector2(px, below_child),
			Vector2(cx, below_child), Vector2(cx, c.end.y)])
	var above_parent := p.position.y - gap + off
	var lane := _free_lane(px, 1.0 if cx >= px else -1.0, below_child, above_parent, [parent, child])
	return PackedVector2Array([Vector2(px, p.position.y), Vector2(px, above_parent), Vector2(lane, above_parent),
		Vector2(lane, below_child), Vector2(cx, below_child), Vector2(cx, c.end.y)])


## 여러 레벨을 건너는 선의 세로 통로 x. 선행 옆 반 칸부터 시작해 1/4 칸씩 넓혀 가며
## y_top ~ y_bottom 구간에서 어느 노드와도 겹치지 않는 x 를 찾는다 (dir 쪽 먼저).
## 선행이 반 칸 위치(자식들 가운데)에 있으면 '반 칸 옆'이 다른 노드 열일 수 있어서 필요하다.
func _free_lane(px: float, dir: float, y_top: float, y_bottom: float, skip: Array) -> float:
	for k in range(2, 4 * columns() + 2):
		for side: float in [dir, -dir]:
			var x := px + side * COL_W * 0.25 * k
			if _lane_is_free(x, y_top, y_bottom, skip):
				return x
	return px + dir * COL_W * 0.5


func _lane_is_free(x: float, y_top: float, y_bottom: float, skip: Array) -> bool:
	var seg := Rect2(Vector2(x, y_top), Vector2.ZERO).expand(Vector2(x, y_bottom))
	for id: String in _slots:
		if skip.has(id):
			continue
		if _node_rect(_slots[id]).grow(2.0).intersects(seg, true):
			return false
	return true


## 툴팁을 띄울 곳 (캠프 메뉴가 화면 맨 위에 두고 넘겨준다)
func setup(tooltip: SkillTooltip) -> void:
	_tooltip = tooltip


## GameState 변화 반영: 노드 색, 선 색, 열려 있는 툴팁 내용
func refresh() -> void:
	for id: String in _buttons:
		_apply_style(_buttons[id], _state_colors(id), _highlighted.has(id))
	for lv: int in _placeholders:
		_apply_style(_placeholders[lv], C_LOCKED)
	for i in _level_labels.size():
		var open := false
		if i < SkillTreeDB.LEVELS.size():
			for node in SkillTreeDB.LEVELS[i]["nodes"]:
				open = open or GameState.is_skill_unlocked(node["id"])
		_level_labels[i].add_theme_color_override("font_color", Color(1, 0.85, 0.3) if open else Color(0.45, 0.45, 0.48))
	queue_redraw()
	if not _hover.is_empty():
		_show_tooltip(_hover)


func hide_tooltip() -> void:
	_hover = ""
	_set_highlight("")
	if _tooltip != null:
		_tooltip.visible = false


## 지금 강조 중인 선행 노드 id (마우스를 올린 노드의 parents, 없으면 빈 배열)
func highlighted_parents() -> Array[String]:
	return _highlighted.duplicate()


func node_button(id: String) -> Button:
	return _buttons.get(id)


func placeholder_button(level: int) -> Button:
	return _placeholders.get(level)


## 노드 효과 문구: 능력치 모디파이어 + 해금 기능
static func effect_text(node: Dictionary) -> String:
	var parts: PackedStringArray = []
	var mods := UiKit.format_mods(node.get("mods", {}))
	if not mods.is_empty():
		parts.append(mods)
	var feature: String = node.get("unlocks", "")
	if not feature.is_empty():
		parts.append(SkillTreeDB.feature_label(feature))
	return ", ".join(parts)


## 열 수 (잎 노드 수)
static func columns() -> int:
	var n := 0
	for node in SkillTreeDB.all_nodes():
		if SkillTreeDB.children_of(node["id"]).is_empty():
			n += 1
	return maxi(1, n)


## 트리 배치: id -> Vector2(열, 행). 행 = 레벨 - 1. 잎은 깊이 우선 순서대로 한 열씩, 부모는 자식들 가운데.
static func layout() -> Dictionary:
	var out := {}
	var next_col: Array[float] = [0.0]
	for root in SkillTreeDB.children_of(""):
		_place(root, out, next_col)
	return out


static func _place(id: String, out: Dictionary, next_col: Array[float]) -> void:
	var kids := SkillTreeDB.children_of(id)
	var row := float(SkillTreeDB.level_of(id) - 1)
	if kids.is_empty():
		out[id] = Vector2(next_col[0], row)
		next_col[0] += 1.0
		return
	for k in kids:
		_place(k, out, next_col)
	var first: Vector2 = out[kids[0]]
	var last: Vector2 = out[kids[kids.size() - 1]]
	out[id] = Vector2((first.x + last.x) * 0.5, row)


# ---------------------------------------------------------------- 내부
## 행(레벨 - 1) → 화면 y. Level 1 이 맨 아래, MAX_LEVEL 이 맨 위
func _row_y(row: float) -> float:
	return TOP + (SkillTreeDB.MAX_LEVEL - 1 - row) * ROW_H


## 노드의 그래프 안 사각형 (테스트·배치 확인용)
func node_rect(id: String) -> Rect2:
	return _node_rect(_slots[id])


func _node_rect(slot: Vector2) -> Rect2:
	var x := LABEL_W + slot.x * COL_W + (COL_W - NODE_SIZE.x) * 0.5
	return Rect2(Vector2(x, _row_y(slot.y)), NODE_SIZE)


func _make_button(rect: Rect2) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.position = rect.position
	b.size = rect.size
	b.custom_minimum_size = rect.size
	add_child(b)
	return b


## [배경, 테두리, 글자] 색
func _state_colors(id: String) -> Array:
	if GameState.has_skill(id):
		return C_OWNED
	if not GameState.is_skill_unlocked(id):
		return C_LOCKED
	return C_BUYABLE if GameState.can_buy_skill(id) else C_POOR


func _apply_style(b: Button, colors: Array, highlight := false) -> void:
	var bg: Color = colors[0]
	var border: Color = colors[1]
	if highlight:
		bg = bg.lightened(PARENT_BG_LIGHTEN)
		border = border.lerp(Color.WHITE, PARENT_BORDER_TO_WHITE)
	var normal := _box(bg, border)
	var hover := _box(bg.lightened(0.12), border)
	for st in ["normal", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		b.add_theme_color_override(st, colors[2])


static func _box(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(CORNER)
	sb.set_content_margin_all(PADDING)
	return sb


func _on_node_pressed(id: String) -> void:
	if press_blocked:
		return
	if GameState.can_buy_skill(id):
		GameState.buy_skill(id)


func _on_node_hovered(key: String) -> void:
	_hover = key
	_set_highlight(key)
	_show_tooltip(key)


## key 노드의 선행 노드만 강조 스타일로 바꾸고, 전에 강조했던 노드는 되돌린다. 빈 레벨 칸·"" 이면 강조 해제.
func _set_highlight(key: String) -> void:
	var next: Array[String] = []
	if _buttons.has(key):
		next = SkillTreeDB.parents_of(key)
	var changed := _highlighted.duplicate()
	changed.append_array(next)
	_highlighted = next
	for id: String in changed:
		if _buttons.has(id):
			_apply_style(_buttons[id], _state_colors(id), _highlighted.has(id))
	queue_redraw()


func _on_node_unhovered(key: String) -> void:
	if _hover == key:
		hide_tooltip()


func _show_tooltip(key: String) -> void:
	if _tooltip == null:
		return
	if key.begins_with("#"):
		var lv := int(key.substr(1))
		_tooltip.show_at(_placeholders[lv].get_global_rect(), tr("UI_SKILL_LEVEL") % lv,
			tr("UI_SKILL_LOCKED"), tr("UI_SKILL_NOT_READY"), "", "", "", Color(0.6, 0.6, 0.6))
		return
	var node := SkillTreeDB.get_node_def(key)
	var lv := SkillTreeDB.level_of(key)
	var cost := int(node["cost"])
	var status := ""
	var hint := ""
	var hint_color := Color(0.5, 1.0, 0.6)
	if GameState.has_skill(key):
		status = tr("UI_SKILL_ACQUIRED")
		hint = status
	elif not GameState.is_skill_unlocked(key):
		status = tr("UI_SKILL_LOCKED")
		var missing: PackedStringArray = []
		for p: String in SkillTreeDB.parents_of(key):
			if not GameState.has_skill(p):
				missing.append("'%s'" % SkillTreeDB.skill_name(p))
		hint = tr("UI_SKILL_REQUIRES_PARENTS") % ", ".join(missing)
		hint_color = Color(1.0, 0.5, 0.45)
	elif GameState.can_buy_skill(key):
		status = tr("UI_SKILL_AVAILABLE")
		hint = tr("UI_SKILL_CLICK_TO_LEARN")
	else:
		status = tr("UI_SKILL_NO_XP")
		hint = tr("UI_SKILL_XP_NEEDED") % [cost, GameState.demolition_xp]
		hint_color = Color(1.0, 0.75, 0.4)
	var sub := "%s  ·  %s" % [tr("UI_SKILL_LEVEL") % lv, status]
	var names: PackedStringArray = []
	for p: String in SkillTreeDB.parents_of(key):
		names.append(SkillTreeDB.skill_name(p))
	if not names.is_empty():
		sub += "  ·  " + tr("UI_SKILL_PREREQ") % ", ".join(names)
	_tooltip.show_at((_buttons[key] as Button).get_global_rect(), SkillTreeDB.skill_name(key), sub,
		SkillTreeDB.skill_desc(key),
		tr("UI_SKILL_EFFECT") % effect_text(node), tr("UI_SKILL_COST") % cost, hint, hint_color)
