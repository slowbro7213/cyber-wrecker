class_name Building
extends Node3D
## 철거 대상 아파트 1개 동 (계단식). 층마다 BuildingPlanDB 배치대로 2세대(UnitPlanDB 평면)를 벽식 구조로 생성하고,
## 가운데 코어(계단홀·계단·엘리베이터, 파괴 불가)는 BuildingCore 가 맡는다.
## - 층 f 의 바닥면 y = f * FLOOR_HEIGHT, 천장 슬래브 하단 = 바닥 + CEILING_HEIGHT.
## - 층 f 의 천장 = 층 f+1 의 바닥. 플레이어는 위층부터 천장 → 벽 → 아래층 순으로 철거.
## - 이미 철거 완료된 층(> current_floor)은 생성하지 않는다.
## - 조각(Destructible)으로 만드는 층은 현재 층과 바로 아래층(발밑 슬래브)뿐이다 (LIVE_FLOORS).
##   그 아래는 외피(_shell, 세대마다 충돌 상자 + FacadeShell 외관)로 대신하고, 한 층 내려갈 때마다 다음 층을 조각으로 바꾼다.
##   35층 × 2세대 조각을 한꺼번에 만들지 않기 위한 처리다. 코어는 외피와 별개로 1층부터 작업층까지 있다.
## - 처음(build)에는 두 층을 바로 만든다. 층을 철거해 내려가면 플레이어가 서는 층은 이미 조각으로 있고,
##   새로 필요한 그 아래층은 여러 프레임에 나눠 만든다 (STREAM_BUDGET_MSEC, 한 프레임에 몰아 만들면 약 55ms 멈칫한다).
##   외피는 그 층이 다 만들어진 뒤에 한 층 낮춘다 (밖에서 볼 때 빈틈이 없게). 철거한 층은 외벽도 남지 않는다.
## - 층을 100% 철거해도 바로 내려가지 않는다 (마지막 층 제외). GameState.mark_floor_cleared + 코어 open_descent 로
##   계단·엘리베이터를 열고, 플레이어가 아래층에 내려서면(is_descent_reached) main 이 descend() 를 부른다:
##   위층 코어(홀·벽·계단·지붕, 타격 대상이 아니던 구조)를 파편으로 부수고 철거 완료 보너스를 플레이어에게 날려 보낸 뒤
##   층을 넘기고(advance_floor) 다음 아래층을 만든다.

signal floor_cleared(floor_index: int)

## 조각으로 생성해 두는 층 수 (현재 층 + 아래층)
const LIVE_FLOORS := 2
## 층을 나눠 만들 때 한 프레임에 쓰는 시간(ms)
const STREAM_BUDGET_MSEC := 3.0
## 철거한 층 바닥보다 이만큼 아래에 서면 아래층으로 내려선 것으로 본다 (중간 참보다 낮고 아래층 바닥보다 높다)
const DESCENT_DEPTH := Balance.FLOOR_HEIGHT * 0.8
## 위층 코어를 부술 때 파편 색 (콘크리트)
const CORE_DEBRIS_COLOR := Color(0.62, 0.61, 0.58)

## 벽 종류별 겹 표면 (바깥 겹 → 안쪽 겹). [skin, 마감 면 방향] — 방향 -1 = 바깥쪽, +1 = 안쪽, 0 = 없음.
## 겹 수는 Balance.EXTERIOR_WALL_LAYERS / INTERIOR_WALL_LAYERS 와 같아야 한다 (test_layered_pieces 검증).
## exterior: 건물 바깥에 닿는 벽 / core: 계단홀·코어에 닿는 벽 (홀 쪽은 맨벽) / interior: 세대 안 칸막이벽
const WALL_SKINS := {
	"exterior": [["facade", -1], ["bare_wall", 0], ["finish", 1]],
	"core": [["bare_wall", 0], ["bare_wall", 0], ["finish", 1]],
	"interior": [["finish", -1], ["finish", 1]],
}
## 천장 슬래브 겹 표면 (위 → 아래). 겹 수 = Balance.CEILING_LAYERS
const CEILING_SKINS := ["slab_floor", "slab_bare", "slab_ceiling"]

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
var _surfaces := SurfaceMaterials.new()
var _flash_material: StandardMaterial3D
var _weak_material: StandardMaterial3D
var _weak_mesh: SphereMesh
var _collapsing := false
var _shell: StaticBody3D
var _facade: FacadeShell
var _floor_debris: FloorDebris
var _concrete_grit: ConcreteGrit
var _shell_floor := -1          # 외피가 덮는 꼭대기 = 이 층 바닥면 (다 만들어진 가장 낮은 조각 층)
var _ceiling_layout: Array = []
var _wall_layout: Array = []
var _restored_seams: Dictionary[String, Array] = {}
var _stream_queue: Array[int] = []   # 나눠 만들 층 (앞에서부터)
var _stream_index := -1              # 만들고 있는 층의 다음 항목 (-1 = 시작 전)
var _stream_stacks := {}             # 만들고 있는 층의 겹 묶음
## 계단홀·계단·엘리베이터 (build 에서 생성)
var core: BuildingCore
## 떨어진 자원 픽업 (build 에서 생성)
var pickups: PickupField
## 파편 등 일회성 연출 노드를 붙일 부모. 조립하는 쪽(main)에서 주입. 미지정 시 자기 자신.
var fx_root: Node


func build() -> void:
	_init_shared_resources()
	_ceiling_layout = ceiling_layout()
	_wall_layout = wall_layout()
	set_process(false)
	_shell = StaticBody3D.new()
	_shell.name = "Shell"
	_shell.collision_layer = Layers.WORLD
	add_child(_shell)
	_facade = FacadeShell.new()
	_facade.name = "Facade"
	add_child(_facade)
	core = BuildingCore.new()
	core.name = "Core"
	add_child(core)
	core.build(GameState.current_floor)
	pickups = PickupField.new()
	pickups.name = "Pickups"
	add_child(pickups)
	_floor_debris = FloorDebris.new()
	_floor_debris.name = "FloorDebris"
	var footprint: Array[Rect2] = []
	for unit: Dictionary in BuildingPlanDB.UNITS:
		footprint.append_array(BuildingPlanDB.unit_footprint(unit))
	_floor_debris.setup(footprint)
	add_child(_floor_debris)
	_concrete_grit = ConcreteGrit.new()
	_concrete_grit.setup(_grit_bounds(GameState.current_floor))
	add_child(_concrete_grit)
	_stream_floors(true)
	_restored_seams.clear()


func _process(_delta: float) -> void:
	_stream_step(STREAM_BUDGET_MSEC)


## 조각으로 생성된 층 목록 (오름차순)
func built_floors() -> Array:
	var out := _alive.keys()
	out.sort()
	return out


## 외피가 덮는 높이 (0 이면 외피 없음). 아래층을 나눠 만드는 동안에는 한 층 위에 머문다
func shell_height() -> float:
	return floor_surface_y(maxi(0, _shell_floor))


## 아래층을 나눠 만드는 중인가
func is_streaming() -> bool:
	return not _stream_queue.is_empty()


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


## 층 f 평면 중앙 (전역 좌표, 바닥 위 0.2m)
func floor_center(f: int) -> Vector3:
	var p := BuildingPlanDB.floor_center()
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


## 층에 남은 조각 (복사본). 층이 만들어지지 않았으면 빈 배열
func alive_pieces(f: int) -> Array[Destructible]:
	var out: Array[Destructible] = []
	out.assign(_alive.get(f, []))
	return out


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
	# TODO(기획): 약점 구체는 임시 표현. 금이 더 심하게 간 균열 표현으로 교체 예정 (Destructible 참고).
	_weak_material = StandardMaterial3D.new()
	_weak_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_weak_material.albedo_color = Color(1.0, 0.55, 0.1)
	_weak_mesh = SphereMesh.new()
	_weak_mesh.radius = 0.12
	_weak_mesh.height = 0.24
	_weak_mesh.radial_segments = 12
	_weak_mesh.rings = 6


## 현재 층 기준으로 필요한 층을 조각으로 만들고, 그 아래를 외피로 갱신.
## immediate 면 모두 바로 만든다 (처음 생성). 아니면 현재 층은 바로(나눠 만들던 중이면 마저) 만들고, 아래층은 나눠 만든다.
func _stream_floors(immediate := false) -> void:
	if immediate or _stream_queue.has(GameState.current_floor):
		_stream_step(INF)
	for f in range(GameState.current_floor, _lowest_live_floor() - 1, -1):
		if _alive.has(f) or _stream_queue.has(f):
			continue
		if immediate or f == GameState.current_floor:
			_build_floor(f)
		else:
			_stream_queue.append(f)
	if _stream_queue.is_empty():
		_on_floors_ready()
	else:
		set_process(true)
	if core.top_floor() != GameState.current_floor:
		core.set_top_floor(GameState.current_floor)


## 나눠 만들기: 큐 앞 층의 조각을 budget_msec 동안 만든다 (INF = 큐를 모두 끝낸다)
func _stream_step(budget_msec: float) -> void:
	var start := Time.get_ticks_usec()
	while not _stream_queue.is_empty():
		var f := _stream_queue[0]
		if _stream_index < 0:
			_begin_floor(f)
			_stream_stacks = {}
			_stream_index = 0
		var total := _ceiling_layout.size() + _wall_layout.size()
		while _stream_index < total:
			_add_layout_piece(f, _stream_index, _stream_stacks)
			_stream_index += 1
			if (Time.get_ticks_usec() - start) / 1000.0 >= budget_msec:
				return
		_stream_queue.pop_front()
		_stream_index = -1
		_stream_stacks = {}
		if _stream_queue.is_empty():
			_on_floors_ready()
		if (Time.get_ticks_usec() - start) / 1000.0 >= budget_msec:
			return
	set_process(false)


## 필요한 층이 모두 만들어짐 → 외피를 가장 낮은 조각 층 바닥까지 맞춘다
func _on_floors_ready() -> void:
	var lowest := _lowest_live_floor()
	if _shell_floor != lowest:
		_shell_floor = lowest
		_rebuild_shell()


func _lowest_live_floor() -> int:
	return maxi(0, GameState.current_floor - LIVE_FLOORS + 1)


## 외피: 평면 직사각형마다 [지면 ~ 조각 층 아래] 높이의 충돌 상자(외벽 바깥면에 맞춰 두께만큼 키운다).
## 보이는 외관(외벽·창·저층부·코니스·공동현관)은 FacadeShell 이 그린다.
func _rebuild_shell() -> void:
	for c in _shell.get_children():
		c.queue_free()
	var h := shell_height()
	_facade.rebuild(maxi(0, _shell_floor))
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


## 층 하나를 한 번에 만든다
func _build_floor(f: int) -> void:
	_begin_floor(f)
	var stacks := {}   # 겹 묶음 key -> Array[Destructible] (같은 자리의 겹끼리 공유)
	for i in _ceiling_layout.size() + _wall_layout.size():
		_add_layout_piece(f, i, stacks)


func _begin_floor(f: int) -> void:
	_alive[f] = []
	_totals[f] = 0
	_spawn_lore(f)


## 레이아웃 항목 i (천장 → 벽 순서) 의 조각 하나
func _add_layout_piece(f: int, i: int, stacks: Dictionary) -> void:
	var y0 := floor_surface_y(f)
	if i < _ceiling_layout.size():
		var piece: Dictionary = _ceiling_layout[i]
		var r: Rect2 = piece["rect"]
		var c := r.get_center()
		var y := y0 + Balance.CEILING_HEIGHT + (float(piece["y0"]) + float(piece["y1"])) * 0.5
		_add_piece(f, piece, Vector3(c.x, y, c.y),
			Vector3(r.size.x, float(piece["y1"]) - float(piece["y0"]), r.size.y), Vector3.DOWN, stacks)
		return
	var entry: Dictionary = _wall_layout[i - _ceiling_layout.size()]
	var along: float = entry["len"]
	var thick: float = entry["thick"]
	var on_x: bool = entry["on_x"]
	var h: float = entry["y1"] - entry["y0"]
	var c2: Vector2 = entry["center"]
	var axis: Vector2 = entry["axis"]
	var box := Vector3(along, h, thick) if on_x else Vector3(thick, h, along)
	var wall := _add_piece(f, entry, Vector3(c2.x, y0 + (entry["y0"] + entry["y1"]) * 0.5, c2.y), box,
		Vector3(axis.x, 0.0, axis.y), stacks)
	if wall != null:
		InteriorDressing.dress_wall_piece(wall, entry, GameState.saved_fracture(wall.piece_id))


## 천장 슬래브 조각 목록 (층과 무관한 평면 정보, 건물 좌표). key = "세대_c_사각형_x_z_겹" (조각 id 접미사).
## 세대마다 각 직사각형을 CEILING_TILE_MAX 이하의 균등 타일로 나누고, 타일마다 두께 방향으로 CEILING_LAYERS 겹
## (0 = 맨 위, 위층 바닥 쪽). y0/y1 은 슬래브 아랫면(= 천장고) 기준 높이. stack = 같은 타일의 겹끼리 같은 값.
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
					var stack := "%s_c_%d_%d_%d" % [unit["id"], ri, ix, iz]
					var rect := Rect2(r.position + Vector2(t.x * ix, t.y * iz), t)
					var n := Balance.CEILING_LAYERS
					var lt := Balance.SLAB_THICKNESS / n
					for layer in n:
						out.append({"key": "%s_%d" % [stack, layer], "stack": stack, "unit": unit["id"],
							"mat": "ceiling", "rect": rect, "layer": layer, "layers": n,
							"y0": Balance.SLAB_THICKNESS - lt * (layer + 1), "y1": Balance.SLAB_THICKNESS - lt * layer,
							"skin": CEILING_SKINS[layer], "face_dir": Vector3.ZERO,
							"cells": Balance.FULL_SURFACE_CELLS})
	return out


## 벽 조각 목록 (층과 무관한 평면 정보, 건물 좌표).
## 벽 선분을 [솔리드 구간 | 개구부] 로 자르고, 각 구간을 WALL_SEG_MAX 이하 폭의 열로 나눈 뒤
## 열마다 세로 구성(_vertical_profile)으로 조각을 만든다. 벽 재질 조각은 두께 방향으로 겹을 나눈다
## (벽 종류 _classify_wall, 겹 0 = 바깥쪽). key = "세대_w_벽_열_행_겹", stack = 겹 번호를 뺀 key.
## axis: 겹 0 → 마지막 겹 방향 (건물 xz), thick: 겹 두께, center: 겹 중심.
## top_row: 천장에 닿는 맨 윗줄. 외벽·코어쪽 벽의 맨 윗줄은 y1 = 천장고 + 슬래브 두께 (위층 바닥까지).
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
		var cls := _classify_wall(unit, a, b, on_x)
		var kind: String = cls["kind"]
		var axis: Vector2 = cls["axis"]
		var skins: Array = WALL_SKINS[kind]
		# 외벽 색 띠 (FacadeDB). 조각 중심으로 고르므로 띠 경계는 조각 경계와 같다
		var band_of := func(along: float) -> String:
			if kind != "exterior":
				return ""
			return FacadeDB.band_for(unit["id"], -axis, along, wall["openings"])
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
					var stack := "%s_w_%d_%d_%d" % [unit["id"], wi, col, row]
					var top_row := is_equal_approx(float(part[2]), Balance.CEILING_HEIGHT)
					var y1: float = part[2]
					# 외벽·코어쪽 벽의 맨 윗줄은 슬래브 두께만큼 올려 위층 바닥까지 닿게 한다.
					# (슬래브는 벽 중심선까지만 덮으므로, 안 그러면 벽 바깥쪽 절반 위가 비어 하늘이 비친다)
					if top_row and kind != "interior" and part[0] == "wall":
						y1 += Balance.SLAB_THICKNESS
					var base := {"stack": stack, "unit": unit["id"], "mat": part[0], "y0": part[1], "y1": y1,
						"len": w, "on_x": on_x, "axis": axis, "kind": kind, "span": span["type"], "top_row": top_row,
						"wall_index": wi, "col": col, "band": band_of.call(mid)}
					var nl := skins.size() if Balance.LAYERED_MATERIALS.has(part[0]) else 1
					if part[0] == "wall":
						base["cells"] = (Balance.FULL_SURFACE_CELLS if span["type"] == "solid"
							else Balance.OPENING_WALL_CELLS)
					var lt := Balance.WALL_THICKNESS / nl
					for layer in nl:
						var e := base.duplicate()
						e["key"] = "%s_%d" % [stack, layer]
						e["layer"] = layer
						e["layers"] = nl
						e["thick"] = lt
						e["center"] = center + axis * (-Balance.WALL_THICKNESS * 0.5 + lt * (layer + 0.5))
						var skin: Array = skins[layer] if nl > 1 else ["", 0]
						e["skin"] = skin[0]
						e["face_dir"] = Vector3(axis.x, 0.0, axis.y) * float(skin[1])
						out.append(e)
				col += 1


## 벽 종류와 겹 축. 벽 중심선 양옆을 세대 바닥 안/밖으로 판정한다.
## 한쪽만 세대 안 → 바깥쪽이 계단홀·코어면 "core", 아니면 "exterior" (axis = 바깥 → 세대 안).
## 양쪽 다 세대 안 → "interior" (axis = 벽 법선 +방향).
static func _classify_wall(unit: Dictionary, a: Vector2, b: Vector2, on_x: bool) -> Dictionary:
	var normal := Vector2(0, 1) if on_x else Vector2(1, 0)
	var rects := BuildingPlanDB.unit_footprint(unit)
	var mid := (a + b) * 0.5
	var probe := Balance.WALL_THICKNESS * 1.25
	var in_pos := _in_rects(rects, mid + normal * probe)
	var in_neg := _in_rects(rects, mid - normal * probe)
	if in_pos and in_neg:
		return {"kind": "interior", "axis": normal}
	var inward := normal if in_pos else -normal
	var core_rects: Array[Rect2] = [BuildingPlanDB.shaft(), BuildingPlanDB.stair()]
	core_rects.append_array(BuildingPlanDB.hall())
	var kind := "core" if _in_rects(core_rects, mid - inward * probe) else "exterior"
	return {"kind": kind, "axis": inward}


static func _in_rects(rects: Array[Rect2], p: Vector2) -> bool:
	for r in rects:
		if r.has_point(p):
			return true
	return false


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
	return [["wall", 0.0, ch]]


## 조각을 만든다. 이미 파괴된 조각이면 만들지 않고 null 을 돌려준다.
## entry: ceiling_layout / wall_layout 항목. axis: 겹 0 → 마지막 겹 방향 (월드). stacks: 층 안에서 겹 묶음 공유용.
func _add_piece(f: int, entry: Dictionary, pos: Vector3, box_size: Vector3, axis: Vector3,
		stacks: Dictionary) -> Destructible:
	_totals[f] = int(_totals[f]) + 1
	var id := "f%d_%s" % [f, entry["key"]]
	var mat_id: String = entry["mat"]
	if f == GameState.current_floor and GameState.destroyed_ids.has(id):
		if entry.has("cells"):
			var bounds := AABB(pos - box_size * 0.5, box_size)
			if not _restored_seams.has(mat_id):
				_restored_seams[mat_id] = []
			_restored_seams[mat_id].append(bounds)
			_expose_fracture_seams(f, mat_id, bounds)
		return null
	var skin: String = entry["skin"]
	var face_dir: Vector3 = entry["face_dir"]
	var band: String = entry.get("band", "") if skin == "facade" else ""
	var mat: Material = _materials[mat_id] if skin.is_empty() 		else _surfaces.get_material(skin, face_dir, false, band)
	var dmg: Material = _damaged_materials[mat_id] if skin.is_empty() 		else _surfaces.get_material(skin, face_dir, true, band)
	var piece := Destructible.new()
	piece.setup(id, f, mat_id, box_size, _get_mesh(box_size), _get_shape(box_size),
		mat, dmg, _flash_material, _weak_material, _weak_mesh)
	var layers := int(entry["layers"])
	if layers > 1:
		var stack_key: String = entry["stack"]
		if not stacks.has(stack_key):
			var arr: Array[Destructible] = []
			stacks[stack_key] = arr
		var layer := int(entry["layer"])
		piece.set_layer(stacks[stack_key], layer, axis, Balance.layer_hp(mat_id, layer, layers), 1.0 / layers)
	piece.position = pos
	add_child(piece)
	piece.broken.connect(_on_piece_broken)
	if entry.has("cells"):
		piece.enable_fracture(axis, GameState.saved_fracture(id), int(entry["cells"]))
		piece.fracture_changed.connect(_on_piece_fracture_changed)
		piece.cell_damaged.connect(_on_piece_cell_damaged)
		piece.cell_broken.connect(_on_piece_cell_broken)
		if f == GameState.current_floor:
			for bounds: AABB in _restored_seams.get(mat_id, []):
				piece.expose_fracture_seam(bounds)
	if Balance.PIECE_STAGES.has(mat_id):
		piece.stage_broken.connect(_on_piece_stage_broken)
		piece.fracture_changed.connect(_on_piece_fracture_changed)
		piece.glass_cell_broken.connect(_on_piece_glass_cell_broken)
	_alive[f].append(piece)
	return piece


func _get_mesh(box_size: Vector3) -> Mesh:
	if not _meshes.has(box_size):
		var m := BoxMesh.new()
		# 틈 없이 충돌 상자와 같은 크기. 표면 텍스처가 월드 투영이라 이웃 조각과 이어져 보인다.
		m.size = box_size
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
func _on_piece_fracture_changed(piece: Destructible) -> void:
	if piece.floor_index == GameState.current_floor:
		GameState.record_fracture(piece.piece_id, piece.fracture_state())


func _on_piece_cell_damaged(piece: Destructible, point: Vector3, normal: Vector3,
		hp_lost: int, material: Material, crit: bool) -> void:
	var color: Color = MAT_COLORS[piece.material_id]
	_concrete_grit.spill(point, normal, global_position.y + floor_surface_y(piece.floor_index),
		material, color, hp_lost, crit)


func _on_piece_cell_broken(piece: Destructible, point: Vector3, shard: MeshInstance3D,
		fragments: Array[PackedVector3Array], normal: Vector3) -> void:
	var color: Color = MAT_COLORS[piece.material_id]
	Fx.debris(_fx_parent(), point, color, 7)
	_floor_debris.drop(shard, fragments, normal, color, floor_surface_y(piece.floor_index))


func _grit_bounds(f: int) -> AABB:
	var area := BuildingPlanDB.bounds()
	return AABB(Vector3(area.position.x, floor_surface_y(f), area.position.y),
		Vector3(area.size.x, Balance.FLOOR_HEIGHT, area.size.y))


func _expose_fracture_seams(f: int, mat_id: String, bounds: AABB) -> void:
	for neighbor: Destructible in _alive[f]:
		if neighbor.material_id == mat_id:
			neighbor.expose_fracture_seam(bounds)


func _on_piece_broken(piece: Destructible, with_drops: bool) -> void:
	var f := piece.floor_index
	(_alive.get(f, []) as Array).erase(piece)
	if f == GameState.current_floor:
		GameState.mark_destroyed(piece.piece_id, piece.material_id)
		if not _collapsing and VoronoiCells.supports_material(piece.material_id):
			_expose_fracture_seams(f, piece.material_id,
				AABB(piece.position - piece.size * 0.5, piece.size))
	var demo: float = Balance.DEMOLITION_PER_PIECE.get(piece.material_id, 1.0) * piece.share
	if not with_drops:
		demo *= Balance.COLLAPSE_DEMOLITION_RATIO
	GameState.add_demolition(demo)

	var fx_parent := _fx_parent()
	if with_drops:
		if not VoronoiCells.supports_material(piece.material_id):
			Fx.debris(fx_parent, piece.global_position, MAT_COLORS[piece.material_id])
		_drop_resources(piece, piece.stage())
	EventBus.piece_destroyed.emit(piece, with_drops)
	_check_floor_clear(f)


## 단계 조각의 앞 단계(예: 창 유리)가 깨졌다. 파편과 그 단계 자원(Balance.drop_table)을 준다. 철거량은 조각이 부서질 때.
func _on_piece_stage_broken(piece: Destructible, stage: int) -> void:
	_drop_resources(piece, stage)


func _on_piece_glass_cell_broken(shard: MeshInstance3D) -> void:
	Fx.falling_glass(_fx_parent(), shard)


## 자원 굴림 + 픽업 생성 ('행운' 포함). stage: 깨진 단계 (단계 없는 조각은 0 = 드랍 표 전체)
func _drop_resources(piece: Destructible, stage: int) -> void:
	var fx_parent := _fx_parent()
	var luck := Combat.roll_luck(GameState.stats, GameState.rng)
	if luck > 1.0:
		Fx.luck_text(fx_parent, piece.global_position, luck)
		EventBus.luck_triggered.emit(piece.global_position, luck)
	var drops := Combat.roll_drops(piece.material_id, GameState.harvestable(),
		GameState.stat("resource_yield") * luck * piece.share, GameState.rng,
		Combat.drop_bonuses(GameState.stats, piece.kill_drop_bonus()), stage)
	for res_id in drops:
		pickups.spawn(res_id, int(drops[res_id]), piece.global_position,
			global_position.y + floor_surface_y(piece.floor_index))


func _fx_parent() -> Node:
	return fx_root if fx_root != null else self


func _check_floor_clear(f: int) -> void:
	if _collapsing or f != GameState.current_floor or GameState.floor_clear_pending:
		return
	if floor_progress(f) < Balance.FLOOR_CLEAR_RATIO:
		return
	# 남은 조각 붕괴 (FLOOR_CLEAR_RATIO 가 1.0 이면 남은 조각이 없다)
	_collapsing = true
	for piece in _alive[f].duplicate():
		Fx.debris(_fx_parent(), piece.global_position, MAT_COLORS[piece.material_id], 6)
		piece.break_piece(false)
	_collapsing = false
	# 철거한 층은 조각 목록에서도 지운다 (built_floors 에 남지 않게)
	_alive.erase(f)
	_totals.erase(f)
	for item in _lore.get(f, []):
		item.queue_free()
	_lore.erase(f)
	if f == 0:
		# 마지막 층 → 건물 철거 완료
		_floor_debris.clear()
		_concrete_grit.begin_floor(_grit_bounds(f))
		GameState.advance_floor()
		_stream_floors.call_deferred()
	else:
		# 아래층으로 직접 내려가기를 기다린다. 계단·엘리베이터 열기는 물리 콜백이 끝난 뒤에
		GameState.mark_floor_cleared()
		core.open_descent.call_deferred()
	floor_cleared.emit(f)
	EventBus.floor_cleared.emit(f)


## 철거 완료한 층에서 아래층으로 내려섰는가 (world_pos = 플레이어 발 위치). 계단 구간(경사로·중간 참) 위는 아직 아니다
func is_descent_reached(world_pos: Vector3) -> bool:
	if not GameState.floor_clear_pending:
		return false
	var p := to_local(world_pos)
	if p.y > floor_surface_y(GameState.current_floor) - DESCENT_DEPTH:
		return false
	var stairs := BuildingCore.stair_block_volume().grow(BuildingCore.STAIR_BLOCK_ZONE_MARGIN)
	return not stairs.has_point(Vector2(p.x, p.z))


## 아래층으로 내려섬: 위층 코어를 부수고 철거 완료 보너스를 주고 층을 넘긴다. 기다리는 중이 아니면 아무것도 하지 않는다.
func descend() -> void:
	if not GameState.floor_clear_pending:
		return
	var f := GameState.current_floor
	_break_core_with_bonus(f)
	_floor_debris.clear()
	GameState.advance_floor()
	_concrete_grit.begin_floor(_grit_bounds(GameState.current_floor))
	_stream_floors()   # 위층 코어를 걷어내고(코어 set_top_floor) 다음 아래층을 나눠 만든다
	EventBus.floor_descended.emit(GameState.current_floor)


## 층 f 코어 자리에 파편 + 보너스 자원(플레이어에게 날아가 자동 습득)
func _break_core_with_bonus(f: int) -> void:
	var fx := _fx_parent()
	var y := floor_surface_y(f) + 1.0
	var areas: Array[Rect2] = BuildingPlanDB.hall()
	areas.append(BuildingPlanDB.stair())
	areas.append(BuildingPlanDB.shaft())
	for r in areas:
		var c := r.get_center()
		Fx.debris(fx, to_global(Vector3(c.x, y, c.y)), CORE_DEBRIS_COLOR, 18)
	var ground := global_position.y + floor_surface_y(f)
	var drops: Array = []   # [res_id, amount]
	for res_id: String in Balance.FLOOR_CLEAR_BONUS:
		var left := int(Balance.FLOOR_CLEAR_BONUS[res_id])
		var chunk := Balance.FLOOR_CLEAR_BONUS_CHUNK if res_id == Res.AGGREGATE else 1
		while left > 0:
			drops.append([res_id, mini(chunk, left)])
			left -= chunk
	for i in drops.size():
		var r: Rect2 = areas[i % areas.size()]
		var p := Vector3(randf_range(r.position.x, r.end.x), y, randf_range(r.position.y, r.end.y))
		pickups.spawn(drops[i][0], int(drops[i][1]), to_global(p), ground, true)
