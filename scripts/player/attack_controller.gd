class_name AttackController
extends Node
## 조준 자동 공격: 화면 중앙 레이가 사거리 내 '현재 층' 구조물에 닿으면
## 공격 속도에 맞춰 자동으로 타격. 타격 지점 반경 내 조각 중 카메라 쪽에서 드러난 겹에 피해.
## 관통 스탯이 있으면 맞은 겹 뒤 겹에도 피해 (Combat.pierce_ratio).
## 공격 1회 = 들어 올리기 → 내려치기 → 되돌리기 (주기 1 / attack_speed, 비율은 Balance.SWING_*).
## 조준 중이면 휘두르기 시작하고, 내려친 순간에 그때의 조준점으로 피해를 준다. 그때 조준이 빠졌거나 에너지가 없으면 헛스윙(피해·소모 없음).

## 공격(스윙) 1회를 마침 (빗맞음 포함). 오버클럭 횟수 세기에 쓴다.
signal attacked
## 내려쳐서 조각에 피해를 줬다 (빗나감 피해·일격·관통 포함). crit = 치명타가 하나라도 있음. 화면 반응용.
signal struck(point: Vector3, crit: bool)
## 치명타 충격파가 터졌다. 화면 반응용 (월드 연출은 EventBus.shockwave_triggered).
signal shockwave_fired(center: Vector3, radius: float)

var enabled := false
## HUD 표시용 조준 상태
var aim_valid := false
var aim_point := Vector3.ZERO
var aim_distance := 0.0
var aim_piece: Destructible = null

var _player: Player
var _aim: Node3D   # 조준 기준 (Player.head, 화면 흔들림이 없는 시점)
var _cooldown := 0.0
## 내려친 순간까지 남은 시간. 음수면 휘두르는 중이 아니다.
var _impact_left := -1.0


func setup(player: Player, aim: Node3D) -> void:
	_player = player
	_aim = aim


func _physics_process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	_update_aim()
	if not enabled:
		_impact_left = -1.0   # 휘두르던 공격은 취소 (무기 동작 원위치는 Player.set_active)
		return
	if is_swinging():
		_impact_left -= delta
		if _impact_left <= 0.0:
			_impact_left = -1.0
			if aim_valid and GameState.energy > 0.0:
				_perform_attack()
	elif aim_valid and _cooldown <= 0.0 and GameState.energy > 0.0:
		var speed := GameState.stat("attack_speed")
		_cooldown = Balance.swing_cycle(speed)
		_impact_left = Balance.swing_impact_delay(speed)
		_player.start_swing(_cooldown)


## 휘두르는 중(내려치기 전)인지
func is_swinging() -> bool:
	return _impact_left >= 0.0


func _update_aim() -> void:
	aim_valid = false
	aim_piece = null
	if not enabled:
		return
	var space := _player.get_world_3d().direct_space_state
	var from := _aim.global_position
	var to := from - _aim.global_transform.basis.z * GameState.stat("attack_range")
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
	# 빗맞음은 조각마다 따로 판정. 약점을 맞힌 주 타격은 확률 절반.
	# 주 타격을 먼저 판정한다: 약점 적중 성공 여부가 이번 공격 반경과 약점 연쇄에 쓰인다.
	var primary_missed := Combat.roll_miss(GameState.stats, GameState.rng, weak_hit)
	var weak_success := weak_hit and not primary_missed
	var targets := query_pieces(_player, point, Combat.attack_radius(GameState.stats, weak_success), 64,
		_aim.global_position)
	if not targets.has(primary):
		targets.append(primary)
	var any_crit := false
	var dealt := false   # 피해를 준 조각이 있는지 (대상은 모두 살아 있는 조각)
	var viewpoint := _aim.global_position
	for t in targets:
		var is_primary := t == primary
		var missed := primary_missed if is_primary else Combat.roll_miss(GameState.stats, GameState.rng)
		if missed:
			t.take_miss(point, is_primary)
			# 빗나가도 스킬로 얻은 비율만큼 피해 (약점은 생기거나 옮겨지지 않는다)
			var miss_amount := Combat.miss_damage(GameState.stats)
			dealt = dealt or miss_amount > 0
			t.take_hit(miss_amount, false, point, false)
			continue
		var behind := t.layers_behind(viewpoint)   # 맞기 전에 정한다 (앞 겹이 깨져도 같은 대상)
		if Combat.roll_execute(GameState.stats, GameState.rng):   # 일격: 남은 HP 전부
			EventBus.execute_triggered.emit(point if is_primary else t.global_position)
			dealt = true
			t.take_hit(t.remaining_hp(), false, point, is_primary)
			_pierce(behind, Combat.hit_amount(GameState.stats))   # 일격의 관통은 치명타 아닌 기본 피해 기준
			continue
		var hit := Combat.roll_hit(GameState.stats, GameState.rng, is_primary and weak_hit)
		any_crit = any_crit or hit["crit"]
		dealt = dealt or int(hit["amount"]) > 0
		t.take_hit(hit["amount"], hit["crit"], point, is_primary, false, is_primary and reveal_weak)
		_pierce(behind, hit["amount"])
	if dealt:
		struck.emit(point, any_crit)
	if any_crit and Combat.roll_shockwave(GameState.stats, GameState.rng):
		_shockwave(point)
	if weak_success and Combat.weak_chain_enabled(GameState.stats):
		weak_chain(primary, point)
	attacked.emit()


## 약점 연쇄: 조준점에서 연쇄 반경 안의 다른 조각 약점 중 가까운 것부터 최대 개수만큼 피해. 치명타·빗맞음 없음.
## 연쇄로 맞은 약점은 옮겨지지 않는다 (직접 맞힌 약점만 이동).
func weak_chain(primary: Destructible, origin: Vector3) -> void:
	var radius := GameState.stat("weak_chain_radius")
	var pieces: Array[Destructible] = []
	var points: Array[Vector3] = []
	for t in query_pieces(_player, origin, radius, Balance.SHOCKWAVE_MAX_PIECES, _aim.global_position):
		if t != primary and t.has_weak_spot():
			pieces.append(t)
			points.append(t.weak_spot_position())
	var picks := Combat.pick_chain_targets(origin, points, radius, int(GameState.stat("weak_chain_count")))
	if picks.is_empty():
		return
	var hit_points: Array[Vector3] = []
	for i in picks:
		hit_points.append(points[i])
	EventBus.weak_chain_triggered.emit(origin, hit_points)
	var amount := Combat.weak_chain_damage(GameState.stats)
	for i in picks:
		pieces[i].take_hit(amount, false, points[i], false)


## 충격파: 조준점 중심 구(반지름 = 공격 반경 × 배율) 안의 현재 층 조각 전부에 같은 피해. 빗맞음 판정 없음.
func _shockwave(center: Vector3) -> void:
	var radius := Combat.shockwave_radius(GameState.stats)
	var amount := Combat.shockwave_damage(GameState.stats)
	var pierce := Combat.shockwave_pierce_damage(GameState.stats)
	var viewpoint := _aim.global_position
	EventBus.shockwave_triggered.emit(center, radius)
	shockwave_fired.emit(center, radius)
	for t in query_pieces(_player, center, radius, Balance.SHOCKWAVE_MAX_PIECES, viewpoint):
		var behind: Array[Destructible] = []
		if pierce > 0:
			behind = t.layers_behind(viewpoint)
		t.take_hit(amount, false, t.global_position, false)
		if not behind.is_empty():   # 충격파 관통: 바로 뒤 한 겹
			behind[0].take_hit(pierce, false, behind[0].global_position, false)


## 관통: 앞 겹에 준 피해 amount 를 기준으로 뒤 겹들(가까운 것부터)에 Combat.pierce_ratio 만큼 피해.
## 앞 겹의 남은 피해가 이미 넘어가 깨진 겹은 건너뛴다 (take_hit 가드).
func _pierce(behind: Array[Destructible], amount: int) -> void:
	for depth in behind.size():
		var dmg := Combat.pierce_amount(amount, Combat.pierce_ratio(GameState.stats, depth))
		if dmg <= 0:
			return
		behind[depth].take_hit(dmg, false, behind[depth].global_position, false)


## 지점 반경 내 현재 층의 파괴 가능 조각 목록.
## viewpoint 를 주면 그 지점에서 볼 때 드러난 겹만 남긴다 (뒤 겹은 앞 겹이 깨질 때까지 맞지 않음).
static func query_pieces(from_node: Node3D, center: Vector3, radius: float, max_results := 64,
		viewpoint := Vector3.INF) -> Array[Destructible]:
	var shape := SphereShape3D.new()
	shape.radius = radius
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis.IDENTITY, center)
	params.collision_mask = Layers.DESTRUCTIBLE
	var out: Array[Destructible] = []
	for r in from_node.get_world_3d().direct_space_state.intersect_shape(params, max_results):
		var c: Object = r["collider"]
		var d := c as Destructible
		if d == null or d.floor_index != GameState.current_floor or d.is_broken():
			continue
		if viewpoint != Vector3.INF and not d.is_exposed_from(viewpoint):
			continue
		out.append(d)
	return out
