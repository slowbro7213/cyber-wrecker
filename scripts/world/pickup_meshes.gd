class_name PickupMeshes
extends RefCounted
## 자원 픽업 메쉬·재질 공유 캐시 (AGENTS.md §4.4). PickupField 가 메쉬 종류(kind)마다 MultiMesh 를 둔다.
## kind 0..STONE_COUNT-1 = 골재 돌 메쉬(골재 픽업은 생성 때마다 돌아가며 고른다),
## kind REBAR_START부터는 철근 묶음 메쉬,
## kind BOX = 나머지 자원이 함께 쓰는 상자 (자원 색은 인스턴스 색으로 칠한다).
## 돌 메쉬는 조각 파편(Fx.debris)도 함께 쓴다.
## 재질은 모두 pickup.gdshader (제자리 회전·인스턴스 색). 모델의 텍스처·재질 값은 외부 MAT_ 리소스에서 가져온다.

const AGGREGATE_MODELS: Array[PackedScene] = [
	preload("res://assets/models/pickups/SM_Stone01.glb"),
	preload("res://assets/models/pickups/SM_Stone02.glb"),
	preload("res://assets/models/pickups/SM_Stone03.glb"),
]
const REBAR_MODELS: Array[PackedScene] = [
	preload("res://assets/models/pickups/SM_RebarBundle01.glb"),
	preload("res://assets/models/pickups/SM_RebarBundle02.glb"),
]
const SHADER := preload("res://assets/shader/pickup.gdshader")
## 돌 메쉬 수 (= AGGREGATE_MODELS.size())
const STONE_COUNT := 3
## 상자 메쉬 kind
const REBAR_START := STONE_COUNT
const BOX := REBAR_START + 2
const KIND_COUNT := BOX + 1
## 픽업 한 변 크기(m)
const PICKUP_SIZE := 0.22
## 상자 픽업 자체 발광 (sRGB 자원 색 × 이 값)
const BOX_EMISSION := 0.35
const BOX_ROUGHNESS := 1.0

static var _meshes: Array[Mesh] = []
static var _materials: Array[ShaderMaterial] = []
static var _lifts := PackedFloat32Array()
static var _next_stone := 0
static var _next_rebar := 0


## 자원 하나에 쓸 메쉬 종류. 골재와 철근은 종류별로 순서대로 고른다.
static func kind_for(res_id: String) -> int:
	if res_id == Res.REBAR:
		var rebar_kind := REBAR_START + _next_rebar
		_next_rebar = (_next_rebar + 1) % REBAR_MODELS.size()
		return rebar_kind
	if res_id != Res.AGGREGATE:
		return BOX
	var kind := _next_stone
	_next_stone = (_next_stone + 1) % STONE_COUNT
	return kind


static func mesh(kind: int) -> Mesh:
	_ensure()
	return _meshes[kind]


static func material(kind: int) -> ShaderMaterial:
	_ensure()
	return _materials[kind]


## 메쉬 크기 배율 (모델 GLB는 PICKUP_SIZE로 줄인다)
static func scale_of(kind: int) -> float:
	return 1.0 if kind == BOX else PICKUP_SIZE


## 픽업 원점에서 메쉬 원점까지 높이 (모델의 높이 중심을 원점에 맞춘다)
static func lift_of(kind: int) -> float:
	_ensure()
	return _lifts[kind]


## 인스턴스 색 (선형). 모델은 텍스처 그대로, 상자는 자원 색.
static func tint_for(res_id: String) -> Color:
	if res_id == Res.AGGREGATE or res_id == Res.REBAR:
		return Color.WHITE
	return (Res.COLORS[res_id] as Color).srgb_to_linear()


static func _ensure() -> void:
	if not _meshes.is_empty():
		return
	for model_scene: PackedScene in AGGREGATE_MODELS + REBAR_MODELS:
		var model := model_scene.instantiate()
		var model_mesh := (model.get_child(0) as MeshInstance3D).mesh
		model.free()
		var mat := _new_material()
		var source := model_mesh.surface_get_material(0) as BaseMaterial3D
		if source != null:
			mat.set_shader_parameter("albedo_texture", source.albedo_texture)
			mat.set_shader_parameter("roughness", source.roughness)
			mat.set_shader_parameter("specular_amount", source.metallic_specular)
		_meshes.append(model_mesh)
		_materials.append(mat)
		_lifts.append(-model_mesh.get_aabb().get_center().y * PICKUP_SIZE)
	var box := BoxMesh.new()
	box.size = Vector3.ONE * PICKUP_SIZE
	var box_mat := _new_material()
	box_mat.set_shader_parameter("roughness", BOX_ROUGHNESS)
	# StandardMaterial3D 발광(sRGB 색 × 0.35)을 선형 색 × 계수로 근사
	box_mat.set_shader_parameter("emission_strength",
		Color(BOX_EMISSION, BOX_EMISSION, BOX_EMISSION).srgb_to_linear().r)
	_meshes.append(box)
	_materials.append(box_mat)
	_lifts.append(0.0)


static func _new_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("spin_speed", PickupField.SPIN_SPEED)
	return mat
