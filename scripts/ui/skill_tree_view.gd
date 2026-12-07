class_name SkillTreeView
extends HBoxContainer
## 스킬트리 보기 창: 스크롤 대신 확대/축소 + 드래그 이동.
## - 마우스 휠: 마우스 위치를 중심으로 확대/축소.
## - 오른쪽 세로 막대: 확대/축소 막대 (위 = 확대, 아래 = 축소). 휠과 같은 기능이다.
## - 최대로 축소하면 Level 1 ~ MAX_LEVEL 전체 그래프가 창 안에 들어온다 (fit_zoom, 창 크기에 따라 다시 계산).
## - 그래프가 창보다 크면(확대 상태) 좌클릭 드래그로 이동한다. 드래그로 끝난 클릭은 스킬 습득으로 치지 않는다.
## 그래프(SkillTreeGraph)는 배치·상태·설명창만 맡고, 이 클래스는 보기(배율·위치)만 맡는다.

## 그래프 원래 크기 대비 최대 확대 배율
const ZOOM_MAX := 1.5
## 휠 한 칸당 배율
const WHEEL_STEP := 1.1
## 이만큼(px) 넘게 움직여야 드래그로 본다 (그 아래는 클릭)
const DRAG_THRESHOLD := 6.0
## 막대 값 범위 (0 = 최대 확대, BAR_RANGE = 최대 축소)
const BAR_RANGE := 100.0

var graph: SkillTreeGraph
var zoom := 1.0

var _clip: Control
var _bar: VScrollBar
var _syncing_bar := false
var _pressing := false
var _dragging := false
var _press_pos := Vector2.ZERO


func _init() -> void:
	add_theme_constant_override("separation", 4)
	_clip = Control.new()
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_PASS
	_clip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clip.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_clip)
	graph = SkillTreeGraph.new()
	_clip.add_child(graph)
	_bar = VScrollBar.new()
	_bar.min_value = 0.0
	_bar.max_value = BAR_RANGE + BAR_RANGE * 0.1
	_bar.page = BAR_RANGE * 0.1
	_bar.step = 0.0
	_bar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_bar)


func _ready() -> void:
	_bar.value_changed.connect(_on_bar_value_changed)
	_clip.resized.connect(_on_clip_resized)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		_pressing = false
		_dragging = false
		return
	var mb := event as InputEventMouseButton
	if mb != null:
		_handle_button(mb)
		return
	var mm := event as InputEventMouseMotion
	if mm != null and _pressing:
		_handle_drag(mm)


## 최대 축소 배율: 그래프 전체가 창에 들어오는 배율 (원래 크기보다 크게 하지는 않음)
func fit_zoom() -> float:
	var gs := _graph_size()
	var vs := _clip.size
	if gs.x <= 0.0 or gs.y <= 0.0 or vs.x <= 0.0 or vs.y <= 0.0:
		return 1.0
	return minf(1.0, minf(vs.x / gs.x, vs.y / gs.y))


## 배율 변경. pivot(창 안 좌표)이 가리키던 그래프 지점이 그대로 있도록 위치를 맞춘다.
func set_zoom(z: float, pivot := Vector2(-1, -1)) -> void:
	var nz := clampf(z, fit_zoom(), ZOOM_MAX)
	if pivot.x < 0.0:
		pivot = _clip.size * 0.5
	var graph_point := (pivot - graph.position) / zoom
	zoom = nz
	graph.scale = Vector2.ONE * zoom
	_set_offset(pivot - graph_point * zoom)
	_sync_bar()
	graph.hide_tooltip()


## 보기 이동 (창 안 px). 그래프가 창보다 작은 축은 가운데 고정.
func pan_by(delta: Vector2) -> void:
	_set_offset(graph.position + delta)
	graph.hide_tooltip()


## 처음 보기: 최대 축소(트리 전체), 맨 아래(Level 1) 가운데
func reset_view() -> void:
	zoom = fit_zoom()
	graph.scale = Vector2.ONE * zoom
	var content := _graph_size() * zoom
	_set_offset(Vector2((_clip.size.x - content.x) * 0.5, _clip.size.y - content.y))
	_sync_bar()


## 그래프가 창보다 커서 드래그로 옮길 수 있는지
func can_pan() -> bool:
	var content := _graph_size() * zoom
	return content.x > _clip.size.x + 0.5 or content.y > _clip.size.y + 0.5


## 맨 아래(Level 1)가 보이는지 (테스트용)
func is_showing_bottom() -> bool:
	return graph.position.y + _graph_size().y * zoom <= _clip.size.y + 0.5


## 그래프 전체가 창 안에 들어오는지
func is_showing_all() -> bool:
	var content := _graph_size() * zoom
	return content.x <= _clip.size.x + 0.5 and content.y <= _clip.size.y + 0.5


## 확대/축소 막대 (테스트용)
func zoom_bar() -> VScrollBar:
	return _bar


func _graph_size() -> Vector2:
	return graph.get_combined_minimum_size()


func _set_offset(pos: Vector2) -> void:
	var content := _graph_size() * zoom
	var vs := _clip.size
	for axis in 2:
		if content[axis] <= vs[axis]:
			pos[axis] = (vs[axis] - content[axis]) * 0.5
		else:
			pos[axis] = clampf(pos[axis], vs[axis] - content[axis], 0.0)
	graph.position = pos


## 배율 → 막대 값 (로그 눈금: 위 = 확대)
func _sync_bar() -> void:
	var lo := log(fit_zoom())
	var hi := log(ZOOM_MAX)
	var t := 1.0 if hi - lo < 0.0001 else (log(zoom) - lo) / (hi - lo)
	_syncing_bar = true
	_bar.value = (1.0 - t) * BAR_RANGE
	_syncing_bar = false


func _on_bar_value_changed(value: float) -> void:
	if _syncing_bar:
		return
	var t := 1.0 - clampf(value / BAR_RANGE, 0.0, 1.0)
	set_zoom(exp(lerpf(log(fit_zoom()), log(ZOOM_MAX), t)))


func _on_clip_resized() -> void:
	set_zoom(zoom)


func _handle_button(mb: InputEventMouseButton) -> void:
	var inside := _clip.get_global_rect().has_point(mb.position)
	match mb.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if inside and mb.pressed:
				var f := WHEEL_STEP if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / WHEEL_STEP
				set_zoom(zoom * f, mb.position - _clip.get_global_rect().position)
				get_viewport().set_input_as_handled()
		MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_pressing = inside
				_dragging = false
				_press_pos = mb.position
			else:
				if _dragging:
					# 드래그를 끝낸 놓기는 노드 클릭(습득)으로 치지 않는다
					graph.press_blocked = true
					graph.set_deferred("press_blocked", false)
				_pressing = false
				_dragging = false


func _handle_drag(mm: InputEventMouseMotion) -> void:
	if not _dragging:
		if not can_pan() or mm.position.distance_to(_press_pos) < DRAG_THRESHOLD:
			return
		_dragging = true
		pan_by(mm.position - _press_pos)   # 문턱까지 움직인 만큼도 반영
		return
	pan_by(mm.relative)
