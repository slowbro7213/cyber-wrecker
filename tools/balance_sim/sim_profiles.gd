class_name SimProfiles
extends RefCounted
## 밸런스 시뮬레이터의 플레이어 유형 (데이터). 새 유형은 항목만 추가하면 run_sim / SimSuite 에 자동 포함된다.
##
## 필드:
##   name, desc         표시용
##   work_efficiency    작업 시간 중 실제 타격 비율 (이동·조준·층 이동 손실 반영)
##   skills             "cheapest" = 살 수 있는 가장 싼 스킬부터 / "none"
##   shop               "cheapest" = 골재 환산 가장 싼 것부터
##                      "ordered"  = shop_order 순서에서 살 수 있는 첫 항목
##                      "strict"   = shop_order 순서대로, 앞 항목을 못 사면 모은다
##                      "none"
##   shop_order         "weapon"(다음 무기) 또는 ShopDB 아이템 id 목록
##   cards              "first" = 제시된 첫 장 / "priority" = card_order 에서 먼저 나오는 것
##   card_order         CardDB id 우선순위
##   reads_lore         기록물을 모두 읽는가 (엔딩 3.2 판정용)
##   must_finish        SimSuite.TARGETS.max_days 안에 철거를 끝내야 하는가 (false 면 결과만 보고)
##
## "standard" 가 밸런스 목표(SimSuite.TARGETS)의 기준 유형이다.

const PROFILES := {
	"standard": {
		"name": "성실형 (기준)",
		"desc": "매일 에너지를 다 쓰고, 캠프에서 살 수 있는 가장 싼 것부터 산다.",
		"work_efficiency": 0.75,
		"skills": "cheapest",
		"shop": "cheapest",
		"shop_order": [],
		"cards": "first",
		"card_order": [],
		"reads_lore": false,
		"must_finish": true,
	},
	"casual": {
		"name": "캐주얼",
		"desc": "돌아다니는 시간이 많다(타격 비율 50%). 구매는 성실형과 같다.",
		"work_efficiency": 0.5,
		"skills": "cheapest",
		"shop": "cheapest",
		"shop_order": [],
		"cards": "first",
		"card_order": [],
		"reads_lore": true,
		"must_finish": true,
	},
	"optimizer": {
		"name": "최적화형",
		"desc": "타격 비율 90%. 무기를 우선 모으고, 피해·공속 카드를 고른다.",
		"work_efficiency": 0.9,
		"skills": "cheapest",
		"shop": "ordered",
		"shop_order": ["weapon", "weapon_reinforce", "battery_pack", "demolition_drone", "cutter_drone", "auto_collector",
			"magnet_module"],
		"cards": "priority",
		"card_order": ["fatigue_fracture", "resonance", "overload_strike", "efficient_actuator", "power_saving", "shatter_radius", "weak_point_sensor"],
		"reads_lore": false,
		"must_finish": true,
	},
	"automation": {
		"name": "자동화 위주",
		"desc": "회수 드론·궤도 파쇄 드론·커터 드론·로봇개(강화 포함)를 먼저 사 모은다 (엔딩 2/3 경로).",
		"work_efficiency": 0.75,
		"skills": "cheapest",
		"shop": "ordered",
		"shop_order": ["auto_collector", "demolition_drone", "cutter_drone", "robot_dog", "robot_dog_damage",
			"robot_dog_speed", "robot_dog_range", "battery_pack", "weapon_reinforce", "weapon", "magnet_module"],
		"cards": "first",
		"card_order": [],
		"reads_lore": true,
		"must_finish": true,
	},
	"weapon_only": {
		"name": "무기 위주",
		"desc": "자동화 아이템을 사지 않고 무기와 무기 강화만 (엔딩 4 경로).",
		"work_efficiency": 0.75,
		"skills": "cheapest",
		"shop": "ordered",
		"shop_order": ["weapon", "weapon_reinforce", "battery_pack", "magnet_module"],
		"cards": "first",
		"card_order": [],
		"reads_lore": false,
		"must_finish": true,
	},
	"skills_only": {
		"name": "청구 안 함 (하한)",
		"desc": "자원을 쓰지 않고 스킬과 카드로만 성장. 청구 시스템이 진행에 얼마나 필수인지 보는 하한선 (완료 목표 없음).",
		"work_efficiency": 0.75,
		"skills": "cheapest",
		"shop": "none",
		"shop_order": [],
		"cards": "first",
		"card_order": [],
		"reads_lore": false,
		"must_finish": false,
	},
}


static func ids() -> Array:
	return PROFILES.keys()


static func get_profile(id: String) -> Dictionary:
	return PROFILES.get(id, {})
