extends GutTest
## 층 철거 100% 규칙과 남은 잔해 안내 (LeftoverReveal).


func _stats(radar: bool) -> StatBlock:
	var s := StatBlock.new()
	if radar:
		s.add_modifiers({"add": {"radar_drone": 1.0}})
	s.recompute()
	return s


func test_floor_needs_every_piece() -> void:
	assert_eq(Balance.FLOOR_CLEAR_RATIO, 1.0, "모두 부숴야 아래층으로")
	assert_lt(Balance.LEFTOVER_REVEAL_RATIO, Balance.FLOOR_CLEAR_RATIO)


func test_reveal_waits_delay_without_radar() -> void:
	var s := _stats(false)
	assert_eq(LeftoverReveal.delay(s), Balance.LEFTOVER_REVEAL_DELAY)
	assert_false(LeftoverReveal.should_reveal(0.89, 100.0, s), "90% 미만이면 안내 없음")
	assert_false(LeftoverReveal.should_reveal(0.9, Balance.LEFTOVER_REVEAL_DELAY - 0.1, s), "5초 전에는 안내 없음")
	assert_true(LeftoverReveal.should_reveal(0.9, Balance.LEFTOVER_REVEAL_DELAY, s), "90% 이후 5초 → 안내")


func test_radar_drone_reveals_immediately() -> void:
	var s := _stats(true)
	assert_eq(LeftoverReveal.delay(s), 0.0)
	assert_true(LeftoverReveal.should_reveal(0.9, 0.0, s), "레이더 드론: 지연 없음")
	assert_false(LeftoverReveal.should_reveal(0.5, 0.0, s), "90% 전에는 레이더 드론도 안내 없음")
