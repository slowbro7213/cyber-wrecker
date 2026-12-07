extends GutTest
## 하루 결과 통계(GameState.day_report)와 결과 팝업(DayReportPopup) 표시.


func before_each() -> void:
	GameState.reset_new_game()
	GameState.start_day()


func after_each() -> void:
	get_tree().paused = false


func test_day_report_counts_round() -> void:
	GameState.demolition_xp = 7.0      # 지난 라운드에서 남은 경험치
	GameState.mark_destroyed("a", "wall")
	GameState.mark_destroyed("b", "wall")
	GameState.mark_destroyed("c", "door")
	GameState.add_demolition(3.0)
	GameState.add_resource(Res.AGGREGATE, 12)
	GameState.add_resource(Res.REBAR, 2)
	var r := GameState.day_report()
	assert_eq(int(r["day"]), 1)
	assert_eq(int(r["pieces"]), 3, "파괴 조각 합계")
	assert_eq(r["broken"], {"wall": 2, "door": 1}, "재질별 파괴 수")
	assert_almost_eq(float(r["demolition"]), 3.0, 0.0001, "이번 철거량")
	assert_almost_eq(float(r["xp_gained"]), 3.0, 0.0001, "획득 경험치")
	assert_almost_eq(float(r["xp_total"]), 10.0, 0.0001, "보유 경험치 = 남은 7 + 획득 3")
	assert_almost_eq(float(r["demolition_total"]), 3.0, 0.0001, "누적 철거량")
	assert_eq(r["resources"], {Res.AGGREGATE: 12, Res.REBAR: 2}, "습득 자원")
	assert_eq(int(r["resources_total"][Res.AGGREGATE]), 12, "보유 자원")


func test_new_day_resets_round_stats() -> void:
	GameState.mark_destroyed("a", "ceiling")
	GameState.add_demolition(1.0)
	GameState.start_day()
	var r := GameState.day_report()
	assert_eq(int(r["pieces"]), 0)
	assert_eq(r["broken"], {})
	assert_almost_eq(float(r["xp_gained"]), 0.0, 0.0001)
	assert_almost_eq(float(r["demolition_total"]), 1.0, 0.0001, "누적은 유지")


func test_popup_shows_report_and_closes() -> void:
	var popup := DayReportPopup.new()
	add_child_autofree(popup)
	GameState.mark_destroyed("a", "window")
	GameState.add_demolition(2.5)
	GameState.add_resource(Res.AGGREGATE, 4)
	GameState.resources[Res.REBAR] = 9   # 지난 라운드부터 들고 있던 자원
	popup.open(GameState.day_report(), "테스트 한마디")
	assert_true(popup.is_open())
	assert_true(get_tree().paused, "팝업 중 일시정지")
	assert_eq(popup.value_text("demolition"), "+2.5")
	assert_eq(popup.value_text("xp_gained"), "+2.5")
	assert_eq(popup.value_text("broken_window"), "1개")
	assert_eq(popup.value_text("broken_ceiling"), "0개", "안 깬 재질도 0개로 표시")
	assert_eq(popup.value_text("res_" + Res.AGGREGATE), "+4")
	assert_eq(popup.value_text("res_" + Res.REBAR), "", "얻지 않은 자원은 줄 없음")
	assert_eq(popup.value_text("held_" + Res.AGGREGATE), "4", "보유 자원")
	assert_eq(popup.value_text("held_" + Res.REBAR), "9", "이번에 안 얻은 자원도 보유량 표시")
	for id in Res.ALL:
		assert_ne(popup.value_text("held_" + id), "", "보유 자원은 모든 종류 표시: " + id)
	watch_signals(popup)
	popup.close()
	assert_signal_emitted(popup, "closed", "캠프 복귀 → closed")
	assert_false(get_tree().paused, "닫으면 일시정지 해제")
