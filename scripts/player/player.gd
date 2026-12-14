class_name Player
extends CharacterBody3D
## 1인칭 철거 로봇. 이동/시점/상호작용만 담당하고 공격은 AttackController, 자동화는 DroneController,
## 오버클럭은 OverclockController, 공격 화면 반응은 ImpactFeedbackPlayer(+ CameraShake).

const JUMP_VELOCITY := 4.5
const GRAVITY := 14.0
const MOUSE_SENS := 0.0025  # 감도 배율 1.0 기준 (GameSettings.mouse_sensitivity 를 곱함)
const INTERACT_DIST := 2.2
const CLICK_RANGE := 4.0

## 시점(이동·마우스 회전). 조준 레이의 기준이다. 카메라는 그 자식이고 화면 흔들림만큼 더 돈다.
var head: Node3D
var camera: Camera3D
var attack: AttackController
var drones: DroneController
var overclock: OverclockController
var weapon_view: WeaponView
var camera_shake: CameraShake
var impact_feedback: ImpactFeedbackPlayer
var headlamp: SpotLight3D

var controls_enabled := false
var working := false          # 건물 내부 작업 중
var respawn_point := Vector3.ZERO
var fall_limit_y := -10.0
var nearby_interactable: Node = null   # E 키 근접 상호작용 (기록물)
var aim_clickable: Node = null         # 화면 중앙 조준 중인 좌클릭 대상


func _ready() -> void:
	add_to_group("player")
	collision_layer = Layers.PLAYER
	collision_mask = Layers.WORLD | Layers.DESTRUCTIBLE

	var col := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	col.shape = capsule
	col.position.y = 0.9
	add_child(col)

	head = Node3D.new()
	head.position.y = 1.6
	add_child(head)
	camera = Camera3D.new()
	camera.fov = 80.0
	camera.near = 0.05
	head.add_child(camera)
	# 로봇 헤드램프 (건물 내부 조명)
	headlamp = SpotLight3D.new()
	headlamp.spot_range = 10.0
	headlamp.spot_angle = 50.0
	headlamp.light_energy = 0.6
	headlamp.light_color = Color(1.0, 0.95, 0.85)
	headlamp.visible = false
	head.add_child(headlamp)

	weapon_view = WeaponView.new()
	weapon_view.position = Vector3(0.38, -0.32, -0.55)   # 쉬는 자세 위치 (_ready 에서 기억한다)
	head.add_child(weapon_view)   # 카메라가 아니라 머리에 붙여야 화면 흔들림 때 월드와 함께 움직인다

	attack = AttackController.new()
	add_child(attack)
	attack.setup(self, head)
	attack.struck.connect(_on_attack_struck)

	camera_shake = CameraShake.new()
	add_child(camera_shake)
	camera_shake.setup(camera)
	impact_feedback = ImpactFeedbackPlayer.new()
	add_child(impact_feedback)
	impact_feedback.setup(attack, camera_shake)

	overclock = OverclockController.new()
	add_child(overclock)
	attack.attacked.connect(overclock.on_attacked)

	drones = DroneController.new()
	add_child(drones)
	drones.setup(self)


func set_active(active: bool, is_working: bool) -> void:
	var was_working := working
	controls_enabled = active
	working = is_working and active
	if was_working and not working:   # 하루 종료·엔딩 등으로 작업 중단: 공격 동작을 바로 원위치
		weapon_view.reset_pose()
	attack.enabled = working
	drones.enabled = working
	overclock.enabled = working
	headlamp.visible = working
	velocity = Vector3.ZERO


func teleport(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	set_respawn(pos)


## 수평으로 point 쪽을 바라보게 돌리고 시선을 수평으로 맞춘다.
func look_toward(point: Vector3) -> void:
	var d := point - global_position
	if Vector2(d.x, d.z).is_zero_approx():
		return
	rotation = Vector3(0.0, atan2(-d.x, -d.z), 0.0)
	head.rotation = Vector3.ZERO


## 떨어졌을 때 돌아올 지점 (걸어서 층을 옮긴 뒤 등)
func set_respawn(pos: Vector3) -> void:
	respawn_point = pos
	fall_limit_y = pos.y - 4.0


func _unhandled_input(event: InputEvent) -> void:
	if not controls_enabled or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		var sens := MOUSE_SENS * GameSettings.mouse_sensitivity
		rotate_y(-event.relative.x * sens)
		head.rotate_x(-event.relative.y * sens)
		head.rotation.x = clampf(head.rotation.x, deg_to_rad(-89), deg_to_rad(89))
	elif event.is_action_pressed("interact") and nearby_interactable != null:
		nearby_interactable.interact()
	elif event.is_action_pressed("primary") and try_click():
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	if controls_enabled:
		if Input.is_action_just_pressed("jump") and is_on_floor():
			velocity.y = JUMP_VELOCITY
		var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		var dir := (transform.basis * Vector3(input.x, 0, input.y)).normalized()
		var speed := GameState.stat("move_speed")
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
	else:
		velocity.x = 0.0
		velocity.z = 0.0
	move_and_slide()
	weapon_view.set_motion(Vector2(velocity.x, velocity.z).length() if is_on_floor() else 0.0)
	_update_aim_clickable()
	# 외벽을 부수고 떨어진 경우 복귀
	if global_position.y < fall_limit_y:
		teleport(respawn_point)


func _process(_delta: float) -> void:
	_update_interactable()


## 공격 동작 시작 (cycle = 공격 1회 주기, 초). 피해는 AttackController 가 내려친 순간에 준다.
func start_swing(cycle: float) -> void:
	weapon_view.play_attack(cycle, GameState.stat("attack_radius"), attack.aim_distance)


func _on_attack_struck(_point: Vector3, is_crit: bool) -> void:
	weapon_view.resolve_contact(is_crit, GameState.stat("attack_radius"), attack.aim_distance)


func _update_interactable() -> void:
	nearby_interactable = null
	if not controls_enabled:
		return
	var best := INTERACT_DIST
	for n in get_tree().get_nodes_in_group("interactable"):
		var d := (n as Node3D).global_position.distance_to(global_position)
		if d < best:
			best = d
			nearby_interactable = n


## 조준 중인 좌클릭 대상을 클릭. 대상이 있었으면 true.
func try_click() -> bool:
	if not controls_enabled or aim_clickable == null:
		return false
	aim_clickable.click()
	return true


## 화면 중앙 레이로 좌클릭 대상 탐색. 벽 등 월드에 가려지면 대상 없음.
func _update_aim_clickable() -> void:
	aim_clickable = null
	if not controls_enabled:
		return
	var from := head.global_position
	var to := from - head.global_transform.basis.z * CLICK_RANGE
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD | Layers.DESTRUCTIBLE | Layers.CLICKABLE, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return
	var col: Object = hit["collider"]
	if col is CollisionObject3D and ((col as CollisionObject3D).collision_layer & Layers.CLICKABLE) != 0 and col.has_method("click"):
		aim_clickable = col

