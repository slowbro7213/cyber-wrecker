class_name BuildingPlanDB
extends RefCounted
## 동(棟) 평면 — 계단식(홀식) 아파트 한 층: 가운데 코어(계단홀 + 엘리베이터 + 계단실)와 양옆 2세대.
## 좌표: 건물 로컬 (x, z) 미터. +z = 남쪽(앞면, 캠프 방향). 세대 평면(UnitPlanDB)을 offset/mirror_x 로 배치한다.
## 이 파일과 UnitPlanDB 의 수치는 실제 치수(도면 좌표)다. 월드 좌표 = 도면 좌표 × Balance.PLAN_SCALE (게임용 과장).
## 도면 좌표 상수(_ 접두사)는 직접 쓰지 말고, 배율이 적용된 함수(hall(), shaft(), stair(), to_world() ...)를 쓴다.
##
##  x: -14.4            -2.4 -0.2   2.4    6.0            15.0
## z-4.8                 ┌────┬─────┬──────┬──────────────┐
##       ┌───────────────┤승강│ 홀  │계단실│              │
##  -3.6 │               │ 기 │     │ ⇅    │  B 세대      │
##  -2.6 │  A 세대       ├─문─┘     │      │  (타워형 ㄴ자,│
##       │  (판상형 1자) │          문     │   좌우 반전)  │
##   0.0 │              문  계단홀  ├──────┴──┐           │
##   0.9 │               │          문 ← B 현관          │
##       │               │          │                    │
##   4.8 └───────────────┴──로비문──┴────────────────────┘   (로비문은 1층만)
##
## 코어는 파괴되지 않는 정적 구조(WORLD)다. 1층 로비에서 계단/엘리베이터로 작업층까지 올라간다.

## 세대 배치 (offset 은 도면 좌표). id 는 조각 id 에 들어간다 (f{층}_{id}_c_..). 순서·offset·mirror 를 바꾸면 세이브 호환이 깨진다.
const UNITS := [
	{"id": "A", "name": "A호 (판상형)", "type": "flat", "offset": Vector2(-8.4, 0.6), "mirror_x": false},
	{"id": "B", "name": "B호 (타워형)", "type": "tower_l", "offset": Vector2(8.7, 0.0), "mirror_x": true},
]

## 계단홀 바닥 (층마다 슬래브)
const _HALL: Array[Rect2] = [
	Rect2(-2.4, -2.6, 4.8, 7.4),
	Rect2(-0.2, -4.8, 2.6, 2.2),
]
## 엘리베이터 샤프트
const _SHAFT := Rect2(-2.4, -4.8, 2.2, 2.2)
## 계단실 (B 세대 ㄴ자의 빈 칸). 첫 계단은 동쪽 칸(x 4.2~6.0), 둘째 계단은 서쪽 칸(x 2.4~4.2)
const _STAIR := Rect2(2.4, -4.8, 3.6, 4.8)
const _STAIR_SPLIT_X := 4.2
const _STAIR_LANDING_DEPTH := 1.2   # 층 참(남쪽 끝) 과 중간 참(북쪽 끝)의 깊이
const STAIR_STEPS := 8             # 계단 한 번(반 층)의 단 수 (시각용, 충돌은 경사로)

## 코어 벽 (세대 벽이 맡지 않는 면). when: always / ground(1층만) / stops(엘리베이터가 서는 층 = 1층과 작업층)
const _CORE_WALLS := [
	{"a": Vector2(-2.4, -4.8), "b": Vector2(6.0, -4.8), "openings": []},                   # 북측
	{"a": Vector2(-2.4, -4.8), "b": Vector2(-2.4, -3.6), "openings": []},                  # 승강기 서측 (A 세대 뒤)
	{"a": Vector2(-2.4, -2.6), "b": Vector2(-0.2, -2.6), "openings": [                     # 승강기 문
		{"at": -1.3, "w": 1.1, "when": "stops"}]},
	{"a": Vector2(-0.2, -4.8), "b": Vector2(-0.2, -2.6), "openings": []},                  # 승강기 | 홀
	{"a": Vector2(2.4, -4.8), "b": Vector2(2.4, 0.0), "openings": [                        # 홀 | 계단실
		{"at": -0.6, "w": 1.2, "when": "always"}]},
	{"a": Vector2(-2.4, 4.8), "b": Vector2(2.4, 4.8), "openings": [                        # 남측 입면 (1층 로비문)
		{"at": 0.0, "w": 1.8, "when": "ground"}]},
]
## 승강기 문 앞 호출 버튼 위치 (홀 쪽)
const _ELEVATOR_CALL_PANEL := Vector2(-0.45, -2.45)

## 엘리베이터 앞 지점: 엘리베이터로 이동(워프)했을 때 내리는 곳 (작업층·로비). 하루 시작 트리거는 1층 카 안이다.
const _HALL_SPAWN := Vector2(-1.3, -1.6)


# ---------------------------------------------------------------- 도면 → 월드 (배율 적용)
static func scaled(p: Vector2) -> Vector2:
	return p * Balance.PLAN_SCALE


static func scaled_rect(r: Rect2) -> Rect2:
	return Rect2(r.position * Balance.PLAN_SCALE, r.size * Balance.PLAN_SCALE)


## 계단홀 바닥 (층마다 슬래브)
static func hall() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for r in _HALL:
		out.append(scaled_rect(r))
	return out


## 엘리베이터 샤프트
static func shaft() -> Rect2:
	return scaled_rect(_SHAFT)


## 계단실. 첫 계단은 동쪽 칸, 둘째 계단은 서쪽 칸 (경계 = stair_split_x())
static func stair() -> Rect2:
	return scaled_rect(_STAIR)


static func stair_split_x() -> float:
	return _STAIR_SPLIT_X * Balance.PLAN_SCALE


## 층 참(남쪽 끝)과 중간 참(북쪽 끝)의 깊이
static func stair_landing_depth() -> float:
	return _STAIR_LANDING_DEPTH * Balance.PLAN_SCALE


## 코어 벽 (a, b, 개구부 at/w 에 배율 적용, when 유지)
static func core_walls() -> Array:
	var out := []
	for w: Dictionary in _CORE_WALLS:
		var openings := []
		for o: Dictionary in w["openings"]:
			openings.append({"at": float(o["at"]) * Balance.PLAN_SCALE, "w": float(o["w"]) * Balance.PLAN_SCALE,
				"when": o["when"]})
		out.append({"a": scaled(w["a"]), "b": scaled(w["b"]), "openings": openings})
	return out


## 승강기 문 앞 호출 버튼 위치 (홀 쪽)
static func elevator_call_panel() -> Vector2:
	return scaled(_ELEVATOR_CALL_PANEL)


## 작업층 도착 지점: 엘리베이터 앞
static func hall_spawn() -> Vector2:
	return scaled(_HALL_SPAWN)


static func get_unit(unit_id: String) -> Dictionary:
	for u in UNITS:
		if u["id"] == unit_id:
			return u
	return {}


## 세대 로컬 좌표(도면) → 건물 로컬 좌표(월드, 배율 적용)
static func to_world(unit: Dictionary, p: Vector2) -> Vector2:
	var q := Vector2(-p.x, p.y) if unit["mirror_x"] else p
	return scaled(q + (unit["offset"] as Vector2))


static func rect_to_world(unit: Dictionary, r: Rect2) -> Rect2:
	var a := to_world(unit, r.position)
	var b := to_world(unit, r.end)
	return Rect2(Vector2(minf(a.x, b.x), minf(a.y, b.y)), r.size * Balance.PLAN_SCALE)


## 세대 벽을 건물 좌표로 변환 (a<b 유지, 반전 시 x 방향 벽의 개구부 좌표도 반전)
static func unit_walls(unit: Dictionary) -> Array:
	var out := []
	for w: Dictionary in UnitPlanDB.walls(unit["type"]):
		var a := to_world(unit, w["a"])
		var b := to_world(unit, w["b"])
		var on_x := is_equal_approx(a.y, b.y)
		var openings := []
		for o: Dictionary in w["openings"]:
			var at: float = o["at"]
			if on_x and unit["mirror_x"]:
				at = -at
			at += (unit["offset"] as Vector2).x if on_x else (unit["offset"] as Vector2).y
			openings.append({"at": at * Balance.PLAN_SCALE, "w": float(o["w"]) * Balance.PLAN_SCALE,
				"type": o["type"]})
		if (on_x and a.x > b.x) or (not on_x and a.y > b.y):
			var t := a
			a = b
			b = t
		out.append({"a": a, "b": b, "openings": openings})
	return out


## 세대 바닥 직사각형 (건물 좌표). 외피와 천장 슬래브 범위
static func unit_footprint(unit: Dictionary) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for r: Rect2 in UnitPlanDB.footprint(unit["type"]):
		out.append(rect_to_world(unit, r))
	return out


## 모든 세대 바닥 직사각형 (건물 좌표)
static func footprint() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for u in UNITS:
		out.append_array(unit_footprint(u))
	return out


## 동 전체 외곽 (세대 + 코어)
static func bounds() -> Rect2:
	var r := stair().merge(shaft())
	for h in hall():
		r = r.merge(h)
	for f in footprint():
		r = r.merge(f)
	return r


## 세대 안의 실(室) 중심 (건물 좌표). 테스트·배치용
static func room_center(unit_id: String, room_id: String) -> Vector2:
	var u := get_unit(unit_id)
	var room := UnitPlanDB.get_room(u["type"], room_id)
	var r: Rect2 = room["rects"][0]
	return to_world(u, r.get_center())


## 점이 어느 세대 안에 있는지 (없으면 "")
static func unit_at(p: Vector2) -> String:
	for u in UNITS:
		for r in unit_footprint(u):
			if r.has_point(p):
				return u["id"]
	return ""


## 동 전체(세대 + 코어) 바닥 직사각형
## 한 층 평면의 중앙 (월드 배율, 건물 로컬 x, z). 워프 후 플레이어가 바라보는 곳.
static func floor_center() -> Vector2:
	var bounds := Rect2()
	var first := true
	for r in all_rects():
		bounds = r if first else bounds.merge(r)
		first = false
	return bounds.get_center()


static func all_rects() -> Array[Rect2]:
	var out: Array[Rect2] = footprint()
	out.append_array(hall())
	out.append(shaft())
	out.append(stair())
	return out


static func is_inside_building(p: Vector2) -> bool:
	for r in all_rects():
		if r.has_point(p):
			return true
	return false


## 동 외곽선: 직사각형 합집합의 경계 선분 [{"a", "b", "out"(바깥쪽 단위 법선)}].
## 플레이어가 건물 밖으로 나가지 못하게 하는 보이지 않는 벽(BuildingCore)에 쓴다.
static func outline() -> Array:
	var rects := all_rects()
	var xs := {}
	var zs := {}
	for r in rects:
		xs[snappedf(r.position.x, 0.001)] = true
		xs[snappedf(r.end.x, 0.001)] = true
		zs[snappedf(r.position.y, 0.001)] = true
		zs[snappedf(r.end.y, 0.001)] = true
	var xl: Array = xs.keys()
	var zl: Array = zs.keys()
	xl.sort()
	zl.sort()
	var out := []
	var eps := 0.01
	for z: float in zl:          # x 방향 경계
		_scan(out, xl, func(s: float) -> Vector2: return Vector2(s, z), Vector2(0, eps))
	for x: float in xl:          # z 방향 경계
		_scan(out, zl, func(s: float) -> Vector2: return Vector2(x, s), Vector2(eps, 0))
	return out


## 한 직선 위를 구간별로 훑으며 한쪽만 건물 안인 구간을 경계로 모은다 (같은 방향 구간은 이어 붙임)
static func _scan(out: Array, cuts: Array, at: Callable, n: Vector2) -> void:
	var cur := {}
	for i in cuts.size() - 1:
		var m: Vector2 = at.call((float(cuts[i]) + float(cuts[i + 1])) * 0.5)
		var plus := is_inside_building(m + n)
		var minus := is_inside_building(m - n)
		var normal := Vector2.ZERO
		if plus != minus:
			normal = -n.normalized() if plus else n.normalized()
		if not cur.is_empty() and cur["out"] == normal and normal != Vector2.ZERO:
			cur["b"] = at.call(float(cuts[i + 1]))
			continue
		if not cur.is_empty():
			out.append(cur)
		cur = {}
		if normal != Vector2.ZERO:
			cur = {"a": at.call(float(cuts[i])), "b": at.call(float(cuts[i + 1])), "out": normal}
	if not cur.is_empty():
		out.append(cur)


static func is_in_hall(p: Vector2) -> bool:
	for h in hall():
		if h.has_point(p):
			return true
	return false
