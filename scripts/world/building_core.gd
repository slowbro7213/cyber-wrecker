class_name BuildingCore
extends Node3D
## 계단식 아파트의 코어 (계단홀 + 계단실 + 엘리베이터). 파괴되지 않는 정적 구조(WORLD)다.
## - 1층부터 작업층(GameState.current_floor)까지 층마다 홀 슬래브·코어 벽을 만들고, 작업층 아래 층에는 계단을 놓는다.
## - 작업층에는 지붕(임시 덮개)을 씌운다. 하루 시작 시 플레이어는 작업층 엘리베이터 앞(hall_spawn())으로 바로 온다.
## - 작업층 외곽선을 따라 보이지 않는 벽(Boundary)을 둔다: 벽·창이 뚫려도 건물 밖으로 나가거나 떨어질 수 없다.
## - 계단은 반 층마다 꺾이는 2단 경사로(충돌) + 계단 모양(시각, MultiMesh). CharacterBody3D 는 단차를 못 오르기 때문이다.
## - 계단은 막아 둔다 (사용자 결정: 층 이동은 엘리베이터로만). 층마다 층 참을 뺀 계단 구간 전체(stair_block_volume)를
##   보이지 않는 상자로 채워, 층 참 쪽이든 주변 벽을 부순 틈이든 계단 안으로 들어가지 못하게 한다.
##   상자 둘레 구역(stair_block_zone)에 플레이어가 들어오고 나가면
##   EventBus.stair_block_changed 를 낸다 (HUD 가 로비/작업층 문구를 띄운다).
## - 층을 100% 철거하면(open_descent) 그 층과 아래층의 계단 막이를 풀고, 아래층에 엘리베이터 문을 내고 정지층에 넣는다.
##   플레이어가 아래층으로 내려서면 Building 이 set_top_floor 로 위층 코어를 걷어내고, 막이와 정지층이 원래대로 돌아간다.
## 평면 데이터는 BuildingPlanDB (배율이 적용된 함수만 쓴다). 노드 원점 = 건물 로컬 원점.

## 작업층 외곽 보이지 않는 벽 높이 (바닥 아래 0.5m 부터)
const BOUNDARY_HEIGHT := 6.0
## 계단 막이 상자 높이 (층 바닥부터 위층 바닥까지 = 그 층 계단 부피 전체. 작업층 임시 지붕보다 높다).
## 위층에서 보면 아래층 상자 윗면이 바닥과 같은 높이라, 계단 구멍이 평평한 바닥처럼 막힌다.
const STAIR_BLOCK_HEIGHT := Balance.FLOOR_HEIGHT
## 계단 막이 상자를 둘레 벽 중심선에서 들이는 거리 (벽 두께 절반 + 여유). 계단실 쪽 벽 겹을 조준할 수 있게 벽과 겹치지 않는다
const STAIR_BLOCK_INSET := Balance.WALL_THICKNESS * 0.5 + 0.05
## 안내 구역: 층 참 쪽으로 STAIR_BLOCK_ZONE_DEPTH, 나머지 둘레로 STAIR_BLOCK_ZONE_MARGIN 만큼 상자보다 넓다.
## 둘레 여유는 STAIR_BLOCK_INSET 보다 작게 두어, 벽이 멀쩡하면 옆 세대·홀에서는 구역에 닿지 않는다
const STAIR_BLOCK_ZONE_DEPTH := 0.8
const STAIR_BLOCK_ZONE_MARGIN := 0.2

var elevator: Elevator

var _top := -1
var _floors := {}          # 층 -> StaticBody3D (그 층의 슬래브·벽·계단)
var _steps: MultiMeshInstance3D
var _boundary: StaticBody3D
var _surfaces := SurfaceMaterials.new()   # 홀 벽·슬래브·계단 표면 (core_* skin)
var _mat_floor: Material
var _stair_blocks := {}    # 층 -> [막이 StaticBody3D, 안내 구역 Area3D]
var _descent_floor := -1   # 철거 완료 후 내려갈 층 (엘리베이터 문을 내는 층, -1 = 없음)


func build(top_floor: int) -> void:
	_mat_floor = _surfaces.get_material("core_slab", Vector3.ZERO, false)
	_steps = MultiMeshInstance3D.new()
	_steps.name = "StairSteps"
	add_child(_steps)

	_build_boundary()

	elevator = Elevator.new()
	elevator.name = "Elevator"
	add_child(elevator)
	var door := _elevator_door()
	elevator.setup(BuildingPlanDB.shaft(), door[0], door[1], BuildingPlanDB.elevator_call_panel(), self)
	set_top_floor(top_floor)


## 작업층이 바뀌면(층 철거) 위층 코어를 걷어내고 새 작업층을 다시 만든다. -1 = 전부 철거.
func set_top_floor(top_floor: int) -> void:
	_descent_floor = -1
	for f: int in _floors.keys():
		if f >= top_floor:
			(_floors[f] as Node).queue_free()
			_floors.erase(f)
			_stair_blocks.erase(f)
	_top = top_floor
	if _top < 0:
		_boundary.collision_layer = 0
		elevator.visible = false
		return
	for f in range(0, _top + 1):
		if not _floors.has(f):
			_build_floor(f)
	_boundary.position.y = floor_y(_top)
	var stops: Array[int] = [0]
	if _top > 0:
		stops.append(_top)
	elevator.set_stops(stops)
	_rebuild_steps()


func top_floor() -> int:
	return _top


## 작업층(_top)을 100% 철거함 → 아래층으로 직접 내려갈 수 있게 한다: 작업층·아래층 계단 막이를 풀고,
## 아래층 코어를 엘리베이터 문이 있게 다시 만들어 정지층에 넣는다. 1층(로비)이 작업층이면 아무것도 하지 않는다.
func open_descent() -> void:
	if _top <= 0:
		return
	var below := _top - 1
	_descent_floor = below
	if _floors.has(below):
		(_floors[below] as Node).queue_free()
		_floors.erase(below)
	_build_floor(below)
	set_stairs_blocked(_top, false)
	set_stairs_blocked(below, false)
	var stops: Array[int] = [0, below, _top]
	if below == 0:
		stops = [0, _top]
	elevator.set_stops(stops)


## 층 f 의 계단 막이(상자 + 안내 구역)를 켜고 끈다
func set_stairs_blocked(f: int, blocked: bool) -> void:
	var pair: Array = _stair_blocks.get(f, [])
	if pair.is_empty():
		return
	(pair[0] as StaticBody3D).collision_layer = Layers.WORLD if blocked else 0
	(pair[1] as Area3D).set_deferred("monitoring", blocked)   # 끄면 안에 있던 플레이어에 exited 가 나간다


func is_stairs_blocked(f: int) -> bool:
	var pair: Array = _stair_blocks.get(f, [])
	return not pair.is_empty() and (pair[0] as StaticBody3D).collision_layer != 0


## 층 f 의 계단홀 위 한 점 (건물 로컬, 바닥 위 0.2m)
func hall_point(f: int) -> Vector3:
	var p := BuildingPlanDB.hall_spawn()
	return Vector3(p.x, floor_y(f) + 0.2, p.y)


static func floor_y(f: int) -> float:
	return f * Balance.FLOOR_HEIGHT


## 계단 막이 벽이 서는 z (층 참 북쪽 끝 = 오르는 계단·내려가는 계단이 시작하는 곳, 건물 로컬)
static func stair_block_z() -> float:
	return BuildingPlanDB.stair().end.y - BuildingPlanDB.stair_landing_depth()


## 계단 막이 상자 (xz 평면, 건물 로컬): 층 참을 뺀 계단 구간(경사로 + 중간 참), 둘레 벽에서 STAIR_BLOCK_INSET 만큼 안쪽
static func stair_block_volume() -> Rect2:
	var s := BuildingPlanDB.stair()
	var i := STAIR_BLOCK_INSET
	return Rect2(s.position.x + i, s.position.y + i, s.size.x - i * 2.0, stair_block_z() - s.position.y - i)


## 계단 막이 안내 구역 (xz 평면, 건물 로컬): 상자 + 둘레 여유 + 층 참 쪽 STAIR_BLOCK_ZONE_DEPTH
static func stair_block_zone() -> Rect2:
	var v := stair_block_volume().grow(STAIR_BLOCK_ZONE_MARGIN)
	v.size.y = stair_block_z() + STAIR_BLOCK_ZONE_DEPTH - v.position.y
	return v


## 계단 경사로 [칸 x0, x1, 시작 z, 끝 z, 시작 높이(층 기준), 끝 높이] — 층 f 에서 f+1 로
static func flights() -> Array:
	var s := BuildingPlanDB.stair()
	var d := BuildingPlanDB.stair_landing_depth()
	var split := BuildingPlanDB.stair_split_x()
	var z_floor := s.end.y - d          # 층 참 북쪽 끝
	var z_mid := s.position.y + d       # 중간 참 남쪽 끝
	var half := Balance.FLOOR_HEIGHT * 0.5
	return [
		[split, s.end.x, z_floor, z_mid, 0.0, half],               # 동쪽 칸: 북쪽으로 오른다
		[s.position.x, split, z_mid, z_floor, half, Balance.FLOOR_HEIGHT],  # 서쪽 칸: 남쪽으로 오른다
	]


# ---------------------------------------------------------------- 생성
func _build_floor(f: int) -> void:
	var body := StaticBody3D.new()
	body.name = "CoreF%d" % f
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	add_child(body)
	_floors[f] = body
	var y := floor_y(f)
	var t := Balance.SLAB_THICKNESS
	var stair := BuildingPlanDB.stair()
	var d := BuildingPlanDB.stair_landing_depth()
	var halls := BuildingPlanDB.hall()
	# 슬래브 (1층은 지면)
	if f > 0:
		for h: Rect2 in halls:
			_slab(body, h, y - t)
		_slab(body, Rect2(stair.position.x, stair.end.y - d, stair.size.x, d), y - t)   # 층 참
	# 벽
	for w: Dictionary in BuildingPlanDB.core_walls():
		_wall(body, w, f)
	if f < _top:
		# 중간 참 + 경사로 2개
		_slab(body, Rect2(stair.position.x, stair.position.y, stair.size.x, d), y + Balance.FLOOR_HEIGHT * 0.5 - t)
		for fl: Array in flights():
			_ramp(body, fl, y)
	_stair_block(body, f)
	if f == _top:
		# 작업층 지붕 (위층이 철거된 자리의 임시 덮개)
		var roof_y := y + Balance.CEILING_HEIGHT
		for h: Rect2 in halls:
			_slab(body, h, roof_y)
		_slab(body, stair, roof_y)
		_slab(body, BuildingPlanDB.shaft(), roof_y)


func _slab(body: StaticBody3D, r: Rect2, y_bottom: float) -> void:
	var t := Balance.SLAB_THICKNESS
	var c := r.get_center()
	StaticGeo.add_box(body, Transform3D(Basis.IDENTITY, Vector3(c.x, y_bottom + t * 0.5, c.y)),
		Vector3(r.size.x, t, r.size.y), _mat_floor)


## 코어 벽: 층 높이 전체. 개구부는 when 조건에 맞는 층에서만 뚫리고 위는 인방 벽.
## 홀 쪽은 도장(core_wall), 건물 바깥에 닿는 면은 외벽 마감(core_facade).
func _wall(body: StaticBody3D, w: Dictionary, f: int) -> void:
	var a: Vector2 = w["a"]
	var b: Vector2 = w["b"]
	var on_x := is_equal_approx(a.y, b.y)
	var openings := []
	for o: Dictionary in w["openings"]:
		if _opening_active(o["when"], f):
			openings.append({"at": o["at"], "w": o["w"], "type": "door"})
	var y := floor_y(f)
	var th := Balance.WALL_THICKNESS
	var fh := Balance.FLOOR_HEIGHT
	for span in Building.split_spans(a.x if on_x else a.y, b.x if on_x else b.y, openings):
		var s0: float = span["s0"]
		var s1: float = span["s1"]
		var y0 := y if span["type"] == "solid" else y + Balance.DOOR_HEIGHT
		var mid := (s0 + s1) * 0.5
		var c := Vector2(mid, a.y) if on_x else Vector2(a.x, mid)
		var size := Vector3(s1 - s0, y + fh - y0, th) if on_x else Vector3(th, y + fh - y0, s1 - s0)
		StaticGeo.add_box(body, Transform3D(Basis.IDENTITY, Vector3(c.x, (y0 + y + fh) * 0.5, c.y)), size,
			_wall_material(c, on_x))


## 벽 양옆 중 건물 밖인 쪽이 있으면 그쪽 면만 외벽 마감
func _wall_material(c: Vector2, on_x: bool) -> Material:
	var normal := Vector2(0, 1) if on_x else Vector2(1, 0)
	var probe := Balance.WALL_THICKNESS * 1.25
	var out_pos := not BuildingPlanDB.is_inside_building(c + normal * probe)
	var out_neg := not BuildingPlanDB.is_inside_building(c - normal * probe)
	if out_pos == out_neg:
		return _surfaces.get_material("core_wall", Vector3.ZERO, false)
	var outward := normal if out_pos else -normal
	return _surfaces.get_material("core_facade", Vector3(outward.x, 0.0, outward.y), false,
		FacadeDB.CORE_BAND)


func _opening_active(when: String, f: int) -> bool:
	match when:
		"ground":
			return f == 0
		"stops":
			return f == 0 or f == _top or f == _descent_floor
	return true


## 계단 막이: 계단 구간을 채우는 보이지 않는 상자(이 층 몸체, WORLD) + 둘레 안내 구역(Area3D, 플레이어 감지)
func _stair_block(body: StaticBody3D, f: int) -> void:
	var v := stair_block_volume()
	var y := floor_y(f)
	var h := STAIR_BLOCK_HEIGHT
	var block := StaticBody3D.new()
	block.name = "StairBlock"
	block.collision_layer = Layers.WORLD
	block.collision_mask = 0
	body.add_child(block)
	StaticGeo.add_box(block, Transform3D(Basis.IDENTITY, Vector3(v.get_center().x, y + h * 0.5, v.get_center().y)),
		Vector3(v.size.x, h, v.size.y), null)
	var zone := Area3D.new()
	zone.name = "StairBlockZone"
	zone.collision_layer = 0
	zone.collision_mask = Layers.PLAYER
	zone.monitorable = false
	var r := stair_block_zone()
	var shape := BoxShape3D.new()
	shape.size = Vector3(r.size.x, 2.0, r.size.y)
	var col := CollisionShape3D.new()
	col.shape = shape
	zone.add_child(col)
	body.add_child(zone)
	zone.position = Vector3(r.get_center().x, y + 1.0, r.get_center().y)
	zone.body_entered.connect(func(_b: Node3D) -> void: EventBus.stair_block_changed.emit(f, true))
	zone.body_exited.connect(func(_b: Node3D) -> void: EventBus.stair_block_changed.emit(f, false))
	_stair_blocks[f] = [block, zone]


## 경사로: 윗면이 (z0, y0) → (z1, y1) 을 지나는 판 (계단 밑판). 단 모양은 _rebuild_steps 가 위에 얹는다.
func _ramp(body: StaticBody3D, fl: Array, y: float) -> void:
	var t := Balance.SLAB_THICKNESS
	var p0 := Vector3(0, y + float(fl[4]), fl[2])
	var p1 := Vector3(0, y + float(fl[5]), fl[3])
	var dir := (p1 - p0).normalized()
	var up := Vector3(0, absf(dir.z), -dir.y * signf(dir.z)).normalized()
	var basis := Basis(up.cross(dir), up, dir)
	var center := (p0 + p1) * 0.5 - up * t * 0.5
	center.x = (float(fl[0]) + float(fl[1])) * 0.5
	StaticGeo.add_box(body, Transform3D(basis, center),
		Vector3(float(fl[1]) - float(fl[0]), t, p0.distance_to(p1)), _mat_floor)


## 계단 단 모양: 작업층 아래 모든 층의 경사로 위에 단을 쌓는다 (MultiMesh 하나)
func _rebuild_steps() -> void:
	var n := BuildingPlanDB.STAIR_STEPS
	var fls := flights()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var width: float = float(fls[0][1]) - float(fls[0][0])
	var run: float = absf(float(fls[0][3]) - float(fls[0][2])) / n
	var rise := Balance.FLOOR_HEIGHT * 0.5 / n
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, rise, run)
	mesh.material = _mat_floor
	mm.mesh = mesh
	mm.instance_count = maxi(0, _top) * fls.size() * n
	var i := 0
	for f in range(0, maxi(0, _top)):
		for fl: Array in fls:
			var x := (float(fl[0]) + float(fl[1])) * 0.5
			var z0: float = fl[2]
			var dz: float = (float(fl[3]) - z0) / n
			for k in n:
				# k 번째 단: 윗면 높이 = 시작 + rise*(k+1), 앞뒤 길이 run
				var top_y := floor_y(f) + float(fl[4]) + rise * (k + 1)
				var pos := Vector3(x, top_y - rise * 0.5, z0 + dz * (k + 0.5))
				mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pos))
				i += 1
	_steps.multimesh = mm


func _elevator_door() -> Array:
	for w: Dictionary in BuildingPlanDB.core_walls():
		for o: Dictionary in w["openings"]:
			if o["when"] == "stops":
				return [Vector2(o["at"], (w["a"] as Vector2).y), float(o["w"])]
	push_error("BuildingPlanDB 코어 벽에 승강기 문(when=stops)이 없음")
	return [Vector2.ZERO, 1.0]


## 작업층 외곽 보이지 않는 벽: 외벽 바깥면 바로 밖에 얇은 판. 작업층 바닥 아래 0.5m ~ 위 BOUNDARY_HEIGHT.
## 벽 조각보다 바깥이라 조준(레이)은 조각에 먼저 닿는다. 높이는 set_top_floor 에서 작업층에 맞춘다.
func _build_boundary() -> void:
	_boundary = StaticBody3D.new()
	_boundary.name = "Boundary"
	_boundary.collision_layer = Layers.WORLD
	_boundary.collision_mask = 0
	add_child(_boundary)
	var h := BOUNDARY_HEIGHT
	var gap := Balance.WALL_THICKNESS * 0.5 + 0.05
	for seg: Dictionary in BuildingPlanDB.outline():
		var a: Vector2 = seg["a"]
		var b: Vector2 = seg["b"]
		var n: Vector2 = seg["out"]
		var c := (a + b) * 0.5 + n * (gap + 0.05)
		var length := a.distance_to(b) + (gap + 0.1) * 2.0   # 모서리 틈 없이 겹치게
		var size := Vector3(length, h, 0.1) if is_zero_approx(n.x) else Vector3(0.1, h, length)
		StaticGeo.add_box(_boundary, Transform3D(Basis.IDENTITY, Vector3(c.x, h * 0.5 - 0.5, c.y)), size, null)
