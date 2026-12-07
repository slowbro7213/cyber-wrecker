class_name WeaponDB
extends RefCounted
## 무기(장비) 데이터. 수치는 기본 스탯에 더해지는 add 모디파이어.
## TODO(기획): 요구자원(cost)은 기획서 미정 → 임시값.
## 빗맞을 확률은 장비마다 mods.add.miss_chance 로 더하거나 뺀다 (예: -0.03 = 3%p 감소, 기본 10%).
## TODO(기획): 장비별 빗맞을 확률 증감 수치 미정 → 지금은 모두 0.

const DEFAULT_WEAPON := "sledgehammer"

const ORDER := ["sledgehammer", "morningstar", "warhammer", "hammer_drill"]

const WEAPONS := {
	"sledgehammer": {
		"name": "오함마",
		"tier": 0,
		"desc": "막노동 최적화, 묵직한 손맛의 수동 해머입니다.",
		"cost": {},
		"mods": {"add": {"damage": 1, "miss_chance": 0.0}},
		"harvest": ["aggregate"],
		"color": Color(0.45, 0.45, 0.48),
	},
	"morningstar": {
		"name": "모닝스타",
		"tier": 1,
		"desc": "22세기에도 클레릭이 존재할까요? 적어도 지금의 모닝스타는 머리에 박힌 합금 가시의 파괴력이 대단합니다.",
		"cost": {"aggregate": 150},
		"mods": {"add": {"damage": 4, "crit_chance": 0.002, "crit_mult": 0.2, "attack_speed": -0.1, "miss_chance": 0.0}},
		"harvest": ["aggregate"],
		"color": Color(0.6, 0.55, 0.4),
	},
	"warhammer": {
		"name": "워해머",
		"tier": 2,
		"desc": "고전 SF 장르 게임에서나 나올법한 머리가 큰 해머를 직접 구현하였습니다.",
		"cost": {"aggregate": 600},
		"mods": {"add": {"damage": 8, "attack_speed": 0.2, "attack_radius": 0.2, "attack_range": 2.0, "energy_per_attack": 0.3, "miss_chance": 0.0}},
		"harvest": ["aggregate"],
		"color": Color(0.35, 0.4, 0.6),
	},
	"hammer_drill": {
		"name": "해머드릴",
		"tier": 3,
		"desc": "수동 장비보다 에너지를 많이 잡아먹지만 파괴력이 크게 오릅니다.",
		"cost": {"aggregate": 2000},
		"mods": {"add": {"damage": 20, "attack_speed": 0.2, "attack_radius": 0.2, "attack_range": 2.0, "energy_per_attack": 1.6, "miss_chance": 0.0}},
		"harvest": ["aggregate", "rebar"],
		"color": Color(0.85, 0.6, 0.1),
	},
}


static func get_weapon(id: String) -> Dictionary:
	return WEAPONS.get(id, WEAPONS[DEFAULT_WEAPON])


static func max_tier() -> int:
	var t := 0
	for id in WEAPONS:
		t = maxi(t, int(WEAPONS[id]["tier"]))
	return t
