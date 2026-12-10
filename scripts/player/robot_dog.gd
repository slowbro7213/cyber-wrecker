class_name RobotDog
extends CharacterBody3D
## 자동화 장비 '로봇개'. 플레이어 주위를 돌지 않고 작업층을 혼자 돌아다니며 사거리 안의 아무 조각이나 때린다.
## - 사거리(robot_dog_range, 머리 기준) 안에 현재 층 조각이 있으면 멈춰서 ROBOT_DOG_INTERVAL 마다 그중 하나를 때린다.
## - 없으면 가까운 남은 조각 몇 개 중 하나를 골라 그쪽으로 걸어간다(robot_dog_speed). 조각에 막히면 막은 조각이
##   사거리에 들어오므로 그것부터 부순다. 코어 벽 등에 막혀 한동안 못 움직이면 표적을 바꾼다.
## 1타 피해 = 로봇 피해량 × robot_dog_damage_ratio, 빗맞을 확률은 드론과 같은 drone_miss_chance.
## 하루 작업을 시작하거나 층을 내려갈 때 main 이 deploy() 로 작업층에 내려놓고, 작업이 끝나면 recall() 한다.

const EYE_HEIGHT := 0.6
const GRAVITY := 20.0
const TARGET_POOL := 6           # 가까운 조각 몇 개 중에서 표적을 고른다
const STUCK_SECONDS := 1.5       # 이 시간 동안 거의 못 움직이면 표적 변경
const STUCK_DISTANCE := 0.2
const BODY_COLOR := Color(0.75, 0.78, 0.82)
const EYE_COLOR := Color(1.0, 0.5, 0.15)

## 연출(타격 파편)을 붙일 노드. 비어 있으면 자기 자신
var fx_root: Node

var _building: Building
var _active := false
var _target: Destructible
var _timer := 0.0
var _stuck_time := 0.0
var _stuck_from := Vector3.ZERO
var _body: Node3D
var _walk_phase := 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = Layers.WORLD | Layers.DESTRUCTIBLE
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.4, 0.5, 0.7)
	col.shape = shape
	col.position.y = 0.25
	add_child(col)
	_body = _build_visual()
	add_child(_body)
	visible = false
	set_physics_process(false)


func bind(building: Building) -> void:
	_building = building


## 작업층에 내려놓는다. 로봇개를 청구하지 않았으면 아무것도 하지 않는다.
func deploy(at: Vector3) -> void:
	_active = GameState.stat("robot_dog_count") > 0.0
	visible = _active
	set_physics_process(_active)
	_target = null
	velocity = Vector3.ZERO
	_timer = Balance.ROBOT_DOG_INTERVAL
	if _active:
		global_position = at
		_stuck_from = at
		_stuck_time = 0.0


func recall() -> void:
	_active = false
	visible = false
	set_physics_process(false)
	_target = null


func is_active() -> bool:
	return _active


## 지금 걸어가는 표적 (없으면 null)
func target() -> Destructible:
	return _target if _is_valid(_target) else null


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0
	_timer -= delta
	var eye := global_position + Vector3(0, EYE_HEIGHT, 0)
	var in_range := AttackController.query_pieces(self, eye, GameState.stat("robot_dog_range"), 32, eye)
	if not in_range.is_empty():
		velocity.x = 0.0
		velocity.z = 0.0
		_stuck_time = 0.0
		_stuck_from = global_position
		var victim: Destructible = _target if in_range.has(_target) else in_range[GameState.rng.randi_range(0, in_range.size() - 1)]
		_face(victim.global_position)
		if _timer <= 0.0:
			_timer = Balance.ROBOT_DOG_INTERVAL
			_strike(victim)
	else:
		_walk(delta)
	move_and_slide()


func _walk(delta: float) -> void:
	if not _is_valid(_target):
		_target = _pick_target()
	if _target == null:
		velocity.x = 0.0
		velocity.z = 0.0
		return
	var to := _target.global_position - global_position
	to.y = 0.0
	var dir := to.normalized() if to.length() > 0.01 else Vector3.ZERO
	var speed := GameState.stat("robot_dog_speed")
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	_face(_target.global_position)
	_walk_phase += delta * speed * 6.0
	_body.position.y = absf(sin(_walk_phase)) * 0.04
	# 코어 벽 등에 막혀 못 가면 다른 표적
	_stuck_time += delta
	if _stuck_time >= STUCK_SECONDS:
		if global_position.distance_to(_stuck_from) < STUCK_DISTANCE:
			_target = _pick_target(true)
		_stuck_time = 0.0
		_stuck_from = global_position


## 가까운 남은 조각 TARGET_POOL 개 중 하나. random_any 면 층 전체에서 아무거나 (막혔을 때)
func _pick_target(random_any := false) -> Destructible:
	if _building == null or GameState.current_floor < 0:
		return null
	var pieces := _building.alive_pieces(GameState.current_floor)
	if pieces.is_empty():
		return null
	if not random_any:
		var here := global_position
		pieces.sort_custom(func(a: Destructible, b: Destructible) -> bool:
			return a.global_position.distance_squared_to(here) < b.global_position.distance_squared_to(here))
		pieces.resize(mini(TARGET_POOL, pieces.size()))
	return pieces[GameState.rng.randi_range(0, pieces.size() - 1)]


func _strike(piece: Destructible) -> void:
	if GameState.energy <= 0.0:
		return
	GameState.consume_energy(Balance.ROBOT_DOG_ENERGY_PER_HIT)
	Fx.debris(fx_root if fx_root != null else self, piece.global_position,
		Building.MAT_COLORS[piece.material_id], 4)
	if Combat.roll_drone_miss(GameState.stats, GameState.rng):   # 빗맞아도 에너지는 소모
		piece.take_miss(piece.global_position, false)
		return
	var hit := Combat.roll_hit(GameState.stats, GameState.rng, false, GameState.stat("robot_dog_damage_ratio"))
	piece.take_hit(hit["amount"], hit["crit"], piece.global_position, false, true)


func _face(world_pos: Vector3) -> void:
	var flat := Vector3(world_pos.x, global_position.y, world_pos.z)
	if flat.distance_to(global_position) > 0.05:
		look_at(flat, Vector3.UP)


static func _is_valid(p: Destructible) -> bool:
	return p != null and is_instance_valid(p) and not p.is_broken() and p.floor_index == GameState.current_floor


## 상자로 만든 임시 모양: 몸통, 머리(앞 = -Z), 눈, 다리 4개
func _build_visual() -> Node3D:
	var root := Node3D.new()
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = BODY_COLOR
	body_mat.metallic = 0.4
	body_mat.roughness = 0.5
	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = EYE_COLOR
	eye_mat.emission_enabled = true
	eye_mat.emission = EYE_COLOR
	_add_box(root, Vector3(0.36, 0.2, 0.62), Vector3(0, 0.38, 0), body_mat)
	_add_box(root, Vector3(0.24, 0.2, 0.24), Vector3(0, 0.5, -0.38), body_mat)
	_add_box(root, Vector3(0.18, 0.04, 0.02), Vector3(0, 0.53, -0.505), eye_mat)
	for x in [-0.14, 0.14]:
		for z in [-0.22, 0.22]:
			_add_box(root, Vector3(0.07, 0.3, 0.07), Vector3(x, 0.15, z), body_mat)
	return root


static func _add_box(parent: Node3D, box_size: Vector3, pos: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = box_size
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)
