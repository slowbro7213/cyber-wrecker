class_name HitCalibrator
extends RefCounted
## 1타당 함께 맞는 조각 수 실측 → ProgressionSim.PIECES_PER_HIT 갱신용.
## 실제 Building(현재 평면)을 만들고, 현재 층의 벽/천장 표면 위 무작위 조준점에서
## AttackController.query_cell_hits로 세대 안 시점에서 드러난 셀 수를 센다.

const DEFAULT_RADII := [0.1, 0.15, 0.2, 0.3, 0.5, 0.75, 1.0, 1.5]
## 충격파 반지름(공격 반경 × 배율) 후보 → ProgressionSim.SHOCKWAVE_PIECES
const SHOCKWAVE_RADII := [2.0, 4.0, 6.0, 8.0, 12.0, 16.0, 24.0]


## 반환: [[반경, 벽 평균, 천장 평균, 벽 최대], ...]. host 는 씬 트리 안의 Node3D(물리 월드 접근용).
static func measure(host: Node3D, radii: Array = DEFAULT_RADII, samples: int = 400, seed_value: int = 7) -> Array:
	var b := Building.new()
	host.add_child(b)
	b.build()
	await host.get_tree().physics_frame
	await host.get_tree().physics_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var live: Array = b._alive[GameState.current_floor]
	var walls := live.filter(func(p: Destructible) -> bool: return p.material_id != "ceiling")
	var ceils := live.filter(func(p: Destructible) -> bool: return p.material_id == "ceiling")
	var out := []
	for r in radii:
		var w := _sample(host, walls, float(r), samples, rng, false)
		var c := _sample(host, ceils, float(r), samples, rng, true)
		out.append([float(r), w[0], c[0], w[1]])
	b.queue_free()
	return out


static func _sample(host: Node3D, pieces: Array, radius: float, samples: int,
		rng: RandomNumberGenerator, ceiling: bool) -> Array:
	var total := 0
	var mx := 0
	var rooms := BuildingPlanDB.footprint()
	var done := 0
	var tries := 0
	while done < samples and tries < samples * 50:
		tries += 1
		var p: Destructible = pieces[rng.randi() % pieces.size()]
		var sz := p.size
		var off := Vector3(rng.randf_range(-0.5, 0.5) * sz.x, rng.randf_range(-0.5, 0.5) * sz.y, rng.randf_range(-0.5, 0.5) * sz.z)
		var n := Vector3.DOWN                        # 천장 아랫면
		if not ceiling:
			var side := 1.0 if rng.randf() < 0.5 else -1.0
			n = Vector3(side, 0, 0) if sz.x < sz.z else Vector3(0, 0, side)   # 벽 두께 방향의 한쪽 면
		off -= off * n.abs()
		off += n * (sz * n.abs()).length() * 0.5
		var point := p.global_position + off
		# 실제 플레이처럼 세대 안(바닥 위 눈높이 근처)에서 드러난 겹을 조준한 경우만 센다
		var eye := point + n * 1.5
		var eye_local := eye - host.global_position
		if not _in_rects(rooms, Vector2(eye_local.x, eye_local.z)) or not p.is_exposed_from(eye):
			continue
		if p.material_id == "window":
			var ray := PhysicsRayQueryParameters3D.create(eye, point - n * 0.3,
				Layers.WORLD | Layers.DESTRUCTIBLE)
			var surface := host.get_world_3d().direct_space_state.intersect_ray(ray)
			if surface.get("collider") != p:
				continue
			point = surface["position"]
		var hit := AttackController.query_cell_hits(host, point, radius, eye).size()
		total += hit
		mx = maxi(mx, hit)
		done += 1
	return [float(total) / maxi(1, done), mx]


static func _in_rects(rects: Array[Rect2], p: Vector2) -> bool:
	for r in rects:
		if r.has_point(p):
			return true
	return false


## PIECES_PER_HIT / SHOCKWAVE_PIECES 에 붙여 넣을 형식 (벽 평균 기준)
static func format_table(rows: Array, table_name := "PIECES_PER_HIT") -> PackedStringArray:
	var lines: PackedStringArray = []
	lines.append("반경 | 벽 평균 | 천장 평균 | 벽 최대")
	var pairs: PackedStringArray = []
	for r in rows:
		lines.append("%.2f | %.2f | %.2f | %d" % r)
		pairs.append("[%s, %.1f]" % [str(r[0]), r[1]])
	lines.append("")
	lines.append("ProgressionSim.%s 갱신값:" % table_name)
	lines.append("	" + ", ".join(pairs) + ",")
	return lines
