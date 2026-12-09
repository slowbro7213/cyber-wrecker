class_name LoreDB
extends RefCounted
## 건물 내 남겨진 기록물. 제목·본문은 localization/lore.csv.
## type "note"   : 종이 노트. 바로 열람.
## type "tablet" : 태블릿. 에너지를 공급(Balance.TABLET_POWER_COST)해야 열람.
## floor: 0 = 1층. unit: 세대 id (BuildingPlanDB.UNITS). pos: 그 세대 평면(UnitPlanDB) 로컬 (x, z) — 평면 안쪽이어야 한다.

const ENTRIES := [
	{
		"id": "note_eviction_notice",
		"floor": 34,  # 최상층
		"unit": "B",
		"pos": Vector2(-4.5, -3.3),  # 침실3
		"type": "note",
	},
	{
		"id": "tablet_board_minutes",
		"floor": 24,
		"unit": "B",
		"pos": Vector2(4.5, 3.3),  # 침실2
		"type": "tablet",
	},
	{
		"id": "note_child_drawing",
		"floor": 12,
		"unit": "A",
		"pos": Vector2(-1.5, 3.5),  # 거실
		"type": "note",
	},
]


## 번역 키 (localization/lore.csv)
static func title_key(id: String) -> String:
	return "LORE_%s_TITLE" % id.to_upper()


static func body_key(id: String) -> String:
	return "LORE_%s_BODY" % id.to_upper()


## 현재 언어의 기록물 제목
static func title(id: String) -> String:
	return Loc.t(title_key(id))


## 현재 언어의 기록물 본문
static func body(id: String) -> String:
	return Loc.t(body_key(id))


static func get_entry(id: String) -> Dictionary:
	for e in ENTRIES:
		if e["id"] == id:
			return e
	return {}
