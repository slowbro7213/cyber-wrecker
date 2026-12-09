class_name FacadeLayout
extends RefCounted
## 외피 외관의 배치 계산 (노드 비의존, 건물 좌표). FacadeShell 이 이 결과로 메쉬를 그린다.
## 외벽 면은 Building.wall_layout() 의 바깥 겹 조각과 1:1 이라 작업층 조각과 경계·띠 색·창 자리가 같다.
## 벽 조각은 벽 중심선 끝점까지만 있으므로, 볼록 모서리에는 두께 절반 크기의 빈 기둥이 생긴다 (convex_corners).

static var _faces: Array = []


## 세대 외벽의 바깥 면 (층 바닥 기준, 겹 조각은 바깥 겹만). Building.wall_layout() 항목에 아래 키를 더한 사본:
## out(바깥 법선 Vector2), wall_center(벽 중심선 위 조각 중심), face_center(바깥 면 위 조각 중심)
static func wall_faces() -> Array:
	if _faces.is_empty():
		var t := Balance.WALL_THICKNESS
		for e: Dictionary in Building.wall_layout():
			if e["kind"] != "exterior" or int(e["layer"]) != 0:
				continue
			var axis: Vector2 = e["axis"]
			var f: Dictionary = e.duplicate()
			var wc: Vector2 = (e["center"] as Vector2) - axis * (-t * 0.5 + float(e["thick"]) * 0.5)
			f["out"] = -axis
			f["wall_center"] = wc
			f["face_center"] = wc - axis * t * 0.5
			_faces.append(f)
	return _faces


## 코어 벽 중 건물 바깥에 닿는 것 [{a, b, on_x, out, openings}] (BuildingPlanDB.core_walls 항목 기준)
static func core_faces() -> Array:
	var out := []
	var probe := Balance.WALL_THICKNESS * 1.25
	for w: Dictionary in BuildingPlanDB.core_walls():
		var a: Vector2 = w["a"]
		var b: Vector2 = w["b"]
		var on_x := is_equal_approx(a.y, b.y)
		var normal := Vector2(0, 1) if on_x else Vector2(1, 0)
		var mid := (a + b) * 0.5
		var out_pos := not BuildingPlanDB.is_inside_building(mid + normal * probe)
		var out_neg := not BuildingPlanDB.is_inside_building(mid - normal * probe)
		if out_pos == out_neg:
			continue
		out.append({"a": a, "b": b, "on_x": on_x, "out": normal if out_pos else -normal,
			"openings": w["openings"]})
	return out


## 동 외곽선의 볼록 모서리 [{p: 꼭짓점, a, b: 두 면의 바깥 법선}]. a, b 순서는 Vector3(a) × UP = Vector3(b)
## (외관 키트 모서리 모듈의 로컬 +X = a, +Z = b 가 되게).
static func convex_corners() -> Array:
	var normals := {}   # 꼭짓점 키 -> [점, 법선들]
	for s: Dictionary in BuildingPlanDB.outline():
		for p: Vector2 in [s["a"], s["b"]]:
			var key := "%.2f,%.2f" % [p.x, p.y]
			if not normals.has(key):
				normals[key] = [p, []]
			var list: Array = normals[key][1]
			if not list.has(s["out"]):
				list.append(s["out"])
	var out := []
	var eps := 0.05
	for key: String in normals:
		var p: Vector2 = normals[key][0]
		var ns: Array = normals[key][1]
		if ns.size() != 2:
			continue
		var inside := 0
		for d: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
			if BuildingPlanDB.is_inside_building(p + d * eps):
				inside += 1
		if inside != 1:
			continue
		var a: Vector2 = ns[0]
		var b: Vector2 = ns[1]
		if not to3(a).cross(Vector3.UP).is_equal_approx(to3(b)):
			var tmp := a
			a = b
			b = tmp
		out.append({"p": p, "a": a, "b": b})
	return out


## 색 띠 줄눈 [{p: 바깥 면 위 점, out}]: 한 벽 안에서 띠가 바뀌는 조각 경계 + 코어와 이어지는 벽 끝(띠가 다르면)
static func band_joints() -> Array:
	var walls := {}   # "세대_벽" -> {col: face}
	for f: Dictionary in wall_faces():
		var key := "%s_%d" % [f["unit"], f["wall_index"]]
		if not walls.has(key):
			walls[key] = {}
		(walls[key] as Dictionary)[int(f["col"])] = f
	var core_rects: Array[Rect2] = [BuildingPlanDB.shaft(), BuildingPlanDB.stair()]
	core_rects.append_array(BuildingPlanDB.hall())
	var t := Balance.WALL_THICKNESS
	var out := []
	for key: String in walls:
		var cols: Dictionary = walls[key]
		var order: Array = cols.keys()
		order.sort()
		var first: Dictionary = cols[order[0]]
		var on_x: bool = first["on_x"]
		var normal: Vector2 = first["out"]
		var dir := Vector2(1, 0) if on_x else Vector2(0, 1)
		var line: Vector2 = (first["face_center"] as Vector2)
		var at := func(s: float) -> Vector2: return Vector2(s, line.y) if on_x else Vector2(line.x, s)
		for i in order.size():
			var f: Dictionary = cols[order[i]]
			var s: float = _along(f, on_x)
			var half := float(f["len"]) * 0.5
			if i + 1 < order.size():
				var g: Dictionary = cols[order[i + 1]]
				if g["band"] != f["band"]:
					out.append({"p": at.call(s + half), "out": normal})
			for end: float in ([s - half] if i == 0 else []) + ([s + half] if i == order.size() - 1 else []):
				var beyond: Vector2 = at.call(end + signf(end - s) * 0.3) - normal * (t * 0.5 + 0.3)
				var p: Vector2 = at.call(end)
				# 오목 모서리(코어 벽이 직각으로 막는 끝)는 줄눈이 보이지 않는다
				if f["band"] != FacadeDB.CORE_BAND and _in_rects(core_rects, beyond) 						and not BuildingPlanDB.is_inside_building(p + normal * 0.05):
					out.append({"p": p, "out": normal})
	return out


## 공동현관: 1층에만 열리는 코어 로비문 ({} = 없음). {p: 바깥 면 위 문 중심, out, w}
static func lobby_door() -> Dictionary:
	for c: Dictionary in core_faces():
		for o: Dictionary in c["openings"]:
			if o["when"] != "ground":
				continue
			var a: Vector2 = c["a"]
			var at: float = o["at"]
			var p := Vector2(at, a.y) if bool(c["on_x"]) else Vector2(a.x, at)
			return {"p": p + (c["out"] as Vector2) * Balance.WALL_THICKNESS * 0.5, "out": c["out"],
				"w": float(o["w"])}
	return {}


## 선분 a→b 를 따라 모듈 폭(module_width) 기준으로 늘여 놓을 모듈 변환들 (로컬 +Z = out, 원점 = 바깥 면 위).
## 양 끝을 extend 만큼 늘인다 (모서리 모듈과 맞물리게). 모듈 수 = 길이 / 폭 반올림, 폭은 길이에 맞춰 늘인다.
static func stretched_modules(a: Vector2, b: Vector2, out: Vector2, y: float, module_width: float,
		extend: float) -> Array[Transform3D]:
	var dir := (b - a).normalized()
	var p0 := a - dir * extend
	var length := a.distance_to(b) + extend * 2.0
	var n := maxi(1, roundi(length / module_width))
	var piece := length / n
	var basis := facing(out)
	basis.x *= piece / module_width
	var off := out * Balance.WALL_THICKNESS * 0.5
	var xfs: Array[Transform3D] = []
	for i in n:
		var c := p0 + dir * piece * (i + 0.5) + off
		xfs.append(Transform3D(basis, Vector3(c.x, y, c.y)))
	return xfs


## 외관 키트 모듈 회전: 로컬 +Z(바깥 돌출) = out, +Y = 위, +X = 바깥에서 볼 때 오른쪽
static func facing(out: Vector2) -> Basis:
	var z := to3(out)
	return Basis(Vector3.UP.cross(z), Vector3.UP, z)


static func to3(v: Vector2) -> Vector3:
	return Vector3(v.x, 0.0, v.y)


static func _along(f: Dictionary, on_x: bool) -> float:
	var c: Vector2 = f["face_center"]
	return c.x if on_x else c.y


static func _in_rects(rects: Array[Rect2], p: Vector2) -> bool:
	for r in rects:
		if r.has_point(p):
			return true
	return false
