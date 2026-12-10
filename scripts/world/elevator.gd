class_name Elevator
extends AnimatableBody3D
## 코어의 엘리베이터 카. 정해진 정지층(1층과 작업층, 층 철거 완료 후에는 그 아래층도)만 오간다.
## - 카 안 버튼: 카를 움직이지 않고 car_button_pressed 만 알린다 (층 이동은 main 이 워프로 처리).
##   문구는 1층에서 작업층으로, 작업층에서 로비로, 아래층 정지가 열려 있으면(층 철거 완료) 이동할 층 선택.
## - 각 정지층 승강장 버튼: 카 호출.
## - 승강장 문(게이트)은 카가 그 층에 서 있을 때만 열린다 (빈 샤프트로 떨어지지 않게).
## 노드 원점 = 건물 로컬 원점과 같은 좌표계의 부모(BuildingCore) 기준. 카 바닥 윗면 y = 층 바닥 높이.

signal arrived(floor_index: int)
## 카 안 버튼을 눌렀다 (카가 서 있는 층)
signal car_button_pressed(floor_index: int)

const CAR_SIZE := Vector3(2.0, 0.1, 2.0)
const GATE_THICKNESS := 0.08
## 승강장 문(정지) / 카 바닥판(움직임: UV 기반 재질이라 텍스처가 같이 움직인다)
const GATE_MATERIAL := "res://assets/materials/interior/MAT_Int_Door_Steel.tres"
const CAR_MATERIAL := "res://assets/materials/interior/MAT_Int_Metal_Painted.tres"

## 이동 속도 (m/s). 테스트에서 높여 쓸 수 있다.
var speed: float = Balance.ELEVATOR_SPEED
## 카가 서 있는(이동 중이면 향하는) 층
var stop_floor := 0

var _moving := false
var _target_y := 0.0
var _stops: Array[int] = []
var _gates := {}          # 층 -> StaticBody3D
var _call_panels := {}    # 층 -> ClickPanel
var _car_panel: ClickPanel
var _shaft := Rect2()
var _door_center := Vector2.ZERO
var _door_width := 1.0
var _panel_pos := Vector2.ZERO
var _gate_mat: Material
var _stop_root: Node3D        # 승강장 게이트/버튼을 붙일 노드 (카와 같은 좌표계)


func _init() -> void:
	collision_layer = Layers.WORLD
	collision_mask = 0
	sync_to_physics = true


## shaft: 샤프트 평면, door_center/door_width: 승강장 문 (x 방향 벽 위), panel_pos: 호출 버튼 위치,
## stop_root: 승강장 게이트/버튼을 붙일 노드 (카의 부모와 같은 좌표계)
func setup(shaft: Rect2, door_center: Vector2, door_width: float, panel_pos: Vector2, stop_root: Node3D) -> void:
	_stop_root = stop_root
	_shaft = shaft
	_door_center = door_center
	_door_width = door_width
	_panel_pos = panel_pos
	_gate_mat = load(GATE_MATERIAL) as Material
	var c := shaft.get_center()
	position = Vector3(c.x, 0.0, c.y)
	StaticGeo.add_box(self, Transform3D(Basis.IDENTITY, Vector3(0, -CAR_SIZE.y * 0.5, 0)), CAR_SIZE,
		load(CAR_MATERIAL) as Material)
	_car_panel = ClickPanel.new()
	add_child(_car_panel)
	# 문 반대쪽(북쪽) 벽 앞
	_car_panel.position = Vector3(0.6, 1.2, -CAR_SIZE.z * 0.5 + 0.1)
	_car_panel.setup(Vector3(0.3, 0.4, 0.06), Color(0.3, 0.8, 1.0), "")
	_car_panel.clicked.connect(_on_car_panel_clicked)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 2.1, 0)
	light.omni_range = 3.0
	light.light_energy = 0.8
	add_child(light)


func _physics_process(delta: float) -> void:
	if not _moving:
		return
	var y := move_toward(position.y, _target_y, speed * delta)
	position.y = y
	if is_equal_approx(y, _target_y):
		_moving = false
		_refresh()
		arrived.emit(stop_floor)


## 정지층 설정 (1층 + 작업층). 카가 사라진 층에 있으면 가장 가까운 정지층으로 옮긴다.
func set_stops(stops: Array[int]) -> void:
	_stops = stops.duplicate()
	_stops.sort()
	for f in _gates.keys():
		if not _stops.has(f):
			(_gates[f] as Node).queue_free()
			(_call_panels[f] as Node).queue_free()
			_gates.erase(f)
			_call_panels.erase(f)
	for f in _stops:
		if not _gates.has(f):
			_add_stop(f)
	if not _stops.has(stop_floor):
		snap_to(_stops[-1])
	_refresh()


func call_to(f: int) -> void:
	if not _stops.has(f) or (f == stop_floor and not _moving):
		return
	stop_floor = f
	_target_y = floor_y(f)
	_moving = true
	_refresh()


func snap_to(f: int) -> void:
	stop_floor = f
	_target_y = floor_y(f)
	position.y = _target_y
	_moving = false
	_refresh()


func is_moving() -> bool:
	return _moving


func is_open_at(f: int) -> bool:
	return not _moving and stop_floor == f


func stops() -> Array[int]:
	return _stops


func car_panel() -> ClickPanel:
	return _car_panel


func call_panel(f: int) -> ClickPanel:
	return _call_panels.get(f)


static func floor_y(f: int) -> float:
	return f * Balance.FLOOR_HEIGHT


func _add_stop(f: int) -> void:
	var y := floor_y(f)
	var gate := StaticGeo.static_box(_stop_root,
		Vector3(_door_center.x, y + Balance.DOOR_HEIGHT * 0.5, _door_center.y),
		Vector3(_door_width, Balance.DOOR_HEIGHT, GATE_THICKNESS), _gate_mat)
	_gates[f] = gate
	var panel := ClickPanel.new()
	_stop_root.add_child(panel)
	panel.position = Vector3(_panel_pos.x, y + 1.2, _panel_pos.y)
	panel.setup(Vector3(0.2, 0.3, 0.06), Color(1.0, 0.75, 0.2), "UI_ELEVATOR_CALL")
	panel.clicked.connect(call_to.bind(f))
	_call_panels[f] = panel


func _on_car_panel_clicked() -> void:
	if _moving or _stops.size() < 2:
		return
	car_button_pressed.emit(stop_floor)


## 아래층 정지가 열려 있는가 (층 철거 완료 후 내려가기 전: 정지층 = 1층 + 아래층 + 작업층)
func is_descent_open() -> bool:
	return _stops.size() > 2


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh()   # 카 안 버튼 문구는 tr() 로 만든 글이라 언어가 바뀌면 다시 만든다


func _refresh() -> void:
	for f: int in _gates:
		var gate: StaticBody3D = _gates[f]
		var open := is_open_at(f)
		gate.collision_layer = 0 if open else Layers.WORLD
		gate.visible = not open
	if _car_panel == null or _stops.size() < 2:
		return
	if _moving:
		_car_panel.prompt = tr("UI_ELEVATOR_MOVING")
	elif stop_floor == _stops[0]:
		_car_panel.prompt = tr("UI_ELEVATOR_UP") % (_stops[-1] + 1)
	elif is_descent_open():
		_car_panel.prompt = tr("UI_ELEVATOR_CHOOSE")
	else:
		_car_panel.prompt = tr("UI_ELEVATOR_TO_LOBBY") % (_stops[0] + 1)
