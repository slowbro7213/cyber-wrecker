class_name Building
extends Node3D
## 철거 대상 아파트 1개 동. 벽식 구조를 절차적으로 생성한다.
## - 층 f 의 바닥면 y = f * FLOOR_HEIGHT, 천장 슬래브는 층 상단.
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
	return Balance.CELL * Balance.BUILDING_CELLS_X


static func depth() -> float:
	return Balance.CELL * Balance.BUILDING_CELLS_Z


static func floor_surface_y(f: int) -> float:
	return f * Balance.FLOOR_HEIGHT


func floor_spawn(f: int) -> Vector3:
	return global_position + Vector3(-2.0, floor_surface_y(f) + 0.2, 1.0)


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
	var H := Balance.FLOOR_HEIGHT
	var S := Balance.SLAB_THICKNESS
	var C := Balance.CELL
	var hw := width() * 0.5
	var hd := depth() * 0.5

	# 천장 슬래브 타일
	for ix in Balance.BUILDING_CELLS_X:
		for iz in Balance.BUILDING_CELLS_Z:
			var pos := Vector3(-hw + C * (ix + 0.5), y0 + H - S * 0.5, -hd + C * (iz + 0.5))
			_add_piece(f, "f%d_c_%d_%d" % [f, ix, iz], "ceiling", pos, Vector3(C, S, C))

	# 벽 세그먼트 (높이 방향 WALL_ROWS 분할)
	var wall_h := (H - S) / Balance.WALL_ROWS
	var segs := _wall_layout()
	for si in segs.size():
		var seg: Dictionary = segs[si]
		var p: Vector2 = seg["p"]
		var seg_size := Vector3(C, wall_h, Balance.WALL_THICKNESS) if seg["ax"] else Vector3(Balance.WALL_THICKNESS, wall_h, C)
		for r in Balance.WALL_ROWS:
			var mats: Array = seg["m"]
			var pos := Vector3(p.x, y0 + wall_h * (r + 0.5), p.y)
			_add_piece(f, "f%d_w_%d_%d" % [f, si, r], mats[mini(r, mats.size() - 1)], pos, seg_size)


## 세대 배치 (평면). ax=true 면 x축 방향 벽. m = [아래 행 재질, 위 행 재질]
func _wall_layout() -> Array:
	var segs := []
	var C := Balance.CELL
	var hw := width() * 0.5
	var hd := depth() * 0.5
	# 외벽 (앞/뒤: 창문 포함)
	for ix in Balance.BUILDING_CELLS_X:
		var x := -hw + C * (ix + 0.5)
		var top := "window" if ix % 2 == 0 else "wall"
		segs.append({"p": Vector2(x, hd), "ax": true, "m": ["wall", top]})
		segs.append({"p": Vector2(x, -hd), "ax": true, "m": ["wall", top]})
	# 외벽 (측면)
	for iz in Balance.BUILDING_CELLS_Z:
		var z := -hd + C * (iz + 0.5)
		segs.append({"p": Vector2(-hw, z), "ax": false, "m": ["wall", "wall"]})
		segs.append({"p": Vector2(hw, z), "ax": false, "m": ["wall", "wall"]})
	# 복도 벽 (z = -1), 홀수 칸은 현관문
	for ix in Balance.BUILDING_CELLS_X:
		var x := -hw + C * (ix + 0.5)
		segs.append({"p": Vector2(x, -1.0), "ax": true, "m": ["door", "wall"] if ix % 2 == 1 else ["wall", "wall"]})
	# 세대 간 내력벽 (x = -4, 0, 4), z 중앙 칸은 방문
	for wx in [-4.0, 0.0, 4.0]:
		for iz in Balance.BUILDING_CELLS_Z:
			var z := -hd + C * (iz + 0.5)
			segs.append({"p": Vector2(wx, z), "ax": false, "m": ["door", "wall"] if iz == 3 else ["wall", "wall"]})
	return segs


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
