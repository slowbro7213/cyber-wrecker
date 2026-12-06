extends GutTest
## EndingResolver.resolve(자동화 비율, 무기 비율, 기록 열람 비율)


func test_normal_clear() -> void:
	assert_eq(EndingResolver.resolve(0.3, 0.3, 0.0), "ending_1")


func test_automation_max() -> void:
	assert_eq(EndingResolver.resolve(1.0, 0.3, 0.0), "ending_2")


func test_both_max_threat() -> void:
	assert_eq(EndingResolver.resolve(1.0, 1.0, 0.0), "ending_3_1")


func test_both_max_with_lore_scouted() -> void:
	assert_eq(EndingResolver.resolve(1.0, 1.0, 1.0), "ending_3_2")


func test_no_automation_weapon_max() -> void:
	assert_eq(EndingResolver.resolve(0.0, 1.0, 0.0), "ending_4")
