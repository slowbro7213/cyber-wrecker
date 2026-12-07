class_name ShopDB
extends RefCounted
## AI 부관에게 청구하는 아이템/모듈. 레벨제, 레벨당 mods 가 누적된다.
## category:
##   "weapon"     → 무기 강화(엔딩 판정의 '무기강화' 축)
##   "automation" → 자동화(엔딩 판정의 '자동화' 축)
##   "utility"    → 그 외
## tab: 청구 탭의 서브탭 (TABS 의 키). 장비 = 로봇 밖에서 따로 움직이는 드론, 모듈 = 로봇에 다는 부품.
## TODO(기획): 장비/모듈 분류는 임시안. 장치(캠프 옆 부지에 세우는 설비) 탭은 아직 항목이 없다.

const ORDER := ["battery_pack", "weapon_reinforce", "magnet_module", "auto_collector", "demolition_drone", "cutter_drone"]

## 청구 서브탭 (표시 순서). 값 = 탭 이름
const TABS := {"equipment": "장비 청구", "module": "모듈 청구", "device": "장치 청구"}

const ITEMS := {
	"battery_pack": {
		"name": "배터리 팩 증설",
		"desc": "최대 에너지 +25",
		"tab": "module",
		"category": "utility",
		"max_level": 3,
		"base_cost": {"aggregate": 20},
		"growth": 1.6,
		"mods": {"add": {"energy_max": 25}},
	},
	"weapon_reinforce": {
		"name": "무기 강화",
		"desc": "피해량 +1",
		"tab": "module",
		"category": "weapon",
		"max_level": 3,
		"base_cost": {"aggregate": 15},
		"growth": 1.5,
		"mods": {"add": {"damage": 1}},
	},
	"magnet_module": {
		"name": "자력 수거 모듈",
		"desc": "습득 반경 +2m",
		"tab": "module",
		"category": "utility",
		"max_level": 3,
		"base_cost": {"aggregate": 40},
		"growth": 2.0,
		"mods": {"add": {"pickup_radius": 2.0}},
	},
	"auto_collector": {
		"name": "회수 드론",
		"desc": "떨어진 자원을 거리와 무관하게 자동 회수",
		"tab": "equipment",
		"category": "automation",
		"max_level": 1,
		"base_cost": {"aggregate": 300},
		"growth": 1.0,
		"mods": {"add": {"auto_collect": 1.0}},
	},
	"demolition_drone": {
		"name": "궤도 파쇄 드론",
		"desc": "로봇 주위를 궤도 비행하며 작업 반경 안의 구조물을 자동으로 때려 부수는 드론 (최대 1기)",
		"tab": "equipment",
		"category": "automation",
		"max_level": 1,
		"base_cost": {"aggregate": 120},
		"growth": 2.2,
		"mods": {"add": {"drone_count": 1}},
	},
	"cutter_drone": {
		"name": "커터 드론",
		"desc": "궤도 파쇄 드론과 함께 돌며 구조물을 절단한다. 커터 드론이 부순 조각은 철근 드랍 확률 +30%p. (최대 1기)",
		"tab": "equipment",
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


## 서브탭에 속한 아이템 id (ORDER 순서)
static func items_in_tab(tab: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in ORDER:
		if ITEMS[id]["tab"] == tab:
			out.append(id)
	return out


static func max_level_sum(category: String) -> int:
	var total := 0
	for id in ITEMS:
		if ITEMS[id]["category"] == category:
			total += int(ITEMS[id]["max_level"])
	return total
