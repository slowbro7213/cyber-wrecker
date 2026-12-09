extends GutTest
## 이동 중 무기 들썩임 (WeaponBob)


func test_no_offset_without_intensity() -> void:
	for phase: float in [0.0, 0.7, PI / 2.0, PI, 4.0]:
		assert_eq(WeaponBob.offset(phase, 0.0), Vector3.ZERO)
		assert_eq(WeaponBob.roll(phase, 0.0), 0.0)


func test_offset_stays_within_amplitude() -> void:
	for i in 32:
		var o := WeaponBob.offset(TAU * i / 32.0, 1.0)
		assert_true(absf(o.x) <= WeaponBob.AMPLITUDE.x + 0.0001)
		assert_true(absf(o.y) <= WeaponBob.AMPLITUDE.y + 0.0001)


func test_dips_twice_per_stride() -> void:
	# 좌우 끝(위상 π/2, 3π/2)마다 내려간다 = 발걸음마다
	assert_almost_eq(WeaponBob.offset(PI / 2.0, 1.0).y, -WeaponBob.AMPLITUDE.y, 0.0001)
	assert_almost_eq(WeaponBob.offset(PI * 1.5, 1.0).y, -WeaponBob.AMPLITUDE.y, 0.0001)
	assert_almost_eq(WeaponBob.offset(0.0, 1.0).y, WeaponBob.AMPLITUDE.y, 0.0001)


func test_bobs_while_moving_and_settles_when_stopped() -> void:
	var bob: WeaponBob = autofree(WeaponBob.new())
	add_child(bob)
	bob.set_motion(float(Balance.BASE_STATS["move_speed"]))
	var moved := false
	for i in 30:
		bob._process(1.0 / 30.0)
		moved = moved or bob.position.length() > 0.005
	assert_true(moved, "이동 중에는 흔들린다")
	bob.set_motion(0.0)
	for i in 90:
		bob._process(1.0 / 30.0)
	assert_almost_eq(bob.position.length(), 0.0, 0.001, "멈추면 제자리로")
	assert_almost_eq(bob.rotation.z, 0.0, 0.001)
