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
	# 실내는 단색 환경광으로 바꾼다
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


func test_forward_plus_effects_enabled() -> void:
	var rig := _make_rig()
	assert_true(rig.environment.ssao_enabled)
	assert_true(rig.environment.ssil_enabled)
	assert_true(rig.environment.ssr_enabled)
	assert_true(rig.environment.sdfgi_enabled)


func test_sdfgi_uses_fine_cells_against_slab_leaks() -> void:
	# 슬래브·벽(0.2m)보다 칸이 충분히 작아야 지붕으로 빛이 덜 샌다
	var rig := _make_rig()
	assert_lte(rig.environment.sdfgi_min_cell_size, Balance.SLAB_THICKNESS / 4.0 + 0.001)
	assert_eq(rig.environment.sdfgi_y_scale, Environment.SDFGI_Y_SCALE_50_PERCENT)
