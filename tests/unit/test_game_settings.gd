extends GutTest
## GameSettings 저장/로드. 경로는 pre_run 훅에서 테스트용으로 교체되어 있다.


func after_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	GameSettings.reset_to_defaults()


func test_resolutions_available() -> void:
	assert_false(GameSettings.available_resolutions().is_empty(), "사용 가능한 해상도 목록 존재")


func test_defaults() -> void:
	GameSettings.reset_to_defaults()
	assert_eq(GameSettings.window_mode, GameSettings.MODE_WINDOWED)
	assert_eq(GameSettings.resolution, Vector2i(2560, 1440))


func test_save_load_roundtrip() -> void:
	GameSettings.window_mode = GameSettings.MODE_FULLSCREEN
	GameSettings.resolution = Vector2i(1920, 1080)
	GameSettings.save_settings()
	GameSettings.reset_to_defaults()
	GameSettings.load_settings()
	assert_eq(GameSettings.window_mode, GameSettings.MODE_FULLSCREEN)
	assert_eq(GameSettings.resolution, Vector2i(1920, 1080))


func test_missing_file_keeps_defaults() -> void:
	GameSettings.load_settings()
	assert_eq(GameSettings.resolution, GameSettings.DEFAULT_RESOLUTION)


func test_mouse_sensitivity_roundtrip_and_clamp() -> void:
	assert_eq(GameSettings.mouse_sensitivity, GameSettings.DEFAULT_SENSITIVITY, "기본 감도 1.0")
	GameSettings.set_mouse_sensitivity(1.75)
	GameSettings.save_settings()
	GameSettings.reset_to_defaults()
	GameSettings.load_settings()
	assert_almost_eq(GameSettings.mouse_sensitivity, 1.75, 0.0001, "감도 저장/로드")
	GameSettings.set_mouse_sensitivity(99.0)
	assert_eq(GameSettings.mouse_sensitivity, GameSettings.SENSITIVITY_MAX, "상한 제한")
	GameSettings.set_mouse_sensitivity(0.0)
	assert_eq(GameSettings.mouse_sensitivity, GameSettings.SENSITIVITY_MIN, "하한 제한")


func test_settings_panel_applies_sensitivity_slider() -> void:
	var panel := SettingsPanel.new()
	add_child_autofree(panel)
	GameSettings.set_mouse_sensitivity(0.5)
	panel.sync_from_settings()
	var slider: HSlider = panel._sens_slider
	assert_almost_eq(slider.value, 0.5, 0.0001, "슬라이더가 현재 감도로 동기화")
	slider.value = 2.0
	assert_almost_eq(GameSettings.mouse_sensitivity, 0.5, 0.0001, "적용 전에는 반영 안 됨")
	panel._on_apply()
	assert_almost_eq(GameSettings.mouse_sensitivity, 2.0, 0.0001, "적용 시 감도 반영")
