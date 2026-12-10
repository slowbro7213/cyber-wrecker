class_name PickupField
extends Node3D
## 바닥에 떨어진 자원 픽업 전체를 관리하는 컴포넌트 (Building 의 자식).
## 규칙은 PickupState 가 맡고, 이 노드는 매 프레임 플레이어·습득 스탯을 한 번만 읽어 전체를 진행한 뒤
## 습득된 것을 GameState 에 더하고 지운다. 좌표는 전역이다.
## 표현은 MultiMesh (AGENTS.md §5 대량 반복 오브젝트): 구역(CELL_SIZE 격자)·메쉬 종류(PickupMeshes kind)마다
## MultiMeshInstance3D 하나. 구역으로 나눠 화면 밖 구역은 통째로 컬링된다.
## 인스턴스 i = 그 묶음의 states[i]. 제자리 회전과 색은 셰이더가 그리므로(pickup.gdshader, 인스턴스 사용자 데이터)
## 매 프레임 변환을 고치는 것은 떨어지거나 날아오는 픽업뿐이다.

const SPIN_SPEED := 2.5   # 픽업이 제자리에서 도는 속도(rad/s), 셰이더에 넘긴다
## 구역 한 변(m). 픽업은 생성 위치의 구역 묶음에 들어가고, 날아가도 묶음은 바뀌지 않는다
## (묶음 AABB 는 인스턴스 변환에서 자동 계산되어 날아가는 픽업도 포함한다).
const CELL_SIZE := 8.0
## 묶음의 첫 인스턴스 버퍼 크기. 차면 두 배로 늘린다.
const INITIAL_CAPACITY := 32


## 구역·메쉬 종류 하나의 픽업 묶음. 인스턴스 i = states[i] (GPU 버퍼는 다시 읽지 않는다).
class Batch:
	extends RefCounted
	var view: MultiMeshInstance3D
	var multimesh: MultiMesh
	var states: Array[PickupState] = []
	## 인스턴스별 시작 각도 (셰이더 회전, states 와 같은 순서)
	var angles := PackedFloat32Array()
	## 인스턴스 기본 변환 (크기). 위치만 바꿔 쓴다
	var basis: Basis
	## 픽업 원점 → 메쉬 원점
	var lift: Vector3
	## 빈 칸 변환: 크기 0 으로 구역 중심에 둔다 (자동 AABB 가 원점까지 늘어나지 않게)
	var hidden: Transform3D

	## 인스턴스 i 의 변환·색·각도를 states[i] 에서 쓴다
	func write(i: int) -> void:
		var state := states[i]
		multimesh.set_instance_transform(i, Transform3D(basis, state.position + lift))
		var data := PickupMeshes.tint_for(state.res_id)
		data.a = angles[i]
		multimesh.set_instance_custom_data(i, data)


var _batches: Array[Batch] = []
var _batch_by_key := {}   # Vector4i(구역 x, y, z, kind) → Batch
var _count := 0


func _init() -> void:
	# 부모 변환과 무관하게 지역 좌표 = 전역 좌표
	top_level = true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	global_transform = Transform3D.IDENTITY
	set_process(_count > 0)


## 자원 픽업 하나를 world_pos 에 만든다. ground_y = 떨어질 바닥면 높이(전역).
## homing 이면 습득 스탯과 무관하게 플레이어에게 날아온다.
func spawn(res_id: String, amount: int, world_pos: Vector3, ground_y: float,
		homing := false) -> void:
	var state := PickupState.create(res_id, amount, world_pos, ground_y, homing)
	var kind := PickupMeshes.kind_for(res_id)
	var batch := _batch_for(Vector3(world_pos.x, ground_y, world_pos.z), kind)
	var i := batch.states.size()
	if i >= batch.multimesh.instance_count:
		_grow(batch)
	batch.states.append(state)
	batch.angles.append(randf() * TAU)
	batch.write(i)
	batch.multimesh.visible_instance_count = i + 1
	_count += 1
	set_process(true)


## 남아 있는 픽업 수
func count() -> int:
	return _count


## 모든 픽업을 지운다 (습득 없음)
func clear() -> void:
	for batch in _batches:
		batch.view.queue_free()
	_batches.clear()
	_batch_by_key.clear()
	_count = 0
	set_process(false)


func _process(delta: float) -> void:
	step(delta)


## delta 초 진행 (테스트는 직접 부른다)
func step(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var has_player := player != null
	var player_pos := player.global_position if has_player else Vector3.ZERO
	var radius := 0.0
	var auto := false
	if has_player:
		radius = GameState.stat("pickup_radius")
		auto = GameState.stat("auto_collect") > 0.0 and player.get("working") == true
	for batch in _batches:
		var states := batch.states
		if states.is_empty():
			continue
		var mm := batch.multimesh
		var scale_basis := batch.basis
		var lift := batch.lift
		# 뒤에서부터: 지울 때 마지막 항목을 그 자리로 옮기므로 (이미 처리한 항목)
		for i in range(states.size() - 1, -1, -1):
			var state := states[i]
			var was_resting := state.is_landed and not state.is_collecting
			if state.advance(delta, has_player, player_pos, radius, auto):
				GameState.add_resource(state.res_id, state.amount)
				_remove(batch, i)
				continue
			# 움직인 픽업만 변환 갱신 (착지한 프레임 포함). 수천 개를 도는 루프라 풀어 쓴다.
			if not was_resting or state.is_collecting:
				mm.set_instance_transform(i, Transform3D(scale_basis, state.position + lift))
	if _count == 0:
		set_process(false)


func _batch_for(pos: Vector3, kind: int) -> Batch:
	var cell := Vector3i((pos / CELL_SIZE).floor())
	var key := Vector4i(cell.x, cell.y, cell.z, kind)
	var found: Batch = _batch_by_key.get(key)
	if found != null:
		return found
	var batch := Batch.new()
	var size := PickupMeshes.scale_of(kind)
	batch.basis = Basis.from_scale(Vector3.ONE * size)
	batch.lift = Vector3(0, PickupMeshes.lift_of(kind), 0)
	batch.hidden = Transform3D(Basis.from_scale(Vector3.ZERO),
		(Vector3(cell) + Vector3.ONE * 0.5) * CELL_SIZE)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true   # rgb = 색, a = 시작 각도 (instance_count 가 0 일 때만 정할 수 있다)
	mm.mesh = PickupMeshes.mesh(kind)
	batch.multimesh = mm
	var view := MultiMeshInstance3D.new()
	view.multimesh = mm
	view.material_override = PickupMeshes.material(kind)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # 작은 대량 개체 (AGENTS.md §5)
	add_child(view)
	batch.view = view
	_batches.append(batch)
	_batch_by_key[key] = batch
	return batch


## 인스턴스 버퍼를 두 배로 늘린다. instance_count 를 바꾸면 버퍼가 지워지므로 states 에서 다시 쓴다.
func _grow(batch: Batch) -> void:
	var mm := batch.multimesh
	var shown := mm.visible_instance_count
	mm.instance_count = maxi(INITIAL_CAPACITY, mm.instance_count * 2)
	for j in batch.states.size():
		batch.write(j)
	for j in range(batch.states.size(), mm.instance_count):
		mm.set_instance_transform(j, batch.hidden)
	mm.visible_instance_count = shown


## 인스턴스 i 를 지운다: 마지막 인스턴스를 그 자리로 옮기고 표시 개수를 줄인다.
func _remove(batch: Batch, i: int) -> void:
	var states := batch.states
	var mm := batch.multimesh
	var last := states.size() - 1
	if i != last:
		states[i] = states[last]
		batch.angles[i] = batch.angles[last]
		batch.write(i)
	states.remove_at(last)
	batch.angles.remove_at(last)
	mm.set_instance_transform(last, batch.hidden)
	mm.visible_instance_count = last
	_count -= 1
