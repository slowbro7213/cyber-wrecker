class_name FacadeShell
extends Node3D
## 외피 층(조각으로 만들지 않은 아래층)의 외관. Building 이 외피 높이가 바뀔 때 rebuild() 를 부른다.
## - 외벽: 세대 외벽 바깥 면(FacadeLayout.wall_faces)을 층마다 그린다. 색 띠는 작업층 조각과 같은 규칙(FacadeDB).
##   저층부(FacadeDB.STONE_FLOORS)는 석재 + 1층 화강석 걸레받이이고, 코어 바깥 면도 석재로 덮는다.
##   그 위 층의 코어 바깥 면은 BuildingCore 의 벽 그대로다 (같은 띠 색).
## - 창: 작업층 창 조각과 같은 내피 키트 메쉬를 같은 자리에 (InteriorModelDB). 창 너머는 어두운 상자.
## - 외관 키트(FacadeDB): 띠 줄눈, 코니스(포디움 위), 공동현관 포털(1층 코어 로비문).
## 메쉬는 층 종류별로 한 번 만들어 공유하고 층마다 MultiMesh 로 놓는다. 충돌은 Building 의 외피 상자가 맡는다
## (포털 기둥만 여기서). 외피 아래 칸(층 < shell_floor)만 그린다.

## 코어 바깥 면을 덮는 석재가 코어 벽과 겹치지 않게 띄우는 거리
const OVERLAY_GAP := 0.004
## 창 너머 어두운 상자를 벽 안쪽 면에서 들이는 거리
const BACKING_INSET := 0.03

static var _floor_meshes := {}   # 층 종류(0 ~ STONE_FLOORS) -> ArrayMesh
static var _kit := {}            # 외관 키트 메쉬 이름 -> Mesh
static var _materials := {}      # 재질 이름 -> Material
static var _backing_material: StandardMaterial3D


## 외피가 덮는 층 수(= 가장 낮은 조각 층)에 맞춰 다시 만든다. 0 이면 비운다.
func rebuild(shell_floor: int) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	if shell_floor <= 0:
		return
	var fh := Balance.FLOOR_HEIGHT
	var typical: Array[Transform3D] = []
	var floors: Array[Transform3D] = []
	for f in shell_floor:
		var xf := Transform3D(Basis.IDENTITY, Vector3(0.0, f * fh, 0.0))
		floors.append(xf)
		if f < FacadeDB.STONE_FLOORS:
			_add_multimesh(floor_mesh(f), [xf])
		else:
			typical.append(xf)
	_add_multimesh(floor_mesh(FacadeDB.STONE_FLOORS), typical)
	_add_windows(floors)
	_add_band_joints(typical)
	if shell_floor >= FacadeDB.STONE_FLOORS:
		_add_cornice()
	_add_portal()
	_add_backing(shell_floor * fh)


## 층 종류(0 = 1층, 1 = 2층, STONE_FLOORS 이상 = 일반층)의 외벽 메쉬 (층 바닥 기준, 캐시)
static func floor_mesh(f: int) -> ArrayMesh:
	var kind := mini(f, FacadeDB.STONE_FLOORS)
	if not _floor_meshes.has(kind):
		_floor_meshes[kind] = _build_floor_mesh(kind)
	return _floor_meshes[kind]


## 외관 키트 메쉬 (처음 부를 때 GLB 를 한 번 읽어 캐시한다)
static func kit_mesh(mesh_name: String) -> Mesh:
	if _kit.is_empty():
		var root: Node = (load(FacadeDB.KIT_PATH) as PackedScene).instantiate()
		for c in root.find_children("*", "MeshInstance3D", true, false):
			_kit[String(c.name)] = (c as MeshInstance3D).mesh
		root.free()
	var m: Mesh = _kit.get(mesh_name)
	if m == null:
		push_error("FacadeShell: 외관 키트에 %s 메쉬가 없다" % mesh_name)
	return m


## 창 조각 자리마다 놓을 내피 키트 메쉬 {메쉬 이름: [층 바닥 기준 Transform3D]} (작업층 InteriorDressing 과 같다)
static func window_slots() -> Dictionary:
	var out := {}
	for face: Dictionary in FacadeLayout.wall_faces():
		if face["mat"] == "wall":
			continue
		var names := InteriorModelDB.opening_models(face["span"], face["len"])
		if names.is_empty():
			continue
		var wc: Vector2 = face["wall_center"]
		var on_x: bool = face["on_x"]
		var sides := InteriorDressing.room_sides(wc, on_x)
		var side: float = sides[0] if not sides.is_empty() else 1.0
		var xf := Transform3D(InteriorDressing.facing_basis(on_x, side), Vector3(wc.x, float(face["y0"]), wc.y))
		for n: String in names:
			if not out.has(n):
				out[n] = []
			(out[n] as Array).append(xf)
	return out


# ---------------------------------------------------------------- 노드
func _add_multimesh(mesh: Mesh, xfs: Array) -> MultiMeshInstance3D:
	if mesh == null or xfs.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	add_child(mmi)
	return mmi


func _add_windows(floors: Array[Transform3D]) -> void:
	var slots := window_slots()
	for n: String in slots:
		var xfs := []
		for fl in floors:
			for xf: Transform3D in slots[n]:
				xfs.append(fl * xf)
		_add_multimesh(InteriorDressing.mesh(n), xfs)


func _add_band_joints(floors: Array[Transform3D]) -> void:
	var xfs := []
	for j: Dictionary in FacadeLayout.band_joints():
		var p: Vector2 = j["p"]
		var local := Transform3D(FacadeLayout.facing(j["out"]), Vector3(p.x, 0.0, p.y))
		for fl in floors:
			xfs.append(fl * local)
	_add_multimesh(kit_mesh(FacadeDB.BAND_JOINT), xfs)


## 포디움 위 석재 띠: 외곽선 변마다 늘여 놓고, 볼록 모서리에 모서리 모듈
func _add_cornice() -> void:
	var y := FacadeDB.STONE_FLOORS * Balance.FLOOR_HEIGHT
	var half := Balance.WALL_THICKNESS * 0.5
	var xfs := []
	for s: Dictionary in BuildingPlanDB.outline():
		xfs.append_array(FacadeLayout.stretched_modules(s["a"], s["b"], s["out"], y, FacadeDB.MODULE_WIDTH, half))
	_add_multimesh(kit_mesh(FacadeDB.CORNICE), xfs)
	var corners := []
	for c: Dictionary in FacadeLayout.convex_corners():
		var a: Vector2 = c["a"]
		var b: Vector2 = c["b"]
		var p: Vector2 = (c["p"] as Vector2) + (a + b) * half
		corners.append(Transform3D(Basis(FacadeLayout.to3(a), Vector3.UP, FacadeLayout.to3(b)), Vector3(p.x, y, p.y)))
	_add_multimesh(kit_mesh(FacadeDB.CORNICE_CORNER), corners)


## 공동현관 포털 + 기둥 충돌 (1층이 외피일 때만 부른다)
func _add_portal() -> void:
	var door := FacadeLayout.lobby_door()
	if door.is_empty():
		return
	var p: Vector2 = door["p"]
	var xf := Transform3D(FacadeLayout.facing(door["out"]), Vector3(p.x, 0.0, p.y))
	_add_multimesh(kit_mesh(FacadeDB.PORTAL), [xf])
	var body := StaticBody3D.new()
	body.name = "PortalCollision"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	add_child(body)
	var fin := Vector3(FacadeDB.MODULE_WIDTH * 0.5 - FacadeDB.PORTAL_CLEAR_HALF, Balance.DOOR_HEIGHT,
		FacadeDB.PORTAL_DEPTH)
	for side: float in [-1.0, 1.0]:
		var x := side * (FacadeDB.PORTAL_CLEAR_HALF + fin.x * 0.5)
		StaticGeo.add_box(body, xf * Transform3D(Basis.IDENTITY, Vector3(x, fin.y * 0.5, fin.z * 0.5)), fin, null)


## 창 너머로 보이는 빈 세대: 세대 바닥 직사각형마다 벽 안쪽 면보다 조금 들인 어두운 상자
func _add_backing(height: float) -> void:
	if _backing_material == null:
		_backing_material = StaticGeo.material(FacadeDB.INTERIOR_DARK)
	var shrink := Balance.WALL_THICKNESS + BACKING_INSET * 2.0
	for r: Rect2 in BuildingPlanDB.footprint():
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(r.size.x - shrink, height, r.size.y - shrink)
		mi.mesh = box
		mi.material_override = _backing_material
		var c := r.get_center()
		mi.position = Vector3(c.x, height * 0.5, c.y)
		add_child(mi)


# ---------------------------------------------------------------- 외벽 메쉬
static func _build_floor_mesh(kind: int) -> ArrayMesh:
	var tools := {}   # 재질 이름 -> SurfaceTool
	var t := Balance.WALL_THICKNESS
	var fh := Balance.FLOOR_HEIGHT
	for face: Dictionary in FacadeLayout.wall_faces():
		var mat := FacadeDB.surface_for(kind, face["band"])
		var n := FacadeLayout.to3(face["out"])
		var fc: Vector2 = face["face_center"]
		var c := Vector3(fc.x, 0.0, fc.y)
		var half := float(face["len"]) * 0.5
		var y0: float = face["y0"]
		var y1: float = face["y1"]
		if face["mat"] != "wall":
			_reveal(tools, mat, c, n, half, y0, y1, t)
		elif kind == 0 and y0 < FacadeDB.PLINTH_HEIGHT:
			_wall_quad(tools, FacadeDB.PLINTH, c, n, half, y0, minf(y1, FacadeDB.PLINTH_HEIGHT))
			if y1 > FacadeDB.PLINTH_HEIGHT:
				_wall_quad(tools, mat, c, n, half, FacadeDB.PLINTH_HEIGHT, y1)
		else:
			_wall_quad(tools, mat, c, n, half, y0, y1)
	if kind < FacadeDB.STONE_FLOORS:
		_core_overlay(tools, kind)
	for corner: Dictionary in FacadeLayout.convex_corners():
		var a := FacadeLayout.to3(corner["a"])
		var b := FacadeLayout.to3(corner["b"])
		var p := FacadeLayout.to3(corner["p"])
		var mat := FacadeDB.surface_for(kind, _corner_band(corner))
		var h := t * 0.5
		_quad(tools, mat, [p + a * h, p + a * h + b * h, p + a * h + b * h + Vector3.UP * fh,
			p + a * h + Vector3.UP * fh], a)
		_quad(tools, mat, [p + b * h, p + b * h + a * h, p + b * h + a * h + Vector3.UP * fh,
			p + b * h + Vector3.UP * fh], b)
	var mesh := ArrayMesh.new()
	for mat_name: String in tools:
		var st: SurfaceTool = tools[mat_name]
		st.generate_tangents()
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _material(mat_name))
	return mesh


## 저층부 코어 바깥 면을 석재로 덮는다 (1층은 로비문 자리를 비운다)
static func _core_overlay(tools: Dictionary, kind: int) -> void:
	var t := Balance.WALL_THICKNESS
	for cf: Dictionary in FacadeLayout.core_faces():
		var a: Vector2 = cf["a"]
		var b: Vector2 = cf["b"]
		var on_x: bool = cf["on_x"]
		var n := FacadeLayout.to3(cf["out"])
		var openings := []
		for o: Dictionary in cf["openings"]:
			if kind == 0 and o["when"] == "ground":
				openings.append({"at": o["at"], "w": o["w"], "type": "door"})
		for span: Dictionary in Building.split_spans(a.x if on_x else a.y, b.x if on_x else b.y, openings):
			var mid := (float(span["s0"]) + float(span["s1"])) * 0.5
			var p := Vector2(mid, a.y) if on_x else Vector2(a.x, mid)
			var c := FacadeLayout.to3(p) + n * (t * 0.5 + OVERLAY_GAP)
			var half := (float(span["s1"]) - float(span["s0"])) * 0.5
			var y0 := Balance.DOOR_HEIGHT if span["type"] == "door" else 0.0
			if kind == 0 and y0 == 0.0:
				_wall_quad(tools, FacadeDB.PLINTH, c, n, half, 0.0, FacadeDB.PLINTH_HEIGHT)
				y0 = FacadeDB.PLINTH_HEIGHT
			_wall_quad(tools, FacadeDB.STONE, c, n, half, y0, Balance.FLOOR_HEIGHT)


## 모서리 기둥 색: 세대 모서리면 그 세대 옆면 띠, 아니면 코어 띠
static func _corner_band(corner: Dictionary) -> String:
	var inward := -((corner["a"] as Vector2) + (corner["b"] as Vector2)) * 0.5
	var unit := BuildingPlanDB.unit_at((corner["p"] as Vector2) + inward)
	if unit.is_empty():
		return FacadeDB.CORE_BAND
	return String((FacadeDB.UNIT_BANDS.get(unit, {}) as Dictionary).get("side", FacadeDB.DEFAULT_BAND))


## 바깥 면 사각형 (c = 바닥 높이의 면 중심, n = 바깥 법선, 폭 = half * 2)
static func _wall_quad(tools: Dictionary, mat: String, c: Vector3, n: Vector3, half: float,
		y0: float, y1: float) -> void:
	var r := Vector3.UP.cross(n) * half
	_quad(tools, mat, [c - r + Vector3.UP * y0, c + r + Vector3.UP * y0, c + r + Vector3.UP * y1,
		c - r + Vector3.UP * y1], n)


## 개구부 조각 둘레의 문선(벽 두께 방향 네 면). 바닥에 닿는 구간(전창)은 아랫면이 없다.
static func _reveal(tools: Dictionary, mat: String, c: Vector3, n: Vector3, half: float,
		y0: float, y1: float, depth: float) -> void:
	var r := Vector3.UP.cross(n)
	var d := -n * depth
	var lo := Vector3.UP * y0
	var hi := Vector3.UP * y1
	for side: float in [-1.0, 1.0]:
		var e := c + r * half * side
		_quad(tools, mat, [e + lo, e + lo + d, e + hi + d, e + hi], -r * side)
	var w := r * half
	_quad(tools, mat, [c - w + hi, c + w + hi, c + w + hi + d, c - w + hi + d], Vector3.DOWN)
	if y0 > 0.001:
		_quad(tools, mat, [c - w + lo, c + w + lo, c + w + lo + d, c - w + lo + d], Vector3.UP)


## 사각형 하나 (점 4개, 앞면 법선 n). 감기 방향은 법선에 맞춰 고른다. UV 는 월드 좌표 / 텍스처 타일
## (외관 키트 텍스처 한 장 = 모듈 폭 × 층고, SurfaceMaterials.FACADE_TILE)
static func _quad(tools: Dictionary, mat: String, pts: Array, n: Vector3) -> void:
	if not tools.has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		tools[mat] = st
	var st: SurfaceTool = tools[mat]
	var p0: Vector3 = pts[0]
	var p1: Vector3 = pts[1]
	var p2: Vector3 = pts[2]
	var order := [0, 1, 2, 0, 2, 3]
	if (p1 - p0).cross(p2 - p0).dot(n) > 0.0:   # Godot 앞면 = 법선 쪽에서 볼 때 시계 방향
		order = [0, 2, 1, 0, 3, 2]
	var tile := SurfaceMaterials.FACADE_TILE
	var horizontal := absf(n.y) < 0.5
	var u_axis := Vector3.UP.cross(n) if horizontal else Vector3.RIGHT
	for i: int in order:
		var p: Vector3 = pts[i]
		var uv := Vector2(p.dot(u_axis) / tile.x, 1.0 - p.y / tile.y) if horizontal \
			else Vector2(p.x / tile.x, p.z / tile.y)
		st.set_normal(n)
		st.set_uv(uv)
		st.add_vertex(p)


static func _material(mat_name: String) -> Material:
	if not _materials.has(mat_name):
		_materials[mat_name] = load(FacadeDB.MATERIAL_DIR + mat_name + ".tres")
	return _materials[mat_name]
