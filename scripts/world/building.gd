class_name Building
extends Node3D
## 철거 대상 아파트 1개 동. 층마다 UnitPlanDB 평면(32평형 1세대)을 벽식 구조로 생성한다.
## - 층 f 의 바닥면 y = f * FLOOR_HEIGHT, 천장 슬래브 하단 = 바닥 + CEILING_HEIGHT.
## - 층 f 의 천장 = 층 f+1 의 바닥. 플레이어는 위층부터 천장 → 벽 → 아래층 순으로 철거.
## - 이미 철거 완료된 층(> current_floor)은 생성하지 않는다.

signal floor_cleared(floor_index: int)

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
## 파편/자원 등 일회성 노드를 붙일 부모. 조립하는 쪽(main)에서 주입. 미지정 시 자기 자신.
var fx_root: Node


func build() -> void:
	_init_shared_resources()
	for f in range(0, GameState.current_floor + 1):
		_build_floor(f)
	_spawn_lore()


# ---------------------------------------------------------------- 좌표 헬퍼
static func width() -> float:
	return UnitPlanDB.bounds().size.x


static func depth() -> float:
	return UnitPlanDB.bounds().size.y


static func floor_surface_y(f: int) -> float:
	return f * Balance.FLOOR_HEIGHT


func floor_spawn(f: int) -> Vector3:
	var p := UnitPlanDB.SPAWN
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
	_flash_material = StandardMaterial3D.new()
	_flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_material.albedo_color = Color(1, 1, 1, 0.55)
	_weak_material = StandardMaterial3D.new()
	_weak_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_weak_material.albedo_color = Color(1.0, 0.55, 0.1)
	_weak_mesh = SphereMesh.new()
	_weak_mesh.radius = 0.12
	_weak_mesh.height = 0.24
	_weak_mesh.radial_segments = 12
	_weak_mesh.rings = 6


func _build_floor(f: int) -> void:
	_alive[f] = []
	_totals[f] = 0
	var y0 := floor_surface_y(f)
	var slab_y := y0 + Balance.CEILING_HEIGHT + Balance.SLAB_THICKNESS * 0.5
	for piece in ceiling_layout():
		var r: Rect2 = piece["rect"]
		var c := r.get_center()
		_add_piece(f, "f%d_c_%s" % [f, piece["key"]], "ceiling", Vector3(c.x, slab_y, c.y),
			Vector3(r.size.x, Balance.SLAB_THICKNESS, r.size.y))
	for piece in wall_layout():
		var along: float = piece["len"]
		var on_x: bool = piece["on_x"]
		var h: float = piece["y1"] - piece["y0"]
		var c: Vector2 = piece["center"]
		var box := Vector3(along, h, Balance.WALL_THICKNESS) if on_x else Vector3(Balance.WALL_THICKNESS, h, along)
		_add_piece(f, "f%d_w_%s" % [f, piece["key"]], piece["mat"],
			Vector3(c.x, y0 + (piece["y0"] + piece["y1"]) * 0.5, c.y), box)


## 천장 슬래브 타일 목록 (층과 무관한 평면 정보). key 는 조각 id 접미사.
## 각 직사각형을 CEILING_TILE_MAX 이하의 균등 타일로 나눈다.
static func ceiling_layout() -> Array:
	var out := []
	for ri in UnitPlanDB.FOOTPRINT.size():
		var r: Rect2 = UnitPlanDB.FOOTPRINT[ri]
		var nx := ceili(r.size.x / Balance.CEILING_TILE_MAX - 0.001)
		var nz := ceili(r.size.y / Balance.CEILING_TILE_MAX - 0.001)
		var t := Vector2(r.size.x / nx, r.size.y / nz)
		for ix in nx:
			for iz in nz:
				out.append({"key": "%d_%d_%d" % [ri, ix, iz],
					"rect": Rect2(r.position + Vector2(t.x * ix, t.y * iz), t)})
	return out


## 벽 조각 목록 (층과 무관한 평면 정보).
## 벽 선분을 [솔리드 구간 | 개구부] 로 자르고, 각 구간을 WALL_SEG_MAX 이하 폭의 열로 나눈 뒤
## 열마다 세로 구성(_vertical_profile)으로 조각을 만든다. key = "벽_열_행".
static func wall_layout() -> Array:
	var out := []
	for wi in UnitPlanDB.WALLS.size():
		var wall: Dictionary = UnitPlanDB.WALLS[wi]
		var a: Vector2 = wall["a"]
		var b: Vector2 = wall["b"]
		var on_x := is_equal_approx(a.y, b.y)  # z 고정 → x 방향으로 뻗은 벽
		var s0 := a.x if on_x else a.y
		var s1 := b.x if on_x else b.y
		var fixed := a.y if on_x else a.x
		var col := 0
		for span in _wall_spans(s0, s1, wall["openings"]):
			var span_len: float = span["s1"] - span["s0"]
			var n := ceili(span_len / Balance.WALL_SEG_MAX - 0.001)
			var w := span_len / n
			for i in n:
				var mid: float = span["s0"] + w * (i + 0.5)
				var center := Vector2(mid, fixed) if on_x else Vector2(fixed, mid)
				var profile := _vertical_profile(span["type"])
				for row in profile.size():
					var part: Array = profile[row]
					out.append({"key": "%d_%d_%d" % [wi, col, row], "mat": part[0],
						"y0": part[1], "y1": part[2], "center": center, "len": w, "on_x": on_x})
				col += 1
	return out


## 벽 선분 [s0, s1] 을 개구부 기준으로 구간 분할. type "solid" 또는 개구부 type.
static func _wall_spans(s0: float, s1: float, openings: Array) -> Array:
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


func _add_piece(f: int, id: String, mat_id: String, pos: Vector3, box_size: Vector3) -> void:
	_totals[f] = int(_totals[f]) + 1
	if f == GameState.current_floor and GameState.destroyed_ids.has(id):
		return
	var piece := Destructible.new()
	piece.setup(id, f, mat_id, box_size, _get_mesh(box_size), _get_shape(box_size),
		_materials[mat_id], _damaged_materials[mat_id], _flash_material, _weak_material, _weak_mesh)
	piece.position = pos
	add_child(piece)
	piece.broken.connect(_on_piece_broken)
	_alive[f].append(piece)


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


func _spawn_lore() -> void:
	for entry in LoreDB.ENTRIES:
		var f := int(entry["floor"])
		if f > GameState.current_floor:
			continue
		var item := LoreItem.new()
		var p: Vector2 = entry["pos"]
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
		GameState.mark_destroyed(piece.piece_id)
	var demo: float = Balance.DEMOLITION_PER_PIECE.get(piece.material_id, 1.0)
	if not with_drops:
		demo *= Balance.COLLAPSE_DEMOLITION_RATIO
	GameState.add_demolition(demo)

	var fx_parent := _fx_parent()
	if with_drops:
		Fx.debris(fx_parent, piece.global_position, MAT_COLORS[piece.material_id])
		var drops := Combat.roll_drops(piece.material_id, GameState.harvestable(), GameState.stat("resource_yield"), GameState.rng)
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
	floor_cleared.emit(f)
	EventBus.floor_cleared.emit(f)
