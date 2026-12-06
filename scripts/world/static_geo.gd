class_name StaticGeo
extends RefCounted
## 파괴되지 않는 정적 상자 지오메트리 헬퍼 (지면·울타리·건물 코어 등).
## 충돌 셰이프와 메시는 크기별로 공유 캐시하고, 재질은 MeshInstance3D.material_override 로 입힌다.

static var _meshes := {}
static var _shapes := {}


static func material(color: Color, roughness: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m


## body 에 상자 하나(충돌 + 메시)를 붙인다. xform 은 body 로컬 변환(상자 중심). mat 이 null 이면 충돌만.
static func add_box(body: CollisionObject3D, xform: Transform3D, box_size: Vector3, mat: Material) -> void:
	var col := CollisionShape3D.new()
	col.shape = box_shape(box_size)
	col.transform = xform
	body.add_child(col)
	if mat != null:
		var mi := MeshInstance3D.new()
		mi.mesh = box_mesh(box_size)
		mi.material_override = mat
		mi.transform = xform
		body.add_child(mi)


## parent 아래에 상자 하나짜리 StaticBody3D 를 만든다
static func static_box(parent: Node, pos: Vector3, box_size: Vector3, mat: Material,
		layer: int = Layers.WORLD) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	body.position = pos
	add_box(body, Transform3D.IDENTITY, box_size, mat)
	parent.add_child(body)
	return body


static func box_mesh(box_size: Vector3) -> BoxMesh:
	if not _meshes.has(box_size):
		var m := BoxMesh.new()
		m.size = box_size
		_meshes[box_size] = m
	return _meshes[box_size]


static func box_shape(box_size: Vector3) -> BoxShape3D:
	if not _shapes.has(box_size):
		var s := BoxShape3D.new()
		s.size = box_size
		_shapes[box_size] = s
	return _shapes[box_size]
