extends GutTest
## 하루 사이클 통합 테스트: 캠프 → 부관 클릭 → 현관 → 작업/공격 → ESC 일시정지 → 층 철거 → 에너지 0 → 저장/로드.
## 하나의 main 씬을 공유하는 **순서 의존** 흐름 테스트다. GUT 는 선언 순서대로 실행하므로 순서를 바꾸지 말 것.
## 주의: GUT 의 wait_seconds 는 _physics_process 기반이라 트리 일시정지 중에는 멈춘다.
##       일시정지 구간에서는 _real_seconds()(SceneTreeTimer, process_always) 를 쓴다.

const MainScene := preload("res://scenes/main.tscn")

var _main: Node
var _top := Balance.FLOOR_COUNT - 1
var _broken_id := ""


func before_all() -> void:
	GameState.delete_save()
	GameState.reset_new_game()
	_main = MainScene.instantiate()
	add_child(_main)


func after_each() -> void:
	# 실패한 단계가 트리를 정지시킨 채 끝나면 이후 대기가 멈추므로 항상 해제
	get_tree().paused = false


func after_all() -> void:
	_main.queue_free()
	await wait_process_frames(2)


func test_01_starts_in_camp_free_roam() -> void:
	await wait_process_frames(3)
	assert_eq(_main.state, _main.State.CAMP, "시작 상태 = 캠프")
	assert_eq(_main.building.built_floors(), [_top - 1, _top], "조각은 현재 층 + 아래층만 생성")
	assert_almost_eq(_main.building.shell_height(), Building.floor_surface_y(_top - 1), 0.001, "그 아래는 외피")
	assert_true(_main.player.controls_enabled, "시작 시 자유 이동")
	assert_false(_main.camp_menu.is_open(), "시작 시 메뉴 없음")


func test_02_arrow_keys_move_like_wasd() -> void:
	for pair: Array in [["move_forward", KEY_UP], ["move_back", KEY_DOWN],
			["move_left", KEY_LEFT], ["move_right", KEY_RIGHT]]:
		var ev := InputEventKey.new()
		ev.physical_keycode = pair[1]
		assert_true(InputMap.event_is_action(ev, pair[0]), "%s 에 화살표 키 연결" % pair[0])


func test_03_click_adjutant_opens_camp_menu() -> void:
	_face_adjutant(0.0)
	await wait_physics_frames(3)
	assert_eq(_main.player.aim_clickable, _main.adjutant, "AI 부관 조준 감지")
	assert_true(_main.player.try_click(), "좌클릭 처리")
	assert_true(_main.camp_menu.is_open(), "좌클릭 → 캠프 메뉴 열림")
	assert_false(_main.player.controls_enabled, "메뉴 중 조작 정지")
	_main.camp_menu.close()
	assert_false(_main.camp_menu.is_open(), "메뉴 닫힘")
	assert_true(_main.player.controls_enabled, "메뉴 닫기 → 조작 복귀")


func test_04_no_click_target_when_looking_away() -> void:
	_face_adjutant(PI)
	await wait_physics_frames(3)
	assert_null(_main.player.aim_clickable, "부관을 보지 않으면 클릭 대상 없음")


func test_05_entrance_starts_day_on_top_floor() -> void:
	# 현관 트리거 진입 = 하루 시작 (물리 이벤트 경로 검증)
	_main.player.teleport(Vector3(0, 0.2, Building.depth() * 0.5 + 1.5))
	await wait_physics_frames(5)
	assert_eq(_main.state, _main.State.WORKING, "현관 진입 → 작업 상태")
	assert_eq(GameState.day, 1, "DAY 1")
	assert_gt(_main.player.global_position.y, Building.floor_surface_y(_top) - 0.5, "최상층으로 이동")


func test_06_aiming_ceiling_auto_attacks() -> void:
	_main.player.head.rotation.x = deg_to_rad(85)
	var e0: float = GameState.energy
	await wait_physics_frames(10)
	assert_true(_main.player.attack.aim_valid, "천장 조준 시 유효 타깃")
	await wait_seconds(2.0)
	assert_lt(GameState.energy, e0 - float(Balance.BASE_STATS["energy_per_attack"]), "공격/상시 에너지 소모")
	assert_true(GameState.demolition_total > 0.0 or _any_damaged(_top), "공격이 구조물에 피해")


func test_07_esc_pause_freezes_game() -> void:
	_main._unhandled_input(_esc())
	assert_true(_main.pause_menu.is_open(), "ESC → 일시정지 메뉴")
	assert_true(get_tree().paused, "트리 정지")
	var e_paused: float = GameState.energy
	var demo_paused: float = GameState.demolition_total
	await _real_seconds(0.6)
	assert_eq(GameState.energy, e_paused, "일시정지 중 에너지 소모 정지")
	assert_eq(GameState.demolition_total, demo_paused, "일시정지 중 공격 정지")
	_main.pause_menu._unhandled_input(_esc())
	assert_false(_main.pause_menu.is_open(), "일시정지 메뉴에서 ESC → 이어하기")
	assert_false(get_tree().paused, "트리 재개")


func test_08_settings_inside_pause_menu() -> void:
	_main.pause_menu.open()
	_main.pause_menu.show_settings()
	assert_true(_main.pause_menu.is_settings_open(), "ESC 메뉴 → 설정 화면")
	assert_true(get_tree().paused, "설정 중 일시정지 유지")
	_main.pause_menu._unhandled_input(_esc())
	assert_true(_main.pause_menu.is_open(), "설정에서 ESC → ESC 메뉴 유지")
	assert_false(_main.pause_menu.is_settings_open(), "설정 닫힘")
	_main.pause_menu.close()
	assert_false(get_tree().paused, "이어하기 → 일시정지 해제")
	assert_eq(_main.state, _main.State.WORKING, "작업 재개")


func test_09_lower_floor_not_targetable() -> void:
	# 바닥 슬래브(아래층 천장)는 공격 불가
	_main.player.head.rotation.x = deg_to_rad(-85)
	await wait_physics_frames(5)
	assert_false(_main.player.attack.aim_valid, "아래층 조각은 조준 불가")


func test_10_clearing_floor_descends() -> void:
	var alive: Array = _main.building._alive[_top].duplicate()
	var need := int(ceil(alive.size() * Balance.FLOOR_CLEAR_RATIO)) + 2
	for i in mini(need, alive.size()):
		if is_instance_valid(alive[i]) and not alive[i].is_broken():
			alive[i].break_piece(true)
	await wait_process_frames(2)
	assert_eq(GameState.current_floor, _top - 1, "층 철거 → current_floor 감소")
	assert_eq(_main.building.alive_count(_top), 0, "잔여 조각 붕괴")
	assert_gt(GameState.demolition_total, 0.0, "철거량 누적")
	assert_true(GameState.destroyed_ids.is_empty(), "새 층 파괴 기록 초기화")
	assert_has(_main.building.built_floors(), _top - 2, "한 층 내려가면 다음 아래층을 조각으로 생성")
	assert_almost_eq(_main.building.shell_height(), Building.floor_surface_y(_top - 2), 0.001, "외피가 한 층 낮아짐")


func test_11_inspiration_card_pick_unpauses() -> void:
	var picked := false
	while _main.card_picker.is_open():
		_main.card_picker._on_pick(_main.card_picker._offer[0])
		picked = true
		await wait_process_frames(2)
	if picked:
		assert_gt(GameState.cards_taken.size(), 0, "영감 카드 선택")
	assert_false(get_tree().paused, "카드 선택 후 일시정지 해제")


func test_12_energy_depleted_returns_to_camp_and_saves() -> void:
	var piece: Destructible = _main.building._alive[_top - 1][0]
	_broken_id = piece.piece_id
	piece.break_piece(true)
	GameState.energy = 0.01
	GameState.consume_energy(1.0)
	await wait_process_frames(2)
	assert_eq(_main.state, _main.State.CAMP, "에너지 0 → 캠프 복귀")
	assert_true(_main.player.controls_enabled, "복귀 후 자유 이동")
	assert_false(_main.camp_menu.is_open(), "복귀 후 메뉴 자동 오픈 없음")
	assert_almost_eq(GameState.energy, GameState.stat("energy_max"), 0.0001, "캠프 복귀 시 충전")
	assert_file_exists(GameState.save_path)


func test_13_save_roundtrip_restores_progress() -> void:
	var snapshot := GameState.to_dict()
	GameState.reset_new_game()
	assert_true(GameState.load_game(), "저장 파일 로드")
	assert_eq(GameState.current_floor, _top - 1, "층 복원")
	assert_has(GameState.destroyed_ids, _broken_id, "파괴 기록 복원")
	assert_almost_eq(GameState.demolition_total, float(snapshot["demolition_total"]), 0.001, "철거량 복원 (JSON 부동소수 오차 허용)")


# ---------------------------------------------------------------- helpers
func _face_adjutant(yaw: float) -> void:
	_main.player.teleport(_main.ADJUTANT_POS + Vector3(0, 0.2, 2.0))
	_main.player.rotation = Vector3(0, yaw, 0)
	_main.player.head.rotation = Vector3.ZERO


func _esc() -> InputEventAction:
	var ev := InputEventAction.new()
	ev.action = "ui_cancel"
	ev.pressed = true
	return ev


func _any_damaged(f: int) -> bool:
	for p in _main.building._alive[f]:
		if p.hp < p.max_hp:
			return true
	return false


## 트리 일시정지 중에도 흐르는 실시간 대기
func _real_seconds(t: float) -> void:
	await get_tree().create_timer(t).timeout
