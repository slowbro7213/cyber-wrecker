class_name HitCalibrator
extends RefCounted
## 1타당 함께 맞는 조각 수 실측 → ProgressionSim.PIECES_PER_HIT 갱신용.
## 실제 Building(현재 평면)을 만들고, 현재 층의 벽/천장 표면 위 무작위 조준점에서
## AttackController.query_pieces(실제 공격과 같은 질의)로 맞는 조각 수를 센다. 물리 프레임이 필요하므로 await 로 호출한다.

const DEFAULT_RADII := [0.3, 0.4, 0.5, 0.75, 1.0, 1.5]
## 충격파 반지름(공격 반경 × 배율) 후보 → ProgressionSim.SHOCKWAVE_PIECES
const SHOCKWAVE_RADII := [2.0, 4.0, 6.0, 8.0, 12.0, 16.0, 24.0]


## 반환: [[반경, 벽 평균, 천장 평균, 벽 최대], ...]. host 는 씬 트리 안의 Node3D(물리 월드 접근용).
## max_results: 질의 상한 (충격파는 Balance.SHOCKWAVE_MAX_PIECES).
static func measure(host: Node3D, radii: Array = DEFAULT_RADII, samples: int = 400, seed_value: int = 7,
		max_results := 64) -> Array:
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
		var w := _sample(host, walls, float(r), samples, rng, false, max_results)
		var c := _sample(host, ceils, float(r), samples, rng, true, max_results)
		out.append([float(r), w[0], c[0], w[1]])
	b.queue_free()
	return out


static func _sample(host: Node3D, pieces: Array, radius: float, samples: int, rng: RandomNumberGenerator, ceiling: bool,
		max_results: int) -> Array:
	var total := 0
	var mx := 0
	for i in samples:
		var p: Destructible = pieces[rng.randi() % pieces.size()]
		var sz := p.size
		var off := Vector3(rng.randf_range(-0.5, 0.5) * sz.x, rng.randf_range(-0.5, 0.5) * sz.y, rng.randf_range(-0.5, 0.5) * sz.z)
		if ceiling:
			off.y = -sz.y * 0.5          # 천장 아랫면
		elif sz.x < sz.z:
			off.x = sz.x * 0.5           # z 방향 벽의 표면
		else:
			off.z = sz.z * 0.5           # x 방향 벽의 표면
		var n := AttackController.query_pieces(host, p.global_position + off, radius, max_results).size()
		total += n
		mx = maxi(mx, n)
	return [float(total) / samples, mx]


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
