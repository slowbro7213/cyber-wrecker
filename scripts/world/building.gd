class_name Building
extends Node3D
## 철거 대상 아파트 1개 동 (계단식). 층마다 BuildingPlanDB 배치대로 2세대(UnitPlanDB 평면)를 벽식 구조로 생성하고,
## 가운데 코어(계단홀·계단·엘리베이터, 파괴 불가)는 BuildingCore 가 맡는다.
## - 층 f 의 바닥면 y = f * FLOOR_HEIGHT, 천장 슬래브 하단 = 바닥 + CEILING_HEIGHT.
## - 층 f 의 천장 = 층 f+1 의 바닥. 플레이어는 위층부터 천장 → 벽 → 아래층 순으로 철거.
## - 이미 철거 완료된 층(> current_floor)은 생성하지 않는다.
## - 조각(Destructible)으로 만드는 층은 현재 층과 바로 아래층(발밑 슬래브)뿐이다 (LIVE_FLOORS).
##   그 아래는 외피 덩어리(_shell, 충돌 있는 외벽 상자) 하나로 대신하고, 한 층 내려갈 때마다 다음 층을 조각으로 바꾼다.
##   35층 × 2세대 조각을 한꺼번에 만들지 않기 위한 처리다. 코어는 외피와 별개로 1층부터 작업층까지 있다.

signal floor_cleared(floor_index: int)

## 조각으로 생성해 두는 층 수 (현재 층 + 아래층)
const LIVE_FLOORS := 2

const MAT_COLORS := {
	"ceiling": Color(0.72, 0.71, 0.68),
	"wall": Color(0.78, 0.74, 0.66),
	"window": Color(0.55, 0.68, 0.75),
	"door": Color(0.5, 0.36, 0.24),
}

var _alive := {}         # floor -> Array[Destructible]
var _totals := {}        # floor -> int (생성 당시 전체 조각 수, 이미 파괴된 것 포함)
var _lore := {}          # floor -> Array[LoreItem]
var _meshes := {}
var _shapes := {}
var _materials := {}
var _damaged_materials := {}
var _flash_material: StandardMaterial3D
var _weak_material: StandardMaterial3D
var _weak_mesh: SphereMesh
var _collapsing := false
var _shell: StaticBody3D
var _shell_material: StandardMaterial3D
## 계단홀·계단·엘리베이터 (build 에서 생성)
var core: BuildingCore
## 파편/자원 등 일회성 노드를 붙일 부모. 조립하는 쪽(main)에서 주입. 미지정 시 자기 자신.
var fx_root: Node


func build() -> void:
	_init_shared_resources()
	_shell = StaticBody3D.new()
	_shell.name = "Shell"
	_shell.collision_layer = Layers.WORLD
	add_child(_shell)
	core = BuildingCore.new()
	core.name = "Core"
	add_child(core)
	core.build(GameState.current_floor)
	_stream_floors()


## 조각으로 생성된 층 목록 (오름차순)
func built_floors() -> Array:
	var out := _alive.keys()
	out.sort()
	return out


## 외피가 덮는 높이 (0 이면 외피 없음)
func shell_height() -> float:
	return floor_surface_y(_lowest_live_floor())


# ---------------------------------------------------------------- 좌표 헬퍼
static func width() -> float:
	return BuildingPlanDB.bounds().size.x


static func depth() -> float:
	return BuildingPlanDB.bounds().size.y


## 건물 앞면(남쪽) z — 1층 로비 입구가 여기에 있다
static func front_z() -> float:
	return BuildingPlanDB.bounds().end.y


static func floor_surface_y(f: int) -> float:
	return f * Balance.FLOOR_HEIGHT


## 층 f 의 엘리베이터 앞 지점 (전역 좌표). 1층 = 하루 시작 트리거, 작업층 = 도착 지점
func floor_spawn(f: int) -> Vector3:
	var p := BuildingPlanDB.hall_spawn()
	return global_position + Vector3(p.x, floor_surface_y(f) + 0.2, p.y)


## 층 f, 세대 unit_id 의 실(room_id) 중앙 (전역 좌표, 바닥 위 0.2m)
func room_point(f: int, unit_id: String, room_id: String) -> Vector3:
	var p := BuildingPlanDB.room_center(unit_id, room_id)
	return global_position + Vector3(p.x, floor_surface_y(f) + 0.2, p.y)


func floor_progress(f: int) -> float:
	if not _totals.has(f):
		return 1.0
	var total: int = _totals[f]
	return 1.0 - float(_alive[f].size()) / maxf(1.0, total)


func alive_count(f: int) -> int:
	return _alive.get(f, []).size()


# ---------------------------------------------------------------- 생성
func _init_shared_resources() -> void:
	for mat_id in MAT_COLORS:
		var m := StandardMaterial3D.new()
		m.albedo_color = MAT_COLORS[mat_id]
		m.roughness = 0.95
		_materials[mat_id] = m
		var d := StandardMaterial3D.new()
		d.albedo_color = (MAT_COLORS[mat_id] as Color).darkened(0.35)
		d.roughness = 1.0
		_damaged_materials[mat_id] = d
	_shell_material = StandardMaterial3D.new()
	_shell_material.albedo_color = (MAT_COLORS["wall"] as Color).darkened(0.1)
	_shell_material.roughness = 1.0
	_flash_material = StandardMaterial3D.new()
	_flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_material.albedo_color = Color(1, 1, 1, 0.55)
	# TODO(기획): 약점 구체는 임시 표현. 금이 더 심하게 간 균열 표현으로 교체 예정 (Destructible 참고).
	_weak_material = StandardMaterial3D.new()
	_weak_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_weak_material.albedo_color = Color(1.0, 0.55, 0.1)
	_weak_mesh = SphereMesh.new()
	_weak_mesh.radius = 0.12
	_weak_mesh.height = 0.24
	_weak_mesh.radial_segments = 12
	_weak_mesh.rings = 6


## 현재 층 기준으로 필요한 층을 조각으로 만들고, 그 아래를 외피로 갱신
func _stream_floors() -> void:
	for f in range(_lowest_live_floor(), GameState.current_floor + 1):
		if not _alive.has(f):
			_build_floor(f)
	_rebuild_shell()
	if core.top_floor() != GameState.current_floor:
		core.set_top_floor(GameState.current_floor)


func _lowest_live_floor() -> int:
	return maxi(0, GameState.current_floor - LIVE_FLOORS + 1)


## 외피: 평면 직사각형마다 [지면 ~ 조각 층 아래] 높이의 상자. 외벽 바깥면에 맞춰 두께만큼 키운다.
func _rebuild_shell() -> void:
	for c in _shell.get_children():
		c.queue_free()
	var h := shell_height()
	if h <= 0.0:
		return
	var t := Balance.WALL_THICKNESS
	for r: Rect2 in BuildingPlanDB.footprint():
		var box := Vector3(r.size.x + t, h, r.size.y + t)
		var c := r.get_center()
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = box
		col.shape = shape
		col.position = Vector3(c.x, h * 0.5, c.y)
		_shell.add_child(col)
		var mi := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = box
		mesh.material = _shell_material
		mi.mesh = mesh
		mi.position = col.position
		_shell.add_child(mi)


func _build_floor(f: int) -> void:
	_alive[f] = []
	_totals[f] = 0
	_spawn_lore(f)
	var y0 := floor_surface_y(f)
	var slab_y := y0 + Balance.CEILING_HEIGHT + Balance.SLAB_THICKNESS * 0.5
	for piece in ceiling_layout():
		var r: Rect2 = piece["rect"]
		var c := r.get_center()
		_add_piece(f, "f%d_%s" % [f, piece["key"]], "ceiling", Vector3(c.x, slab_y, c.y),
			Vector3(r.size.x, Balance.SLAB_THICKNESS, r.size.y))
	for entry in wall_layout():
		var along: float = entry["len"]
		var on_x: bool = entry["on_x"]
		var h: float = entry["y1"] - entry["y0"]
		var c: Vector2 = entry["center"]
		var box := Vector3(along, h, Balance.WALL_THICKNESS) if on_x else Vector3(Balance.WALL_THICKNESS, h, along)
		var piece := _add_piece(f, "f%d_%s" % [f, entry["key"]], entry["mat"],
			Vector3(c.x, y0 + (entry["y0"] + entry["y1"]) * 0.5, c.y), box)
		if piece != null:
			InteriorDressing.dress_wall_piece(piece, entry)


## 천장 슬래브 타일 목록 (층과 무관한 평면 정보, 건물 좌표). key = "세대_c_사각형_x_z" (조각 id 접미사).
## 세대마다 각 직사각형을 CEILING_TILE_MAX 이하의 균등 타일로 나눈다.
static func ceiling_layout() -> Array:
	var out := []
	for unit: Dictionary in BuildingPlanDB.UNITS:
		var rects := BuildingPlanDB.unit_footprint(unit)
		for ri in rects.size():
			var r: Rect2 = rects[ri]
			var nx := ceili(r.size.x / Balance.CEILING_TILE_MAX - 0.001)
			var nz := ceili(r.size.y / Balance.CEILING_TILE_MAX - 0.001)
			var t := Vector2(r.size.x / nx, r.size.y / nz)
			for ix in nx:
				for iz in nz:
					out.append({"key": "%s_c_%d_%d_%d" % [unit["id"], ri, ix, iz], "unit": unit["id"],
						"rect": Rect2(r.position + Vector2(t.x * ix, t.y * iz), t)})
	return out


## 벽 조각 목록 (층과 무관한 평면 정보, 건물 좌표).
## 벽 선분을 [솔리드 구간 | 개구부] 로 자르고, 각 구간을 WALL_SEG_MAX 이하 폭의 열로 나눈 뒤
## 열마다 세로 구성(_vertical_profile)으로 조각을 만든다. key = "세대_w_벽_열_행".
## span = 그 열의 구간 종류("solid" 또는 개구부 type). 문·창 메쉬 선택에 쓴다 (InteriorDressing).
static func wall_layout() -> Array:
	var out := []
	for unit: Dictionary in BuildingPlanDB.UNITS:
		_append_unit_walls(out, unit)
	return out


static func _append_unit_walls(out: Array, unit: Dictionary) -> void:
	var walls := BuildingPlanDB.unit_walls(unit)
	for wi in walls.size():
		var wall: Dictionary = walls[wi]
		var a: Vector2 = wall["a"]
		var b: Vector2 = wall["b"]
		var on_x := is_equal_approx(a.y, b.y)  # z 고정 → x 방향으로 뻗은 벽
		var s0 := a.x if on_x else a.y
		var s1 := b.x if on_x else b.y
		var fixed := a.y if on_x else a.x
		var col := 0
		for span in split_spans(s0, s1, wall["openings"]):
			var span_len: float = span["s1"] - span["s0"]
			var n := ceili(span_len / Balance.WALL_SEG_MAX - 0.001)
			var w := span_len / n
			for i in n:
				var mid: float = span["s0"] + w * (i + 0.5)
				var center := Vector2(mid, fixed) if on_x else Vector2(fixed, mid)
				var profile := _vertical_profile(span["type"])
				for row in profile.size():
					var part: Array = profile[row]
					out.append({"key": "%s_w_%d_%d_%d" % [unit["id"], wi, col, row], "unit": unit["id"], "mat": part[0],
						"y0": part[1], "y1": part[2], "center": center, "len": w, "on_x": on_x,
						"span": span["type"]})
				col += 1


## 벽 선분 [s0, s1] 을 개구부 기준으로 구간 분할. type "solid" 또는 개구부 type. (BuildingCore 도 사용)
static func split_spans(s0: float, s1: float, openings: Array) -> Array:
	var sorted := openings.duplicate()
	sorted.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p["at"] < q["at"])
	var spans := []
	var cursor := s0
	for o in sorted:
		var o0: float = o["at"] - o["w"] * 0.5
		var o1: float = o["at"] + o["w"] * 0.5
		if o0 - cursor > 0.05:
			spans.append({"s0": cursor, "s1": o0, "type": "solid"})
		spans.append({"s0": o0, "s1": o1, "type": o["type"]})
		cursor = o1
	if s1 - cursor > 0.05:
		spans.append({"s0": cursor, "s1": s1, "type": "solid"})
	return spans


## 구간 종류별 세로 구성: [[재질, 바닥 기준 y0, y1], ...]
static func _vertical_profile(type: String) -> Array:
	var ch := Balance.CEILING_HEIGHT
	match type:
		"door":
			return [["door", 0.0, Balance.DOOR_HEIGHT], ["wall", Balance.DOOR_HEIGHT, ch]]
		"window":
			return [["wall", 0.0, Balance.SILL_HEIGHT], ["window", Balance.SILL_HEIGHT, Balance.DOOR_HEIGHT],
				["wall", Balance.DOOR_HEIGHT, ch]]
		"sliding":
			return [["window", 0.0, Balance.DOOR_HEIGHT], ["wall", Balance.DOOR_HEIGHT, ch]]
	var rows := []
	var rh := ch / Balance.WALL_ROWS
	for r in Balance.WALL_ROWS:
		rows.append(["wall", rh * r, rh * (r + 1)])
	return rows


## 조각을 만든다. 이미 파괴된 조각이면 만들지 않고 null 을 돌려준다.
func _add_piece(f: int, id: String, mat_id: String, pos: Vector3, box_size: Vector3) -> Destructible:
	_totals[f] = int(_totals[f]) + 1
	if f == GameState.current_floor and GameState.destroyed_ids.has(id):
		return null
	var piece := Destructible.new()
	piece.setup(id, f, mat_id, box_size, _get_mesh(box_size), _get_shape(box_size),
		_materials[mat_id], _damaged_materials[mat_id], _flash_material, _weak_material, _weak_mesh)
	piece.position = pos
	add_child(piece)
	piece.broken.connect(_on_piece_broken)
	_alive[f].append(piece)
	return piece


func _get_mesh(box_size: Vector3) -> Mesh:
	if not _meshes.has(box_size):
		var m := BoxMesh.new()
		m.size = box_size - Vector3(0.02, 0.02, 0.02) # 미세한 틈으로 조각 경계 표현
		_meshes[box_size] = m
	return _meshes[box_size]


func _get_shape(box_size: Vector3) -> Shape3D:
	if not _shapes.has(box_size):
		var s := BoxShape3D.new()
		s.size = box_size
		_shapes[box_size] = s
	return _shapes[box_size]


func _spawn_lore(f: int) -> void:
	for entry in LoreDB.ENTRIES:
		if int(entry["floor"]) != f:
			continue
		var item := LoreItem.new()
		var p := BuildingPlanDB.to_world(BuildingPlanDB.get_unit(entry["unit"]), entry["pos"])
		item.position = Vector3(p.x, floor_surface_y(f) + 0.05, p.y)
		add_child(item)
		item.setup(entry)
		if not _lore.has(f):
			_lore[f] = []
		_lore[f].append(item)


# ---------------------------------------------------------------- 파괴 처리
func _on_piece_broken(piece: Destructible, with_drops: bool) -> void:
	var f := piece.floor_index
	_alive[f].erase(piece)
	if f == GameState.current_floor:
		GameState.mark_destroyed(piece.piece_id, piece.material_id)
	var demo: float = Balance.DEMOLITION_PER_PIECE.get(piece.material_id, 1.0)
	if not with_drops:
		demo *= Balance.COLLAPSE_DEMOLITION_RATIO
	GameState.add_demolition(demo)

	var fx_parent := _fx_parent()
	if with_drops:
		Fx.debris(fx_parent, piece.global_position, MAT_COLORS[piece.material_id])
		var luck := Combat.roll_luck(GameState.stats, GameState.rng)
		if luck > 1.0:
			Fx.luck_text(fx_parent, piece.global_position, luck)
			EventBus.luck_triggered.emit(piece.global_position, luck)
		var drops := Combat.roll_drops(piece.material_id, GameState.harvestable(),
			GameState.stat("resource_yield") * luck, GameState.rng,
			Combat.drop_bonuses(GameState.stats, piece.kill_drop_bonus()))
		for res_id in drops:
			var pk := Pickup.new()
			fx_parent.add_child(pk)
			pk.global_position = piece.global_position
			pk.setup(res_id, int(drops[res_id]), global_position.y + floor_surface_y(f))
	EventBus.piece_destroyed.emit(piece, with_drops)
	_check_floor_clear(f)


func _fx_parent() -> Node:
	return fx_root if fx_root != null else self


func _check_floor_clear(f: int) -> void:
	if _collapsing or f != GameState.current_floor:
		return
	if floor_progress(f) < Balance.FLOOR_CLEAR_RATIO:
		return
	# 남은 조각 붕괴
	_collapsing = true
	for piece in _alive[f].duplicate():
		Fx.debris(_fx_parent(), piece.global_position, MAT_COLORS[piece.material_id], 6)
		piece.break_piece(false)
	_collapsing = false
	for item in _lore.get(f, []):
		item.queue_free()
	_lore.erase(f)
	GameState.advance_floor()
	# 붕괴(물리 콜백 안일 수 있음)가 끝난 뒤 다음 아래층을 조각으로 만든다
	_stream_floors.call_deferred()
	floor_cleared.emit(f)
	EventBus.floor_cleared.emit(f)
