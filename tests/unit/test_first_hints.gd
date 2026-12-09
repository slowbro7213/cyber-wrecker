extends GutTest
## 첫 등장 힌트: 한 번만 표시되고, 본 기록은 저장/로드·새 게임을 따른다.


func before_each() -> void:
	GameState.reset_new_game()


func test_hint_marked_only_once() -> void:
	assert_true(GameState.mark_hint_seen(HintDB.WEAK_SPOT), "처음엔 표시 대상")
	assert_false(GameState.mark_hint_seen(HintDB.WEAK_SPOT), "두 번째부터는 표시 안 함")


func test_hints_seen_survive_save_roundtrip() -> void:
	GameState.mark_hint_seen(HintDB.WEAK_SPOT)
	var d := GameState.to_dict()
	GameState.reset_new_game()
	assert_true(GameState.hints_seen.is_empty(), "새 게임은 힌트 기록 초기화")
	GameState.from_dict(d)
	assert_true(GameState.hints_seen.has(HintDB.WEAK_SPOT), "로드 후 기록 유지")


func test_old_save_without_hints_loads() -> void:
	var d := GameState.to_dict()
	d.erase("hints_seen")
	GameState.from_dict(d)
	assert_true(GameState.hints_seen.is_empty(), "힌트 기록이 없는 세이브도 로드")


func test_hud_shows_first_hint_once() -> void:
	var hud := Hud.new()
	add_child_autofree(hud)
	hud.show_first_hint(HintDB.WEAK_SPOT)
	assert_true(hud.is_first_hint_visible(), "첫 등장 시 표시")
	hud.show_first_hint("unknown_hint")
	assert_eq(GameState.hints_seen, [HintDB.WEAK_SPOT] as Array[String], "없는 힌트 id 는 무시")


func test_hint_entries_have_text() -> void:
	for id: String in HintDB.HINTS:
		var h: Dictionary = HintDB.HINTS[id]
		assert_ne(HintDB.text(id), HintDB.text_key(id), "%s 힌트 문구 (번역)" % id)
		assert_gt(float(h.get("duration", 0.0)), 0.0, "%s 표시 시간" % id)
