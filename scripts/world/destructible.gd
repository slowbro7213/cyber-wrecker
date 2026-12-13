class_name Destructible
extends StaticBody3D
## 파괴 가능한 구조물 조각 (천장 타일 / 벽 세그먼트의 한 겹).
## 피해 처리와 연출만 담당. 파괴 시 broken 시그널 → Building 이 보상/진행을 처리.
## 겹 조각(set_layer)은 같은 자리의 겹 묶음(stack)을 공유한다. 보는 쪽에서 앞 겹이 남아 있으면 드러나지 않은 것이고
## (is_exposed_from), 겹을 깨고 남은 피해는 바로 뒤 겹으로 넘어간다 (take_hit).
## 단계 조각(Balance.PIECE_STAGES, 예: 창 = 유리 → 틀)은 단계마다 HP 가 있고, 단계를 깨고 남은 피해는 다음 단계로 넘어간다.
## hp / max_hp 는 지금 단계 또는 마지막으로 맞은 셀의 값이다.

signal broken(piece: Destructible, with_drops: bool)
## 마지막이 아닌 단계가 깨졌다. stage = 깨진 단계 번호
signal stage_broken(piece: Destructible, stage: int)
## 한 겹의 셀 HP 또는 열린 구멍이 바뀌었다.
signal fracture_changed(piece: Destructible)
## A fracture cell lost HP, including the hit that broke it.
signal cell_damaged(piece: Destructible, point: Vector3, normal: Vector3, hp_lost: int,
		material: Material, crit: bool)
## 셀 하나가 떨어졌다. fragments = 착지 후 다시 쪼갤 파편별 삼각형 (shard 로컬 좌표, 합치면 셀 모양)
signal cell_broken(piece: Destructible, point: Vector3, shard: MeshInstance3D,
		fragments: Array[PackedVector3Array], normal: Vector3)
## One glass cell released a thin shard.
signal glass_cell_broken(shard: MeshInstance3D)

var piece_id := ""
var floor_index := 0
var material_id := "wall"
var max_hp := Balance.PIECE_HP
var hp := Balance.PIECE_HP
var size := Vector3.ONE
## 한 자리(1겹일 때 조각 1개) 중 이 조각의 몫. 철거량·자원에 곱한다. 1겹 = 1.0
var share := 1.0

var _mesh: MeshInstance3D
var _box_collision: CollisionShape3D
var _fracture: FractureSurface
var _window_glass: WindowGlass
var _damaged_material: Material
var _flash_material: Material
var _weak_spot: MeshInstance3D
var _highlight: MeshInstance3D   # 남은 잔해 안내 (set_highlighted)
var _fracture_highlight: Material
var _is_broken := false
var _kill_drop_bonus: Dictionary = {}
var _damaged_swaps: Dictionary = {}  # 키트 메쉬 표면 재질 → 손상 재질
var _stack: Array[Destructible] = []
var _stack_index := 0
var _stack_axis := Vector3.ZERO
var _stage_hps: Array[int] = []
var _stage := 0
var _stage_meshes: Array[Mesh] = []  # [k] = 단계 k 가 깨진 뒤 보일 메쉬 (null = 그대로)


func setup(id: String, floor_i: int, mat_id: String, box_size: Vector3, mesh: Mesh, shape: Shape3D,
		material: Material, damaged_material: Material, flash_material: Material, weak_material: Material,
		weak_mesh: Mesh) -> void:
	piece_id = id
	floor_index = floor_i
	material_id = mat_id
	size = box_size
	_stage_hps = Balance.stage_hps(mat_id)
	max_hp = _stage_hps[0]
	hp = max_hp
	collision_layer = Layers.DESTRUCTIBLE
	collision_mask = 0
	_damaged_material = damaged_material
	_flash_material = flash_material

	_box_collision = CollisionShape3D.new()
	_box_collision.shape = shape
	add_child(_box_collision)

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
	_stage_hps.assign([layer_hp])
	max_hp = layer_hp
	hp = layer_hp
	share = layer_share


## viewpoint 에서 볼 때 이 겹 앞(viewpoint 쪽)에 남은 겹이 없으면 true. 겹이 아닌 조각은 항상 true.
func is_exposed_from(viewpoint: Vector3, point := Vector3.INF) -> bool:
	if _stack.size() <= 1:
		return true
	var side := signf((viewpoint - global_position).dot(_stack_axis))
	if side == 0.0:
		return true
	for other in _stack:
		if other != self and _is_alive(other) and (other._stack_index - _stack_index) * side > 0.0:
			if point == Vector3.INF or other._fracture == null or other._fracture.health.is_empty():
				return false
			var target := global_position + (point - global_position).clamp(-size * 0.5, size * 0.5)
			if other._fracture.occludes(other.to_local(viewpoint), other.to_local(target)):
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
		reveal_weak := false, drop_bonus: Dictionary = {}, cell := -1,
		split_at := Vector3.INF) -> void:
	if _is_broken or amount <= 0:
		return
	if _window_glass != null and _window_glass.is_empty() and cell >= 0:
		return # The last glass cell already broke during this attack's target list.
	if _has_glass():
		if cell < 0:
			cell = _window_glass.first_intact_cell() if from_drone else _window_glass.target_at(hit_point)
		if _window_glass.cell_hp(cell) == 0:
			return
	EventBus.damage_dealt.emit(hit_point if primary or cell >= 0 else global_position, amount, crit, from_drone)
	if _has_glass():
		_damage_glass(cell, amount, drop_bonus)
		return
	if _fracture != null:
		if _apply_cell_damage(amount, hit_point, drop_bonus, cell, split_at, crit):
			return
	elif _apply_damage(amount, drop_bonus):
		return
	if _window_glass != null:
		fracture_changed.emit(self)
	if primary and (_weak_spot.visible or reveal_weak):
		_relocate_weak_spot(hit_point)


## 범위 판정에서 선택한 셀에 피해를 적용한다.
func take_cell_hit(amount: int, crit: bool, target: Dictionary, primary := false,
		reveal_weak := false) -> void:
	take_hit(amount, crit, target["point"], primary, false, reveal_weak, {},
		int(target["cell"]), target["split_at"])


## 첫 타격이면 씨앗이 놓인 셀이 주 타격 지점이다.
func target_cell_at(point: Vector3) -> int:
	if _has_glass():
		return _window_glass.target_at(point)
	if _fracture == null:
		return -1
	return 0 if _fracture.health.is_empty() else _fracture.closest_cell(to_local(point))


## 범위 판정과 같은 셀의 남은 HP를 반환한다.
func cell_hp(index: int) -> int:
	if _has_glass():
		return _window_glass.cell_hp(index)
	if _window_glass != null and index >= 0:
		return 0
	if index < 0:
		return remaining_hp()
	return max_hp if _fracture.health.is_empty() else _fracture.health[index]


## 타격 반경과 겹의 시야가 겹치는 셀을 각각 반환한다.
func range_cells(center: Vector3, radius: float, viewpoint: Vector3) -> Array[Dictionary]:
	if _has_glass():
		return _window_glass.range_cells(center, radius, viewpoint)
	var targets: Array[Dictionary] = []
	if _fracture == null:
		if is_exposed_from(viewpoint, center):
			targets.append({"piece": self, "cell": -1, "point": center, "split_at": center})
		return targets
	var local := to_local(center)
	var eye := to_local(viewpoint)
	var shadows: Array[PackedVector2Array] = []
	var side := signf((viewpoint - global_position).dot(_stack_axis))
	for other in _stack:
		if not _is_alive(other) or (other._stack_index - _stack_index) * side <= 0.0:
			continue
		if other._fracture == null or other._fracture.health.is_empty():
			return targets
		shadows.append_array(other._fracture.shadows_on(eye, to_local(other.global_position),
			_fracture.slice_depth(local)))
	var polygons := _fracture.polygons_for_hit(local, piece_id.hash())
	for i in polygons.size():
		if cell_hp(i) == 0:
			continue
		var point := _fracture.exposed_hit_point(polygons[i], local, radius, shadows)
		if point != Vector3.INF:
			targets.append({"piece": self, "cell": i, "point": to_global(point), "split_at": center})
	return targets


## 벽과 천장에 셀 파쇄를 연결하고 저장된 손상을 복원한다.
func enable_fracture(axis: Vector3, state: Dictionary, cell_count: int) -> void:
	_fracture = FractureSurface.new()
	_fracture.setup(size, axis, cell_count)
	add_child(_fracture)
	if not state.is_empty():
		_build_fracture(Vector3.ZERO, state)
		hp = _fracture.health.max()


## Update the visible fracture edge beside a removed piece.
func expose_fracture_seam(removed: AABB) -> void:
	if _fracture == null or _is_broken:
		return
	var bounds := AABB(position - size * 0.5, size)
	if _fracture.expose_neighbor(bounds, removed, piece_id.hash()) and _mesh.visible:
		_mesh.mesh = _fracture.exposed_mesh()
		if _highlight != null:
			_highlight.mesh = _mesh.mesh


## 현재 셀 배치 기준점과 HP를 저장한다.
func fracture_state() -> Dictionary:
	if _window_glass != null:
		if _window_glass.is_empty():
			return {"frame_hp": hp}
		var panes := _window_glass.saved_panes()
		return {} if panes.is_empty() else {"glass_panes": panes}
	if _fracture == null or _fracture.health.is_empty():
		return {}
	return {"origin": [_fracture.origin.x, _fracture.origin.y],
		"hp": _fracture.health.duplicate(), "crack_centers": _fracture.crack_centers_state()}


## 겹의 해당 위치에 재료가 남아 있는지 확인한다.
func has_solid_at(point: Vector3) -> bool:
	return not _is_broken and (_fracture == null or _fracture.health.is_empty()
		or _fracture.has_solid_at(to_local(point)))


func _build_fracture(local: Vector3, state := {}) -> void:
	_fracture.build(self, _mesh.material_override, max_hp, piece_id.hash(), local, state)
	if _highlight != null:
		_fracture_highlight = _highlight.material_override
		_highlight.hide()
		_highlight.queue_free()
		_highlight = null
		_fracture.set_highlight(_fracture_highlight)
	_box_collision.set_deferred("disabled", true)
	_mesh.hide()


func _apply_cell_damage(amount: int, point: Vector3, drop_bonus: Dictionary, cell: int,
		split_at: Vector3, crit: bool) -> bool:
	var local := to_local(point)
	if _fracture.health.is_empty():
		_build_fracture(local if split_at == Vector3.INF else to_local(split_at))
	var index := _fracture.closest_cell(local) if cell < 0 else cell
	if index < 0 or _fracture.health[index] <= 0:
		return true
	var previous_hp := _fracture.health[index]
	var overflow := amount - previous_hp
	hp = maxi(0, -overflow)
	_fracture.health[index] = hp
	var center := local if split_at == Vector3.INF else to_local(split_at)
	_fracture.refresh_cell(index, max_hp, previous_hp, center)
	if hp < previous_hp:
		var face := _stack_axis
		if absf(face.y) > 0.5:
			face = Vector3.DOWN
		elif (point - global_position).dot(face) <= 0.0:
			face = -face
		cell_damaged.emit(self, point, face, previous_hp - hp, _mesh.material_override, crit)
	if hp == 0:
		var pierced := layers_behind(point)
		if pierced.is_empty() and absf((point - global_position).dot(_stack_axis)) < 0.0001:
			var next := _next_layer()
			if next != null:
				pierced.append(next)
		_weak_spot.hide()
		cell_broken.emit(self, point, _fracture.detached_mesh(index),
			_fracture.cell_fragments(index, absi(hash(piece_id) + index)), _stack_axis)
		if _fracture.health.max() == 0:
			_kill_drop_bonus = drop_bonus
			break_piece(true)
		if overflow > 0:
			for next in pierced:
				if next._fracture != null and next.has_solid_at(point):
					next._apply_cell_damage(overflow, point, drop_bonus, -1, split_at, crit)
					break
		if _is_broken:
			return true
	fracture_changed.emit(self)
	return hp == 0


## HP 를 깎고, 깨지면 남은 피해를 바로 뒤 겹으로 넘긴다 (피해 숫자는 처음 맞은 조각에서 한 번만 표시).
## 반환: 이 조각이 깨졌는지.
func _apply_damage(amount: int, drop_bonus: Dictionary) -> bool:
	var overflow := amount - hp
	hp -= amount
	if hp <= 0 and _stage < _stage_hps.size() - 1:
		_kill_drop_bonus = drop_bonus   # 단계 드랍도 이 타격 출처의 가산을 받는다
		_advance_stage()
		if overflow > 0:
			return _apply_damage(overflow, drop_bonus)
		_play_hit_feedback()
		return false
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
## stage_meshes: [k] = 단계 k 가 깨진 뒤 보일 메쉬 (예: 유리를 뺀 창). 단계 조각이 아니면 빈 배열.
func use_model(mesh: Mesh, xform: Transform3D, damaged_swaps: Dictionary,
		stage_meshes: Array[Mesh] = []) -> void:
	_mesh.mesh = mesh
	_mesh.transform = xform
	_mesh.material_override = null
	_damaged_material = null
	_damaged_swaps = damaged_swaps
	_stage_meshes = stage_meshes


## Set up the glass panes and a frame collider with actual openings.
func enable_window_glass(definitions: Array[Dictionary], frame_shape: Shape3D, state: Dictionary) -> void:
	_box_collision.disabled = true
	var frame := CollisionShape3D.new()
	frame.shape = frame_shape
	frame.transform = _mesh.transform
	add_child(frame)
	_window_glass = WindowGlass.new()
	add_child(_window_glass)
	_window_glass.setup(self, definitions, _mesh.transform, max_hp, piece_id.hash(), state)
	if _window_glass.is_split() or _window_glass.is_empty():
		_mesh.mesh = _stage_meshes[0]
	if _window_glass.is_empty():
		_stage = 1
		max_hp = _stage_hps[1]
		hp = clampi(int(state.get("frame_hp", max_hp)), 1, max_hp)
		if hp * 2 <= max_hp:
			_show_damaged()


func _has_glass() -> bool:
	return _window_glass != null and not _window_glass.is_empty()


func _damage_glass(cell: int, amount: int, drop_bonus: Dictionary) -> void:
	var remaining := _window_glass.cell_hp(cell)
	var shard := _window_glass.damage_cell(cell, amount)
	_mesh.mesh = _stage_meshes[0]
	if _highlight != null:
		_highlight.mesh = _mesh.mesh
	if shard != null:
		glass_cell_broken.emit(shard)
	if _window_glass.is_empty():
		_kill_drop_bonus = drop_bonus
		_advance_stage()
		if amount > remaining and _apply_damage(amount - remaining, drop_bonus):
			return
	fracture_changed.emit(self)


## 조각이 부서질 때까지 남은 HP (지금 단계 + 뒤 단계). 일격이 쓴다.
func remaining_hp(point := Vector3.INF) -> int:
	if _fracture != null:
		if _fracture.health.is_empty() or point == Vector3.INF:
			return max_hp if _fracture.health.is_empty() else _fracture.health.max()
		var index := _fracture.closest_cell(to_local(point))
		return _fracture.health[index] if index >= 0 else 0
	var total := hp
	for i in range(_stage + 1, _stage_hps.size()):
		total += _stage_hps[i]
	return total


## 지금 단계 번호 (단계 조각이 아니면 0)
func stage() -> int:
	return _stage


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
	if _fracture != null and not _fracture.health.is_empty():
		_fracture_highlight = material if on else null
		_fracture.set_highlight(_fracture_highlight)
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
	return _highlight != null or _fracture_highlight != null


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


## 지금 단계를 깨고 다음 단계로 넘어간다. 깨진 단계의 표면을 뺀 메쉬로 바꾼다.
func _advance_stage() -> void:
	var done := _stage
	_stage += 1
	max_hp = _stage_hps[_stage]
	hp = max_hp
	if done < _stage_meshes.size() and _stage_meshes[done] != null:
		for i in _mesh.get_surface_override_material_count():
			_mesh.set_surface_override_material(i, null)
		_mesh.mesh = _stage_meshes[done]
		if _highlight != null:
			_highlight.mesh = _mesh.mesh
	stage_broken.emit(self, done)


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
	if _fracture != null and not _fracture.has_solid_at(p):
		p = local
		p[axis] = signf(local[axis]) * (half[axis] + 0.01)
	_weak_spot.position = p
	if not _weak_spot.visible:
		_weak_spot.visible = true
		EventBus.weak_spot_revealed.emit(self)
