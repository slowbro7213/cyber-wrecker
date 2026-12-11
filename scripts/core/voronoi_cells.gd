class_name VoronoiCells
extends RefCounted
## 벽·천장 겹의 표면을 타격점 기준 보로노이 셀로 나눈다.

## 문과 창은 자체 단계 및 메쉬를 사용한다.
static func supports_material(material_id: String) -> bool:
	return material_id == "wall" or material_id == "ceiling"


## 각 씨앗에 더 가까운 영역만 직사각형에서 잘라낸다.
static func split(half: Vector2, impact: Vector2, seed: int,
		count: int) -> Array[PackedVector2Array]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var first := impact.clamp(-half * 0.999, half * 0.999)
	var columns := ceili(sqrt(float(count)))
	var rows := ceili(float(count) / columns)
	var grid := Vector2(columns, rows)
	var impact_slot := ((first + half) / (half * 2.0) * grid).floor()
	var seeds: Array[Vector2] = [first]
	for i in columns * rows:
		var slot := Vector2(i % columns, floori(float(i) / columns))
		if slot == impact_slot:
			continue
		var jitter := Vector2(rng.randf_range(0.2, 0.8), rng.randf_range(0.2, 0.8))
		seeds.append(((slot + jitter) / grid * 2.0 - Vector2.ONE) * half)
		if seeds.size() == count:
			break
	var bounds := PackedVector2Array([
		-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y),
	])
	var cells: Array[PackedVector2Array] = []
	for i in seeds.size():
		var polygon := bounds
		for j in seeds.size():
			if i != j:
				var middle := (seeds[i] + seeds[j]) * 0.5
				polygon = clip_half_plane(polygon, middle, seeds[j] - seeds[i])
		cells.append(polygon)
	return cells


## 볼록 다각형을 그 안의 무작위 씨앗으로 다시 나눈다. min_area 보다 작은 조각은 버린다.
## 다각형이 작으면 넓이를 min_area 로 나눈 만큼만 나눈다 (최소 1조각 = 원래 다각형).
static func split_polygon(polygon: PackedVector2Array, rng_seed: int, count: int,
		min_area: float) -> Array[PackedVector2Array]:
	var total := area(polygon)
	count = clampi(mini(count, floori(total / maxf(min_area, 0.000001))), 1, count)
	if count == 1:
		return [polygon]
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var lo := polygon[0]
	var hi := polygon[0]
	for point in polygon:
		lo = lo.min(point)
		hi = hi.max(point)
	var seeds: Array[Vector2] = []
	for attempt in count * 16:
		var candidate := Vector2(rng.randf_range(lo.x, hi.x), rng.randf_range(lo.y, hi.y))
		if Geometry2D.is_point_in_polygon(candidate, polygon):
			seeds.append(candidate)
			if seeds.size() == count:
				break
	var parts: Array[PackedVector2Array] = []
	for i in seeds.size():
		var part := polygon
		for j in seeds.size():
			if i != j and part.size() >= 3:
				part = clip_half_plane(part, (seeds[i] + seeds[j]) * 0.5, seeds[j] - seeds[i])
		if part.size() >= 3 and area(part) >= min_area:
			parts.append(part)
	return parts if not parts.is_empty() else [polygon]


## 다각형 넓이 (꼭짓점 순서와 무관한 양수).
static func area(polygon: PackedVector2Array) -> float:
	var sum := 0.0
	for i in polygon.size():
		sum += polygon[i].cross(polygon[(i + 1) % polygon.size()])
	return absf(sum) * 0.5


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
