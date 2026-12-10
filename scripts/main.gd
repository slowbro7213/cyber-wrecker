extends Node3D
## 게임 흐름(하루 사이클) 상태 머신 + 씬 조립.
##
## CAMP(캠프/단지 안 자유 이동, 에너지 소모 없음)
##   ├─ AI 부관 좌클릭 → 캠프 메뉴(스킬트리/청구) 열기/닫기
##   ├─ 제조기 좌클릭 → 무기 제조 메뉴 (스킬 '제조술' 습득 후)
##   └─ 1층 로비 엘리베이터 카 안 진입 → 작업층 엘리베이터 앞으로 워프 + 하루 시작 → WORKING ──에너지 0──▶ REPORT
##                                       └──전 층 철거──▶ ENDING
## WORKING 중 엘리베이터 카 안 버튼 → 로비로 워프 + 그날 작업 종료(REPORT).
## WORKING 중 층 100% 철거 → "철거 완료, 아래층으로 이동하세요". 계단으로 아래층에 내려서거나 카 안 버튼 → 선택 팝업
##   (로비 / 아래층)에서 아래층을 고르면 Building.descend(): 위층 코어 파괴 + 철거 완료 보너스, 그 층이 새 작업층.
##   내려가기 전에 하루가 끝나면 다음 날 시작 때 처리.
## REPORT: 대기 중인 영감 카드 선택 → 저장 → 결과 팝업(일시정지) ─[캠프 복귀]→ CAMP (충전)
## 영감 카드는 작업 도중 조건을 채워도 바로 띄우지 않고 하루가 끝날 때(결과 팝업 직전) 띄운다.
## ESC(자유 이동 중) → PauseMenu: SceneTree 일시정지 (상태와 무관한 오버레이)

enum State { CAMP, WORKING, REPORT, ENDING }

const CAMP_SPAWN := Vector3(0, 0.2, 13.0)
const ADJUTANT_POS := Vector3(2.5, 0.0, 10.5)
const FABRICATOR_POS := Vector3(4.8, 0.0, 10.9)
## 로비 엘리베이터 카 안 하루 시작 트리거 한 변 (m). 카 바닥(Elevator.CAR_SIZE) 안에 들어가는 크기
const LOBBY_TRIGGER_SIZE := 1.4
## 엘리베이터 선택 팝업의 선택지 id
const CHOICE_LOBBY := "lobby"
const CHOICE_DOWN := "down"
const SITE_HALF := 30.0  # 동 울타리 반폭 (건물 외곽 x ±21m 바깥)
const INTRO_TEXT := "UI_INTRO"  # 번역 키

var state := State.CAMP
var player: Player
var building: Building
var adjutant: AdjutantNpc
var fabricator: Fabricator
var hud: Hud
var camp_menu: CampMenu
var craft_menu: WeaponCraftMenu
var status_popup: StatusPopup
var card_picker: CardPicker
var popup: TextPopup
var elevator_choice: ChoicePopup
var day_report: DayReportPopup
var pause_menu: PauseMenu
var lighting: LightingRig
var leftover_guide: LeftoverGuide
var robot_dog: RobotDog

var _low_energy_warned := false
var _day_end_line := ""   # 하루 종료 부관 한마디 (결과 팝업·캠프 결산에 같이 씀)
var _announced_offers := 0  # 작업 중 HUD 에 알린 대기 카드 수


func _ready() -> void:
	_setup_input()
	GameSettings.load_settings()
	GameSettings.apply_locale()
	GameSettings.apply_audio()
	GameSettings.apply(get_window())
	UiKit.install_theme()
	add_child(LineBreakLanguage.new())   # 한글 줄바꿈을 띄어쓰기 단위로
	_build_environment()
	_build_site()

	building = Building.new()
	building.fx_root = self
	add_child(building)
	building.build()
	_build_lobby_trigger()

	adjutant = AdjutantNpc.new()
	add_child(adjutant)
	adjutant.position = ADJUTANT_POS
	adjutant.look_at(CAMP_SPAWN * Vector3(1, 0, 1), Vector3.UP)

	fabricator = Fabricator.new()
	add_child(fabricator)
	fabricator.position = FABRICATOR_POS
	fabricator.look_at(CAMP_SPAWN * Vector3(1, 0, 1), Vector3.UP)

	player = Player.new()
	add_child(player)

	leftover_guide = LeftoverGuide.new()
	add_child(leftover_guide)
	leftover_guide.setup(building)
	robot_dog = RobotDog.new()
	robot_dog.fx_root = self
	add_child(robot_dog)
	robot_dog.bind(building)

	hud = Hud.new()
	add_child(hud)
	hud.bind(player, building)
	player.camera_shake.bind_canvas(hud)   # 공격 화면 흔들림에 HUD도 함께 흔든다
	camp_menu = CampMenu.new()
	add_child(camp_menu)
	craft_menu = WeaponCraftMenu.new()
	add_child(craft_menu)
	status_popup = StatusPopup.new()
	add_child(status_popup)
	card_picker = CardPicker.new()
	add_child(card_picker)
	popup = TextPopup.new()
	add_child(popup)
	elevator_choice = ChoicePopup.new()
	add_child(elevator_choice)
	day_report = DayReportPopup.new()
	add_child(day_report)
	pause_menu = PauseMenu.new()
	add_child(pause_menu)

	adjutant.clicked.connect(_open_camp_menu)
	fabricator.clicked.connect(_open_craft_menu)
	camp_menu.closed.connect(_on_camp_menu_closed)
	craft_menu.closed.connect(_on_camp_menu_closed)
	status_popup.closed.connect(_on_camp_menu_closed)
	hud.status_requested.connect(open_status_popup)
	camp_menu.reset_requested.connect(_reset_save)
	card_picker.closed.connect(_on_modal_closed)
	popup.closed.connect(_on_modal_closed)
	elevator_choice.chosen.connect(_on_elevator_choice_chosen)
	elevator_choice.cancelled.connect(_on_modal_closed)
	building.core.elevator.car_button_pressed.connect(_on_elevator_car_button_pressed)
	day_report.closed.connect(_on_day_report_closed)
	pause_menu.resumed.connect(_on_modal_closed)
	pause_menu.quit_requested.connect(_quit_game)
	EventBus.energy_depleted.connect(_end_day)
	EventBus.card_offer_requested.connect(_on_card_offer_requested)
	EventBus.lore_opened.connect(_on_lore_opened)
	EventBus.damage_dealt.connect(_on_damage_dealt)
	EventBus.hit_missed.connect(_on_hit_missed)
	EventBus.shockwave_triggered.connect(_on_shockwave_triggered)
	EventBus.execute_triggered.connect(_on_execute_triggered)
	EventBus.weak_chain_triggered.connect(_on_weak_chain_triggered)
	EventBus.floor_cleared.connect(_on_floor_cleared)
	EventBus.floor_descended.connect(_on_floor_descended)
	EventBus.building_demolished.connect(_on_building_demolished)

	if GameState.building_done:
		_show_ending()
	else:
		_enter_camp(tr(INTRO_TEXT))


func _process(delta: float) -> void:
	if state != State.WORKING:
		return
	GameState.consume_energy(GameState.stat("energy_drain") * delta)
	if not _low_energy_warned and GameState.energy < GameState.stat("energy_max") * Balance.LOW_ENERGY_RATIO:
		_low_energy_warned = true
		_say("low_energy")
	if building.is_descent_reached(player.global_position):
		building.descend()


func _unhandled_input(event: InputEvent) -> void:
	var free_roam := state != State.ENDING and state != State.REPORT and not _is_station_menu_open() and not get_tree().paused
	if event.is_action_pressed("ui_cancel") and free_roam:
		get_viewport().set_input_as_handled()
		pause_menu.open()
	elif event.is_action_pressed("toggle_status") and free_roam and state == State.CAMP:
		get_viewport().set_input_as_handled()
		open_status_popup()
	elif event is InputEventMouseButton and event.pressed and free_roam:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# ---- 디버그 (프로토타입 전용)
	elif event.is_action_pressed("debug_resources"):
		GameState.add_resource(Res.AGGREGATE, 500)
		GameState.add_resource(Res.REBAR, 50)
	elif event.is_action_pressed("debug_xp"):
		GameState.add_demolition(50.0)
	elif event.is_action_pressed("debug_end_day"):
		_end_day()


# ================================================================ 상태 전이
## 캠프 복귀: 충전 후 단지 안 자유 이동. summary 는 부관 로그와 캠프 메뉴 상단에 표시.
func _enter_camp(summary: String) -> void:
	state = State.CAMP
	GameState.refill_energy()
	player.teleport(CAMP_SPAWN)
	building.core.elevator.snap_to(0)   # 로비에 카를 세워 둔다 (카 안에 들어서면 하루 시작)
	player.rotation = Vector3.ZERO
	player.head.rotation = Vector3.ZERO
	player.set_active(true, false)
	lighting.set_indoor(false)
	hud.visible = true
	hud.set_status_button_visible(true)
	hud.hint_text = "UI_CAMP_HINT"
	camp_menu.set_summary(summary)
	hud.push_log(summary.get_slice("\n", 0))
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _open_camp_menu() -> void:
	if state != State.CAMP or _is_station_menu_open():
		return
	player.set_active(false, false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	camp_menu.open()


## 제조기 좌클릭: 제조술 미습득이면 부관 안내만, 습득했으면 무기 제조 메뉴
func _open_craft_menu() -> void:
	if state != State.CAMP or _is_station_menu_open():
		return
	if not fabricator.is_unlocked():
		_say("fabricator_locked")
		return
	player.set_active(false, false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	craft_menu.open()


## 상태 팝업 (HUD 좌상단 [상태] 버튼 / Tab). 아파트에 들어가기 전(캠프)에만 연다.
func open_status_popup() -> void:
	if state != State.CAMP or _is_station_menu_open():
		return
	player.set_active(false, false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	status_popup.open()


## 캠프 메뉴, 무기 제조 메뉴, 상태 팝업 중 하나가 열려 있는지
func _is_station_menu_open() -> bool:
	return camp_menu.is_open() or craft_menu.is_open() or status_popup.is_open()


## 캠프 메뉴·무기 제조 메뉴·상태 팝업 닫힘 → 자유 이동 복귀
func _on_camp_menu_closed() -> void:
	if state != State.CAMP:
		return
	player.set_active(true, false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## 1층 로비 엘리베이터 카 안 진입 = 하루 시작. 카를 움직이지 않고 작업층 엘리베이터 앞으로 바로 옮긴다.
func _start_work() -> void:
	if state != State.CAMP or _is_station_menu_open() or GameState.current_floor < 0:
		return
	GameState.start_day()
	_low_energy_warned = false
	state = State.WORKING
	hud.hint_text = ""
	hud.set_status_button_visible(false)
	building.descend()   # 어제 층을 다 부수고 내려가지 않았다면 여기서 마저 (보너스 포함)
	_arrive_at_work_floor()
	player.set_active(true, true)
	leftover_guide.set_enabled(true)
	lighting.set_indoor(true)
	_say("day_start")
	_say("enter_building")


## 에너지 0 → REPORT: 대기 중인 영감 카드를 먼저 고르고(_continue_day_end), 저장 후 결과 팝업.
## 캠프 이동은 결과 팝업의 [캠프 복귀]에서.
func _end_day() -> void:
	if state != State.WORKING:
		return
	state = State.REPORT
	player.set_active(false, false)
	_stop_work_helpers()
	_announced_offers = 0
	_day_end_line = AdjutantLines.pick("day_end", GameState.rng)
	EventBus.adjutant_message.emit(_day_end_line)
	_continue_day_end()


## 하루 종료 진행: 카드가 남았으면 카드 선택(닫히면 다시 여기로), 다 고르면 저장 + 결과 팝업
func _continue_day_end() -> void:
	if state != State.REPORT or card_picker.is_open() or day_report.is_open():
		return
	if GameState.pending_card_offers() > 0:
		card_picker.open()
		return
	GameState.end_day()
	day_report.open(GameState.day_report(), _day_end_line)


func _on_day_report_closed() -> void:
	if state != State.REPORT:
		return
	_enter_camp(_day_summary())
	# 결과 팝업 동안 미뤄 둔 영감 카드
	_try_show_cards.call_deferred()


## 층 100% 철거: 아래층으로는 플레이어가 계단·엘리베이터로 직접 내려간다 (HUD 안내)
func _on_floor_cleared(_f: int) -> void:
	if GameState.current_floor < 0:
		return
	_say("floor_cleared")


## 아래층으로 내려섬 (Building.descend): 떨어졌을 때 돌아올 곳을 새 작업층으로, 로봇개도 새 작업층에
func _on_floor_descended(f: int) -> void:
	player.set_respawn(building.floor_spawn(f))
	if state == State.WORKING:
		robot_dog.deploy(building.floor_spawn(f))


## 작업층 엘리베이터 앞에 내린다 (카도 그 층에 세워 문이 열려 있게), 엘리베이터가 아니라 층 중앙 쪽을 바라본다.
func _arrive_at_work_floor() -> void:
	_warp_to_elevator(GameState.current_floor)
	robot_dog.deploy(building.floor_spawn(GameState.current_floor))


## 층 f 엘리베이터 앞으로 워프하고 카도 그 층에 세운다. 층 중앙 쪽을 바라본다.
func _warp_to_elevator(f: int) -> void:
	building.core.elevator.snap_to(f)
	player.teleport(building.floor_spawn(f))
	player.look_toward(building.floor_center(f))


## 엘리베이터 카 안 버튼: 캠프(로비)에서는 하루 시작, 작업 중에는 로비로 (층 철거 완료면 로비 / 아래층 선택)
func _on_elevator_car_button_pressed(_floor_index: int) -> void:
	match state:
		State.CAMP:
			_start_work()
		State.WORKING:
			if GameState.floor_clear_pending:
				var options: Array[Dictionary] = [
					{"id": CHOICE_LOBBY, "text": tr("UI_ELEVATOR_CHOICE_LOBBY")},
					{"id": CHOICE_DOWN, "text": tr("UI_ELEVATOR_CHOICE_DOWN") % GameState.current_floor},
				]
				elevator_choice.open(tr("UI_ELEVATOR_CHOICE_TITLE"), tr("UI_ELEVATOR_CHOICE_BODY"), options)
			else:
				_go_to_lobby()


func _on_elevator_choice_chosen(id: String) -> void:
	if state != State.WORKING:
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if id == CHOICE_LOBBY:
		_go_to_lobby()
	elif id == CHOICE_DOWN:
		building.descend()   # 위층 코어 파괴 + 보너스, 아래층이 새 작업층 (EventBus.floor_descended)
		_arrive_at_work_floor()


## 로비 엘리베이터 앞으로 워프하고 그날 작업을 끝낸다 (남은 에너지와 무관, 결과 팝업 → 캠프)
func _go_to_lobby() -> void:
	_warp_to_elevator(0)
	_end_day()


## 작업이 끝날 때: 남은 잔해 안내를 끄고 로봇개를 거둔다
func _stop_work_helpers() -> void:
	leftover_guide.set_enabled(false)
	robot_dog.recall()
	hud.clear_floor_text()


func _on_building_demolished() -> void:
	_say("building_done")
	state = State.ENDING
	player.set_active(false, false)
	_stop_work_helpers()
	# 마지막 파괴 처리 콜스택이 끝난 뒤 표시
	_show_ending.call_deferred()


func _show_ending() -> void:
	state = State.ENDING
	player.set_active(false, false)
	_stop_work_helpers()
	hud.visible = false
	camp_menu.close()
	craft_menu.close()
	status_popup.close()
	var ending := GameState.resolve_ending()
	var body := EndingResolver.body(ending) + "\n\n" + tr("UI_ENDING_STATS") % [GameState.day,
		GameState.automation_ratio() * 100.0, GameState.weapon_ratio() * 100.0, GameState.lore_read.size(), LoreDB.ENTRIES.size()]
	popup.open(EndingResolver.title(ending), body, tr("UI_NEW_GAME"))


## 게임 종료: 진행 상황 저장 후 종료 (작업 중이었다면 당일 진행분까지 저장되고, 다음 실행은 캠프에서 시작)
func _quit_game() -> void:
	GameState.save_game()
	get_tree().quit()


func _reset_save() -> void:
	GameState.delete_save()
	get_tree().paused = false
	get_tree().reload_current_scene()


# ================================================================ 모달
## 캠프에서 대기 카드 표시 (작업 중에는 하루 종료 때로 미룬다, 하루 종료 때는 _continue_day_end 가 띄운다)
func _try_show_cards() -> void:
	if state != State.CAMP or card_picker.is_open() or popup.is_open() or pause_menu.is_open() \
			or day_report.is_open():
		return
	if GameState.pending_card_offers() > 0:
		card_picker.open()


## 영감 카드 조건 도달: 작업 중이면 HUD 로 알리기만 하고 하루 종료 때 고른다
func _on_card_offer_requested() -> void:
	if state == State.WORKING:
		var n := GameState.pending_card_offers()
		if n > _announced_offers:
			_announced_offers = n
			hud.push_log(tr("UI_CARDS_PENDING") % n)
		return
	_try_show_cards()


func _on_lore_opened(entry: Dictionary) -> void:
	_say("lore_found")
	popup.open(LoreDB.title(entry["id"]), LoreDB.body(entry["id"]))


func _on_modal_closed() -> void:
	if state == State.ENDING:
		_reset_save()
		return
	if state == State.REPORT:
		# 하루 종료 중: 다음 카드 또는 결과 팝업
		_continue_day_end.call_deferred()
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _is_station_menu_open() else Input.MOUSE_MODE_CAPTURED
	# 대기 중인 카드가 더 있으면 연속 표시
	_try_show_cards.call_deferred()


func _on_damage_dealt(pos: Vector3, amount: int, crit: bool, from_drone: bool) -> void:
	Fx.damage_number(self, pos, amount, crit, from_drone)


func _on_hit_missed(pos: Vector3) -> void:
	Fx.miss_text(self, pos)


func _on_execute_triggered(pos: Vector3) -> void:
	Fx.execute_text(self, pos)


func _on_shockwave_triggered(pos: Vector3, radius: float) -> void:
	Fx.shockwave(self, pos, radius)


func _on_weak_chain_triggered(origin: Vector3, targets: Array[Vector3]) -> void:
	var from := origin
	for p in targets:   # 가까운 순으로 이어지는 번개
		Fx.chain_bolt(self, from, p)
		from = p


# ================================================================ 헬퍼
func _say(event: String) -> void:
	EventBus.adjutant_message.emit(AdjutantLines.pick(event, GameState.rng))


func _day_summary() -> String:
	var ds := GameState.day_stats
	var parts: PackedStringArray = []
	var gained: Dictionary = ds["resources"]
	for id in Res.ALL:
		if gained.has(id):
			parts.append("%s +%d" % [Res.res_name(id), gained[id]])
	return tr("UI_DAY_SUMMARY") % [
		GameState.day, ds["pieces"], ds["demolition"], ", ".join(parts) if not parts.is_empty() else tr("UI_NONE"),
		_day_end_line]


func _setup_input() -> void:
	# 액션 → 키 목록 (이동은 WASD + 화살표)
	var keys := {
		"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE], "interact": [KEY_E], "toggle_status": [KEY_TAB],
		"debug_resources": [KEY_F1], "debug_xp": [KEY_F2], "debug_end_day": [KEY_F3],
	}
	for action: String in keys:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key: Key in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
	if not InputMap.has_action("primary"):
		InputMap.add_action("primary")
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("primary", mb)


# ================================================================ 월드 조립
func _build_environment() -> void:
	lighting = LightingRig.new()
	add_child(lighting)


func _build_site() -> void:
	# 지면
	_static_box(Vector3(0, -0.5, 0), Vector3(SITE_HALF * 2, 1, SITE_HALF * 2), Color(0.32, 0.31, 0.29))
	# 동간 경계 울타리 (외부 이동 불가)
	var fence_c := Color(0.25, 0.3, 0.25)
	_static_box(Vector3(0, 1.5, SITE_HALF), Vector3(SITE_HALF * 2, 3, 0.2), fence_c)
	_static_box(Vector3(0, 1.5, -SITE_HALF), Vector3(SITE_HALF * 2, 3, 0.2), fence_c)
	_static_box(Vector3(SITE_HALF, 1.5, 0), Vector3(0.2, 3, SITE_HALF * 2), fence_c)
	_static_box(Vector3(-SITE_HALF, 1.5, 0), Vector3(0.2, 3, SITE_HALF * 2), fence_c)
	# 캠프 (텐트 + 충전기)
	_static_box(Vector3(-4, 1.0, 16), Vector3(4, 2, 3), Color(0.35, 0.4, 0.3))
	_static_box(Vector3(3, 0.8, 16), Vector3(0.8, 1.6, 0.8), Color(0.2, 0.6, 0.9))
	# 로비문 간판 (건물 앞면 중앙). 하루 시작 트리거는 로비 안 엘리베이터 앞 (_build_lobby_trigger)
	var label := Label3D.new()
	label.text = "UI_LOBBY_SIGN"
	label.font = UiKit.font()
	label.font_size = 64
	label.outline_size = 10
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0, 3.6, Building.front_z() + 1.5)  # 공동현관 포털(FacadeShell) 위
	add_child(label)


## 하루 시작 트리거: 1층 로비에 서 있는 엘리베이터 카 안 (캠프 동안 카는 로비에 있다). 들어서면 하루 시작.
func _build_lobby_trigger() -> void:
	var c := BuildingPlanDB.shaft().get_center()
	var spot := building.to_global(Vector3(c.x, 0.0, c.y))
	var marker := MeshInstance3D.new()
	var marker_mesh := BoxMesh.new()
	marker_mesh.size = Vector3(LOBBY_TRIGGER_SIZE, 0.05, LOBBY_TRIGGER_SIZE)
	var mm := StandardMaterial3D.new()
	mm.albedo_color = Color(1, 0.8, 0.1)
	mm.emission_enabled = true
	mm.emission = Color(1, 0.7, 0.0)
	marker_mesh.material = mm
	marker.mesh = marker_mesh
	marker.position = spot + Vector3(0, 0.03, 0)
	add_child(marker)
	var label := Label3D.new()
	label.text = "UI_LOBBY_TRIGGER"
	label.font = UiKit.font()
	label.font_size = 40
	label.outline_size = 8
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = spot + Vector3(0, 1.8, 0)
	add_child(label)

	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = Layers.PLAYER
	var shape := CollisionShape3D.new()
	shape.shape = StaticGeo.box_shape(Vector3(LOBBY_TRIGGER_SIZE, 2.5, LOBBY_TRIGGER_SIZE))
	area.add_child(shape)
	area.position = spot + Vector3(0, 1.25, 0)
	add_child(area)
	area.body_entered.connect(_on_entrance_body_entered)


func _on_entrance_body_entered(body: Node3D) -> void:
	if body == player:
		_start_work()


func _static_box(pos: Vector3, box_size: Vector3, color: Color) -> void:
	StaticGeo.static_box(self, pos, box_size, StaticGeo.material(color))
