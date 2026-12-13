class_name FractureSurface
extends Node3D
## 열린 구멍, 셀별 충돌과 균열을 한 겹의 로컬 좌표에서 관리한다.

var health: Array[int] = []
var origin := Vector2.ZERO
var _crack_centers: Array[Vector2] = []
var _depth_axis: int
var _width_axis: int
var _height_axis: int
var _half: Vector2
var _depth: float
var _cell_count: int
var _exposed_edges: Array[Vector4] = []
var _outline := PackedVector2Array()
var _polygons: Array[PackedVector2Array] = []
var _meshes: Array[MeshInstance3D] = []
var _shapes: Array[CollisionShape3D] = []
var _use_mesh_uv := false
var _uv_transform: Transform3D
var _uv_tile: Vector2


## 겹의 두께 방향에 수직인 2D 평면을 설정한다.
func setup(size: Vector3, axis: Vector3, cell_count: int) -> void:
	_cell_count = cell_count
	_depth_axis = axis.abs().max_axis_index()
	_width_axis = (_depth_axis + 1) % 3
	_height_axis = (_depth_axis + 2) % 3
	_half = Vector2(size[_width_axis], size[_height_axis]) * 0.5
	_depth = size[_depth_axis] * 0.5


## Project generated faces onto a kit mesh's UV axes, independent of the cell layout.
func use_mesh_uv(transform_to_kit: Transform3D, tile: Vector2) -> void:
	_use_mesh_uv = true
	_uv_transform = transform_to_kit
	_uv_tile = tile


## Render the intact bounds with the same projection as the individual cells.
func whole_mesh() -> ArrayMesh:
	return _make_mesh(_rectangle())


## 첫 타격 또는 저장 데이터에서 셀 메쉬와 볼록한 충돌체를 만든다.
func build(body: StaticBody3D, material: Material, max_hp: int, seed: int,
		impact: Vector3, state: Dictionary) -> void:
	origin = project(impact)
	if not state.is_empty():
		var saved_origin: Array = state["origin"]
		origin = Vector2(float(saved_origin[0]), float(saved_origin[1]))
	_polygons = VoronoiCells.split(_half, origin, seed, _cell_count)
	var saved_hp: Array = state.get("hp", [])
	var saved_centers: Array = state.get("crack_centers", [])
	for i in _polygons.size():
		var center := origin
		if i < saved_centers.size():
			var coords: Array = saved_centers[i]
			center = Vector2(float(coords[0]), float(coords[1]))
		_crack_centers.append(center)
		health.append(clampi(int(saved_hp[i]), 0, max_hp) if i < saved_hp.size() else max_hp)
		var polygon := _polygons[i]
		var mesh := MeshInstance3D.new()
		mesh.mesh = _make_mesh(polygon)
		mesh.material_override = material
		add_child(mesh)
		_meshes.append(mesh)
		var hull := ConvexPolygonShape3D.new()
		var points := PackedVector3Array()
		for point in polygon:
			points.append(_point(point, -_depth))
			points.append(_point(point, _depth))
		hull.points = points
		var shape := CollisionShape3D.new()
		shape.shape = hull
		shape.position = position
		shape.disabled = health[i] == 0
		body.add_child(shape)
		_shapes.append(shape)
		refresh_cell(i, max_hp)


## Resolve a point inside the pane without snapping through a hole to its nearest edge.
func intact_cell_at(local: Vector3, polygons: Array[PackedVector2Array]) -> int:
	if absf(local[_depth_axis]) > _depth + 0.002:
		return -1
	for i in polygons.size():
		if (health.is_empty() or health[i] > 0) \
				and Geometry2D.is_point_in_polygon(project(local), polygons[i]):
			return i
	return -1


## Update the rendered edge where an adjoining piece has been removed.
func expose_neighbor(bounds: AABB, removed: AABB, seed: int) -> bool:
	var edge := FractureSeam.exposed_edge(bounds, removed, _depth_axis)
	if edge == Vector4.ZERO or _exposed_edges.has(edge):
		return false
	_exposed_edges.append(edge)
	_outline = FractureSeam.outline(_half, _exposed_edges, seed)
	for i in _meshes.size():
		if health[i] > 0:
			_meshes[i].mesh = _make_mesh(_polygons[i])
	return true


## Render the exposed outline before the first hit splits the piece into cells.
func exposed_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_surface(tool, _outline, Geometry2D.triangulate_polygon(_outline))
	return tool.commit()


## 셀의 현재 파손율 및 표시·충돌 상태를 반영한다.
func refresh_cell(index: int, max_hp: int, previous_hp := -1, impact := Vector3.INF) -> void:
	# Keep the first impact fixed as wider cracks grow on subsequent hits.
	if previous_hp == max_hp and impact != Vector3.INF:
		_crack_centers[index] = project(impact)
	var mesh := _meshes[index]
	var center := to_global(_point(_crack_centers[index], 0.0))
	var normal := global_basis[_depth_axis].abs()
	var projection := Vector4(center.x, center.y, center.z, normal.max_axis_index() + 1)
	mesh.set_instance_shader_parameter("fracture_impact", projection)
	if health[index] == 0:
		mesh.set_meta("fracture_impact", projection)
	mesh.visible = health[index] > 0
	mesh.set_instance_shader_parameter("fracture_damage", 1.0 - float(health[index]) / max_hp)
	if health[index] == 0:
		_shapes[index].set_deferred("disabled", true)


## 남은 셀의 실제 형상에 잔해 안내를 그린다.
func set_highlight(material: Material) -> void:
	for mesh in _meshes:
		if mesh != null:
			mesh.material_overlay = material


## Returns the crack centers as JSON-compatible plane coordinates.
func crack_centers_state() -> Array:
	var centers: Array = []
	for center in _crack_centers:
		centers.append([center.x, center.y])
	return centers


## 떨어진 셀의 메쉬를 본체에서 분리해 월드 연출에 넘긴다.
func detached_mesh(index: int) -> MeshInstance3D:
	var shard := _meshes[index]
	_meshes[index] = null
	shard.material_overlay = null
	shard.set_instance_shader_parameter("fracture_damage", 0.95)
	return shard


## 셀을 다시 보로노이로 나눈 파편들의 삼각형(겹 로컬 좌표)을 원본 셀에서 만든다.
## 파편을 모두 합치면 원래 셀 모양이다. 렌더러에서 메쉬를 다시 읽지 않는다.
func cell_fragments(index: int, rng_seed: int) -> Array[PackedVector3Array]:
	var count := rng_seed % (Balance.DEBRIS_FRAGMENTS_MAX - Balance.DEBRIS_FRAGMENTS_MIN + 1) \
		+ Balance.DEBRIS_FRAGMENTS_MIN
	var result: Array[PackedVector3Array] = []
	for part in VoronoiCells.split_polygon(_polygons[index], rng_seed, count,
			Balance.DEBRIS_FRAGMENT_MIN_AREA):
		var vertices: Variant = _render_surface(part).commit_to_arrays()[Mesh.ARRAY_VERTEX]
		if vertices is PackedVector3Array and not vertices.is_empty():
			result.append(vertices)
	return result


## 면 끝이나 구멍에 걸친 범위 공격은 가장 가까운 남은 셀에 피해를 준다.
func closest_cell(local: Vector3) -> int:
	var point := project(local).clamp(-_half, _half)
	var closest := -1
	var distance := INF
	for i in health.size():
		if health[i] <= 0:
			continue
		var polygon := _polygons[i]
		if Geometry2D.is_point_in_polygon(point, polygon):
			return i
		for j in polygon.size():
			var edge := Geometry2D.get_closest_point_to_segment(
				point, polygon[j], polygon[(j + 1) % polygon.size()])
			var distance_squared := point.distance_squared_to(edge)
			if distance_squared < distance:
				closest = i
				distance = distance_squared
	return closest


## 아직 나뉘지 않은 겹은 이번 타격점으로 셀 배치를 계산한다.
func polygons_for_hit(impact: Vector3, seed: int) -> Array[PackedVector2Array]:
	return VoronoiCells.split(_half, project(impact), seed, _cell_count) if health.is_empty() else _polygons


## 구의 중심에 가장 가까운 겹 깊이에서 셀 노출을 비교한다.
func slice_depth(local: Vector3) -> float:
	return clampf(local[_depth_axis], -_depth, _depth)


## 앞 겹에 남은 셀들을 목표 겹의 평면에 투영한다.
func shadows_on(eye: Vector3, offset: Vector3, depth: float) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	var target_depth := depth - eye[_depth_axis]
	if is_zero_approx(target_depth):
		return result
	var slab_center := offset[_depth_axis] - eye[_depth_axis]
	var a := (slab_center - _depth) / target_depth
	var b := (slab_center + _depth) / target_depth
	var near := maxf(minf(a, b), 0.00001)
	var far := minf(maxf(a, b), 1.0)
	if near > far:
		return result
	var eye_plane := project(eye)
	var offset_plane := project(offset)
	var polygons := _polygons
	if health.is_empty():
		polygons = [_rectangle()]
	for index in polygons.size():
		if not health.is_empty() and health[index] <= 0:
			continue
		var projected := PackedVector2Array()
		for fraction: float in [near, far]:
			for point in polygons[index]:
				projected.append(eye_plane + (point + offset_plane - eye_plane) / fraction)
		if projected.size() >= 3:
			var hull := Geometry2D.convex_hull(projected)
			hull.resize(hull.size() - 1)
			if Geometry2D.is_polygon_clockwise(hull):
				hull.reverse()
			if hull.size() >= 3:
				result.append(hull)
	return result


## 셀에서 가려진 부분을 빼고, 남은 영역 중 반경에 닿는 가장 가까운 점을 반환한다.
func exposed_hit_point(polygon: PackedVector2Array, local: Vector3, radius: float,
		shadows: Array[PackedVector2Array]) -> Vector3:
	var visible_parts: Array[PackedVector2Array] = [polygon]
	for shadow in shadows:
		var uncovered: Array[PackedVector2Array] = []
		for part in visible_parts:
			uncovered.append_array(VoronoiCells.subtract_shadow(part, shadow))
		visible_parts = uncovered
	var depth := slice_depth(local)
	var nearest := Vector3.INF
	var distance := radius * radius + 0.000001
	for part in visible_parts:
		var point := _point(VoronoiCells.closest_point(project(local), part), depth)
		var d := local.distance_squared_to(point)
		if d < distance:
			nearest = point
			distance = d
	return nearest


## 로컬 지점이 남은 셀에 속하는지 확인한다.
func has_solid_at(local: Vector3) -> bool:
	var point := project(local)
	for i in health.size():
		if health[i] > 0 and Geometry2D.is_point_in_polygon(point, _polygons[i]):
			return true
	return false


## 시점과 목표 사이에 두께가 있는 셀이 남았는지 검사한다.
func occludes(from: Vector3, to: Vector3) -> bool:
	var depth_delta := to[_depth_axis] - from[_depth_axis]
	if is_zero_approx(depth_delta):
		return has_solid_at(to)
	var near := (-_depth - from[_depth_axis]) / depth_delta
	var far := (_depth - from[_depth_axis]) / depth_delta
	var start := project(from.lerp(to, clampf(minf(near, far), 0.0, 1.0)))
	var end := project(from.lerp(to, clampf(maxf(near, far), 0.0, 1.0)))
	for i in health.size():
		if health[i] <= 0:
			continue
		var polygon := _polygons[i]
		if Geometry2D.is_point_in_polygon(start, polygon) or Geometry2D.is_point_in_polygon(end, polygon):
			return true
		for j in polygon.size():
			if Geometry2D.segment_intersects_segment(start, end, polygon[j],
					polygon[(j + 1) % polygon.size()]) != null:
				return true
	return false


## 3D 로컬 좌표에서 겹의 평면 성분을 뽑는다.
func project(point: Vector3) -> Vector2:
	return Vector2(point[_width_axis], point[_height_axis])


func _point(point: Vector2, depth: float) -> Vector3:
	var out := Vector3.ZERO
	out[_width_axis] = point.x
	out[_height_axis] = point.y
	out[_depth_axis] = depth
	return out


func _make_mesh(polygon: PackedVector2Array) -> ArrayMesh:
	var tool := _render_surface(polygon)
	if _use_mesh_uv:
		tool.generate_tangents()
	return tool.commit()


func _rectangle() -> PackedVector2Array:
	return PackedVector2Array([
		-_half, Vector2(_half.x, -_half.y), _half, Vector2(-_half.x, _half.y),
	])


func _render_surface(polygon: PackedVector2Array) -> SurfaceTool:
	if _outline.is_empty():
		return _cell_surface(polygon)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in Geometry2D.intersect_polygons(_outline, polygon):
		if Geometry2D.is_polygon_clockwise(part):
			part.reverse()
		_append_surface(tool, part, Geometry2D.triangulate_polygon(part))
	return tool


func _cell_surface(polygon: PackedVector2Array) -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var triangles := PackedInt32Array()
	for i in range(1, polygon.size() - 1):
		triangles.append_array([0, i, i + 1])
	_append_surface(tool, polygon, triangles)
	return tool


func _append_surface(tool: SurfaceTool, polygon: PackedVector2Array,
		triangles: PackedInt32Array) -> void:
	if triangles.is_empty():
		return
	for i in range(0, triangles.size(), 3):
		var a := polygon[triangles[i]]
		var b := polygon[triangles[i + 1]]
		var c := polygon[triangles[i + 2]]
		_triangle(tool, _point(a, _depth), _point(c, _depth), _point(b, _depth))
	for i in range(0, triangles.size(), 3):
		var a := polygon[triangles[i]]
		var b := polygon[triangles[i + 1]]
		var c := polygon[triangles[i + 2]]
		_triangle(tool, _point(a, -_depth), _point(b, -_depth), _point(c, -_depth))
	for i in polygon.size():
		var a := polygon[i]
		var b := polygon[(i + 1) % polygon.size()]
		_triangle(tool, _point(a, -_depth), _point(a, _depth), _point(b, _depth))
		_triangle(tool, _point(a, -_depth), _point(b, _depth), _point(b, -_depth))


func _triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal := (c - a).cross(b - a).normalized()
	for vertex: Vector3 in [a, b, c]:
		tool.set_normal(normal)
		if _use_mesh_uv:
			var kit_point := _uv_transform * vertex
			var kit_normal := _uv_transform.basis * normal
			var uv := Vector2(kit_point.x * signf(kit_normal.z), -kit_point.y)
			match kit_normal.abs().max_axis_index():
				Vector3.AXIS_X:
					uv.x = -kit_point.z * signf(kit_normal.x)
				Vector3.AXIS_Y:
					uv = Vector2(kit_point.x, kit_point.z * signf(kit_normal.y))
			tool.set_uv(uv / _uv_tile)
		tool.add_vertex(vertex)
