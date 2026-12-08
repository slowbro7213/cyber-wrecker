extends GutTest
## 층 철거 완료 → 플레이어가 직접 아래층으로 내려가기를 기다리는 상태 (GameState.floor_clear_pending).


func before_each() -> void:
	GameState.reset_new_game()


func after_all() -> void:
	GameState.reset_new_game()


func test_pending_until_advance() -> void:
	var f := GameState.current_floor
	assert_false(GameState.floor_clear_pending)
	GameState.mark_floor_cleared()
	assert_true(GameState.floor_clear_pending)
	assert_eq(GameState.current_floor, f, "철거 완료만으로는 층이 바뀌지 않음")
	GameState.advance_floor()
	assert_eq(GameState.current_floor, f - 1)
	assert_false(GameState.floor_clear_pending, "내려서면 기다림 끝")


func test_pending_survives_save_and_reset() -> void:
	GameState.mark_floor_cleared()
	var d := GameState.to_dict()
	GameState.reset_new_game()
	assert_false(GameState.floor_clear_pending, "새 게임은 기다림 없음")
	GameState.from_dict(d)
	assert_true(GameState.floor_clear_pending, "저장 → 불러오기에도 유지 (다음 날 시작 때 내려간다)")
	GameState.from_dict({})
	assert_false(GameState.floor_clear_pending, "옛 세이브(필드 없음)는 기다림 없음")


func test_bonus_is_registered_resources() -> void:
	for r: String in Balance.FLOOR_CLEAR_BONUS:
		assert_true(Res.ALL.has(r), "보너스 자원 %s 유효" % r)
		assert_gt(int(Balance.FLOOR_CLEAR_BONUS[r]), 0)
