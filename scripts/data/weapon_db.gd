class_name WeaponDB
extends RefCounted
## 무기(장비) 데이터. 수치는 기본 스탯에 더해지는 add 모디파이어. 이름·설명은 localization/weapons.csv.
## TODO(기획): 요구자원(cost)은 기획서 미정 → 임시값.
## 빗맞을 확률은 장비마다 mods.add.miss_chance 로 더하거나 뺀다 (예: -0.03 = 3%p 감소, 기본 10%).
## TODO(기획): 장비별 빗맞을 확률 증감 수치 미정 → 지금은 모두 0.
## 관통: mods.add.pierce_ratio = 맞은 겹 바로 뒤 겹에 타격 피해 × 비율. pierce_falloff > 0 이면 뒤에 남은 모든 겹을
## 관통하고 한 겹 멀어질 때마다 비율 × pierce_falloff (스킬로 얻은 비율에도 적용, Combat.pierce_ratio).
## TODO(기획): 브레이커의 감쇠 배율 0.5(바로 뒤 20% → 맨 뒤 10%)는 임시값.
## model(선택) = 1인칭 표시 GLB 경로, model_scale = 모델 배율 (규약은 WeaponView). 없으면 color 상자로 그린다.
## model_contact(선택) = 모델 좌표에서 타격 면의 중심. 기본값은 손잡이 위쪽 끝(Vector3.UP).
## attack_motion(선택) = 공격 동작 AttackMotion 리소스 경로 (휘두르기 SwingMotion / 찌르기 ThrustMotion).
## 없으면 세로 내려치기 (WeaponView.DEFAULT_MOTION).
## side = true 인 무기는 곁가지(같은 티어의 대안 장비)다. 주 진행 경로(upgrade_path)에서 빠지고, 제조 목록(ORDER)에는 있다.

const DEFAULT_WEAPON := "sledgehammer"

const ORDER := ["sledgehammer", "morningstar", "warhammer", "hammer_drill", "massive_breaker"]

const WEAPONS := {
	"sledgehammer": {
		"tier": 0,
		"cost": {},
		"mods": {"add": {"damage": 1, "attack_range": -2.0, "miss_chance": 0.0}},
		"harvest": ["aggregate"],
		"color": Color(0.45, 0.45, 0.48),
		"model": "res://assets/models/weapons/SM_Sledgehammer.glb",
		"model_scale": 0.6,
		"model_contact": Vector3(-0.106, 0.959, 0.0),
		"attack_motion": "res://resources/attack_motion/swing_horizontal.tres",
	},
	"morningstar": {
		"tier": 1,
		"cost": {"aggregate": 150},
		"mods": {"add": {"damage": 4, "crit_chance": 0.002, "crit_mult": 0.2, "attack_speed": -0.1, "attack_range": -2.0,
			"miss_chance": 0.0}},
		"harvest": ["aggregate"],
		"color": Color(0.6, 0.55, 0.4),
		"model": "res://assets/models/weapons/SM_Morningstar.glb",
		"model_scale": 0.6,
		"model_contact": Vector3(-0.142, 0.898, 0.0),
		"attack_motion": "res://resources/attack_motion/swing_horizontal.tres",
	},
	"warhammer": {
		"tier": 2,
		"cost": {"aggregate": 600},
		"mods": {"add": {"damage": 8, "attack_speed": 0.2, "attack_radius": 0.2, "attack_range": 1.0, "energy_per_attack": 0.3, "miss_chance": 0.0}},
		"harvest": ["aggregate"],
		"color": Color(0.35, 0.4, 0.6),
		"model": "res://assets/models/weapons/SM_Warhammer.glb",
		"model_scale": 0.6,
		"model_contact": Vector3(-0.299, 0.789, 0.0),
		"attack_motion": "res://resources/attack_motion/swing_horizontal.tres",
	},
	"hammer_drill": {
		"tier": 3,
		"cost": {"aggregate": 2000},
		"mods": {
			"add": {"damage": 20, "attack_speed": 0.2, "attack_radius": 0.2, "attack_range": 1.0, "energy_per_attack": 1.6,
				"miss_chance": 0.0, "pierce_ratio": 0.15},
			"mul": {"move_speed": -0.1},
		},
		"harvest": ["aggregate", "rebar"],
		"color": Color(0.85, 0.6, 0.1),
		"model": "res://assets/models/weapons/SM_HammerDrill.glb",
		"model_scale": 0.6,
		"attack_motion": "res://resources/attack_motion/thrust.tres",
	},
	"massive_breaker": {
		"tier": 3,
		"side": true,
		"cost": {"aggregate": 1500, "rebar": 60},
		"mods": {
			"add": {"damage": 12, "attack_speed": -0.15, "attack_radius": 0.2, "attack_range": 1.0, "energy_per_attack": 3.0,
				"drop_chance_rebar": 0.15, "miss_chance": 0.0,
				"pierce_ratio": 0.20, "pierce_falloff": 0.5},
			"mul": {"resource_yield": 0.5, "move_speed": -0.1},
		},
		"harvest": ["aggregate", "rebar"],
		"color": Color(0.55, 0.3, 0.2),
		"model": "res://assets/models/weapons/SM_MassiveBreaker.glb",
		"model_scale": 0.6,
		"model_contact": Vector3(0.010, 0.995, -0.014),
		"attack_motion": "res://resources/attack_motion/thrust.tres",
	},
}


## 번역 키 (localization/weapons.csv)
static func name_key(id: String) -> String:
	return "WEAPON_%s_NAME" % id.to_upper()


static func desc_key(id: String) -> String:
	return "WEAPON_%s_DESC" % id.to_upper()


## 현재 언어의 무기 이름
static func weapon_name(id: String) -> String:
	return Loc.t(name_key(id))


## 현재 언어의 무기 설명
static func weapon_desc(id: String) -> String:
	return Loc.t(desc_key(id))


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
