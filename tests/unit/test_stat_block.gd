extends GutTest
## StatBlock: (base + Σadd) × (1 + Σmul) 후 STAT_MIN 하한.


func test_base_values() -> void:
	var s := StatBlock.new()
	assert_almost_eq(s.get_value("crit_chance"), 0.01, 0.0001, "기본 치명타 1%")
	assert_almost_eq(s.get_value("attack_speed"), 0.8, 0.0001, "기본 공속 0.8")


func test_add_and_mul_modifiers() -> void:
	var s := StatBlock.new()
	s.add_modifiers({"add": {"damage": 4, "attack_speed": -0.1}})
	s.add_modifiers({"mul": {"attack_speed": 0.5}})
	s.recompute()
	assert_almost_eq(s.get_value("damage"), 4.0, 0.0001, "add 모디파이어")
	assert_almost_eq(s.get_value("attack_speed"), 1.1, 0.0001, "가산·증가율 합산 후 최종 배율 적용")


func test_stat_floor() -> void:
	var s := StatBlock.new()
	s.add_modifiers({"add": {"attack_speed": -100}})
	s.recompute()
	assert_almost_eq(s.get_value("attack_speed"), 0.2 / 1.5, 0.0001, "하한 적용 후 최종 배율 적용")
