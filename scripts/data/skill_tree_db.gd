class_name SkillTreeDB
extends RefCounted
## 스킬트리: 노드 그래프 대신 "아파트 층" 구조.
## - TIERS[0] = 1층. n층은 (n-1)층 노드를 하나 이상 습득해야 개방.
## - 각 노드는 1회 습득, 비용은 철거 경험치(demolition_xp).

const TIERS := [
	{
		"label": "1F 기초 공사",
		"nodes": [
			{"id": "grip", "name": "악력 보정", "cost": 5, "mods": {"add": {"damage": 1}}},
			{"id": "battery_cell", "name": "보조 배터리 셀", "cost": 5, "mods": {"add": {"energy_max": 20}}},
		],
	},
	{
		"label": "2F 골조",
		"nodes": [
			{"id": "swing_rhythm", "name": "스윙 리듬", "cost": 15, "mods": {"add": {"attack_speed": 0.15}}},
			{"id": "low_power", "name": "저전력 회로", "cost": 15, "mods": {"mul": {"energy_drain": -0.15}}},
			{"id": "scavenger", "name": "수거 센서", "cost": 10, "mods": {"add": {"pickup_radius": 1.5}}},
		],
	},
	{
		"label": "3F 설비",
		"nodes": [
			{"id": "wide_impact", "name": "충격파 확산", "cost": 40, "mods": {"add": {"attack_radius": 0.3}}},
			{"id": "precision", "name": "구조 해석", "cost": 40, "mods": {"add": {"crit_chance": 0.03}}},
		],
	},
	{
		"label": "4F 마감",
		"nodes": [
			{"id": "heavy_blow", "name": "중타격", "cost": 100, "mods": {"add": {"crit_mult": 0.5}}},
			{"id": "recycler", "name": "선별 재활용", "cost": 100, "mods": {"mul": {"resource_yield": 0.25}}},
		],
	},
	{
		"label": "5F 옥상",
		"nodes": [
			{"id": "overclock", "name": "오버클럭", "cost": 250, "mods": {"mul": {"attack_speed": 0.25}, "add": {"energy_per_attack": 0.5}}},
		],
	},
]


static func get_node_def(id: String) -> Dictionary:
	for tier in TIERS:
		for node in tier["nodes"]:
			if node["id"] == id:
				return node
	return {}


static func tier_of(id: String) -> int:
	for i in TIERS.size():
		for node in TIERS[i]["nodes"]:
			if node["id"] == id:
				return i
	return -1
