extends GutTest
## LightingRig: 실외(하늘 환경광)와 실내(어두운 단색 환경광 + 강한 태양) 전환


func _make_rig() -> LightingRig:
	var rig := LightingRig.new()
	add_child_autofree(rig)
	return rig


func test_starts_outdoor_with_sky_ambient() -> void:
	var rig := _make_rig()
	assert_false(rig.is_indoor())
	assert_eq(rig.environment.ambient_light_source, Environment.AMBIENT_SOURCE_SKY)
	assert_almost_eq(rig.environment.ambient_light_energy, LightingRig.OUTDOOR_AMBIENT, 0.001)
	assert_almost_eq(rig.sun.light_energy, LightingRig.OUTDOOR_SUN, 0.001)
	assert_true(rig.sun.shadow_enabled)


func test_indoor_uses_dim_color_ambient_and_stronger_sun() -> void:
	var rig := _make_rig()
	rig.set_indoor(true)
	assert_true(rig.is_indoor())
	# Compatibility 에서는 하늘 환경광 세기를 실행 중에 바꿀 수 없어 단색 환경광이어야 한다
	assert_eq(rig.environment.ambient_light_source, Environment.AMBIENT_SOURCE_COLOR)
	assert_lt(rig.environment.ambient_light_energy, LightingRig.OUTDOOR_AMBIENT)
	assert_gt(rig.sun.light_energy, LightingRig.OUTDOOR_SUN)
	assert_true(rig.environment.glow_enabled)


func test_back_outdoor_restores_sky() -> void:
	var rig := _make_rig()
	rig.set_indoor(true)
	rig.set_indoor(false)
	assert_eq(rig.environment.ambient_light_source, Environment.AMBIENT_SOURCE_SKY)
	assert_almost_eq(rig.sun.light_energy, LightingRig.OUTDOOR_SUN, 0.001)
	assert_false(rig.environment.glow_enabled)
