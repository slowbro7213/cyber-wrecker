class_name InteriorDressing
extends RefCounted
## 벽 조각(Destructible)에 내피 키트 메쉬를 입힌다. 어떤 메쉬를 쓸지는 InteriorModelDB 에 있다.
## - 문·창 조각: 상자 대신 문짝·창 메쉬로 보이고(Destructible.use_model), 문틀은 장식으로 붙는다.
## - 맨 윗줄 벽 조각: 실내 쪽 면마다 천장 몰딩을 붙인다.
## 메쉬는 모두 조각의 자식이다. 창은 유리판과 창틀의 실제 형상으로 충돌한다.
## 키트 메쉬 좌표: 원점 = 바닥(창은 창대) + 벽 두께 중심면, +X = 벽 방향, +Z = 실내 쪽.

const _ROOM_PROBE := 0.3  # 벽 중심선에서 이만큼 떨어진 점이 세대 안이면 그쪽이 실내

static var _meshes: Dictionary = {}  # 메쉬 이름 -> Mesh
static var _swaps: Dictionary = {}   # Material -> 손상 Material
static var _stage_meshes: Dictionary = {}  # "메쉬 이름|재질" -> Array[Mesh]
static var _window_panes: Dictionary[String, Array] = {}
static var _window_frames: Dictionary[String, Shape3D] = {}


## 벽 조각 하나를 꾸민다. entry = Building.wall_layout() 항목.
static func dress_wall_piece(piece: Destructible, entry: Dictionary, glass_state := {}) -> void:
	var on_x: bool = entry["on_x"]
	var sides := room_sides(entry["center"], on_x)
	var h: float = entry["y1"] - entry["y0"]
	var along: float = entry["len"]
	if entry["mat"] != "wall":
		var names := InteriorModelDB.opening_models(entry["span"], along)
		if not names.is_empty():
			var facing: float = sides[0] if not sides.is_empty() else 1.0
			var xf := Transform3D(facing_basis(on_x, facing), Vector3(0.0, -h * 0.5, 0.0))
			var model := mesh(names[0])
			var stages := stage_meshes(names[0], entry["mat"])
			piece.use_model(model, xf, damaged_swaps(), stages)
			if entry["mat"] == "window" and not stages.is_empty():
				if not _window_panes.has(names[0]):
					_window_panes[names[0]] = WindowGlass.pane_definitions(
						model, InteriorModelDB.STAGE_MATERIALS["glass"])
					_window_frames[names[0]] = stages[0].create_trimesh_shape()
				var panes: Array[Dictionary] = []
				panes.assign(_window_panes[names[0]])
				if not panes.is_empty():
					piece.enable_window_glass(panes, _window_frames[names[0]], glass_state)
			for i in range(1, names.size()):
				piece.add_decor(mesh(names[i]), xf)
	if bool(entry.get("top_row", is_equal_approx(float(entry["y1"]), Balance.CEILING_HEIGHT))):
		var stretch := Basis.from_scale(Vector3(along / InteriorModelDB.MOLDING_LENGTH, 1.0, 1.0))
		var normal := Vector3(0.0, 0.0, 1.0) if on_x else Vector3(1.0, 0.0, 0.0)
		var molding_sides := sides
		if int(entry.get("layers", 1)) > 1:
			molding_sides = finish_sides(entry)
		var half: float = float(entry.get("thick", Balance.WALL_THICKNESS)) * 0.5
		for side: float in molding_sides:
			# 몰딩은 천장면(천장고)에 붙는다. 외벽 윗줄은 슬래브 두께만큼 더 올라가 있으므로 조각 꼭대기가 아니다.
			var ceiling_local := Balance.CEILING_HEIGHT - (float(entry["y0"]) + float(entry["y1"])) * 0.5
			var pos := Vector3(0.0, ceiling_local, 0.0) + normal * side * half
			piece.add_decor(mesh(InteriorModelDB.CROWN_MOLDING),
				Transform3D(facing_basis(on_x, side) * stretch, pos))


## 벽의 어느 쪽이 세대 안(실내)인지. +1 = 벽 법선(+z 또는 +x) 쪽, -1 = 반대쪽. 외벽이면 한쪽만 나온다.
static func room_sides(center: Vector2, on_x: bool) -> Array[float]:
	var out: Array[float] = []
	for side: float in [1.0, -1.0]:
		var offset := Vector2(0.0, side) if on_x else Vector2(side, 0.0)
		if BuildingPlanDB.unit_at(center + offset * _ROOM_PROBE) != "":
			out.append(side)
	return out


## 겹 조각에서 몰딩을 붙일 면: 내장 마감(skin "finish") 겹의 마감 면 쪽만. +1 = 벽 법선 쪽, -1 = 반대쪽.
## 그래서 실내면마다 몰딩이 한 번만 붙는다 (외벽은 안쪽 겹 하나, 내벽은 두 겹이 각자 한 면).
static func finish_sides(entry: Dictionary) -> Array[float]:
	var out: Array[float] = []
	if entry.get("skin", "") != "finish":
		return out
	var dir: Vector3 = entry["face_dir"]
	out.append(signf(dir.z if bool(entry["on_x"]) else dir.x))
	return out


## 키트 메쉬 (처음 부를 때 GLB 를 한 번 읽어 캐시한다)
static func mesh(mesh_name: String) -> Mesh:
	if _meshes.is_empty():
		var root: Node = (load(InteriorModelDB.KIT_PATH) as PackedScene).instantiate()
		for c in root.find_children("*", "MeshInstance3D", true, false):
			_meshes[String(c.name)] = (c as MeshInstance3D).mesh
		root.free()
	var m: Mesh = _meshes.get(mesh_name)
	if m == null:
		push_error("InteriorDressing: 키트에 %s 메쉬가 없다" % mesh_name)
	return m


## 단계 조각의 단계별 메쉬: [k] = 단계 0..k 가 깨진 뒤 보일 메쉬 (그 단계들의 표면을 뺀 복사본, 캐시).
## 단계가 없는 재질이면 빈 배열.
static func stage_meshes(mesh_name: String, mat_id: String) -> Array[Mesh]:
	var key := "%s|%s" % [mesh_name, mat_id]
	if not _stage_meshes.has(key):
		var out: Array[Mesh] = []
		var stages: Array = Balance.PIECE_STAGES.get(mat_id, [])
		var hidden: Array = []
		for k in stages.size() - 1:
			hidden.append_array(InteriorModelDB.STAGE_MATERIALS.get(stages[k]["name"], []))
			out.append(without_surfaces(mesh(mesh_name), hidden))
		_stage_meshes[key] = out
	return _stage_meshes[key]


## 재질 이름(MAT_)이 hidden 에 있는 표면을 뺀 메쉬 복사본. 뺄 표면이 없으면 원본을 그대로 돌려준다.
static func without_surfaces(src: Mesh, hidden: Array) -> Mesh:
	var keep: Array[int] = []
	for i in src.get_surface_count():
		var mat := src.surface_get_material(i)
		if mat == null or not hidden.has(mat.resource_path.get_file().get_basename()):
			keep.append(i)
	if keep.size() == src.get_surface_count():
		return src
	var out := ArrayMesh.new()
	for i in keep:
		out.add_surface_from_arrays(src.surface_get_primitive_type(i), src.surface_get_arrays(i))
		out.surface_set_material(out.get_surface_count() - 1, src.surface_get_material(i))
	return out


## 손상 재질 교체표 {Material: Material}
static func damaged_swaps() -> Dictionary:
	if _swaps.is_empty():
		for src: String in InteriorModelDB.DAMAGED_SWAPS:
			var dst: String = InteriorModelDB.DAMAGED_SWAPS[src]
			_swaps[load(InteriorModelDB.MATERIAL_DIR + src + ".tres")] = \
				load(InteriorModelDB.MATERIAL_DIR + dst + ".tres")
	return _swaps


## 메쉬 +X 를 벽 방향, +Z(실내 쪽)를 side 방향으로 돌리는 회전 (FacadeShell 도 쓴다)
static func facing_basis(on_x: bool, side: float) -> Basis:
	var angle := (0.0 if side > 0.0 else PI) if on_x else side * PI * 0.5
	return Basis(Vector3.UP, angle)
