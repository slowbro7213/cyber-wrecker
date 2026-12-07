class_name SkillTreeDB
extends RefCounted
## 스킬트리: 레벨(Level 1 ~ MAX_LEVEL) 단위의 트리 노드 그래프.
## - LEVELS[0] = Level 1. Level 1 은 루트 스킬 1개뿐이다.
## - 각 노드는 parent(바로 아래 레벨의 노드 id)를 가진다. 부모를 습득해야 자식이 개방된다 (루트는 parent = "").
## - 각 노드는 1회 습득, 비용은 철거 경험치(demolition_xp). 효과(mods)는 노드마다 독립이다 (부모 효과를 물려받지 않음).
## - desc 는 툴팁에 보이는 짧은 설명, 상세 능력치는 mods 에서 만든다.
## - unlocks(선택): 습득하면 열리는 기능 id (FEATURE_*). 표시 문구는 FEATURE_LABELS.
## TODO(기획): Level 6 은 에너지 계열 1개뿐, Level 7 ~ MAX_LEVEL 스킬 미정 (UI 에는 잠긴 빈 칸으로 표시).
## 에너지 계열(최대 에너지): 보조 배터리 셀(L2) → 고밀도 셀 팩(L3) → 전고체 전지(L4) → 슈퍼커패시터 뱅크(L5) → 마이크로 융합 셀(L6).
## 절전 계열(초당 에너지 소모 감소): 보조 배터리 셀(L2) → 저전력 회로(L3) → 폐열 회수 회로(L4) → 적응형 전력 관리(L5).
## TODO(기획): Level 3 이상 노드의 부모 배정은 임시안.

const MAX_LEVEL := 12

## 스킬로 해금되는 기능
const FEATURE_WEAPON_CRAFTING := "weapon_crafting"
const FEATURE_LABELS := {
	FEATURE_WEAPON_CRAFTING: "'무기 제조' 해금 (캠프의 제조기)",
}

## 이름이 바뀐 스킬 id (옛 세이브 호환). 옛 id → 새 id
const RENAMED := {"grip": "actuator_stability"}

const LEVELS := [
	{   # Level 1 (루트)
		"nodes": [
			{"id": "actuator_stability", "name": "액츄에이터 안정성 강화", "parent": "", "cost": 5,
				"desc": "관절 액츄에이터의 떨림을 억제해 타격 에너지를 손실 없이 전달한다.",
				"mods": {"add": {"damage": 1}}},
		],
	},
	{   # Level 2
		"nodes": [
			{"id": "battery_cell", "name": "보조 배터리 셀", "parent": "actuator_stability", "cost": 5,
				"desc": "규격 외 보조 셀을 증설해 한 번 충전으로 더 오래 작업한다.",
				"mods": {"add": {"energy_max": 20}}},
			{"id": "swing_rhythm", "name": "스윙 리듬", "parent": "actuator_stability", "cost": 15,
				"desc": "타격 후 복귀 동작을 최적화해 다음 스윙까지의 간격을 줄인다.",
				"mods": {"add": {"attack_speed": 0.15}}},
			{"id": "scavenger", "name": "수거 센서", "parent": "actuator_stability", "cost": 10,
				"desc": "자원 신호를 감지해 더 먼 거리에서 잔해 속 자원을 회수한다.",
				"mods": {"add": {"pickup_radius": 1.5}}},
			{"id": "fabrication", "name": "제조술", "parent": "actuator_stability", "cost": 10,
				"desc": "철거 장비를 직접 제조하는 공정을 익힌다. 캠프의 제조기로 새 장비를 만들 수 있다.",
				"mods": {}, "unlocks": FEATURE_WEAPON_CRAFTING},
		],
	},
	{   # Level 3
		"nodes": [
			{"id": "dense_cell_pack", "name": "고밀도 셀 팩", "parent": "battery_cell", "cost": 50,
				"desc": "보조 셀을 고밀도 팩으로 묶어 같은 부피에 더 많은 전력을 담는다.",
				"mods": {"add": {"energy_max": 20}}},
			{"id": "low_power", "name": "저전력 회로", "parent": "battery_cell", "cost": 50,
				"desc": "쓰지 않는 회로의 대기 전력을 끊어 상시 소모를 줄인다.",
				"mods": {"mul": {"energy_drain": -0.15}}},
			{"id": "wide_impact", "name": "충격파 확산", "parent": "swing_rhythm", "cost": 40,
				"desc": "충격파를 넓게 퍼뜨려 한 번에 더 넓은 면적을 부순다.",
				"mods": {"add": {"attack_radius": 0.3}}},
			{"id": "precision", "name": "구조 해석", "parent": "scavenger", "cost": 40,
				"desc": "구조 응력을 해석해 치명적인 지점을 더 자주 노린다.",
				"mods": {"add": {"crit_chance": 0.03}}},
		],
	},
	{   # Level 4
		"nodes": [
			{"id": "solid_state_cell", "name": "전고체 전지", "parent": "dense_cell_pack", "cost": 120,
				"desc": "전해질을 고체로 바꿔 발열 걱정 없이 용량을 끌어올린다.",
				"mods": {"add": {"energy_max": 30}}},
			{"id": "heat_recovery", "name": "폐열 회수 회로", "parent": "low_power", "cost": 150,
				"desc": "구동부에서 새어 나가는 열을 전력으로 되돌려 상시 소모를 더 줄인다.",
				"mods": {"mul": {"energy_drain": -0.10}}},
			{"id": "heavy_blow", "name": "중타격", "parent": "wide_impact", "cost": 100,
				"desc": "치명타 순간 출력을 끌어올려 피해를 키운다.",
				"mods": {"add": {"crit_mult": 0.5}}},
			{"id": "recycler", "name": "선별 재활용", "parent": "precision", "cost": 100,
				"desc": "잔해에서 재활용할 수 있는 자원을 골라내 회수량을 늘린다.",
				"mods": {"mul": {"resource_yield": 0.25}}},
		],
	},
	{   # Level 5
		"nodes": [
			{"id": "supercap_bank", "name": "슈퍼커패시터 뱅크", "parent": "solid_state_cell", "cost": 300,
				"desc": "순간 방전용 커패시터 뱅크를 덧붙여 비축 전력을 크게 늘린다.",
				"mods": {"add": {"energy_max": 40}}},
			{"id": "adaptive_power", "name": "적응형 전력 관리", "parent": "heat_recovery", "cost": 400,
				"desc": "작업 부하를 예측해 필요한 부위에만 전력을 나눠 준다. 놀고 있는 관절은 잠재운다.",
				"mods": {"mul": {"energy_drain": -0.10}}},
			{"id": "overclock", "name": "오버클럭", "parent": "heavy_blow", "cost": 250,
				"desc": "구동 한계를 풀어 공격 속도를 크게 올린다. 타격마다 전력을 더 쓴다.",
				"mods": {"mul": {"attack_speed": 0.25}, "add": {"energy_per_attack": 0.5}}},
		],
	},
	{   # Level 6
		"nodes": [
			{"id": "fusion_microcell", "name": "마이크로 융합 셀", "parent": "supercap_bank", "cost": 700,
				"desc": "상용화 직전의 초소형 핵융합 셀. 출처는 묻지 않는 편이 좋다.",
				"mods": {"add": {"energy_max": 50}}},
		],
	},
]


static func get_node_def(id: String) -> Dictionary:
	for lv in LEVELS:
		for node in lv["nodes"]:
			if node["id"] == id:
				return node
	return {}


## 모든 노드 (레벨 오름차순, 레벨 안에서는 정의 순서)
static func all_nodes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for lv in LEVELS:
		for node: Dictionary in lv["nodes"]:
			out.append(node)
	return out


## 노드의 레벨 (1부터). 없으면 0
static func level_of(id: String) -> int:
	for i in LEVELS.size():
		for node in LEVELS[i]["nodes"]:
			if node["id"] == id:
				return i + 1
	return 0


## 부모 id 가 parent_id 인 노드 id 들 (정의 순서). parent_id = "" 이면 루트들
static func children_of(parent_id: String) -> Array[String]:
	var out: Array[String] = []
	for node in all_nodes():
		if node["parent"] == parent_id:
			out.append(node["id"])
	return out


## 개방 규칙 (게임·시뮬레이터 공용): 루트이거나 부모를 습득했으면 개방
static func is_unlocked(id: String, owned: Array) -> bool:
	var node := get_node_def(id)
	if node.is_empty():
		return false
	var parent: String = node["parent"]
	return parent.is_empty() or owned.has(parent)


## 습득한 스킬(owned) 중 feature 를 해금하는 것이 있는지 (게임·시뮬레이터 공용)
static func has_feature(owned: Array, feature: String) -> bool:
	for id in owned:
		if get_node_def(str(id)).get("unlocks", "") == feature:
			return true
	return false


## feature 를 해금하는 스킬 이름 (안내 문구용)
static func feature_skill_name(feature: String) -> String:
	for node in all_nodes():
		if node.get("unlocks", "") == feature:
			return node["name"]
	return ""


## 옛 세이브의 스킬 id 를 현재 id 로 바꾼다 (없는 id 는 버림, 중복 제거)
static func migrate_ids(ids: Array) -> Array[String]:
	var out: Array[String] = []
	for raw in ids:
		var id: String = RENAMED.get(str(raw), str(raw))
		if not get_node_def(id).is_empty() and not out.has(id):
			out.append(id)
	return out
