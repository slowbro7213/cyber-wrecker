extends GutTest
## 플레이어 공격 동작 타이밍 (Balance.swing_cycle / swing_impact_delay)


func test_cycle_matches_attack_speed() -> void:
	assert_almost_eq(Balance.swing_cycle(1.2), 1.0 / 1.2, 0.0001, "주기 = 1 / 공격 속도")
	assert_almost_eq(Balance.swing_cycle(2.4), 0.5 * Balance.swing_cycle(1.2), 0.0001, "공속 2배 → 주기 절반")


func test_impact_inside_cycle_and_scales_with_speed() -> void:
	for speed: float in [0.5, 1.2, 3.0, 9.2]:
		var cycle := Balance.swing_cycle(speed)
		var impact := Balance.swing_impact_delay(speed)
		assert_gt(impact, 0.0)
		assert_lt(impact, cycle, "내려친 뒤 되돌리기 시간이 남는다")
		assert_almost_eq(impact / cycle, Balance.SWING_WINDUP_RATIO + Balance.SWING_STRIKE_RATIO, 0.0001,
			"공속이 바뀌어도 비율은 같다")


func test_raise_is_slower_than_strike() -> void:
	assert_gt(Balance.SWING_WINDUP_RATIO, Balance.SWING_STRIKE_RATIO, "들어 올리기가 내려치기보다 느리다")
	assert_lt(Balance.SWING_WINDUP_RATIO + Balance.SWING_STRIKE_RATIO, 1.0)


func test_zero_speed_does_not_divide_by_zero() -> void:
	assert_true(is_finite(Balance.swing_cycle(0.0)))
