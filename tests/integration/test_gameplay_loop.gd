extends GutTest
## 하루 사이클 통합 테스트: 캠프 → 부관 클릭 → 계단/엘리베이터 → 1층 로비 엘리베이터 카 안 → 작업층 엘리베이터 앞 → 작업/공격
## → 외곽 이탈 차단 → ESC 일시정지 → 층 철거 → 에너지 0 → 저장/로드 → 카 안 버튼으로 로비(작업 종료).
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
	assert_eq(_main.building.core.elevator.stops(), [0, _top] as Array[int], "엘리베이터는 1층 ↔ 작업층")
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
	await wait_process_frames(3)
	assert_true(_main.camp_menu.skill_view().is_showing_all(), "스킬트리는 전체(Level 1~12)가 보이는 최대 축소로 시작")
	assert_false(_main.player.controls_enabled, "메뉴 중 조작 정지")
	# 청구 탭: 서브탭(장비 / 모듈 / 장치) + 카드 행렬, 상세는 마우스오버 설명창
	assert_eq(_main.camp_menu.shop_tab_titles(), PackedStringArray(["장비 청구", "모듈 청구", "장치 청구"]), "청구 서브탭")
	var card: ItemCard = _main.camp_menu.shop_card("battery_pack")
	assert_not_null(card, "모듈 카드")
	assert_string_contains(card.action_text(), "청구 (", "청구 버튼에 요구 자원")
	assert_string_contains(card.title_text(), "Lv.0/3", "이름표에 레벨")
	card.hovered.emit(card)
	assert_true(_main.camp_menu.tooltip().visible, "마우스오버 → 설명창")
	assert_eq(_main.camp_menu.tooltip().title_text(), ShopDB.item_name("battery_pack"))
	assert_string_contains(_main.camp_menu.tooltip().body_text(), ShopDB.item_desc("battery_pack"), "설명은 설명창에")
	card.unhovered.emit(card)
	assert_false(_main.camp_menu.tooltip().visible, "벗어나면 설명창 닫힘")
	_main.camp_menu.close()
	assert_false(_main.camp_menu.is_open(), "메뉴 닫힘")
	assert_true(_main.player.controls_enabled, "메뉴 닫기 → 조작 복귀")


func test_04_no_click_target_when_looking_away() -> void:
	_face_adjutant(PI)
	await wait_physics_frames(3)
	assert_null(_main.player.aim_clickable, "부관을 보지 않으면 클릭 대상 없음")


func test_04b_fabricator_locked_until_fabrication_skill() -> void:
	_main.player.teleport(_main.FABRICATOR_POS + Vector3(0, 0.2, 2.0))
	_main.player.rotation = Vector3.ZERO
	_main.player.head.rotation = Vector3.ZERO
	await wait_physics_frames(3)
	assert_eq(_main.player.aim_clickable, _main.fabricator, "제조기 조준 감지")
	assert_string_contains(_main.fabricator.click_prompt(), "잠김", "제조술 전에는 잠김 안내")
	assert_true(_main.player.try_click(), "좌클릭 처리")
	assert_false(_main.craft_menu.is_open(), "잠긴 제조기는 메뉴를 열지 않음")
	assert_true(_main.player.controls_enabled, "조작 유지")
	# 제조술 습득 (Level 1 → Level 2) — 경험치만 직접 넣어 카드 진행에 영향 없게
	GameState.demolition_xp = 15.0
	assert_true(GameState.buy_skill("actuator_stability"))
	assert_true(GameState.buy_skill("fabrication"))
	assert_string_contains(_main.fabricator.click_prompt(), "무기 제조", "해금 후 안내")
	assert_true(_main.player.try_click(), "좌클릭 처리")
	assert_true(_main.craft_menu.is_open(), "해금 후 좌클릭 → 무기 제조 메뉴")
	assert_false(_main.player.controls_enabled, "메뉴 중 조작 정지")
	assert_string_contains(_main.craft_menu.weapon_button_text("morningstar"), "제조", "미보유 무기는 제조 버튼")
	assert_eq(_main.craft_menu.weapon_button_text(WeaponDB.DEFAULT_WEAPON), "장착 중", "기본 무기는 장착 중")
	var wcard: ItemCard = _main.craft_menu.weapon_card("morningstar")
	assert_eq(wcard.title_text(), "모닝스타", "카드 이름표")
	var model_card: ItemCard = _main.craft_menu.weapon_card(WeaponDB.DEFAULT_WEAPON)
	assert_not_null(model_card.preview_model(), "모델이 있는 무기(오함마)는 카드 미리보기에 3D 모델")
	assert_true(model_card.preview_model().turntable().find_children("*", "MeshInstance3D", true, false).size() > 0,
		"미리보기에 메쉬가 들어감")
	assert_not_null(wcard.preview_model(), "모닝스타도 3D 모델 미리보기")
	assert_not_null(_main.craft_menu.weapon_card("massive_breaker").preview_model(), "브레이커도 3D 모델 미리보기")
	wcard.hovered.emit(wcard)
	assert_true(_main.craft_menu.tooltip().visible, "마우스오버 → 설명창")
	assert_string_contains(_main.craft_menu.tooltip().body_text(), WeaponDB.weapon_desc("morningstar"), "설명은 설명창에")
	wcard.unhovered.emit(wcard)
	_main.craft_menu._unhandled_input(_esc())
	assert_false(_main.craft_menu.is_open(), "Esc → 닫힘")
	assert_true(_main.player.controls_enabled, "닫으면 조작 복귀")


func test_04c_status_popup_from_hud_button_in_camp() -> void:
	assert_true(_main.hud.is_status_button_visible(), "캠프에서는 좌상단 [상태] 버튼이 보임")
	_main.hud.press_status_button()
	assert_true(_main.status_popup.is_open(), "버튼 → 상태 팝업")
	assert_false(_main.player.controls_enabled, "팝업 중 조작 정지")
	assert_string_contains(_main.status_popup.status_text(), "[로봇 스탯]")
	assert_string_contains(_main.status_popup.status_text(), "[궤도 파쇄 드론]")
	var tab := InputEventAction.new()
	tab.action = "toggle_status"
	tab.pressed = true
	_main.status_popup._unhandled_input(tab)
	assert_false(_main.status_popup.is_open(), "Tab → 닫힘")
	assert_true(_main.player.controls_enabled, "닫으면 조작 복귀")
	_main._unhandled_input(tab)
	assert_true(_main.status_popup.is_open(), "캠프 자유 이동 중 Tab → 상태 팝업")
	_main.status_popup._unhandled_input(_esc())
	assert_false(_main.status_popup.is_open(), "Esc → 닫힘")


func test_05a_stairs_blocked_in_lobby() -> void:
	# 계단실 1층 참에서 북쪽(첫 계단)으로 걸어가도 계단 앞 보이지 않는 벽에 막힌다 + 로비 문구
	var s := BuildingPlanDB.stair()
	var start := Vector3((BuildingPlanDB.stair_split_x() + s.end.x) * 0.5, 0.2, s.end.y - 0.3)
	_main.player.teleport(start)
	_main.player.rotation = Vector3.ZERO
	await wait_physics_frames(3)
	Input.action_press("move_forward")
	await wait_seconds(0.8)
	Input.action_release("move_forward")
	await wait_physics_frames(3)
	assert_lt(_main.player.global_position.y, 0.3, "계단을 오르지 못함 (y=%.2f)" % _main.player.global_position.y)
	assert_gt(_main.player.global_position.z, BuildingCore.stair_block_z(), "계단 앞에서 멈춤")
	assert_eq(_main.hud.stair_text(), tr(Hud.STAIR_LOBBY_TEXT), "로비: \"엘리베이터로 이동하세요\"")
	assert_eq(_main.state, _main.State.CAMP, "계단 쪽 이동은 작업 시작 아님")
	_main.player.teleport(start + Vector3(0, 0, 2.0))   # 구역 밖
	await wait_physics_frames(5)
	assert_eq(_main.hud.stair_text(), "", "구역을 벗어나면 문구가 사라짐")


func test_05b_elevator_waits_in_lobby_during_camp() -> void:
	var el: Elevator = _main.building.core.elevator
	assert_true(el.is_open_at(0), "캠프 동안 카는 1층(로비)에 서 있고 문이 열려 있음")
	assert_false(el.is_open_at(_top), "작업층 승강장 문은 닫힘 (빈 샤프트)")
	assert_eq(el.car_panel().prompt, tr("UI_ELEVATOR_UP") % (_top + 1), "로비 카 안 버튼 = 작업층으로")
	# 엘리베이터 문 앞(카 밖)은 트리거가 아니다
	_main.player.teleport(_main.building.floor_spawn(0))
	await wait_physics_frames(5)
	assert_eq(_main.state, _main.State.CAMP, "엘리베이터 문 앞에서는 작업 시작 아님")


func test_05c_lobby_elevator_starts_day_at_top_floor_elevator() -> void:
	# 건물 밖 로비문 앞은 트리거가 아니다
	_main.player.teleport(Vector3(0, 0.2, Building.front_z() + 1.5))
	await wait_physics_frames(5)
	assert_eq(_main.state, _main.State.CAMP, "로비문 밖에서는 작업 시작 아님")
	assert_false(_main.lighting.is_indoor(), "캠프는 실외 조명")
	# 1층 로비 엘리베이터 카 안 트리거 진입 = 하루 시작 + 작업층 엘리베이터 앞으로 워프 (물리 이벤트 경로 검증)
	var c := BuildingPlanDB.shaft().get_center()
	_main.player.teleport(Vector3(c.x, 0.2, c.y))
	await wait_physics_frames(5)
	assert_eq(_main.state, _main.State.WORKING, "로비 엘리베이터 카 안 진입 → 작업 상태")
	assert_true(_main.lighting.is_indoor(), "작업 중에는 실내 조명")
	assert_eq(GameState.day, 1, "DAY 1")
	var p: Vector3 = _main.player.global_position
	assert_almost_eq(p.y, Building.floor_surface_y(_top), 0.5, "최상층으로 바로 이동")
	var door := Vector2(BuildingPlanDB.shaft().get_center().x, BuildingPlanDB.shaft().end.y)
	assert_lt(Vector2(p.x, p.z).distance_to(door), 1.5, "엘리베이터 앞")
	assert_true(_main.building.core.elevator.is_open_at(_top), "엘리베이터가 작업층에 서 있음")
	_assert_facing_floor_center(_top)
	assert_eq(_main.building.core.elevator.car_panel().prompt, tr("UI_ELEVATOR_TO_LOBBY") % 1, "작업층 카 안 버튼 = 로비로")
	assert_false(_main.hud.is_status_button_visible(), "아파트 안(작업 중)에서는 [상태] 버튼 숨김")
	_main.open_status_popup()
	assert_false(_main.status_popup.is_open(), "작업 중에는 상태 팝업이 열리지 않음")


func test_05d_stairs_blocked_on_work_floor() -> void:
	# 작업층 층 참에서 계단 쪽(내려가는 계단)으로 가도 막힌다 + 작업층 문구
	var s := BuildingPlanDB.stair()
	var y := Building.floor_surface_y(_top)
	var start := Vector3((s.position.x + BuildingPlanDB.stair_split_x()) * 0.5, y + 0.2, s.end.y - 0.3)
	_main.player.teleport(start)
	_main.player.rotation = Vector3.ZERO
	await wait_physics_frames(3)
	Input.action_press("move_forward")
	await wait_seconds(0.8)
	Input.action_release("move_forward")
	await wait_physics_frames(3)
	assert_gt(_main.player.global_position.y, y - 0.3, "계단으로 내려가지 못함")
	assert_gt(_main.player.global_position.z, BuildingCore.stair_block_z(), "계단 앞에서 멈춤")
	assert_eq(_main.hud.stair_text(), tr(Hud.STAIR_WORK_TEXT), "작업층: \"현재 층에서 작업하세요\"")
	_main.player.teleport(_main.building.floor_spawn(_top))
	await wait_physics_frames(5)
	assert_eq(_main.hud.stair_text(), "")


func test_05e_stairs_blocked_through_broken_side_wall() -> void:
	# 작업층에서 계단실을 감싸는 세대 벽(동쪽)을 부숴도 그 틈으로 계단에 들어가지 못한다
	var s := BuildingPlanDB.stair()
	var v := BuildingCore.stair_block_volume()
	var y := Building.floor_surface_y(_top)
	var broke := 0
	for p: Destructible in _main.building.alive_pieces(_top):
		var pos := p.global_position
		if absf(pos.x - s.end.x) < 0.3 and pos.z > s.position.y and pos.z < BuildingCore.stair_block_z() \
				and pos.y < y + Balance.CEILING_HEIGHT:
			p.break_piece(false)
			broke += 1
	assert_gt(broke, 0, "계단실 동쪽 벽 조각을 부숨")
	var start := Vector3(s.end.x + 0.8, y + 0.2, v.get_center().y)
	_main.player.teleport(start)
	_main.player.rotation = Vector3(0, PI * 0.5, 0)   # 서쪽(계단 쪽)을 본다
	await wait_physics_frames(3)
	Input.action_press("move_forward")
	await wait_seconds(0.8)
	Input.action_release("move_forward")
	await wait_physics_frames(3)
	assert_gt(_main.player.global_position.x, v.end.x, "부서진 벽 틈으로도 계단에 못 들어감 (x=%.2f)" % _main.player.global_position.x)
	assert_gt(_main.player.global_position.y, y - 0.3, "계단으로 떨어지지 않음")
	assert_eq(_main.hud.stair_text(), tr(Hud.STAIR_WORK_TEXT), "옆으로 다가가도 작업층 문구")
	_main.player.teleport(_main.building.floor_spawn(_top))
	_main.player.rotation = Vector3(0, PI, 0)
	await wait_physics_frames(5)
	assert_eq(_main.hud.stair_text(), "")


func test_06_aiming_ceiling_auto_attacks() -> void:
	# 계단홀 천장은 코어(파괴 불가) → 세대 안(A호 거실)에서 천장 조준
	_main.player.teleport(_main.building.room_point(_top, "A", "living"))
	_main.player.head.rotation.x = deg_to_rad(85)
	var e0: float = GameState.energy
	# 약점 발생은 확률(기본 5%) → 이 단계에서는 100% 로 올려 첫 등장 힌트 흐름을 확인한다
	# 빗맞음(기본 10%)은 끈다 → 06c 에서 따로 확인
	GameState.stats.add_modifiers({"add": {"weak_spot_chance": 1.0, "miss_chance": -1.0}})
	GameState.stats.recompute()
	watch_signals(EventBus)
	await wait_physics_frames(10)
	assert_true(_main.player.attack.aim_valid, "천장 조준 시 유효 타깃")
	# 10 물리 프레임(약 0.17초) < 내려치기까지 걸리는 시간 → 들어 올리는 중, 아직 피해 없음
	assert_lt(10.0 / Engine.physics_ticks_per_second, Balance.swing_impact_delay(GameState.stat("attack_speed")))
	assert_true(_main.player.attack.is_swinging(), "조준 → 휘두르기 시작")
	assert_true(_main.player.weapon_view.is_attacking(), "무기 동작 재생")
	assert_signal_not_emitted(EventBus, "damage_dealt", "내려치기 전에는 피해 없음")
	await wait_seconds(2.0)
	assert_signal_emitted(EventBus, "damage_dealt", "내려친 순간 피해")
	GameState.recalc_stats()
	assert_lt(GameState.energy, e0 - float(Balance.BASE_STATS["energy_per_attack"]), "공격/상시 에너지 소모")
	assert_true(GameState.demolition_total > 0.0 or _any_damaged(_top), "공격이 구조물에 피해")
	assert_true(GameState.hints_seen.has(HintDB.WEAK_SPOT), "약점 첫 등장 기록")
	assert_true(_main.hud.is_first_hint_visible(), "약점 첫 등장 → HUD 힌트 표시")


func test_06a_miss_shows_text_and_deals_no_damage() -> void:
	_main.player.teleport(_main.building.room_point(_top, "A", "living"))
	_main.player.head.rotation.x = deg_to_rad(85)
	# 항상 빗나감. 06 에서 생긴 약점을 맞혀도(확률 절반) 100% 가 되도록 넉넉히 올린다.
	GameState.stats.add_modifiers({"add": {"miss_chance": 2.0}})
	GameState.stats.recompute()
	await wait_physics_frames(10)
	assert_true(_main.player.attack.aim_valid)
	var piece: Destructible = _main.player.attack.aim_piece
	var hp0 := piece.hp
	var demo0 := GameState.demolition_total
	watch_signals(EventBus)
	await wait_for_signal(EventBus.hit_missed, 2.0)
	await wait_process_frames(1)
	var miss_labels := _main.find_children("*", "Label3D", false, false).filter(
		func(n: Node) -> bool: return (n as Label3D).text == tr(Fx.MISS_TEXT))
	assert_gt(miss_labels.size(), 0, "\"빗나감!\" 문구 표시")
	await wait_seconds(1.0)
	GameState.recalc_stats()
	assert_signal_emitted(EventBus, "hit_missed", "빗나감 발생")
	assert_signal_not_emitted(EventBus, "damage_dealt", "빗맞으면 피해 숫자 없음")
	assert_eq(piece.hp, hp0, "조준 조각 피해 없음")
	assert_almost_eq(GameState.demolition_total, demo0, 0.0001)


func test_06a2_crit_shockwave_hits_wide_area() -> void:
	_main.player.teleport(_main.building.room_point(_top, "A", "living"))
	_main.player.head.rotation.x = deg_to_rad(85)
	# 확정 치명타 + 확정 충격파, 빗맞음 없음
	GameState.stats.add_modifiers({"add": {"crit_chance": 1.0, "shockwave_chance": 1.0, "miss_chance": -2.0}})
	GameState.stats.recompute()
	await wait_physics_frames(10)
	assert_true(_main.player.attack.aim_valid)
	var radius := Combat.shockwave_radius(GameState.stats)
	watch_signals(EventBus)
	await wait_for_signal(EventBus.shockwave_triggered, 2.0)
	GameState.recalc_stats()
	assert_signal_emitted(EventBus, "shockwave_triggered", "치명타 → 충격파 발동")
	assert_gt(get_signal_emit_count(EventBus, "damage_dealt"), 10, "충격파가 넓은 범위의 조각 여러 개에 피해")
	var params: Array = get_signal_parameters(EventBus, "shockwave_triggered")
	assert_almost_eq(float(params[1]), radius, 0.001, "반지름 = 공격 반경 × 10")


func test_06a2b_pierce_damages_layers_behind() -> void:
	# A호 안방 천장 (3겹). 피해 1, 빗맞음 없음, 바로 뒤·그 뒤 겹 모두 관통 100% → 남은 피해 이월로는 맨 뒤 겹까지 닿지 않는다
	_main.player.teleport(_main.building.room_point(_top, "A", "master"))
	_main.player.head.rotation.x = deg_to_rad(85)
	GameState.stats.add_modifiers({"add": {"damage": 1.0 - GameState.stat("damage"), "miss_chance": -2.0,
		"pierce_ratio": 1.0, "pierce_falloff": 1.0}})
	GameState.stats.recompute()
	await wait_physics_frames(10)
	assert_true(_main.player.attack.aim_valid)
	var primary: Destructible = _main.player.attack.aim_piece
	var behind := primary.layers_behind(get_viewport().get_camera_3d().global_position)
	assert_eq(behind.size(), Balance.CEILING_LAYERS - 1, "천장 맨 아래 겹 뒤에 2겹")
	await wait_for_signal(_main.player.attack.attacked, 2.0)
	GameState.recalc_stats()
	for b in behind:
		assert_lt(b.hp, b.max_hp, "관통으로 뒤 겹 피해")


func test_06a3_overclock_triggers_and_shows_text() -> void:
	# A호 거실 천장은 06a2 충격파로 깨졌을 수 있으므로 B호 거실 천장을 조준
	_main.player.teleport(_main.building.room_point(_top, "B", "living"))
	_main.player.head.rotation.x = deg_to_rad(85)
	# 확정 발동 + 빠른 공격 → 5번째 공격에 발동
	GameState.stats.add_modifiers({"add": {"overclock_chance": 1.0, "attack_speed": 8.0}})
	GameState.stats.recompute()
	GameState.refill_energy()
	await wait_physics_frames(10)
	assert_true(_main.player.attack.aim_valid, "B호 천장 조준")
	watch_signals(EventBus)
	await wait_for_signal(EventBus.overclock_started, 3.0)
	assert_signal_emitted(EventBus, "overclock_started", "5번째 공격에 오버클럭 발동")
	assert_true(_main.player.overclock.is_active())
	assert_true(GameState.overclock_active, "지속 중 스탯 반영")
	await wait_process_frames(1)
	assert_true(_main.hud.is_overclock_text_visible(), "\"오버클럭 발동!!\" 표시")
	_main.player.overclock.stop()
	assert_false(GameState.overclock_active, "stop → 끝")
	GameState.recalc_stats()
	GameState.refill_energy()


func test_06a4_weak_chain_hits_nearest_other_weak_spots() -> void:
	# 연쇄 개방: 반경 넉넉히, 최대 2곳, 피해 = 피해량 × 50%
	GameState.stats.add_modifiers({"add": {"weak_chain_radius": 6.0, "damage": 10}})
	GameState.stats.recompute()
	var center: Vector3 = _main.building.room_point(_top, "B", "living") + Vector3(0, Balance.CEILING_HEIGHT, 0)
	# 연쇄는 카메라에서 드러난 겹만 대상으로 한다 → 같은 시점으로 고른다
	var pieces := AttackController.query_pieces(_main.player, center, 4.0, 64, _main.player.head.global_position)
	pieces = pieces.filter(func(p: Destructible) -> bool: return p.hp == p.max_hp and not p.has_weak_spot())
	assert_gte(pieces.size(), 4, "주변 멀쩡한 조각 4개 이상")
	var group: Array[Destructible] = []
	for i in 4:
		var p: Destructible = pieces[i]
		p.take_hit(1, false, p.global_position, true, false, true)   # 약점 띄우기 (피해 1)
		assert_true(p.has_weak_spot())
		group.append(p)
	var primary := group[0]
	var origin := primary.weak_spot_position()
	var hp_before := {}
	for p in group:
		hp_before[p] = p.remaining_hp(p.weak_spot_position())
	var chain_dmg := Combat.weak_chain_damage(GameState.stats)
	watch_signals(EventBus)
	_main.player.attack.weak_chain(primary, origin)
	assert_signal_emitted(EventBus, "weak_chain_triggered", "연쇄 발동")
	var params: Array = get_signal_parameters(EventBus, "weak_chain_triggered")
	assert_eq((params[1] as Array).size(), 2, "최대 연쇄 2곳")
	assert_eq(primary.remaining_hp(origin), int(hp_before[primary]), "직접 맞힌 약점은 연쇄 대상 아님")
	var hit := 0
	for p in group.slice(1):
		if not is_instance_valid(p):
			continue
		var remaining: int = p.remaining_hp(p.weak_spot_position())
		if remaining < int(hp_before[p]):
			assert_eq(remaining, int(hp_before[p]) - chain_dmg, "연쇄 피해 = 피해량 × 50%")
			hit += 1
	assert_lte(hit, 2, "그룹 안 연쇄 대상은 최대 2곳")
	GameState.recalc_stats()


func test_06b_cannot_leave_building_through_broken_wall() -> void:
	# A호 남측 외벽(창 포함)을 모두 부수고 밖으로 걸어 나가 본다 → 보이지 않는 벽에 막힘
	for piece: Destructible in _main.building._alive[_top].duplicate():
		if piece.piece_id.begins_with("f%d_A_w_0_" % _top) and not piece.is_broken():
			piece.break_piece(true)
	_main.player.teleport(_main.building.room_point(_top, "A", "living"))
	_main.player.rotation = Vector3(0, PI, 0)   # +z(남쪽, 바깥)을 바라봄
	_main.player.head.rotation = Vector3.ZERO
	await wait_physics_frames(3)
	# 낙하 복귀 로직이 위치를 되돌릴 수 있으므로 매 프레임 최대 이탈을 기록한다
	var max_z := -INF
	var min_y := INF
	Input.action_press("move_forward")
	for i in 40:
		await wait_physics_frames(1)
		max_z = maxf(max_z, _main.player.global_position.z)
		min_y = minf(min_y, _main.player.global_position.y)
	Input.action_release("move_forward")
	assert_lt(max_z, Building.front_z() + 0.3, "외벽선 밖으로 나가지 않음 (최대 z=%.2f)" % max_z)
	assert_gt(min_y, Building.floor_surface_y(_top) - 0.3, "떨어지지 않음 (최저 y=%.2f)" % min_y)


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


func test_08b_click_outside_pause_popup_resumes() -> void:
	# 팝업 안 클릭은 닫지 않고, 바깥(어두운 게임 화면) 좌/우클릭은 이어하기 (실제 GUI 입력 경로)
	var size := get_viewport().get_visible_rect().size
	for button: MouseButton in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		_main.pause_menu.open()
		await _real_seconds(0.05)
		_click(size * 0.5, button)
		await _real_seconds(0.05)
		assert_true(_main.pause_menu.is_open(), "팝업 안 클릭은 메뉴 유지 (%d)" % button)
		_click(Vector2(20, 20), button)
		await _real_seconds(0.05)
		assert_false(_main.pause_menu.is_open(), "팝업 바깥 클릭 → 메뉴 닫힘 (%d)" % button)
		assert_false(get_tree().paused, "팝업 바깥 클릭 → 일시정지 해제 (%d)" % button)
	# 설정 화면에서도 바깥 클릭이면 닫힌다
	_main.pause_menu.open()
	_main.pause_menu.show_settings()
	await _real_seconds(0.05)
	_click(Vector2(20, 20), MOUSE_BUTTON_LEFT)
	await _real_seconds(0.05)
	assert_false(_main.pause_menu.is_open(), "설정 화면에서 바깥 클릭 → 메뉴 닫힘")
	assert_false(get_tree().paused, "일시정지 해제")


func test_09_lower_floor_not_targetable() -> void:
	# 바닥 슬래브(아래층 천장)는 공격 불가
	_main.player.head.rotation.x = deg_to_rad(-85)
	await wait_physics_frames(5)
	assert_false(_main.player.attack.aim_valid, "아래층 조각은 조준 불가")


func test_09b_leftover_reveal_after_90_percent() -> void:
	GameState.refill_energy()
	var b: Building = _main.building
	var alive := b.alive_pieces(_top)
	var i := 0
	while b.floor_progress(_top) < Balance.LEFTOVER_REVEAL_RATIO and i < alive.size():
		if is_instance_valid(alive[i]) and not alive[i].is_broken():
			alive[i].break_piece(true)
		i += 1
	await wait_process_frames(3)
	assert_eq(GameState.current_floor, _top, "90% 로는 내려가지 않음 (100% 필요)")
	assert_false(_main.leftover_guide.is_revealed(), "레이더 드론 없으면 바로 표시하지 않음")
	assert_gt(_main.leftover_guide.waited_seconds(), 0.0, "90% 이후 대기 시간을 센다")
	assert_false(_main.hud.is_leftover_text_visible())
	# 레이더 드론 → 기다리지 않고 바로 표시
	GameState.item_levels["radar_drone"] = 1
	GameState.recalc_stats()
	await wait_process_frames(2)
	assert_true(_main.leftover_guide.is_revealed(), "레이더 드론: 즉시 남은 잔해 표시")
	assert_true(_main.hud.is_leftover_text_visible(), "\"남은 잔해까지 마무리하세요!\" 표시")
	for p in b.alive_pieces(_top):
		assert_true(p.is_highlighted(), "남은 조각 하이라이트")
	GameState.item_levels.erase("radar_drone")
	GameState.recalc_stats()


func test_10_clearing_floor_waits_for_player_descent() -> void:
	_main.building.core.elevator.snap_to(_top)   # 카가 철거될 층에 서 있는 경우
	var b: Building = _main.building
	var alive: Array[Destructible] = b.alive_pieces(_top)
	for piece in alive:
		if piece.material_id == "wall":
			piece.take_hit(piece.max_hp, false, piece.global_position, true)
			break
	var last: Destructible = alive.pop_back()
	for p in alive:
		if is_instance_valid(p) and not p.is_broken():
			p.break_piece(true)
	await wait_process_frames(2)
	assert_eq(GameState.current_floor, _top, "조각이 하나라도 남으면 철거 완료 아님")
	assert_false(GameState.floor_clear_pending)
	last.break_piece(true)
	await wait_process_frames(3)
	# 자동으로 내려가지 않는다
	assert_eq(GameState.current_floor, _top, "100% 철거해도 자동 이동 없음")
	assert_true(GameState.floor_clear_pending, "아래층으로 내려가기를 기다림")
	assert_almost_eq(_main.player.global_position.y, Building.floor_surface_y(_top), 0.6, "플레이어는 그 층에 그대로")
	assert_eq(_main.hud.floor_text(), tr(Hud.FLOOR_CLEARED_TEXT), "\"철거 완료, 아래층으로 이동하세요\"")
	var feedback: ScreenFeedbackPlayer = _main.hud.screen_feedback()
	assert_eq(feedback.last_played, Hud.FLOOR_CLEARED_FEEDBACK, "문구와 함께 철거 완료 화면 반응")
	assert_true(feedback.edge_flash.is_playing(), "가장자리 빛 점멸 중")
	assert_false(_main.leftover_guide.is_revealed(), "철거 완료 → 남은 잔해 안내 끝")
	assert_false(_main.hud.is_leftover_text_visible())
	assert_eq(b.alive_count(_top), 0)
	assert_does_not_have(b.built_floors(), _top, "철거한 층은 조각 목록에서 빠짐")
	assert_gt(GameState.demolition_total, 0.0, "철거량 누적")
	# 이 층과 아래층 계단이 열리고, 엘리베이터가 아래층에도 선다
	var core: BuildingCore = b.core
	assert_false(core.is_stairs_blocked(_top), "철거한 층 계단 막이 해제")
	assert_false(core.is_stairs_blocked(_top - 1), "아래층 계단 막이 해제 (내려가는 길)")
	assert_eq(core.elevator.stops(), [0, _top - 1, _top] as Array[int], "엘리베이터 아래층 정지")
	assert_eq(core.elevator.car_panel().prompt, tr("UI_ELEVATOR_CHOOSE"), "철거 완료: 카 안 버튼 = 이동할 층 선택")
	# 계단으로 실제로 내려갈 수 있다 (층 참 서쪽 칸에서 북쪽 = 내려가는 계단)
	var s := BuildingPlanDB.stair()
	var y := Building.floor_surface_y(_top)
	_main.player.teleport(Vector3((s.position.x + BuildingPlanDB.stair_split_x()) * 0.5, y + 0.2, s.end.y - 0.3))
	_main.player.rotation = Vector3.ZERO
	await wait_physics_frames(3)
	Input.action_press("move_forward")
	await wait_seconds(0.6)
	Input.action_release("move_forward")
	await wait_physics_frames(3)
	assert_lt(_main.player.global_position.y, y - 0.4, "계단을 내려감 (y=%.2f)" % (_main.player.global_position.y - y))
	assert_eq(GameState.current_floor, _top, "계단 중간에서는 아직 내려선 것이 아님")
	await get_tree().create_timer(0.2).timeout
	var debris := b.get_node_or_null("FloorDebris")
	assert_not_null(debris, "셀 잔해는 층 완료 후에도 유지")
	if debris != null and debris.get_child_count() > 0:
		var landed := false
		for child in debris.get_child(0).get_children():
			var batch := child as MeshInstance3D
			if batch != null and batch.mesh != null:
				landed = true
				assert_almost_eq(batch.get_aabb().position.y, y + 0.005, 0.003,
					"착지 메쉬의 아랫면이 바닥에 닿음")
		assert_true(landed, "착지한 셀 메시가 남아 있음")
	else:
		fail_test("층 완료 후 잔해 메시 묶음이 있어야 함")
	_main.player.teleport(b.floor_spawn(_top))
	await wait_physics_frames(3)


func test_10a_descend_by_elevator_breaks_core_and_gives_bonus() -> void:
	var b: Building = _main.building
	var core: BuildingCore = b.core
	var agg_before := GameState.get_res(Res.AGGREGATE)
	var rebar_before := GameState.get_res("rebar")
	watch_signals(EventBus)
	# 카에 타고 카 안 버튼 → 선택 팝업 (로비 / 아래층)
	core.elevator.snap_to(_top)
	var shaft := BuildingPlanDB.shaft().get_center()
	_main.player.teleport(Vector3(shaft.x, Building.floor_surface_y(_top) + 0.3, shaft.y))
	await wait_physics_frames(3)
	core.elevator.car_panel().click()
	var choice: ChoicePopup = _main.elevator_choice
	assert_true(choice.is_open(), "철거 완료 층에서 카 안 버튼 → 선택 팝업")
	assert_eq(choice.option_ids(), PackedStringArray([_main.CHOICE_LOBBY, _main.CHOICE_DOWN]), "로비 / 아래층")
	assert_true(get_tree().paused, "선택 중 일시정지")
	choice.cancel()   # 닫기 → 아무 일도 없음
	assert_false(get_tree().paused)
	assert_true(GameState.floor_clear_pending, "닫으면 그대로")
	assert_eq(_main.state, _main.State.WORKING)
	core.elevator.car_panel().click()
	choice.choose(_main.CHOICE_DOWN)
	assert_eq(GameState.current_floor, _top - 1, "아래층 선택 → 아래층이 작업층")
	var debris := b.get_node_or_null("FloorDebris")
	if debris != null:
		assert_eq(debris.get_child_count(), 0, "하강 보너스와 함께 위층 셀 잔해 정리")
	var p: Vector3 = _main.player.global_position
	assert_almost_eq(p.y, Building.floor_surface_y(_top - 1) + 0.2, 0.3, "아래층 엘리베이터 앞으로 워프")
	assert_true(core.elevator.is_open_at(_top - 1), "카도 아래층에")
	_assert_facing_floor_center(_top - 1)
	# 그 아래층은 여러 프레임에 나눠 만든다. 다 만들기 전에는 외피를 낮추지 않는다 (밖에서 빈틈이 보이지 않게)
	assert_true(b.is_streaming(), "내려서자마자 그 아래층을 나눠 만드는 중 (한 프레임에 몰아 만들지 않음)")
	assert_almost_eq(b.shell_height(), Building.floor_surface_y(_top - 1), 0.001, "만드는 동안 외피는 그대로")
	assert_false(GameState.floor_clear_pending)
	assert_signal_emitted(EventBus, "floor_descended")
	assert_true(GameState.destroyed_ids.is_empty(), "새 층 파괴 기록 초기화")
	assert_eq(_main.hud.floor_text(), tr(Hud.FLOOR_BONUS_TEXT), "\"철거 완료 보너스 획득!\"")
	assert_eq(_main.hud.screen_feedback().last_played, Hud.FLOOR_BONUS_FEEDBACK, "문구와 함께 보너스 화면 반응")
	assert_true(_main.hud.screen_feedback().edge_flash.is_playing(), "가장자리 빛 점멸 중")
	assert_eq(core.top_floor(), _top - 1, "위층 코어(홀·계단·지붕)를 걷어냄")
	assert_true(core.is_stairs_blocked(_top - 1), "내려서면 다시 계단 막힘")
	assert_eq(core.elevator.stops(), [0, _top - 1] as Array[int], "엘리베이터 정지층 원래대로")
	# 보너스 자원은 습득 스탯 없이도 날아와 자동 습득
	await wait_seconds(2.0)
	assert_gte(GameState.get_res(Res.AGGREGATE) - agg_before, int(Balance.FLOOR_CLEAR_BONUS[Res.AGGREGATE]), "골재 보너스")
	assert_gte(GameState.get_res("rebar") - rebar_before, int(Balance.FLOOR_CLEAR_BONUS["rebar"]), "철근 보너스")
	var frames := 0
	while b.is_streaming() and frames < 600:
		await wait_process_frames(1)
		frames += 1
	assert_false(b.is_streaming(), "다음 아래층 생성 완료")
	assert_eq(b.built_floors(), [_top - 2, _top - 1], "조각은 현재 층 + 아래층만")
	assert_eq(b.alive_count(_top - 2), Building.ceiling_layout().size() + Building.wall_layout().size(), "아래층 조각을 모두 만듦")
	assert_almost_eq(b.shell_height(), Building.floor_surface_y(_top - 2), 0.001, "완성 후 외피가 한 층 낮아짐")
	_main.player.teleport(b.floor_spawn(_top - 1))
	await wait_physics_frames(3)


func test_10b_robot_dog_roams_and_attacks() -> void:
	var f := GameState.current_floor
	assert_false(_main.robot_dog.is_active(), "청구 전에는 배치되지 않음")
	GameState.item_levels["robot_dog"] = 1
	GameState.recalc_stats()
	GameState.stats.add_modifiers({"add": {"drone_miss_chance": -2.0}})
	GameState.stats.recompute()
	GameState.refill_energy()
	_main.player.attack.enabled = false   # 플레이어 타격과 섞이지 않게
	_main.robot_dog.deploy(_main.building.floor_spawn(f))
	assert_true(_main.robot_dog.is_active(), "청구하면 작업층에 배치")
	var before: int = _hp_sum(f)
	await wait_seconds(2.5)
	assert_lt(_hp_sum(f), before, "로봇개가 혼자 조각을 때린다")
	GameState.item_levels.erase("robot_dog")
	GameState.recalc_stats()
	_main.robot_dog.recall()
	assert_false(_main.robot_dog.is_active())
	_main.player.attack.enabled = true


func _hp_sum(f: int) -> int:
	var total := 0
	for p in _main.building.alive_pieces(f):
		total += p.hp
	return total


func test_11_inspiration_card_waits_until_day_end() -> void:
	# 작업 중 카드 조건 도달 → 바로 띄우지 않음 (하루 종료 때 결과 팝업 직전에)
	assert_eq(_main.state, _main.State.WORKING)
	var need := GameState.next_card_threshold() - GameState.demolition_total
	GameState.add_demolition(need + 0.1)
	await wait_process_frames(3)
	assert_gt(GameState.pending_card_offers(), 0, "영감 카드 대기")
	assert_false(_main.card_picker.is_open(), "작업 중에는 카드 화면이 뜨지 않음")
	assert_false(get_tree().paused, "작업 계속")


func test_12_energy_depleted_shows_report_then_returns_to_camp() -> void:
	var piece: Destructible = _main.building._alive[_top - 1][0]
	_broken_id = piece.piece_id
	var mat := piece.material_id
	var broken_before := int((GameState.day_stats["broken"] as Dictionary).get(mat, 0))
	piece.break_piece(true)
	var view: WeaponView = _main.player.weapon_view
	view.play_attack(0.6)   # 공격 동작 도중에 하루가 끝난다
	await wait_process_frames(5)
	assert_false(view.is_at_rest(), "공격 동작 중")
	GameState.energy = 0.01
	GameState.consume_energy(1.0)
	await wait_process_frames(2)
	assert_true(view.is_at_rest(), "작업 중단 → 공격 동작 바로 원위치")
	assert_false(view.is_attacking(), "중단 후 동작이 이어지지 않는다")
	# 에너지 0 → 대기 중인 영감 카드 먼저 (결과 팝업은 아직)
	assert_eq(_main.state, _main.State.REPORT, "에너지 0 → 하루 종료 진행")
	assert_true(_main.card_picker.is_open(), "결과 팝업 직전에 영감 카드 화면")
	assert_false(_main.day_report.is_open(), "카드를 고르기 전에는 결과 팝업 없음")
	var taken_before := GameState.cards_taken.size()
	while _main.card_picker.is_open():
		_main.card_picker._on_pick(_main.card_picker._offer[0])
		await wait_process_frames(3)
	assert_gt(GameState.cards_taken.size(), taken_before, "영감 카드 선택")
	assert_eq(GameState.pending_card_offers(), 0, "대기 카드 모두 선택")
	# 카드를 다 고르면 저장 + 결과 팝업 (아직 캠프로 가지 않음)
	assert_true(_main.day_report.is_open(), "결과 팝업 열림")
	assert_true(get_tree().paused, "결과 팝업 중 일시정지")
	assert_file_exists(GameState.save_path)
	var report := GameState.day_report()
	assert_eq(int(report["broken"][mat]), broken_before + 1, "재질별 파괴 수 집계")
	assert_almost_eq(float(report["xp_gained"]), float(report["demolition"]), 0.0001, "획득 경험치 = 이번 철거량")
	assert_eq(_main.day_report.value_text("broken_" + mat), "%d개" % (broken_before + 1), "팝업에 재질별 파괴 수")
	assert_eq(_main.day_report.value_text("xp_total"), "%.1f" % GameState.demolition_xp, "팝업에 보유 경험치")
	_main._unhandled_input(_esc())
	assert_false(_main.pause_menu.is_open(), "결과 화면 중 Esc 로 일시정지 메뉴가 열리지 않음")
	# [캠프 복귀]
	_main.day_report.close()
	await wait_process_frames(2)
	assert_eq(_main.state, _main.State.CAMP, "캠프 복귀 버튼 → 캠프")
	assert_false(_main.lighting.is_indoor(), "캠프 복귀 → 실외 조명")
	assert_false(_main.day_report.is_open(), "결과 팝업 닫힘")
	assert_false(get_tree().paused, "일시정지 해제")
	assert_true(_main.player.controls_enabled, "복귀 후 자유 이동")
	assert_false(_main.camp_menu.is_open(), "복귀 후 메뉴 자동 오픈 없음")
	assert_true(_main.hud.is_status_button_visible(), "캠프 복귀 → [상태] 버튼 다시 보임")
	assert_almost_eq(GameState.energy, GameState.stat("energy_max"), 0.0001, "캠프 복귀 시 충전")
	assert_file_exists(GameState.save_path)


func test_13_save_roundtrip_restores_progress() -> void:
	var snapshot := GameState.to_dict()
	GameState.reset_new_game()
	assert_true(GameState.load_game(), "저장 파일 로드")
	assert_eq(GameState.current_floor, _top - 1, "층 복원")
	assert_has(GameState.destroyed_ids, _broken_id, "파괴 기록 복원")
	assert_almost_eq(GameState.demolition_total, float(snapshot["demolition_total"]), 0.001, "철거량 복원 (JSON 부동소수 오차 허용)")


func test_14_elevator_button_goes_to_lobby_and_ends_day() -> void:
	# 캠프 → 로비 카 안 → 작업층. 작업 중 카 안 버튼 → 로비로 워프 + 그날 작업 종료
	assert_eq(_main.state, _main.State.CAMP)
	var c := BuildingPlanDB.shaft().get_center()
	_main.player.teleport(Vector3(c.x, 0.2, c.y))
	await wait_physics_frames(5)
	assert_eq(_main.state, _main.State.WORKING)
	var f := GameState.current_floor
	var day := GameState.day
	assert_false(GameState.floor_clear_pending)
	assert_gt(GameState.energy, 0.0, "에너지가 남아 있어도")
	_main.building.core.elevator.car_panel().click()
	assert_false(_main.elevator_choice.is_open(), "철거 중인 층에서는 선택 없이 로비로")
	assert_eq(_main.state, _main.State.REPORT, "로비 이동 → 그날 작업 종료")
	assert_almost_eq(_main.player.global_position.y, 0.2, 0.3, "로비로 워프")
	assert_true(_main.building.core.elevator.is_open_at(0), "카도 로비에")
	assert_eq(GameState.current_floor, f, "층 진행은 그대로")
	while _main.card_picker.is_open():
		_main.card_picker._on_pick(_main.card_picker._offer[0])
		await wait_process_frames(3)
	assert_true(_main.day_report.is_open(), "결과 팝업")
	assert_eq(GameState.day, day)
	_main.day_report.close()
	await wait_process_frames(2)
	assert_eq(_main.state, _main.State.CAMP, "결과 팝업 → 캠프")
	assert_true(_main.building.core.elevator.is_open_at(0), "캠프 동안 카는 로비에")


# ---------------------------------------------------------------- helpers
func _assert_facing_floor_center(f: int) -> void:
	var to_center: Vector3 = _main.building.floor_center(f) - _main.player.global_position
	to_center.y = 0.0
	var forward: Vector3 = -_main.player.global_transform.basis.z
	assert_gt(forward.normalized().dot(to_center.normalized()), 0.99, "워프 후 층 중앙 쪽을 바라봄")
	assert_almost_eq(_main.player.head.rotation.x, 0.0, 0.001, "시선은 수평")


func _face_adjutant(yaw: float) -> void:
	_main.player.teleport(_main.ADJUTANT_POS + Vector3(0, 0.2, 2.0))
	_main.player.rotation = Vector3(0, yaw, 0)
	_main.player.head.rotation = Vector3.ZERO


func _click(pos: Vector2, button: MouseButton) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = button
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		get_viewport().push_input(ev)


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
