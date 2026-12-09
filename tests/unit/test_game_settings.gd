extends GutTest
## GameSettings 저장/로드. 경로는 pre_run 훅에서 테스트용으로 교체되어 있다.


func after_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	GameSettings.reset_to_defaults()
	GameSettings.apply_locale()
	GameSettings.apply_audio()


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


func test_brightness_and_volume_roundtrip_and_clamp() -> void:
	assert_eq(GameSettings.brightness, GameSettings.DEFAULT_BRIGHTNESS, "기본 밝기")
	assert_eq(GameSettings.master_volume, GameSettings.DEFAULT_MASTER_VOLUME, "기본 볼륨")
	GameSettings.set_brightness(1.25)
	GameSettings.set_master_volume(0.4)
	GameSettings.save_settings()
	GameSettings.reset_to_defaults()
	GameSettings.load_settings()
	assert_almost_eq(GameSettings.brightness, 1.25, 0.0001, "밝기 저장/로드")
	assert_almost_eq(GameSettings.master_volume, 0.4, 0.0001, "볼륨 저장/로드")
	GameSettings.set_brightness(9.0)
	assert_eq(GameSettings.brightness, GameSettings.BRIGHTNESS_MAX, "밝기 상한")
	GameSettings.set_brightness(0.0)
	assert_eq(GameSettings.brightness, GameSettings.BRIGHTNESS_MIN, "밝기 하한")
	GameSettings.set_master_volume(-1.0)
	assert_eq(GameSettings.master_volume, 0.0, "볼륨 하한")
	GameSettings.set_master_volume(2.0)
	assert_eq(GameSettings.master_volume, 1.0, "볼륨 상한")


func test_master_volume_applies_to_master_bus() -> void:
	var bus := AudioServer.get_bus_index("Master")
	GameSettings.set_master_volume(0.5)
	GameSettings.apply_audio()
	assert_almost_eq(AudioServer.get_bus_volume_db(bus), linear_to_db(0.5), 0.01, "Master 버스 dB")
	assert_false(AudioServer.is_bus_mute(bus))
	GameSettings.set_master_volume(0.0)
	GameSettings.apply_audio()
	assert_true(AudioServer.is_bus_mute(bus), "0 이면 음소거")


func test_settings_panel_has_gameplay_video_audio_tabs() -> void:
	var panel := SettingsPanel.new()
	add_child_autofree(panel)
	panel.sync_from_settings()
	var names: Array[String] = []
	for c in panel.tabs().get_children():
		names.append(String(c.name))
	assert_eq(names, ["UI_SETTINGS_TAB_GAMEPLAY", "UI_SETTINGS_TAB_VIDEO", "UI_SETTINGS_TAB_AUDIO"] as Array[String],
		"탭 순서: 게임플레이 / 비디오 / 오디오 (이름 = 번역 키)")
	assert_true(panel.tabs().get_child(0).is_ancestor_of(panel._locale_option), "언어는 게임플레이 탭")
	assert_true(panel.tabs().get_child(0).is_ancestor_of(panel._sens_slider), "감도는 게임플레이 탭")
	assert_true(panel.tabs().get_child(1).is_ancestor_of(panel._mode_option), "화면 모드는 비디오 탭")
	assert_true(panel.tabs().get_child(1).is_ancestor_of(panel._brightness_slider), "밝기는 비디오 탭")
	assert_true(panel.tabs().get_child(2).is_ancestor_of(panel._volume_slider), "볼륨은 오디오 탭")


func test_settings_panel_apply_button_applies_language_and_volume() -> void:
	var panel := SettingsPanel.new()
	add_child_autofree(panel)
	panel.sync_from_settings()
	watch_signals(EventBus)
	panel._locale_option.select(GameSettings.LOCALES.find("en"))
	panel._volume_slider.value = 0.25
	assert_eq(TranslationServer.get_locale(), "ko", "적용 전에는 그대로")
	assert_eq(GameSettings.master_volume, GameSettings.DEFAULT_MASTER_VOLUME, "볼륨도 적용 전에는 그대로")
	panel._on_apply()
	assert_eq(GameSettings.locale, "en")
	assert_eq(TranslationServer.get_locale(), "en", "적용하면 바로 언어 전환")
	assert_almost_eq(GameSettings.master_volume, 0.25, 0.0001)
	assert_signal_emitted(EventBus, "settings_applied")
	GameSettings.reset_to_defaults()
	GameSettings.load_settings()
	assert_eq(GameSettings.locale, "en", "저장됨")


func test_video_settings_apply_immediately_without_apply_button() -> void:
	var panel := SettingsPanel.new()
	add_child_autofree(panel)
	panel.sync_from_settings()
	watch_signals(EventBus)
	panel._brightness_slider.value = 1.3
	assert_almost_eq(GameSettings.brightness, 1.3, 0.0001, "밝기는 움직이는 즉시 반영")
	assert_signal_emitted(EventBus, "settings_applied", "밝기를 읽는 노드에 알림")
	panel._mode_option.select(GameSettings.MODE_FULLSCREEN)
	panel._mode_option.item_selected.emit(GameSettings.MODE_FULLSCREEN)
	assert_eq(GameSettings.window_mode, GameSettings.MODE_FULLSCREEN, "화면 모드는 고르는 즉시 반영")
	assert_true(panel._res_option.disabled, "전체 화면이면 해상도 선택 막힘")
	var res_index: int = panel._resolutions.find(Vector2i(1280, 720))
	panel._res_option.select(res_index)
	panel._res_option.item_selected.emit(res_index)
	assert_eq(GameSettings.resolution, Vector2i(1280, 720), "해상도는 고르는 즉시 반영")
	GameSettings.reset_to_defaults()
	GameSettings.load_settings()
	assert_almost_eq(GameSettings.brightness, 1.3, 0.0001, "바로 저장됨")
	assert_eq(GameSettings.window_mode, GameSettings.MODE_FULLSCREEN, "바로 저장됨")
	assert_eq(GameSettings.resolution, Vector2i(1280, 720), "바로 저장됨")


func test_video_change_does_not_commit_unapplied_gameplay_settings() -> void:
	var panel := SettingsPanel.new()
	add_child_autofree(panel)
	panel.sync_from_settings()
	panel._locale_option.select(GameSettings.LOCALES.find("en"))   # [적용] 안 누름
	panel._brightness_slider.value = 0.8
	assert_eq(GameSettings.locale, "ko", "언어는 [적용] 전이라 그대로")
	GameSettings.reset_to_defaults()
	GameSettings.load_settings()
	assert_eq(GameSettings.locale, "ko", "저장에도 안 들어감")


func test_sync_from_settings_does_not_commit() -> void:
	GameSettings.set_brightness(0.8)
	var panel := SettingsPanel.new()
	add_child_autofree(panel)
	watch_signals(EventBus)
	panel.sync_from_settings()
	assert_almost_eq(panel._brightness_slider.value, 0.8, 0.0001, "슬라이더가 현재 값으로 동기화")
	assert_signal_not_emitted(EventBus, "settings_applied", "동기화만으로는 반영·저장하지 않음")
	assert_false(FileAccess.file_exists(GameSettings.path), "설정 파일을 쓰지 않음")


func test_lighting_rig_follows_brightness_setting() -> void:
	var rig := LightingRig.new()
	add_child_autofree(rig)
	assert_true(rig.environment.adjustment_enabled, "색 보정 켜짐")
	assert_almost_eq(rig.environment.adjustment_brightness, GameSettings.DEFAULT_BRIGHTNESS, 0.0001)
	GameSettings.set_brightness(0.7)
	EventBus.settings_applied.emit()
	assert_almost_eq(rig.environment.adjustment_brightness, 0.7, 0.0001, "설정 적용 시 밝기 반영")
