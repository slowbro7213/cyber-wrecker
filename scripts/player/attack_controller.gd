class_name AttackController
extends Node
## 조준 자동 공격: 화면 중앙 레이가 사거리 내 '현재 층' 구조물에 닿으면
## 공격 속도에 맞춰 자동으로 타격. 타격 지점 반경 내 모든 조각에 피해.

## 공격(스윙) 1회를 마침 (빗맞음 포함). 오버클럭 횟수 세기에 쓴다.
signal attacked

var enabled := false
## HUD 표시용 조준 상태
var aim_valid := false
var aim_point := Vector3.ZERO
var aim_distance := 0.0
var aim_piece: Destructible = null

var _player: Player
var _camera: Camera3D
var _cooldown := 0.0


func setup(player: Player, camera: Camera3D) -> void:
	_player = player
	_camera = camera


func _physics_process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	_update_aim()
	if enabled and aim_valid and _cooldown <= 0.0 and GameState.energy > 0.0:
		_perform_attack()
		_cooldown = 1.0 / GameState.stat("attack_speed")


func _update_aim() -> void:
	aim_valid = false
	aim_piece = null
	if not enabled:
		return
	var space := _player.get_world_3d().direct_space_state
	var from := _camera.global_position
	var to := from - _camera.global_transform.basis.z * GameState.stat("attack_range")
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD | Layers.DESTRUCTIBLE, [_player.get_rid()])
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return
	var col: Object = hit["collider"]
	if col is Destructible and (col as Destructible).floor_index == GameState.current_floor:
		aim_valid = true
		aim_piece = col
		aim_point = hit["position"]
		aim_distance = from.distance_to(aim_point)


func _perform_attack() -> void:
	GameState.consume_energy(GameState.stat("energy_per_attack"))
	var primary := aim_piece
	var point := aim_point
	var weak_hit := primary.is_weak_spot_hit(point)
	var reveal_weak := not primary.has_weak_spot() and Combat.roll_weak_spot(GameState.stats, GameState.rng)
	var targets := query_pieces(_player, point, GameState.stat("attack_radius"))
	if not targets.has(primary):
		targets.append(primary)
	var any_crit := false
	for t in targets:
		var is_primary := t == primary
		# 빗맞음은 조각마다 따로 판정. 약점을 맞힌 주 타격은 확률 절반.
		if Combat.roll_miss(GameState.stats, GameState.rng, is_primary and weak_hit):
			t.take_miss(point, is_primary)
			continue
		var hit := Combat.roll_hit(GameState.stats, GameState.rng, is_primary and weak_hit)
		any_crit = any_crit or hit["crit"]
		t.take_hit(hit["amount"], hit["crit"], point, is_primary, false, is_primary and reveal_weak)
	_player.play_swing(any_crit)
	if any_crit and Combat.roll_shockwave(GameState.stats, GameState.rng):
		_shockwave(point)
	attacked.emit()


## 충격파: 조준점 중심 구(반지름 = 공격 반경 × 배율) 안의 현재 층 조각 전부에 같은 피해. 빗맞음 판정 없음.
func _shockwave(center: Vector3) -> void:
	var radius := Combat.shockwave_radius(GameState.stats)
	var amount := Combat.shockwave_damage(GameState.stats)
	EventBus.shockwave_triggered.emit(center, radius)
	for t in query_pieces(_player, center, radius, Balance.SHOCKWAVE_MAX_PIECES):
		t.take_hit(amount, false, t.global_position, false)


## 지점 반경 내 현재 층의 파괴 가능 조각 목록
static func query_pieces(from_node: Node3D, center: Vector3, radius: float, max_results := 64) -> Array[Destructible]:
	var shape := SphereShape3D.new()
	shape.radius = radius
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis.IDENTITY, center)
	params.collision_mask = Layers.DESTRUCTIBLE
	var out: Array[Destructible] = []
	for r in from_node.get_world_3d().direct_space_state.intersect_shape(params, max_results):
		var c: Object = r["collider"]
		if c is Destructible and (c as Destructible).floor_index == GameState.current_floor and not (c as Destructible).is_broken():
			out.append(c)
	return out
