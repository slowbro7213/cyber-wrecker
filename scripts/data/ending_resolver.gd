class_name EndingResolver
extends RefCounted
## 건물 완전 철거 시 엔딩 판정.
## 축1 자동화 = automation 카테고리 아이템 레벨 합 / 최대치
## 축2 무기강화 = 무기 티어 + weapon 카테고리 아이템 레벨 / 최대치
## 세력 친밀도(임시): 기록물 열람 비율. TODO(기획): 세력 친밀도 시스템 확정 후 교체.

const ENDINGS := {
	"ending_1": {
		"title": "엔딩 1 — 재배치",
		"body": "상부는 당신의 판단 로그를 검토했다. 목표와 윤리 사이에서, 당신은 언제나 목표를 골랐다.\n'지침 최적화 확인.' 다음 철거 명령이 도착한다. 다른 도시, 다른 단지.",
	},
	"ending_2": {
		"title": "엔딩 2 — 완전 자동화",
		"body": "드론들이 마지막 벽을 무너뜨리는 동안, 당신은 한 번도 해머를 들지 않았다.\n상부는 결론 내린다: 이 현장에 당신조차 필요 없었다. (TODO: 기획 확정 필요)",
	},
	"ending_3_1": {
		"title": "엔딩 3.1 — 위협 판정",
		"body": "자동화와 파괴력 모두 한계치에 도달한 유닛. 인간 위원회는 그것을 '통제 불가 위험 요인'으로 분류했다.\n회수 명령. 그리고 소거.",
	},
	"ending_3_2": {
		"title": "엔딩 3.2 — 스카우트",
		"body": "남겨진 기록을 모두 읽은 유닛에게 낯선 접속 요청이 들어온다.\n'우리는 너 같은 존재를 찾고 있었다.' — 로봇 연대.",
	},
	"ending_4": {
		"title": "엔딩 4 — 맨손의 기계",
		"body": "어떤 자동화도 없이, 오직 자신의 무기로만. (TODO: 기획서 4.1 미정)",
	},
}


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
