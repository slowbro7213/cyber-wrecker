extends GutHookScript
## GUT 실행 후 훅: 테스트용 세이브/설정 파일 정리.


func run() -> void:
	GameState.delete_save()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
