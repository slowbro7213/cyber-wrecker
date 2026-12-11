class_name VoronoiCells
extends RefCounted
## 벽·천장 겹의 표면을 타격점 기준 보로노이 셀로 나눈다.

const COUNT := 2


## 문과 창은 자체 단계 및 메쉬를 사용한다.
static func supports_material(material_id: String) -> bool:
	return material_id == "wall" or material_id == "ceiling"


## 각 씨앗에 더 가까운 영역만 직사각형에서 잘라낸다.
static func split(half: Vector2, impact: Vector2, seed: int) -> Array[PackedVector2Array]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var first := impact.clamp(-half * 0.9, half * 0.9)
	var direction := Vector2.from_angle(rng.randf_range(0.35, 1.22))
	if first.x > 0.0:
		direction.x *= -1.0
	if first.y > 0.0:
		direction.y *= -1.0
	var second := (first + direction * half).clamp(-half * 0.95, half * 0.95)
	var seeds := [first, second]
	var bounds := PackedVector2Array([
		-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y),
	])
	var cells: Array[PackedVector2Array] = []
	for i in COUNT:
		var axis: Vector2 = seeds[1 - i] - seeds[i]
		var middle := (first + second) * 0.5
		cells.append(clip_half_plane(bounds, middle, axis))
	return cells


## 다각형에서 경계의 법선 반대편 부분을 남긴다.
static func clip_half_plane(polygon: PackedVector2Array, origin: Vector2,
		normal: Vector2) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in polygon.size():
		var a := polygon[i]
		var b := polygon[(i + 1) % polygon.size()]
		var da := (a - origin).dot(normal)
		var db := (b - origin).dot(normal)
		if da <= 0.0:
			result.append(a)
		if da * db < 0.0:
			result.append(a.lerp(b, da / (da - db)))
	return result


## 볼록한 가림 영역을 빼서 남은 영역을 볼록 다각형들로 반환한다.
static func subtract_shadow(polygon: PackedVector2Array,
		shadow: PackedVector2Array) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	for i in shadow.size():
		var a := shadow[i]
		var edge := shadow[(i + 1) % shadow.size()] - a
		var normal := Vector2(edge.y, -edge.x)
		var outside := clip_half_plane(polygon, a, -normal)
		if outside.size() >= 3 and not Geometry2D.triangulate_polygon(outside).is_empty():
			result.append(outside)
		polygon = clip_half_plane(polygon, a, normal)
		if polygon.size() < 3:
			break
	return result


## 다각형과 평면 점 사이에서 가장 가까운 위치를 반환한다.
static func closest_point(point: Vector2, polygon: PackedVector2Array) -> Vector2:
	if Geometry2D.is_point_in_polygon(point, polygon):
		return point
	var best := Vector2.INF
	for i in polygon.size():
		var edge := Geometry2D.get_closest_point_to_segment(
			point, polygon[i], polygon[(i + 1) % polygon.size()])
		if best == Vector2.INF or point.distance_squared_to(edge) < point.distance_squared_to(best):
			best = edge
	return best
