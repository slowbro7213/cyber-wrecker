class_name Destructible
extends StaticBody3D
## 파괴 가능한 구조물 조각 (천장 타일 / 벽 세그먼트의 한 겹).
## 피해 처리와 연출만 담당. 파괴 시 broken 시그널 → Building 이 보상/진행을 처리.
## 겹 조각(set_layer)은 같은 자리의 겹 묶음(stack)을 공유한다. 보는 쪽에서 앞 겹이 남아 있으면 드러나지 않은 것이고
## (is_exposed_from), 겹을 깨고 남은 피해는 바로 뒤 겹으로 넘어간다 (take_hit).

signal broken(piece: Destructible, with_drops: bool)

var piece_id := ""
var floor_index := 0
var material_id := "wall"
var max_hp := Balance.PIECE_HP
var hp := Balance.PIECE_HP
var size := Vector3.ONE
## 한 자리(1겹일 때 조각 1개) 중 이 조각의 몫. 철거량·자원에 곱한다. 1겹 = 1.0
var share := 1.0

var _mesh: MeshInstance3D
var _damaged_material: Material
var _flash_material: Material
var _weak_spot: MeshInstance3D
var _highlight: MeshInstance3D   # 남은 잔해 안내 (set_highlighted)
var _is_broken := false
var _kill_drop_bonus: Dictionary = {}
var _damaged_swaps: Dictionary = {}  # 키트 메쉬 표면 재질 → 손상 재질
var _stack: Array[Destructible] = []
var _stack_index := 0
var _stack_axis := Vector3.ZERO


func setup(id: String, floor_i: int, mat_id: String, box_size: Vector3, mesh: Mesh, shape: Shape3D,
		material: Material, damaged_material: Material, flash_material: Material, weak_material: Material,
		weak_mesh: Mesh) -> void:
	piece_id = id
	floor_index = floor_i
	material_id = mat_id
	size = box_size
	max_hp = Balance.piece_hp(mat_id)
	hp = max_hp
	collision_layer = Layers.DESTRUCTIBLE
	collision_mask = 0
	_damaged_material = damaged_material
	_flash_material = flash_material

	var col := CollisionShape3D.new()
	col.shape = shape
	add_child(col)

	_mesh = MeshInstance3D.new()
	_mesh.mesh = mesh
	_mesh.material_override = material
	add_child(_mesh)

	# TODO(기획): 약점은 지금 주황색 구체로 임시 표시한다. 추후 조각 표면에서 금이 더 심하게 간
	# 부분(균열 데칼/텍스처)으로 바꿔, 별도 표식 없이 "부서지기 직전인 곳"으로 읽히게 한다.
	_weak_spot = MeshInstance3D.new()
	_weak_spot.mesh = weak_mesh
	_weak_spot.material_override = weak_material
	_weak_spot.visible = false
	add_child(_weak_spot)


## 겹 조각으로 지정. stack: 같은 자리 겹 묶음 (호출부가 공유 배열을 넘기고, 여기서 자신을 추가한다).
## axis: 겹 0 → 마지막 겹 방향 (월드). hp: 이 겹의 HP (Balance.layer_hp). layer_share: 1 / 겹 수.
func set_layer(stack: Array[Destructible], index: int, axis: Vector3, layer_hp: int, layer_share: float) -> void:
	_stack = stack
	_stack.append(self)
	_stack_index = index
	_stack_axis = axis
	max_hp = layer_hp
	hp = layer_hp
	share = layer_share


## viewpoint 에서 볼 때 이 겹 앞(viewpoint 쪽)에 남은 겹이 없으면 true. 겹이 아닌 조각은 항상 true.
func is_exposed_from(viewpoint: Vector3) -> bool:
	if _stack.size() <= 1:
		return true
	var side := signf((viewpoint - global_position).dot(_stack_axis))
	if side == 0.0:
		return true
	for other in _stack:
		if other != self and _is_alive(other) and (other._stack_index - _stack_index) * side > 0.0:
			return false
	return true


## viewpoint 에서 볼 때 이 겹 뒤에 남은 겹들 (가까운 것부터). 관통 피해 대상. 겹이 아닌 조각은 빈 배열.
func layers_behind(viewpoint: Vector3) -> Array[Destructible]:
	var out: Array[Destructible] = []
	var side := signf((viewpoint - global_position).dot(_stack_axis))
	if _stack.size() <= 1 or side == 0.0:
		return out
	for other in _stack:
		if other != self and _is_alive(other) and (other._stack_index - _stack_index) * side < 0.0:
			out.append(other)
	out.sort_custom(func(a: Destructible, b: Destructible) -> bool:
		return absi(a._stack_index - _stack_index) < absi(b._stack_index - _stack_index))
	return out


## 피해 적용. primary(조준점으로 직접 때림)일 때 이미 약점이 있으면 hit_point 면으로 옮기고,
## 없으면 reveal_weak(확률 판정은 호출부, Combat.roll_weak_spot)일 때만 새로 만든다.
## drop_bonus: 이 타격으로 부서지면 드랍 확률에 더할 가산 {res_id: 가산} (예: 커터 드론). kill_drop_bonus 로 읽는다.
func take_hit(amount: int, crit: bool, hit_point: Vector3, primary: bool, from_drone := false,
		reveal_weak := false, drop_bonus: Dictionary = {}) -> void:
	if _is_broken or amount <= 0:
		return
	EventBus.damage_dealt.emit(hit_point if primary else global_position, amount, crit, from_drone)
	if _apply_damage(amount, drop_bonus):
		return
	if primary and (_weak_spot.visible or reveal_weak):
		_relocate_weak_spot(hit_point)


## HP 를 깎고, 깨지면 남은 피해를 바로 뒤 겹으로 넘긴다 (피해 숫자는 처음 맞은 조각에서 한 번만 표시).
## 반환: 이 조각이 깨졌는지.
func _apply_damage(amount: int, drop_bonus: Dictionary) -> bool:
	var overflow := amount - hp
	hp -= amount
	if hp <= 0:
		_kill_drop_bonus = drop_bonus
		var next := _next_layer()   # 앞쪽 겹은 이미 깨졌으므로 남은 겹 중 가장 가까운 것 = 바로 뒤 겹
		break_piece(true)
		if overflow > 0 and next != null and not next.is_broken():
			next._apply_damage(overflow, drop_bonus)
		return true
	_play_hit_feedback()
	if hp * 2 <= max_hp:
		_show_damaged()
	return false


## 상자 대신 키트 메쉬로 보이게 한다 (문·창 조각). xform 은 조각 기준 배치.
## damaged_swaps {Material: Material}: 손상(HP 절반 이하) 때 바꿀 표면 재질. 충돌·판정 상자는 그대로다.
func use_model(mesh: Mesh, xform: Transform3D, damaged_swaps: Dictionary) -> void:
	_mesh.mesh = mesh
	_mesh.transform = xform
	_mesh.material_override = null
	_damaged_material = null
	_damaged_swaps = damaged_swaps


## 피격 연출 없이 조각에 붙어 있는 장식 메쉬 (문틀, 몰딩). 조각이 부서지면 같이 사라진다.
func add_decor(mesh: Mesh, xform: Transform3D) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = xform
	add_child(mi)


## 남은 잔해 안내 하이라이트를 켜고 끈다. 조각 모양(상자 또는 키트 메쉬)을 material 로 한 번 더 그린다.
func set_highlighted(on: bool, material: Material = null) -> void:
	if on == is_highlighted():
		return
	if not on:
		_highlight.queue_free()
		_highlight = null
		return
	_highlight = MeshInstance3D.new()
	_highlight.mesh = _mesh.mesh
	_highlight.transform = _mesh.transform
	_highlight.material_override = material
	_highlight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_highlight)


func is_highlighted() -> bool:
	return _highlight != null


## 빗맞음. 피해 없음, 약점도 생기거나 옮겨지지 않는다. "빗나감!" 표시용 시그널만 낸다.
func take_miss(hit_point: Vector3, primary: bool) -> void:
	if _is_broken:
		return
	EventBus.hit_missed.emit(hit_point if primary else global_position)


## 마지막 타격(부순 타격)이 준 추가 드랍 가산. 붕괴 등 타격 없이 부서지면 빈 dict.
func kill_drop_bonus() -> Dictionary:
	return _kill_drop_bonus


func has_weak_spot() -> bool:
	return _weak_spot.visible


## 약점(노란 구)의 월드 위치. 약점이 없으면 의미 없음 (has_weak_spot 먼저 확인)
func weak_spot_position() -> Vector3:
	return _weak_spot.global_position


func is_weak_spot_hit(world_point: Vector3) -> bool:
	return _weak_spot.visible and _weak_spot.global_position.distance_to(world_point) <= Balance.WEAK_SPOT_RADIUS


func break_piece(with_drops: bool) -> void:
	if _is_broken:
		return
	_is_broken = true
	collision_layer = 0
	_stack.erase(self)   # 묶음에는 남은 겹만 둔다 (해제된 참조가 남지 않게)
	broken.emit(self, with_drops)
	queue_free()


func is_broken() -> bool:
	return _is_broken


func _show_damaged() -> void:
	if _damaged_material != null:
		_mesh.material_override = _damaged_material
		return
	for i in _mesh.mesh.get_surface_count():
		var mat := _mesh.mesh.surface_get_material(i)
		if _damaged_swaps.has(mat):
			_mesh.set_surface_override_material(i, _damaged_swaps[mat])


## 같은 묶음에서 남은 겹 중 이 겹과 가장 가까운 것 (없으면 null)
func _next_layer() -> Destructible:
	var best: Destructible = null
	var best_d := 1 << 30
	for other in _stack:
		if other != self and _is_alive(other):
			var d := absi(other._stack_index - _stack_index)
			if d < best_d:
				best_d = d
				best = other
	return best


static func _is_alive(p: Object) -> bool:
	return is_instance_valid(p) and not (p as Destructible).is_broken()


func _play_hit_feedback() -> void:
	_mesh.material_overlay = _flash_material
	get_tree().create_timer(0.07).timeout.connect(func() -> void:
		if is_instance_valid(_mesh):
			_mesh.material_overlay = null)
	_mesh.scale = Vector3.ONE * 0.94
	var tw := create_tween()
	tw.tween_property(_mesh, "scale", Vector3.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 맞은 면 위 임의 지점으로 약점 이동 (실력 요소: 약점 조준 시 확정 치명타)
func _relocate_weak_spot(world_hit: Vector3) -> void:
	var local := to_local(world_hit)
	var half := size * 0.5
	# 맞은 면 = 정규화 좌표가 가장 큰 축
	var axis := 0
	var best := -1.0
	for i in 3:
		var r := absf(local[i]) / maxf(half[i], 0.001)
		if r > best:
			best = r
			axis = i
	var p := Vector3(randf_range(-half.x, half.x) * 0.75, randf_range(-half.y, half.y) * 0.75, randf_range(-half.z, half.z) * 0.75)
	p[axis] = signf(local[axis]) * (half[axis] + 0.01)
	_weak_spot.position = p
	if not _weak_spot.visible:
		_weak_spot.visible = true
		EventBus.weak_spot_revealed.emit(self)
