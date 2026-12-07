class_name ShopDB
extends RefCounted
## AI 부관에게 청구하는 아이템/모듈. 레벨제, 레벨당 mods 가 누적된다.
## category:
##   "weapon"     → 무기 강화(엔딩 판정의 '무기강화' 축)
##   "automation" → 자동화(엔딩 판정의 '자동화' 축)
##   "utility"    → 그 외

const ORDER := ["battery_pack", "weapon_reinforce", "magnet_module", "auto_collector", "demolition_drone", "cutter_drone"]

const ITEMS := {
	"battery_pack": {
		"name": "배터리 팩 증설",
		"desc": "최대 에너지 +25",
		"category": "utility",
		"max_level": 3,
		"base_cost": {"aggregate": 20},
		"growth": 1.6,
		"mods": {"add": {"energy_max": 25}},
	},
	"weapon_reinforce": {
		"name": "무기 강화",
		"desc": "피해량 +1",
		"category": "weapon",
		"max_level": 3,
		"base_cost": {"aggregate": 15},
		"growth": 1.5,
		"mods": {"add": {"damage": 1}},
	},
	"magnet_module": {
		"name": "자력 수거 모듈",
		"desc": "습득 반경 +2m",
		"category": "utility",
		"max_level": 3,
		"base_cost": {"aggregate": 40},
		"growth": 2.0,
		"mods": {"add": {"pickup_radius": 2.0}},
	},
	"auto_collector": {
		"name": "회수 드론",
		"desc": "떨어진 자원을 거리와 무관하게 자동 회수",
		"category": "automation",
		"max_level": 1,
		"base_cost": {"aggregate": 300},
		"growth": 1.0,
		"mods": {"add": {"auto_collect": 1.0}},
	},
	"demolition_drone": {
		"name": "궤도 파쇄 드론",
		"desc": "로봇 주위를 궤도 비행하며 작업 반경 안의 구조물을 자동으로 때려 부수는 드론 (최대 1기)",
		"category": "automation",
		"max_level": 1,
		"base_cost": {"aggregate": 120},
		"growth": 2.2,
		"mods": {"add": {"drone_count": 1}},
	},
	"cutter_drone": {
		"name": "커터 드론",
		"desc": "궤도 파쇄 드론과 함께 돌며 구조물을 절단한다. 커터 드론이 부순 조각은 철근 드랍 확률 +30%p. (최대 1기)",
		"category": "automation",
		"max_level": 1,
		"base_cost": {"aggregate": 200},
		"growth": 2.2,
		"mods": {"add": {"cutter_drone_count": 1}},
	},
}


static func get_item(id: String) -> Dictionary:
	return ITEMS.get(id, {})


## 현재 레벨에서 다음 레벨로 올리는 비용
static func cost_for(id: String, current_level: int) -> Dictionary:
	var item := get_item(id)
	var out := {}
	var mult := pow(float(item.get("growth", 1.0)), current_level)
	var base: Dictionary = item.get("base_cost", {})
	for res_id in base:
		out[res_id] = int(ceil(float(base[res_id]) * mult))
	return out


static func max_level_sum(category: String) -> int:
	var total := 0
	for id in ITEMS:
		if ITEMS[id]["category"] == category:
			total += int(ITEMS[id]["max_level"])
	return total
