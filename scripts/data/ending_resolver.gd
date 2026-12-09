class_name EndingResolver
extends RefCounted
## 건물 완전 철거 시 엔딩 판정. 제목·본문은 localization/endings.csv.
## 축1 자동화 = automation 카테고리 아이템 레벨 합 / 최대치
## 축2 무기강화 = 무기 티어 + weapon 카테고리 아이템 레벨 / 최대치
## 세력 친밀도(임시): 기록물 열람 비율. TODO(기획): 세력 친밀도 시스템 확정 후 교체.

const ENDINGS := ["ending_1", "ending_2", "ending_3_1", "ending_3_2", "ending_4"]


## 번역 키 (localization/endings.csv). id 가 "ending_" 으로 시작한다.
static func title_key(id: String) -> String:
	return "%s_TITLE" % id.to_upper()


static func body_key(id: String) -> String:
	return "%s_BODY" % id.to_upper()


## 현재 언어의 엔딩 제목
static func title(id: String) -> String:
	return Loc.t(title_key(id))


## 현재 언어의 엔딩 본문
static func body(id: String) -> String:
	return Loc.t(body_key(id))


## 자동화 축: automation 카테고리 아이템 레벨 합 / 최대 레벨 합 (GameState 와 ProgressionSim 이 공유)
static func automation_ratio(item_levels: Dictionary) -> float:
	var total := 0
	for id in item_levels:
		if ShopDB.get_item(id).get("category", "") == "automation":
			total += int(item_levels[id])
	var max_total := ShopDB.max_level_sum("automation")
	return float(total) / max_total if max_total > 0 else 0.0


## 무기 축: (장착 무기 티어 + weapon 카테고리 아이템 레벨) / 최대
static func weapon_ratio(weapon_id: String, item_levels: Dictionary) -> float:
	var power := int(WeaponDB.get_weapon(weapon_id)["tier"])
	var max_power := WeaponDB.max_tier()
	for id in ShopDB.ITEMS:
		if ShopDB.ITEMS[id]["category"] == "weapon":
			power += int(item_levels.get(id, 0))
			max_power += int(ShopDB.ITEMS[id]["max_level"])
	return float(power) / max_power if max_power > 0 else 0.0


static func resolve(automation_ratio: float, weapon_ratio: float, lore_ratio: float) -> String:
	var auto_max := automation_ratio >= 0.999
	var weapon_max := weapon_ratio >= 0.999
	if auto_max and weapon_max:
		return "ending_3_2" if lore_ratio >= 0.5 else "ending_3_1"
	if auto_max:
		return "ending_2"
	if weapon_max and automation_ratio <= 0.0:
		return "ending_4"
	return "ending_1"
