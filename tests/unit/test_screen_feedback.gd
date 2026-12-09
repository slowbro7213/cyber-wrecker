extends GutTest
## 화면 반응: ScreenFeedback, ScreenFeedbackPlayer, EdgeFlash

const CLEARED := preload("res://resources/feedback/screen_floor_cleared.tres")
const BONUS := preload("res://resources/feedback/screen_floor_bonus.tres")


func test_floor_feedbacks_are_bright_yellow_edge_flashes() -> void:
	for fb: ScreenFeedback in [CLEARED, BONUS]:
		assert_true(fb.has_flash())
		assert_gt(fb.flash_color.r, 0.9, "밝은 노란색")
		assert_gt(fb.flash_color.g, 0.8)
		assert_lt(fb.flash_color.b, 0.5)


func test_bonus_flashes_more_times_and_shorter() -> void:
	assert_eq(CLEARED.flash_count, 1)
	assert_gt(BONUS.flash_count, 1, "보너스는 여러 번 점멸")
	var one_cleared := CLEARED.flash_fade_in + CLEARED.flash_hold + CLEARED.flash_fade_out
	var one_bonus := BONUS.flash_fade_in + BONUS.flash_hold + BONUS.flash_fade_out
	assert_lt(one_bonus, one_cleared, "한 번 점멸은 철거 완료보다 짧다")


func test_flash_duration() -> void:
	var fb := ScreenFeedback.new()
	fb.flash_count = 3
	fb.flash_fade_in = 0.1
	fb.flash_hold = 0.2
	fb.flash_fade_out = 0.3
	fb.flash_gap = 0.05
	assert_almost_eq(fb.flash_duration(), 0.6 * 3 + 0.05 * 2, 0.0001)


func test_player_plays_edge_flash_and_ends_hidden() -> void:
	var player: ScreenFeedbackPlayer = autofree(ScreenFeedbackPlayer.new())
	add_child(player)
	assert_false(player.edge_flash.visible, "평소에는 숨김")
	player.play(BONUS)
	assert_eq(player.last_played, BONUS)
	assert_true(player.edge_flash.visible)
	assert_true(player.edge_flash.is_playing())
	var peak := 0.0
	var t := 0.0
	while t < BONUS.flash_duration() + 0.2:
		await wait_process_frames(1)
		peak = maxf(peak, player.edge_flash.intensity())
		t += get_process_delta_time()
	assert_gt(peak, 0.0, "밝아졌다")
	assert_false(player.edge_flash.is_playing())
	assert_false(player.edge_flash.visible, "점멸이 끝나면 숨김")
	assert_eq(player.edge_flash.intensity(), 0.0)


func test_edge_flash_ignores_mouse() -> void:
	var player: ScreenFeedbackPlayer = autofree(ScreenFeedbackPlayer.new())
	add_child(player)
	assert_eq(player.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(player.edge_flash.mouse_filter, Control.MOUSE_FILTER_IGNORE, "클릭을 막지 않는다")
