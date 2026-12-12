class_name FractureSeam
extends RefCounted
## 같은 평면에서 맞닿았던 조각이 사라지면 렌더링 외곽선에 작은 파단을 만든다.

const EPSILON := 0.0001
const TOOTH_WIDTH := 0.20
const TOOTH_DEPTH := 0.045


## 받는 조각의 로컬 좌표에서 드러난 변을 (축, 부호, 구간 시작, 구간 끝)으로 반환한다.
static func exposed_edge(bounds: AABB, removed: AABB, depth_axis: int) -> Vector4:
	if not is_equal_approx(bounds.position[depth_axis], removed.position[depth_axis]) \
			or not is_equal_approx(bounds.size[depth_axis], removed.size[depth_axis]):
		return Vector4.ZERO
	for axis in 2:
		var normal := (depth_axis + 1 + axis) % 3
		var along := (depth_axis + 2 - axis) % 3
		var start := maxf(bounds.position[along], removed.position[along])
		var end := minf(bounds.end[along], removed.end[along])
		if end - start <= EPSILON:
			continue
		var center := bounds.get_center()[along]
		if is_equal_approx(bounds.end[normal], removed.position[normal]):
			return Vector4(axis, 1, start - center, end - center)
		if is_equal_approx(bounds.position[normal], removed.end[normal]):
			return Vector4(axis, -1, start - center, end - center)
	return Vector4.ZERO


## 노출 구간에 각진 홈을 두고, 구간 양 끝은 기존 외곽선에 연결한다.
static func outline(half: Vector2, edges: Array[Vector4], seed: int) -> PackedVector2Array:
	var polygon := PackedVector2Array()
	for side in [Vector2i(1, -1), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, -1)]:
		var normal: int = side.x
		var along := 1 - normal
		var direction: int = side.y
		var points: Array[Vector2] = []
		var corner := Vector2.ZERO
		corner[normal] = half[normal] * direction
		corner[along] = -half[along]
		points.append(corner)
		for span in _edge_spans(edges, side):
			var count := maxi(1, ceili((span.y - span.x) / TOOTH_WIDTH))
			for i in count:
				var edge_seed := hash(Vector4i(seed, normal, direction, roundi(span.x * 10000)))
				var start := _tooth_boundary(span, i, count, edge_seed)
				var end := _tooth_boundary(span, i + 1, count, edge_seed)
				var variation := _variation(edge_seed, i + count)
				var rim := corner
				rim[along] = start
				points.append(rim)
				rim[along] = lerpf(start, end, lerpf(0.28, 0.72, variation))
				rim[normal] -= direction * minf(TOOTH_DEPTH * lerpf(0.35, 1.0, variation),
					minf(half[normal] * 0.25, (end - start) * 0.22))
				points.append(rim)
				rim = corner
				rim[along] = end
				points.append(rim)
		var end_corner := corner
		end_corner[along] = half[along]
		points.append(end_corner)
		points.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a[along] < b[along])
		if normal == 1 and direction == 1 or normal == 0 and direction == -1:
			points.reverse()
		for point in points:
			if polygon.is_empty() or not point.is_equal_approx(polygon[-1]):
				polygon.append(point)
	polygon.resize(polygon.size() - 1)  # The last corner duplicates the first.
	return polygon


static func _edge_spans(edges: Array[Vector4], side: Vector2i) -> Array[Vector2]:
	var spans: Array[Vector2] = []
	for edge in edges:
		if int(edge.x) == side.x and int(edge.y) == side.y:
			spans.append(Vector2(edge.z, edge.w))
	spans.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var merged: Array[Vector2] = []
	for span in spans:
		if merged.is_empty() or span.x > merged[-1].y + EPSILON:
			merged.append(span)
		else:
			merged[-1] = Vector2(merged[-1].x, maxf(merged[-1].y, span.y))
	return merged


static func _tooth_boundary(span: Vector2, index: int, count: int, seed: int) -> float:
	var jitter := 0.0
	if index > 0 and index < count:
		jitter = lerpf(-0.3, 0.3, _variation(seed, index))
	return lerpf(span.x, span.y, (index + jitter) / count)


static func _variation(seed: int, index: int) -> float:
	return float(posmod(hash(Vector2i(seed, index)), 997)) / 996.0
