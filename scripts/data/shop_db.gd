class_name ShopDB
extends RefCounted
## AI 부관에게 청구하는 아이템/모듈. 레벨제, 레벨당 mods 가 누적된다. 이름·설명은 localization/shop.csv.
## category:
##   "weapon"     → 무기 강화(엔딩 판정의 '무기강화' 축)
##   "automation" → 자동화(엔딩 판정의 '자동화' 축)
##   "utility"    → 그 외
## tab: 청구 탭의 서브탭 (TABS 의 키). 장비 = 로봇 밖에서 따로 움직이는 드론·로봇개, 모듈 = 로봇에 다는 부품.
## requires: (선택) 먼저 청구해야 하는 아이템 id. 그 아이템이 Lv.1 이상이어야 청구할 수 있다 (예: 로봇개 강화).
## TODO(기획): 장비/모듈 분류는 임시안. 장치(캠프 옆 부지에 세우는 설비) 탭은 아직 항목이 없다.
## TODO(기획): 레이더 드론·로봇개·로봇개 강화의 비용, 강화 폭, 최대 레벨, 분류(레이더 = utility, 로봇개 계열 = automation)는 임시값.

const ORDER := ["battery_pack", "weapon_reinforce", "magnet_module", "auto_collector", "demolition_drone", "cutter_drone",
	"radar_drone", "robot_dog", "robot_dog_damage", "robot_dog_speed", "robot_dog_range"]

## 청구 서브탭 (표시 순서). 탭 이름은 tab_name()
const TABS := ["equipment", "module", "device"]

const ITEMS := {
	"battery_pack": {
		"tab": "module",
		"category": "utility",
		"max_level": 3,
		"base_cost": {"aggregate": 20},
		"growth": 1.6,
		"mods": {"add": {"energy_max": 25}},
	},
	"weapon_reinforce": {
		"tab": "module",
		"category": "weapon",
		"max_level": 3,
		"base_cost": {"aggregate": 15},
		"growth": 1.5,
		"mods": {"add": {"damage": 1}},
	},
	"magnet_module": {
		"tab": "module",
		"category": "utility",
		"max_level": 3,
		"base_cost": {"aggregate": 40},
		"growth": 2.0,
		"mods": {"add": {"pickup_radius": 2.0}},
	},
	"auto_collector": {
		"tab": "equipment",
		"category": "automation",
		"max_level": 1,
		"base_cost": {"aggregate": 300},
		"growth": 1.0,
		"mods": {"add": {"auto_collect": 1.0}},
	},
	"demolition_drone": {
		"tab": "equipment",
		"category": "automation",
		"max_level": 1,
		"base_cost": {"aggregate": 120},
		"growth": 2.2,
		"mods": {"add": {"drone_count": 1}},
	},
	"cutter_drone": {
		"tab": "equipment",
		"category": "automation",
		"max_level": 1,
		"base_cost": {"aggregate": 200},
		"growth": 2.2,
		"mods": {"add": {"cutter_drone_count": 1}},
	},
	"radar_drone": {
		"tab": "equipment",
		"category": "utility",
		"max_level": 1,
		"base_cost": {"aggregate": 150},
		"growth": 1.0,
		"mods": {"add": {"radar_drone": 1}},
	},
	"robot_dog": {
		"tab": "equipment",
		"category": "automation",
		"max_level": 1,
		"base_cost": {"aggregate": 250},
		"growth": 1.0,
		"mods": {"add": {"robot_dog_count": 1}},
	},
	"robot_dog_damage": {
		"tab": "equipment",
		"category": "automation",
		"requires": "robot_dog",
		"max_level": 3,
		"base_cost": {"aggregate": 120},
		"growth": 1.8,
		"mods": {"add": {"robot_dog_damage_ratio": 0.2}},
	},
	"robot_dog_speed": {
		"tab": "equipment",
		"category": "automation",
		"requires": "robot_dog",
		"max_level": 3,
		"base_cost": {"aggregate": 80},
		"growth": 1.6,
		"mods": {"add": {"robot_dog_speed": 1.0}},
	},
	"robot_dog_range": {
		"tab": "equipment",
		"category": "automation",
		"requires": "robot_dog",
		"max_level": 3,
		"base_cost": {"aggregate": 80},
		"growth": 1.6,
		"mods": {"add": {"robot_dog_range": 0.5}},
	},
}


## 번역 키 (localization/shop.csv)
static func name_key(id: String) -> String:
	return "SHOP_%s_NAME" % id.to_upper()


static func desc_key(id: String) -> String:
	return "SHOP_%s_DESC" % id.to_upper()


static func tab_key(tab: String) -> String:
	return "SHOP_TAB_%s" % tab.to_upper()


## 현재 언어의 아이템 이름
static func item_name(id: String) -> String:
	return Loc.t(name_key(id))


## 현재 언어의 아이템 설명
static func item_desc(id: String) -> String:
	return Loc.t(desc_key(id))


## 현재 언어의 서브탭 이름
static func tab_name(tab: String) -> String:
	return Loc.t(tab_key(tab))


static func get_item(id: String) -> Dictionary:
	return ITEMS.get(id, {})


## 먼저 청구해야 하는 아이템 id (없으면 "")
static func required_item(id: String) -> String:
	return str(get_item(id).get("requires", ""))


## item_levels(아이템 id → 레벨)로 볼 때 선행 아이템을 갖췄는가
static func is_unlocked(id: String, item_levels: Dictionary) -> bool:
	var req := required_item(id)
	return req.is_empty() or int(item_levels.get(req, 0)) > 0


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
