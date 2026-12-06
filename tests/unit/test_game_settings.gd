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
