class_name WeaponDB
extends RefCounted
## 무기(장비) 데이터. 수치는 기본 스탯에 더해지는 add 모디파이어.
## TODO(기획): 요구자원(cost)은 기획서 미정 → 임시값.
## 빗맞을 확률은 장비마다 mods.add.miss_chance 로 더하거나 뺀다 (예: -0.03 = 3%p 감소, 기본 10%).
## TODO(기획): 장비별 빗맞을 확률 증감 수치 미정 → 지금은 모두 0.
## 관통: mods.add.pierce_ratio = 맞은 겹 바로 뒤 겹에 타격 피해 × 비율. pierce_falloff > 0 이면 뒤에 남은 모든 겹을
## 관통하고 한 겹 멀어질 때마다 비율 × pierce_falloff (스킬로 얻은 비율에도 적용, Combat.pierce_ratio).
## TODO(기획): 매시브 브레이커의 감쇠 배율 0.5(바로 뒤 20% → 맨 뒤 10%)는 임시값.
## model(선택) = 1인칭 표시 GLB 경로, model_scale = 모델 배율 (규약은 WeaponView). 없으면 color 상자로 그린다.
## side = true 인 무기는 곁가지(같은 티어의 대안 장비)다. 주 진행 경로(upgrade_path)에서 빠지고, 제조 목록(ORDER)에는 있다.

const DEFAULT_WEAPON := "sledgehammer"

const ORDER := ["sledgehammer", "morningstar", "warhammer", "hammer_drill", "massive_breaker"]

const WEAPONS := {
	"sledgehammer": {
		"name": "오함마",
		"tier": 0,
		"desc": "막노동 최적화, 묵직한 손맛의 수동 해머입니다.",
		"cost": {},
		"mods": {"add": {"damage": 1, "miss_chance": 0.0}},
		"harvest": ["aggregate"],
		"color": Color(0.45, 0.45, 0.48),
		"model": "res://assets/models/weapons/sledgehammer.glb",
		"model_scale": 0.6,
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
		"desc": "수동 장비보다 에너지를 많이 잡아먹지만 파괴력이 크게 오릅니다. 드릴 날이 맞은 겹 바로 뒤 겹까지 파고듭니다.",
		"cost": {"aggregate": 2000},
		"mods": {"add": {"damage": 20, "attack_speed": 0.2, "attack_radius": 0.2, "attack_range": 2.0, "energy_per_attack": 1.6, "miss_chance": 0.0,
			"pierce_ratio": 0.15}},
		"harvest": ["aggregate", "rebar"],
		"color": Color(0.85, 0.6, 0.1),
	},
	"massive_breaker": {
		"name": "매시브 브레이커",
		"tier": 3,
		"side": true,
		"desc": "구조물을 잘게 부수기보다 통째로 뜯어내는 거대 파쇄기입니다. 에너지를 많이 먹고 느리지만, 잔해에서 건지는 골재와 철근이 훨씬 많습니다. 충격이 맞은 겹 뒤의 모든 겹까지 전해지고, 멀어질수록 약해집니다.",
		"cost": {"aggregate": 1500, "rebar": 60},
		"mods": {
			"add": {"damage": 12, "attack_speed": -0.15, "attack_radius": 0.2, "attack_range": 2.0, "energy_per_attack": 3.0,
				"drop_chance_rebar": 0.15, "miss_chance": 0.0,
				"pierce_ratio": 0.20, "pierce_falloff": 0.5},
			"mul": {"resource_yield": 0.5},
		},
		"harvest": ["aggregate", "rebar"],
		"color": Color(0.55, 0.3, 0.2),
	},
}


static func get_weapon(id: String) -> Dictionary:
	return WEAPONS.get(id, WEAPONS[DEFAULT_WEAPON])


## 주 진행 경로 (곁가지 무기 제외, ORDER 순서). 밸런스 시뮬레이터가 이 순서로 무기를 만든다.
static func upgrade_path() -> Array[String]:
	var out: Array[String] = []
	for id: String in ORDER:
		if not bool(WEAPONS[id].get("side", false)):
			out.append(id)
	return out


static func max_tier() -> int:
	var t := 0
	for id in WEAPONS:
		t = maxi(t, int(WEAPONS[id]["tier"]))
	return t
