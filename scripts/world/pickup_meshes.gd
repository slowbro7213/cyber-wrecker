class_name PickupMeshes
extends RefCounted
## 자원 픽업 메쉬 공유 캐시 (AGENTS.md §4.4). 골재는 돌 메쉬 3종을 돌아가며 쓰고,
## 나머지 자원은 자원 색 상자다. 표시 위치·크기 계산도 여기서 한다 (PickupField 가 쓴다).

const AGGREGATE_MODELS: Array[PackedScene] = [
	preload("res://assets/models/pickups/SM_Stone01.glb"),
	preload("res://assets/models/pickups/SM_Stone02.glb"),
	preload("res://assets/models/pickups/SM_Stone03.glb"),
]
## 픽업 한 변 크기(m)
const PICKUP_SIZE := 0.22

static var _boxes := {}
static var _stones: Array[Mesh] = []
static var _next_stone := 0


## 자원 하나에 쓸 메쉬. 골재는 부를 때마다 다음 돌 메쉬를 준다.
static func mesh_for(res_id: String) -> Mesh:
	if res_id == Res.AGGREGATE:
		return _next_stone_mesh()
	return _box(res_id)


## 메쉬 크기 배율 (돌 GLB 는 약 1m 크기라 PICKUP_SIZE 로 줄인다)
static func scale_for(res_id: String) -> float:
	return PICKUP_SIZE if res_id == Res.AGGREGATE else 1.0


## 픽업 원점에서 메쉬 원점까지 높이 (돌 메쉬 중심을 원점에 맞춘다)
static func lift_for(res_id: String, mesh: Mesh) -> float:
	if res_id != Res.AGGREGATE:
		return 0.0
	return -mesh.get_aabb().get_center().y * PICKUP_SIZE


static func _next_stone_mesh() -> Mesh:
	if _stones.is_empty():
		for model_scene in AGGREGATE_MODELS:
			var model := model_scene.instantiate()
			var stone := model.get_child(0) as MeshInstance3D
			_stones.append(stone.mesh)
			model.free()
	var mesh := _stones[_next_stone]
	_next_stone = (_next_stone + 1) % _stones.size()
	return mesh


static func _box(id: String) -> Mesh:
	if not _boxes.has(id):
		var m := BoxMesh.new()
		m.size = Vector3.ONE * PICKUP_SIZE
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Res.COLORS[id]
		mat.emission_enabled = true
		mat.emission = Res.COLORS[id] * 0.35
		m.material = mat
		_boxes[id] = m
	return _boxes[id]
