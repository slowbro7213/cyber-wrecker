extends GutHookScript
## GUT 실행 전 훅: 테스트가 실제 세이브/설정 파일을 건드리지 않도록 경로를 교체한다.

const TEST_SAVE := "user://test_save.json"
const TEST_SETTINGS := "user://test_settings.cfg"


func run() -> void:
	GameState.save_path = TEST_SAVE
	GameState.delete_save()
	GameSettings.path = TEST_SETTINGS
	GameSettings.reset_to_defaults()
	GameSettings.apply_locale()   # OS 언어와 무관하게 기본 언어(한국어)로 테스트한다
