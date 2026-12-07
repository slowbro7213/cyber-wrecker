class_name UnitPlanDB
extends RefCounted
## 세대 평면 유형 (서울 32평형 = 전용 84㎡급, 방 3 · 욕실 2 · 거실~주방~화재 대피공간, 천장고 2.3m).
## 수치는 실제 치수(도면 좌표)다. 게임에서는 Balance.PLAN_SCALE / HEIGHT_SCALE 로 과장해서 놓는다 (BuildingPlanDB).
## 좌표: 세대 로컬 (x, z) 미터. +z = 남쪽(앞면, 캠프 방향), -z = 북쪽.
## 세대를 건물 어디에 어떤 방향으로 놓는지는 BuildingPlanDB(동 평면)가 정한다.
##
## 벽 데이터: a→b 축 정렬 선분(벽 중심선, a<b). openings 의 "at" 은 벽 진행 축 위의 개구부 중심 좌표, "w" 는 폭.
## 개구부 type: door(문, 방화문 포함) / window(허리창) / sliding(바닥까지 내려오는 큰 창). 세로 구성은 Building 이 결정.
## 주의: 각 유형의 walls 순서와 분할 규칙이 조각 id 를 결정한다. 바꾸면 GameState.SAVE_VERSION 을 올릴 것.
##
## ■ tower_l — 타워형 ㄴ자. 오른쪽 뒤(x 2.7~6.3, z -4.8~0)가 비어 있는 칸 = 계단실 자리.
##  x: -6.3      -2.7 -1.5  0.3 0.9  2.7          6.3
## z-4.8 ┌─────────┬────┬──────┬────┐
##       │ 침실3   │복도│ 주방 │대피│   (계단실)
##  -3.6 │        문    │      ├방화문
##  -1.8 ├─────────┤    ├────┐ │    │
##       │ 안방욕실│    │공용│ │    │
##   0.0 ├──문─────┤    ├─문─┴─┘    ├────────────┐
##       │ 안방    │        거실·식당       현관 문 ← 현관문 (동측 = 계단홀)
##   1.8 │        문                  ├──문────────┤
##   3.6 ├─발코니창┤                  │   침실2    │
##       │ 발코니  │                  │            │
##   4.8 └─────────┴──── 거실 큰 창 ──┴────────────┘
##
## ■ flat — 판상형(1자) 3베이. 남향에 안방·거실·침실2, 북쪽에 침실3·욕실·주방·대피공간 (맞통풍).
##  x: -6.0      -2.4 -1.2 0.6      4.2   6.0
## z-4.2 ┌─────────┬────┬────┬──────┬─────┐
##       │ 침실3   │복도│팬트│ 주방 │대피 │
##  -3.0 │        문    │ 리 │      문     │
##  -2.4 │         │    ├────┤      │     │
##  -1.8 ├─────────┤    │공용│      ├─────┤
##       │ 안방욕실│    │욕실│      │현관 문 ← 현관문 (동측 = 계단홀)
##   0.0 ├──문─────┤    └─문─┴──────┤     │
##       │ 안방   문     거실·식당   ·     │
##   1.2 │         │              ├──문───┤
##   3.0 ├─발코니창┤              │ 침실2 │
##       │ 발코니  │              │       │
##   4.2 └─────────┴── 거실 큰 창 ─┴───────┘

const TYPES := {
	"tower_l": {
		"name": "타워형 (ㄴ자)",
		# 천장 슬래브 범위 (직사각형 2개). Rect2(x, z, 폭, 깊이)
		"footprint": [
			Rect2(-6.3, 0.0, 12.6, 4.8),   # 앞(남향) 동: 안방·발코니 / 거실 / 현관·침실2
			Rect2(-6.3, -4.8, 9.0, 4.8),   # 뒤(북측) 동: 침실3·안방욕실 / 복도 / 공용욕실·주방·대피공간
		],
		# 실(室) 정의. 생성에는 쓰지 않고 스폰·기록물 배치·검증·문서화에 쓴다.
		# type: bedroom / bathroom / living / kitchen / balcony / evacuation / hall
		"rooms": [
			{"id": "master", "name": "안방", "type": "bedroom", "rects": [Rect2(-6.3, 0.0, 3.6, 3.6)]},
			{"id": "master_balcony", "name": "안방 발코니", "type": "balcony", "attached_to": "master",
				"rects": [Rect2(-6.3, 3.6, 3.6, 1.2)]},
			{"id": "master_bath", "name": "안방 욕실", "type": "bathroom", "attached_to": "master",
				"rects": [Rect2(-6.3, -1.8, 3.6, 1.8)]},
			{"id": "bedroom2", "name": "침실2", "type": "bedroom", "rects": [Rect2(2.7, 1.8, 3.6, 3.0)]},
			{"id": "bedroom3", "name": "침실3", "type": "bedroom", "rects": [Rect2(-6.3, -4.8, 3.6, 3.0)]},
			{"id": "common_bath", "name": "공용 욕실", "type": "bathroom", "attached_to": "living",
				"rects": [Rect2(-1.5, -1.8, 1.8, 1.8)]},
			{"id": "living", "name": "거실·식당", "type": "living", "rects": [Rect2(-2.7, 0.0, 5.4, 4.8)]},
			{"id": "kitchen", "name": "주방", "type": "kitchen", "attached_to": "living",
				"rects": [Rect2(0.3, -1.8, 2.4, 1.8), Rect2(-1.5, -3.6, 4.2, 1.8), Rect2(-1.5, -4.8, 2.4, 1.2)]},
			{"id": "evacuation", "name": "화재 대피공간", "type": "evacuation", "attached_to": "kitchen",
				"rects": [Rect2(0.9, -4.8, 1.8, 1.2)]},
			{"id": "hallway", "name": "복도", "type": "hall", "rects": [Rect2(-2.7, -4.8, 1.2, 4.8)]},
			{"id": "entry", "name": "현관", "type": "hall", "rects": [Rect2(2.7, 0.0, 3.6, 1.8)]},
		],
		"walls": [
			# ---- 외벽
			{"a": Vector2(-6.3, 4.8), "b": Vector2(6.3, 4.8), "openings": [      # 남측 입면
				{"at": -4.5, "w": 2.4, "type": "window"},     # 안방 발코니 창
				{"at": 0.0, "w": 3.6, "type": "sliding"},     # 거실 큰 창
				{"at": 4.5, "w": 1.8, "type": "window"},      # 침실2
			]},
			{"a": Vector2(-6.3, -4.8), "b": Vector2(-6.3, 4.8), "openings": [     # 서측
				{"at": -3.3, "w": 1.2, "type": "window"},     # 침실3
				{"at": 1.8, "w": 1.2, "type": "window"},      # 안방
			]},
			{"a": Vector2(6.3, 0.0), "b": Vector2(6.3, 4.8), "openings": [        # 동측 (계단홀 쪽)
				{"at": 0.9, "w": 1.0, "type": "door"},        # 현관문
			]},
			{"a": Vector2(2.7, 0.0), "b": Vector2(6.3, 0.0), "openings": []},    # 계단실 쪽 (ㄴ자 안쪽)
			{"a": Vector2(2.7, -4.8), "b": Vector2(2.7, 0.0), "openings": []},   # 계단실 쪽 (주방 측)
			{"a": Vector2(-6.3, -4.8), "b": Vector2(2.7, -4.8), "openings": [     # 북측 입면
				{"at": -4.5, "w": 1.5, "type": "window"},     # 침실3
				{"at": -0.3, "w": 1.2, "type": "window"},     # 주방
				{"at": 1.8, "w": 1.0, "type": "window"},      # 대피공간
			]},
			# ---- 내벽
			{"a": Vector2(-6.3, 0.0), "b": Vector2(-2.7, 0.0), "openings": [      # 안방 | 안방 욕실
				{"at": -3.5, "w": 0.8, "type": "door"},
			]},
			{"a": Vector2(-1.5, 0.0), "b": Vector2(0.3, 0.0), "openings": [       # 거실 | 공용 욕실
				{"at": -0.6, "w": 0.8, "type": "door"},
			]},
			{"a": Vector2(-6.3, 3.6), "b": Vector2(-2.7, 3.6), "openings": [      # 안방 | 발코니
				{"at": -4.5, "w": 2.4, "type": "sliding"},
			]},
			{"a": Vector2(-2.7, -4.8), "b": Vector2(-2.7, 4.8), "openings": [     # 침실3·안방 | 복도·거실
				{"at": -3.3, "w": 0.9, "type": "door"},       # 침실3 문 (복도에서)
				{"at": 0.9, "w": 0.9, "type": "door"},        # 안방 문 (거실에서)
			]},
			{"a": Vector2(-6.3, -1.8), "b": Vector2(-2.7, -1.8), "openings": []}, # 침실3 | 안방 욕실
			{"a": Vector2(-1.5, -4.8), "b": Vector2(-1.5, 0.0), "openings": []},  # 복도 | 공용 욕실·주방
			{"a": Vector2(-1.5, -1.8), "b": Vector2(0.3, -1.8), "openings": []},  # 공용 욕실 | 주방
			{"a": Vector2(0.3, -1.8), "b": Vector2(0.3, 0.0), "openings": []},    # 공용 욕실 | 주방
			{"a": Vector2(0.9, -4.8), "b": Vector2(0.9, -3.6), "openings": []},   # 주방 | 대피공간
			{"a": Vector2(0.9, -3.6), "b": Vector2(2.7, -3.6), "openings": [      # 주방 | 대피공간
				{"at": 1.8, "w": 0.9, "type": "door"},        # 방화문
			]},
			{"a": Vector2(2.7, 1.8), "b": Vector2(2.7, 4.8), "openings": []},     # 거실 | 침실2
			{"a": Vector2(2.7, 1.8), "b": Vector2(6.3, 1.8), "openings": [        # 현관 | 침실2
				{"at": 3.5, "w": 0.9, "type": "door"},
			]},
		],
		"spawn": Vector2(0.0, 2.4),   # 거실 중앙
	},
	"flat": {
		"name": "판상형 (1자)",
		"footprint": [
			Rect2(-6.0, -4.2, 12.0, 8.4),
		],
		"rooms": [
			{"id": "master", "name": "안방", "type": "bedroom", "rects": [Rect2(-6.0, 0.0, 3.6, 3.0)]},
			{"id": "master_balcony", "name": "안방 발코니", "type": "balcony", "attached_to": "master",
				"rects": [Rect2(-6.0, 3.0, 3.6, 1.2)]},
			{"id": "master_bath", "name": "안방 욕실", "type": "bathroom", "attached_to": "master",
				"rects": [Rect2(-6.0, -1.8, 3.6, 1.8)]},
			{"id": "bedroom2", "name": "침실2", "type": "bedroom", "rects": [Rect2(2.4, 1.2, 3.6, 3.0)]},
			{"id": "bedroom3", "name": "침실3", "type": "bedroom", "rects": [Rect2(-6.0, -4.2, 3.6, 2.4)]},
			{"id": "common_bath", "name": "공용 욕실", "type": "bathroom", "attached_to": "living",
				"rects": [Rect2(-1.2, -2.4, 1.8, 2.4)]},
			{"id": "living", "name": "거실·식당", "type": "living",
				"rects": [Rect2(-2.4, 0.0, 4.8, 4.2), Rect2(2.4, 0.0, 1.8, 1.2)]},
			{"id": "kitchen", "name": "주방", "type": "kitchen", "attached_to": "living",
				"rects": [Rect2(0.6, -4.2, 3.6, 4.2), Rect2(-1.2, -4.2, 1.8, 1.8)]},
			{"id": "evacuation", "name": "화재 대피공간", "type": "evacuation", "attached_to": "kitchen",
				"rects": [Rect2(4.2, -4.2, 1.8, 2.4)]},
			{"id": "hallway", "name": "복도", "type": "hall", "rects": [Rect2(-2.4, -4.2, 1.2, 4.2)]},
			{"id": "entry", "name": "현관", "type": "hall", "rects": [Rect2(4.2, -1.8, 1.8, 3.0)]},
		],
		"walls": [
			# ---- 외벽
			{"a": Vector2(-6.0, 4.2), "b": Vector2(6.0, 4.2), "openings": [      # 남측 입면
				{"at": -4.2, "w": 2.4, "type": "window"},     # 안방 발코니 창
				{"at": 0.0, "w": 3.6, "type": "sliding"},     # 거실 큰 창
				{"at": 4.2, "w": 1.8, "type": "window"},      # 침실2
			]},
			{"a": Vector2(-6.0, -4.2), "b": Vector2(6.0, -4.2), "openings": [    # 북측 입면
				{"at": -4.2, "w": 1.5, "type": "window"},     # 침실3
				{"at": 2.4, "w": 1.2, "type": "window"},      # 주방
				{"at": 5.1, "w": 1.0, "type": "window"},      # 대피공간
			]},
			{"a": Vector2(-6.0, -4.2), "b": Vector2(-6.0, 4.2), "openings": [    # 서측
				{"at": -3.0, "w": 1.2, "type": "window"},     # 침실3
				{"at": 1.5, "w": 1.2, "type": "window"},      # 안방
			]},
			{"a": Vector2(6.0, -4.2), "b": Vector2(6.0, 4.2), "openings": [      # 동측 (계단홀 쪽)
				{"at": -0.6, "w": 1.0, "type": "door"},       # 현관문
			]},
			# ---- 내벽
			{"a": Vector2(-6.0, 0.0), "b": Vector2(-2.4, 0.0), "openings": [     # 안방 | 안방 욕실
				{"at": -3.3, "w": 0.8, "type": "door"},
			]},
			{"a": Vector2(-6.0, -1.8), "b": Vector2(-2.4, -1.8), "openings": []}, # 침실3 | 안방 욕실
			{"a": Vector2(-6.0, 3.0), "b": Vector2(-2.4, 3.0), "openings": [     # 안방 | 발코니
				{"at": -4.2, "w": 2.4, "type": "sliding"},
			]},
			{"a": Vector2(-2.4, -4.2), "b": Vector2(-2.4, 4.2), "openings": [    # 침실3·안방 | 복도·거실
				{"at": -3.0, "w": 0.9, "type": "door"},       # 침실3 문 (복도에서)
				{"at": 1.5, "w": 0.9, "type": "door"},        # 안방 문 (거실에서)
			]},
			{"a": Vector2(-1.2, -4.2), "b": Vector2(-1.2, 0.0), "openings": []}, # 복도 | 팬트리·공용 욕실
			{"a": Vector2(-1.2, 0.0), "b": Vector2(0.6, 0.0), "openings": [      # 거실 | 공용 욕실
				{"at": -0.3, "w": 0.8, "type": "door"},
			]},
			{"a": Vector2(-1.2, -2.4), "b": Vector2(0.6, -2.4), "openings": []}, # 공용 욕실 | 팬트리
			{"a": Vector2(0.6, -2.4), "b": Vector2(0.6, 0.0), "openings": []},   # 공용 욕실 | 주방
			{"a": Vector2(4.2, -4.2), "b": Vector2(4.2, 0.0), "openings": [      # 주방 | 대피공간·현관
				{"at": -3.0, "w": 0.9, "type": "door"},       # 방화문
			]},
			{"a": Vector2(4.2, -1.8), "b": Vector2(6.0, -1.8), "openings": []},  # 대피공간 | 현관
			{"a": Vector2(2.4, 1.2), "b": Vector2(2.4, 4.2), "openings": []},    # 거실 | 침실2
			{"a": Vector2(2.4, 1.2), "b": Vector2(6.0, 1.2), "openings": [       # 거실·현관 | 침실2
				{"at": 3.3, "w": 0.9, "type": "door"},
			]},
		],
		"spawn": Vector2(0.0, 2.1),   # 거실 중앙
	},
}


static func get_type(type_id: String) -> Dictionary:
	return TYPES.get(type_id, {})


static func footprint(type_id: String) -> Array:
	return get_type(type_id).get("footprint", [])


static func walls(type_id: String) -> Array:
	return get_type(type_id).get("walls", [])


static func rooms(type_id: String) -> Array:
	return get_type(type_id).get("rooms", [])


## 평면 외곽 경계 (x, z, 폭, 깊이)
static func bounds(type_id: String) -> Rect2:
	var fp := footprint(type_id)
	var r: Rect2 = fp[0]
	for i in range(1, fp.size()):
		r = r.merge(fp[i])
	return r


## 바닥 면적(㎡, 벽 중심선 기준)
static func floor_area(type_id: String) -> float:
	var a := 0.0
	for r: Rect2 in footprint(type_id):
		a += r.get_area()
	return a


static func is_inside(type_id: String, p: Vector2) -> bool:
	for r: Rect2 in footprint(type_id):
		if r.has_point(p):
			return true
	return false


static func get_room(type_id: String, room_id: String) -> Dictionary:
	for r in rooms(type_id):
		if r["id"] == room_id:
			return r
	return {}


static func rooms_of_type(type_id: String, room_type: String) -> Array:
	return rooms(type_id).filter(func(r: Dictionary) -> bool: return r["type"] == room_type)
