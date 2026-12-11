class_name FloorDebris
extends Node3D
## 현재 작업층의 셀 낙하를 연출하고 착지한 조각을 정적 메쉬로 모은다.

const REGION_SIZE := 6.0
const CHUNK_VERTICES := 12288
const FLUSH_INTERVAL := 0.12

class Batch:
	var node: MeshInstance3D
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()

var _footprint: Array[Rect2] = []
var _holder: Node3D
var _material := StandardMaterial3D.new()
var _regions: Dictionary[Vector2i, Batch] = {}
var _dirty: Dictionary[Batch, bool] = {}
var _landed: Array[MeshInstance3D] = []
var _elapsed := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_material.vertex_color_use_as_albedo = true
	_material.vertex_color_is_srgb = true
	_material.roughness = 0.94
	set_process(false)


## 작업층 바닥 밖으로 착지점이 벗어나지 않도록 세대 평면을 받는다.
func setup(footprint: Array[Rect2]) -> void:
	_footprint = footprint


## 떨어진 셀의 중심을 기준으로 회전시켜 바닥에 눕힌다.
func drop(shard: MeshInstance3D, vertices: PackedVector3Array, normal: Vector3,
		color: Color, floor_y: float) -> void:
	if _holder == null:
		_holder = Node3D.new()
		add_child(_holder)
	shard.reparent(_holder)
	shard.show()
	shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pivot := shard.get_aabb().get_center()
	var start := shard.transform * pivot
	var landing := _floor_point(Vector2(start.x, start.z))
	var yaw := Basis(Vector3.UP, randf_range(-PI, PI))
	var tilt := Basis(Vector3.RIGHT, randf_range(-0.12, 0.12))
	var rest := yaw * tilt * Basis(Quaternion(normal.abs(), Vector3.UP))
	var bottom := INF
	for vertex in vertices:
		bottom = minf(bottom, (rest * (vertex - pivot)).y)
	var end := Vector3(landing.x, floor_y - bottom + 0.005, landing.y)
	var start_basis := shard.basis
	var duration := clampf(sqrt(maxf(start.y - end.y, 0.0) * 2.0 / 18.0), 0.16, 0.58)
	var fall := shard.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_method(func(t: float) -> void:
		var orientation := start_basis.slerp(rest, t)
		shard.transform = Transform3D(orientation, start.lerp(end, t) - orientation * pivot)
	, 0.0, 1.0, duration)
	fall.tween_callback(_land.bind(shard, vertices, color, landing))


## 하강 또는 엔딩 전환에서 낙하 중인 조각과 착지 메쉬를 한꺼번에 걷어낸다.
func clear() -> void:
	set_process(false)
	_elapsed = 0.0
	_dirty.clear()
	_regions.clear()
	_landed.clear()
	if _holder != null:
		remove_child(_holder)
		_holder.queue_free()
		_holder = null


func _floor_point(point: Vector2) -> Vector2:
	var best := point
	var distance := INF
	for rect in _footprint:
		var inset := rect.grow(-0.12)
		var candidate := point.clamp(inset.position, inset.end)
		var squared := point.distance_squared_to(candidate)
		if squared < distance:
			best = candidate
			distance = squared
	return best


func _land(shard: MeshInstance3D, vertices: PackedVector3Array, color: Color,
		point: Vector2) -> void:
	var region := Vector2i((point / REGION_SIZE).floor())
	var batch: Batch = _regions.get(region)
	if batch == null or batch.vertices.size() + vertices.size() > CHUNK_VERTICES:
		batch = Batch.new()
		batch.node = MeshInstance3D.new()
		batch.node.material_override = _material
		batch.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_holder.add_child(batch.node)
		_regions[region] = batch
	var pose := shard.transform
	for i in range(0, vertices.size(), 3):
		var a := pose * vertices[i]
		var b := pose * vertices[i + 1]
		var c := pose * vertices[i + 2]
		var normal := (c - a).cross(b - a).normalized()
		batch.vertices.append(a)
		batch.vertices.append(b)
		batch.vertices.append(c)
		for corner in 3:
			batch.normals.append(normal)
			batch.colors.append(color)
	_dirty[batch] = true
	_landed.append(shard)
	set_process(true)


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < FLUSH_INTERVAL:
		return
	_elapsed = 0.0
	for batch in _dirty:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = batch.vertices
		arrays[Mesh.ARRAY_NORMAL] = batch.normals
		arrays[Mesh.ARRAY_COLOR] = batch.colors
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		batch.node.mesh = mesh
	_dirty.clear()
	for shard in _landed:
		shard.hide()
		shard.queue_free()
	_landed.clear()
	set_process(false)
