class_name Destructible
extends StaticBody3D
## 파괴 가능한 구조물 조각 (천장 타일 / 벽 세그먼트).
## 피해 처리와 연출만 담당. 파괴 시 broken 시그널 → Building 이 보상/진행을 처리.

signal broken(piece: Destructible, with_drops: bool)

var piece_id := ""
var floor_index := 0
var material_id := "wall"
var max_hp := Balance.PIECE_HP
var hp := Balance.PIECE_HP
var size := Vector3.ONE

var _mesh: MeshInstance3D
var _damaged_material: Material
var _flash_material: Material
var _weak_spot: MeshInstance3D
var _is_broken := false
var _kill_drop_bonus: Dictionary = {}
var _damaged_swaps: Dictionary = {}  # 키트 메쉬 표면 재질 → 손상 재질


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


## 피해 적용. primary(조준점으로 직접 때림)일 때 이미 약점이 있으면 hit_point 면으로 옮기고,
## 없으면 reveal_weak(확률 판정은 호출부, Combat.roll_weak_spot)일 때만 새로 만든다.
## drop_bonus: 이 타격으로 부서지면 드랍 확률에 더할 가산 {res_id: 가산} (예: 커터 드론). kill_drop_bonus 로 읽는다.
func take_hit(amount: int, crit: bool, hit_point: Vector3, primary: bool, from_drone := false,
		reveal_weak := false, drop_bonus: Dictionary = {}) -> void:
	if _is_broken or amount <= 0:
		return
	hp -= amount
	EventBus.damage_dealt.emit(hit_point if primary else global_position, amount, crit, from_drone)
	if hp <= 0:
		_kill_drop_bonus = drop_bonus
		break_piece(true)
		return
	_play_hit_feedback()
	if hp * 2 <= max_hp:
		_show_damaged()
	if primary and (_weak_spot.visible or reveal_weak):
		_relocate_weak_spot(hit_point)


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
