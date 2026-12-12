class_name FloorDebris
extends Node3D
## 현재 작업층의 셀 낙하를 연출하고, 착지한 셀을 파편으로 쪼개 정적 메쉬로 모은다.
## 파편은 깨지기 전의 월드 좌표로 표면을 투영해 원래 마감(도장·징두리·외벽 띠 등)을 유지한다
## (interior_surface 셰이더의 baked_projection). 묶음은 6m 구역 × 표면 재질마다 하나다.

const SURFACE_SHADER := preload("res://assets/shader/interior_surface.gdshader")
const REGION_SIZE := 6.0
const CHUNK_VERTICES := 12288
const FLUSH_INTERVAL := 0.12
## 떨어진 셀의 균열 정도 (FractureSurface.detached_mesh 와 같은 값)
const CRACK_AMOUNT := 0.95
## 착지 때 튀는 돌 입자 수 (셀이 파편으로 바뀌는 순간을 가린다)
const LANDING_PARTICLES := 4
const ARRAY_FORMAT := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
	| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) \
	| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)

## 정점 배열 묶음. origins = 깨지기 전 월드 위치 + 균열, rotations = 메쉬 공간 → 원래 월드 회전
class Geometry:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var origins := PackedFloat32Array()
	var rotations := PackedFloat32Array()
	var impacts := PackedFloat32Array()

	## local 삼각형을 pose 로 놓아 추가한다. origin = 깨지기 전 local → 월드 변환.
	func add(local: PackedVector3Array, pose: Transform3D, origin: Transform3D,
			impact := Vector4.ZERO) -> void:
		var q := (origin.basis.get_rotation_quaternion()
			* pose.basis.get_rotation_quaternion().inverse()).normalized()
		for i in range(0, local.size(), 3):
			var a := pose * local[i]
			var b := pose * local[i + 1]
			var c := pose * local[i + 2]
			var normal := (c - a).cross(b - a).normalized()
			for corner in 3:
				var source := local[i + corner]
				vertices.append(pose * source)
				normals.append(normal)
				var world := origin * source
				origins.append_array([world.x, world.y, world.z, CRACK_AMOUNT])
				rotations.append_array([q.x, q.y, q.z, q.w])
				impacts.append_array([impact.x, impact.y, impact.z, impact.w])

	func to_mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_CUSTOM0] = origins
		arrays[Mesh.ARRAY_CUSTOM1] = rotations
		arrays[Mesh.ARRAY_CUSTOM2] = impacts
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, ARRAY_FORMAT)
		return mesh


class Batch:
	var node: MeshInstance3D
	var geometry := Geometry.new()

var _footprint: Array[Rect2] = []
var _holder: Node3D
var _fallback_material := StandardMaterial3D.new()
var _baked: Dictionary[Material, Material] = {}
var _regions: Dictionary[String, Batch] = {}
var _dirty: Dictionary[Batch, bool] = {}
var _landed: Array[MeshInstance3D] = []
var _elapsed := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_fallback_material.roughness = 0.94
	set_process(false)


## 작업층 바닥 밖으로 착지점이 벗어나지 않도록 세대 평면을 받는다.
func setup(footprint: Array[Rect2]) -> void:
	_footprint = footprint


## 떨어진 셀의 중심을 기준으로 회전시켜 바닥에 눕히고, 착지하면 fragments 로 쪼개 흩는다.
## fragments 는 shard 로컬 좌표의 파편별 삼각형이다 (FractureSurface.cell_fragments).
func drop(shard: MeshInstance3D, fragments: Array[PackedVector3Array], normal: Vector3,
		color: Color, floor_y: float) -> void:
	if _holder == null:
		_holder = Node3D.new()
		add_child(_holder)
	var origin := shard.global_transform
	var impact: Vector4 = shard.get_meta("fracture_impact", Vector4.ZERO)
	var material := debris_material(shard.material_override)
	shard.reparent(_holder)
	var whole := Geometry.new()
	for fragment in fragments:
		whole.add(fragment, Transform3D.IDENTITY, origin, impact)
	shard.mesh = whole.to_mesh()
	shard.material_override = material
	shard.show()
	shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pivot := shard.get_aabb().get_center()
	var start := shard.transform * pivot
	var landing := _floor_point(Vector2(start.x, start.z))
	var yaw := Basis(Vector3.UP, randf_range(-PI, PI))
	var tilt := Basis(Vector3.RIGHT, randf_range(-0.12, 0.12))
	var rest := yaw * tilt * Basis(Quaternion(normal.abs(), Vector3.UP))
	var bottom := INF
	for vertex in whole.vertices:
		bottom = minf(bottom, (rest * (vertex - pivot)).y)
	var end := Vector3(landing.x, floor_y - bottom + 0.005, landing.y)
	var start_basis := shard.basis
	var duration := clampf(sqrt(maxf(start.y - end.y, 0.0) * 2.0 / 18.0), 0.16, 0.58)
	var fall := shard.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_method(func(t: float) -> void:
		var orientation := start_basis.slerp(rest, t)
		shard.transform = Transform3D(orientation, start.lerp(end, t) - orientation * pivot)
	, 0.0, 1.0, duration)
	fall.tween_callback(_land.bind(shard, fragments, origin, material, pivot, color, floor_y,
		impact))


## 잔해에 쓸 재질. interior_surface 재질은 원래 좌표 투영을 켠 복제본(원본당 한 번)을 쓴다.
func debris_material(source: Material) -> Material:
	if source == null:
		return _fallback_material
	var shader_material := source as ShaderMaterial
	if shader_material == null or shader_material.shader != SURFACE_SHADER:
		return source
	if not _baked.has(source):
		var baked := shader_material.duplicate() as ShaderMaterial
		baked.set_shader_parameter("baked_projection", true)
		_baked[source] = baked
	return _baked[source]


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


func _land(shard: MeshInstance3D, fragments: Array[PackedVector3Array], origin: Transform3D,
		material: Material, pivot: Vector3, color: Color, floor_y: float, impact: Vector4) -> void:
	var landed := shard.transform
	var center := landed * pivot
	Fx.debris(_holder, center, color, LANDING_PARTICLES)
	for fragment in fragments:
		var local_center := Vector3.ZERO
		for vertex in fragment:
			local_center += vertex
		local_center /= fragment.size()
		var offset := landed.basis * (local_center - pivot)
		offset.y = 0.0
		var direction := offset.normalized() if offset.length_squared() > 0.0001 \
			else Vector3.FORWARD.rotated(Vector3.UP, randf_range(-PI, PI))
		var scatter := randf_range(Balance.DEBRIS_SCATTER.x, Balance.DEBRIS_SCATTER.y)
		var spot := _floor_point(Vector2(center.x + offset.x + direction.x * scatter,
			center.z + offset.z + direction.z * scatter))
		var spin := Basis(Vector3.UP, randf_range(-PI, PI)) * landed.basis
		var bottom := INF
		for vertex in fragment:
			bottom = minf(bottom, (spin * (vertex - local_center)).y)
		var at := Vector3(spot.x, floor_y - bottom + 0.005, spot.y)
		var pose := Transform3D(spin, at - spin * local_center)
		var batch := _batch_for(spot, material, fragment.size())
		batch.geometry.add(fragment, pose, origin, impact)
		_dirty[batch] = true
	_landed.append(shard)
	set_process(true)


func _batch_for(point: Vector2, material: Material, vertex_count: int) -> Batch:
	var region := Vector2i((point / REGION_SIZE).floor())
	var key := "%d,%d|%d" % [region.x, region.y, material.get_instance_id()]
	var batch: Batch = _regions.get(key)
	if batch == null or batch.geometry.vertices.size() + vertex_count > CHUNK_VERTICES:
		batch = Batch.new()
		batch.node = MeshInstance3D.new()
		batch.node.material_override = material
		batch.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_holder.add_child(batch.node)
		_regions[key] = batch
	return batch


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < FLUSH_INTERVAL:
		return
	_elapsed = 0.0
	for batch in _dirty:
		batch.node.mesh = batch.geometry.to_mesh()
	_dirty.clear()
	for shard in _landed:
		shard.hide()
		shard.queue_free()
	_landed.clear()
	set_process(false)
