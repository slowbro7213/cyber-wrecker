class_name UnitPlanDB
extends RefCounted
## 한 층 = 서울 32평형(전용 84㎡급) 아파트 1세대. ㄴ자 평면.
## 좌표: 건물 로컬 (x, z) 미터. +z = 남쪽(앞면, 캠프 방향), -z = 북쪽.
## 오른쪽 뒤(x 2.7~6.3, z -4.8~0)는 비어 있는 칸 = 계단실/엘리베이터 코어 자리 (현관문이 이쪽으로 난다).
##
##  x: -6.3      -2.7 -1.5  0.3 0.9  2.7          6.3
## z-4.8 ┌─────────┬────┬──────┬────┐
##       │ 침실3   │복도│ 주방 │대피│   (코어)
##  -3.6 │        문    │      ├방화문
##  -1.8 ├─────────┤    ├────┐ │    │
##       │ 안방욕실│    │공용│ │    │
##   0.0 ├──문─────┤    ├─문─┴─┘    ├────현관문────┐
##       │ 안방    │        거실·식당       현관   │
##   1.8 │        문                  ├──문────────┤
##   3.6 ├─발코니창┤                  │   침실2    │
##       │ 발코니  │                  │            │
##   4.8 └─────────┴──── 거실 큰 창 ──┴────────────┘
##
## 벽 데이터: a→b 축 정렬 선분(벽 중심선). openings 의 "at" 은 벽 진행 축 위의 개구부 중심 좌표, "w" 는 폭.
## 개구부 type: door(문, 방화문 포함) / window(허리창) / sliding(바닥까지 내려오는 큰 창). 세로 구성은 Building 이 결정.
## 주의: WALLS 순서와 분할 규칙이 조각 id 를 결정한다. 바꾸면 GameState.SAVE_VERSION 을 올릴 것.

## 천장 슬래브 범위 (ㄴ자 = 직사각형 2개). Rect2(x, z, 폭, 깊이)
const FOOTPRINT: Array[Rect2] = [
	Rect2(-6.3, 0.0, 12.6, 4.8),   # 앞(남향) 동: 안방·발코니 / 거실 / 현관·침실2
	Rect2(-6.3, -4.8, 9.0, 4.8),   # 뒤(북측) 동: 침실3·안방욕실 / 복도 / 공용욕실·주방·대피공간
]

## 실(室) 정의. 생성에는 쓰지 않고 스폰·기록물 배치·검증·문서화에 쓴다.
## type: bedroom / bathroom / living / kitchen / balcony / evacuation / hall
const ROOMS := [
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
]

const WALLS := [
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
	{"a": Vector2(6.3, 0.0), "b": Vector2(6.3, 4.8), "openings": [        # 동측
		{"at": 3.3, "w": 1.2, "type": "window"},      # 침실2
	]},
	{"a": Vector2(2.7, 0.0), "b": Vector2(6.3, 0.0), "openings": [        # 코어 쪽 (ㄴ자 안쪽)
		{"at": 4.5, "w": 1.0, "type": "door"},        # 현관문
	]},
	{"a": Vector2(2.7, -4.8), "b": Vector2(2.7, 0.0), "openings": []},    # 코어 쪽 (주방 측)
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
]

## 층 진입 위치 (거실 중앙)
const SPAWN := Vector2(0.0, 2.4)


## 평면 외곽 경계 (x, z, 폭, 깊이)
static func bounds() -> Rect2:
	var r := FOOTPRINT[0]
	for i in range(1, FOOTPRINT.size()):
		r = r.merge(FOOTPRINT[i])
	return r


## 바닥 면적(㎡, 벽 중심선 기준)
static func floor_area() -> float:
	var a := 0.0
	for r in FOOTPRINT:
		a += r.get_area()
	return a


static func is_inside(p: Vector2) -> bool:
	for r in FOOTPRINT:
		if r.has_point(p):
			return true
	return false


static func get_room(id: String) -> Dictionary:
	for r in ROOMS:
		if r["id"] == id:
			return r
	return {}


static func rooms_of_type(type: String) -> Array:
	return ROOMS.filter(func(r: Dictionary) -> bool: return r["type"] == type)
