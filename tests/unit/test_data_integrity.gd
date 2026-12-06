extends GutTest
## 데이터 DB 무결성: 자원 id, 스탯 키, 기록물 층이 유효한지.


func test_weapon_resources_valid() -> void:
	var bad: Array = []
	for id in WeaponDB.WEAPONS:
		for r in WeaponDB.WEAPONS[id]["harvest"]:
			if not Res.ALL.has(r):
				bad.append("%s.harvest.%s" % [id, r])
		for r in WeaponDB.WEAPONS[id]["cost"]:
			if not Res.ALL.has(r):
				bad.append("%s.cost.%s" % [id, r])
	assert_eq(bad, [], "무기 채취/비용 자원 유효")


func test_modifier_stat_keys_registered() -> void:
	var all_mods: Array = []
	for id in WeaponDB.WEAPONS:
		all_mods.append(WeaponDB.WEAPONS[id]["mods"])
	for tier in SkillTreeDB.TIERS:
		for node in tier["nodes"]:
			all_mods.append(node["mods"])
	for id in CardDB.CARDS:
		all_mods.append(CardDB.CARDS[id]["mods"])
	for id in ShopDB.ITEMS:
		all_mods.append(ShopDB.ITEMS[id]["mods"])
	var bad: Array = []
	for m in all_mods:
		for section in ["add", "mul"]:
			for k in m.get(section, {}):
				if not Balance.BASE_STATS.has(k):
					bad.append(k)
	assert_eq(bad, [], "모든 모디파이어 스탯 키가 Balance.BASE_STATS 에 등록됨")


func test_drop_tables_valid() -> void:
	var bad: Array = []
	for mat in Balance.DROP_TABLES:
		for e in Balance.DROP_TABLES[mat]:
			if not Res.ALL.has(e["res"]):
				bad.append("%s.%s" % [mat, e["res"]])
	assert_eq(bad, [], "드랍 테이블 자원 유효")


func test_lore_floors_in_range() -> void:
	var bad: Array = []
	for e in LoreDB.ENTRIES:
		if int(e["floor"]) >= Balance.FLOOR_COUNT:
			bad.append(e["id"])
	assert_eq(bad, [], "기록물 층 유효")
