extends Node
## 헤드리스 테스트 러너.
## 실행: Godot --headless --path . res://tests/test_runner.tscn
## 종료 코드 0 = 전체 통과, 1 = 실패.

const MainScene := preload("res://scenes/main.tscn")
const TEST_SAVE := "user://test_save.json"
const TEST_SETTINGS := "user://test_settings.cfg"

var _failures := 0
var _checks := 0


func _ready() -> void:
	GameState.save_path = TEST_SAVE
	GameState.delete_save()
	GameSettings.path = TEST_SETTINGS
	_test_stat_block()
	_test_combat()
	_test_card_thresholds()
	_test_data_integrity()
	_test_shop_and_skills()
	_test_ending_resolver()
	_test_settings()
	await _test_gameplay_loop()
	GameState.delete_save()
	print("\n==== %d checks, %d failures ====" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func check(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		print("  ok   ", msg)
	else:
		_failures += 1
		printerr("  FAIL ", msg)


# ---------------------------------------------------------------- unit
func _test_stat_block() -> void:
	print("[StatBlock]")
	var s := StatBlock.new()
	check(is_equal_approx(s.get_value("crit_chance"), 0.01), "기본 치명타 1%")
	check(is_equal_approx(s.get_value("attack_speed"), 1.2), "기본 공속 1.2")
	s.add_modifiers({"add": {"damage": 4, "attack_speed": -0.1}})
	s.add_modifiers({"mul": {"attack_speed": 0.5}})
	s.recompute()
	check(is_equal_approx(s.get_value("damage"), 4.0), "add 모디파이어")
	check(is_equal_approx(s.get_value("attack_speed"), (1.2 - 0.1) * 1.5), "(base+add)*(1+mul)")
	s.clear_modifiers()
	s.add_modifiers({"add": {"attack_speed": -100}})
	s.recompute()
	check(is_equal_approx(s.get_value("attack_speed"), Balance.STAT_MIN["attack_speed"]), "하한 적용")


func _test_combat() -> void:
	print("[Combat]")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var s := StatBlock.new()
	check(Combat.roll_hit(s, rng)["amount"] == 0, "피해량 0이면 0 피해")
	s.add_modifiers({"add": {"damage": 5}})
	s.recompute()
	var crit := Combat.roll_hit(s, rng, true)
	check(crit["crit"] and crit["amount"] == 10, "약점 확정 치명타 = 5 * 2.0")
	check(Combat.roll_hit(s, rng, false, 0.01)["amount"] == 1, "파생 공격 최소 1 피해")
	var drops := Combat.roll_drops("wall", ["aggregate"], 1.0, rng)
	check(drops.has("aggregate") and not drops.has("rebar"), "채취 불가 자원은 드랍 안 됨")


func _test_card_thresholds() -> void:
	print("[영감 카드 임계치]")
	var prev := 0.0
	var ok := true
	for i in 10:
		var t := Balance.card_threshold(i)
		ok = ok and t > prev
		prev = t
	check(ok, "임계치 단조 증가")
	var offer := CardDB.roll_offer(GameState.rng, 3)
	check(offer.size() == 3 and offer[0] != offer[1] and offer[1] != offer[2] and offer[0] != offer[2], "중복 없는 3장")


func _test_data_integrity() -> void:
	print("[데이터 무결성]")
	var all_mods: Array = []
	for id in WeaponDB.WEAPONS:
		all_mods.append(WeaponDB.WEAPONS[id]["mods"])
		for r in WeaponDB.WEAPONS[id]["harvest"]:
			check(Res.ALL.has(r), "무기 %s 채취 자원 %s 유효" % [id, r])
		for r in WeaponDB.WEAPONS[id]["cost"]:
			check(Res.ALL.has(r), "무기 %s 비용 자원 유효" % id)
	for tier in SkillTreeDB.TIERS:
		for node in tier["nodes"]:
			all_mods.append(node["mods"])
	for id in CardDB.CARDS:
		all_mods.append(CardDB.CARDS[id]["mods"])
	for id in ShopDB.ITEMS:
		all_mods.append(ShopDB.ITEMS[id]["mods"])
	var bad: Array = []
	for m in all_mods:
		for section in ["add", "mul"]:
			for k in m.get(section, {}):
				if not Balance.BASE_STATS.has(k):
					bad.append(k)
	check(bad.is_empty(), "모든 모디파이어 스탯 키 유효 %s" % str(bad))
	for mat in Balance.DROP_TABLES:
		for e in Balance.DROP_TABLES[mat]:
			check(Res.ALL.has(e["res"]), "드랍 테이블 %s 자원 유효" % mat)
	for e in LoreDB.ENTRIES:
		check(int(e["floor"]) < Balance.FLOOR_COUNT, "기록물 %s 층 유효" % e["id"])


func _test_shop_and_skills() -> void:
	print("[구매/스킬]")
	GameState.reset_new_game()
	check(not GameState.buy_weapon("morningstar"), "자원 부족 시 무기 구매 실패")
	GameState.add_resource(Res.AGGREGATE, 1000)
	check(GameState.buy_weapon("morningstar"), "무기 구매 성공")
	check(GameState.equipped_weapon == "morningstar", "구매 시 자동 장착")
	check(is_equal_approx(GameState.stat("damage"), 4.0), "모닝스타 피해량 4 (기본 0 + 4)")
	check(GameState.get_res(Res.AGGREGATE) == 850, "비용 차감")
	check(GameState.buy_item("weapon_reinforce") and GameState.item_level("weapon_reinforce") == 1, "아이템 레벨업")
	check(GameState.item_next_cost("weapon_reinforce")["aggregate"] > ShopDB.cost_for("weapon_reinforce", 0)["aggregate"], "비용 증가")
	check(not GameState.is_tier_unlocked(1), "2F 잠김")
	GameState.add_demolition(5.0)
	check(GameState.buy_skill("grip"), "1F 스킬 습득")
	check(GameState.is_tier_unlocked(1), "1F 습득 후 2F 개방")
	check(not GameState.buy_skill("overclock"), "잠긴 층 스킬 불가")


func _test_ending_resolver() -> void:
	print("[엔딩]")
	check(EndingResolver.resolve(0.3, 0.3, 0.0) == "ending_1", "일반 클리어 → 1")
	check(EndingResolver.resolve(1.0, 0.3, 0.0) == "ending_2", "자동화 최대 → 2")
	check(EndingResolver.resolve(1.0, 1.0, 0.0) == "ending_3_1", "둘 다 최대 → 3.1")
	check(EndingResolver.resolve(1.0, 1.0, 1.0) == "ending_3_2", "둘 다 최대 + 기록 열람 → 3.2")
	check(EndingResolver.resolve(0.0, 1.0, 0.0) == "ending_4", "자동화 0 + 무기 최대 → 4")


func _test_settings() -> void:
	print("[설정]")
	check(not GameSettings.available_resolutions().is_empty(), "사용 가능한 해상도 목록 존재")
	GameSettings.window_mode = GameSettings.MODE_FULLSCREEN
	GameSettings.resolution = Vector2i(1920, 1080)
	GameSettings.save_settings()
	GameSettings.reset_to_defaults()
	check(GameSettings.window_mode == GameSettings.MODE_WINDOWED, "기본값 복원")
	GameSettings.load_settings()
	check(GameSettings.window_mode == GameSettings.MODE_FULLSCREEN and GameSettings.resolution == Vector2i(1920, 1080), "설정 저장/로드 왕복")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	GameSettings.reset_to_defaults()
	GameSettings.load_settings()
	check(GameSettings.resolution == GameSettings.DEFAULT_RESOLUTION, "설정 파일 없으면 기본값")


# ---------------------------------------------------------------- integration
func _test_gameplay_loop() -> void:
	print("[게임플레이 루프]")
	GameState.reset_new_game()
	var main: Node = MainScene.instantiate()
	add_child(main)
	await _frames(3)
	check(main.state == main.State.CAMP, "시작 상태 = 캠프")
	check(main.player.controls_enabled and not main.camp_menu.is_open(), "시작 시 메뉴 없이 자유 이동")
	var arrow_ok := true
	for pair: Array in [["move_forward", KEY_UP], ["move_back", KEY_DOWN], ["move_left", KEY_LEFT], ["move_right", KEY_RIGHT]]:
		var ev := InputEventKey.new()
		ev.physical_keycode = pair[1]
		arrow_ok = arrow_ok and InputMap.event_is_action(ev, pair[0])
	check(arrow_ok, "화살표 키로도 이동 (WASD와 병행)")

	# AI 부관 조준 → 좌클릭 → 캠프 메뉴
	main.player.teleport(main.ADJUTANT_POS + Vector3(0, 0.2, 2.0))
	main.player.rotation = Vector3.ZERO
	main.player.head.rotation = Vector3.ZERO
	await _physics_frames(3)
	check(main.player.aim_clickable == main.adjutant, "AI 부관 조준 감지")
	check(main.player.try_click(), "좌클릭 처리")
	check(main.camp_menu.is_open() and not main.player.controls_enabled, "좌클릭 → 캠프 메뉴 열림, 조작 정지")
	main.camp_menu.close()
	check(not main.camp_menu.is_open() and main.player.controls_enabled, "메뉴 닫기 → 조작 복귀")
	main.player.teleport(main.ADJUTANT_POS + Vector3(0, 0.2, 2.0))
	main.player.rotation.y = PI
	await _physics_frames(3)
	check(main.player.aim_clickable == null, "부관을 보지 않으면 클릭 대상 없음")

	# 현관 트리거 진입 = 하루 시작 (물리 이벤트 경로 검증)
	main.player.teleport(Vector3(0, 0.2, Building.depth() * 0.5 + 1.5))
	await _physics_frames(5)
	check(main.state == main.State.WORKING and GameState.day == 1, "현관 진입 → 작업 상태, DAY 1")
	check(main.player.global_position.y > Building.floor_surface_y(Balance.FLOOR_COUNT - 1) - 0.5, "최상층으로 이동")

	# 천장을 바라보면 자동 공격
	main.player.head.rotation.x = deg_to_rad(85)
	var e0: float = GameState.energy
	await _physics_frames(10)
	check(main.player.attack.aim_valid, "천장 조준 시 유효 타깃")
	await _seconds(2.0)
	check(GameState.energy < e0 - Balance.BASE_STATS["energy_per_attack"], "공격/상시 에너지 소모")
	var top := Balance.FLOOR_COUNT - 1
	check(GameState.demolition_total > 0.0 or _any_damaged(main.building, top), "공격이 구조물에 피해")

	# ESC 일시정지: 트리 정지 + 에너지 정지 → 이어하기로 복귀
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	main._unhandled_input(esc)
	check(main.pause_menu.is_open() and get_tree().paused, "ESC → 일시정지 메뉴 + 트리 정지")
	var e_paused: float = GameState.energy
	var demo_paused: float = GameState.demolition_total
	await _seconds(0.6)
	check(GameState.energy == e_paused, "일시정지 중 에너지 소모 정지")
	check(GameState.demolition_total == demo_paused, "일시정지 중 공격 정지")
	main.pause_menu._unhandled_input(esc)
	check(not main.pause_menu.is_open() and not get_tree().paused, "일시정지 메뉴에서 ESC → 이어하기")
	main.pause_menu.open()
	main.pause_menu.show_settings()
	check(main.pause_menu.is_settings_open() and get_tree().paused, "ESC 메뉴 → 설정 화면 (일시정지 유지)")
	main.pause_menu._unhandled_input(esc)
	check(main.pause_menu.is_open() and not main.pause_menu.is_settings_open(), "설정에서 ESC → ESC 메뉴로 복귀")
	main.pause_menu.close()
	check(not get_tree().paused and main.state == main.State.WORKING, "이어하기 버튼 → 작업 재개")

	# 바닥 슬래브(아래층 천장)는 공격 불가
	main.player.head.rotation.x = deg_to_rad(-85)
	await _physics_frames(5)
	check(not main.player.attack.aim_valid, "아래층 조각은 조준 불가")

	# 층 철거 → 아래층 이동
	var alive: Array = main.building._alive[top].duplicate()
	var need := int(ceil(alive.size() * Balance.FLOOR_CLEAR_RATIO)) + 2
	for i in mini(need, alive.size()):
		if is_instance_valid(alive[i]) and not alive[i].is_broken():
			alive[i].break_piece(true)
	await _frames(2)
	check(GameState.current_floor == top - 1, "층 철거 → current_floor 감소")
	check(main.building.alive_count(top) == 0, "잔여 조각 붕괴")
	check(GameState.demolition_total > 0.0, "철거량 누적")
	check(GameState.destroyed_ids.is_empty(), "새 층 파괴 기록 초기화")
	if main.card_picker.is_open():
		main.card_picker._on_pick(main.card_picker._offer[0])
		await _frames(2)
		check(GameState.cards_taken.size() >= 1, "영감 카드 선택")
	while main.card_picker.is_open():
		main.card_picker._on_pick(main.card_picker._offer[0])
		await _frames(2)
	check(not get_tree().paused, "카드 선택 후 일시정지 해제")

	# 현재 층 일부 파괴 후 저장 → 복원
	var piece: Destructible = main.building._alive[top - 1][0]
	var pid := piece.piece_id
	piece.break_piece(true)
	GameState.energy = 0.01
	GameState.consume_energy(1.0)
	await _frames(2)
	check(main.state == main.State.CAMP, "에너지 0 → 캠프 복귀")
	check(main.player.controls_enabled and not main.camp_menu.is_open(), "복귀 후 메뉴 자동 오픈 없음, 자유 이동")
	check(is_equal_approx(GameState.energy, GameState.stat("energy_max")), "캠프 복귀 시 충전")
	check(FileAccess.file_exists(TEST_SAVE), "하루 종료 시 저장")

	var snapshot := GameState.to_dict()
	GameState.reset_new_game()
	check(GameState.load_game(), "저장 파일 로드")
	check(GameState.current_floor == top - 1 and GameState.destroyed_ids.has(pid), "층/파괴 기록 복원")
	check(GameState.demolition_total == float(snapshot["demolition_total"]), "철거량 복원")

	main.queue_free()
	await _frames(2)


func _any_damaged(b: Building, f: int) -> bool:
	for p in b._alive[f]:
		if p.hp < p.max_hp:
			return true
	return false


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _physics_frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _seconds(t: float) -> void:
	await get_tree().create_timer(t).timeout
