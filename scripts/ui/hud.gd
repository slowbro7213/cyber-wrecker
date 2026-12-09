class_name Hud
extends CanvasLayer
## 인게임 HUD: 에너지, 자원, 층/철거 진행, 영감 카드 진행, 부관 로그, 상호작용 프롬프트,
## 처음 한 번만 뜨는 힌트(HintDB), 오버클럭 발동 문구, 남은 잔해 안내 문구, 계단 막이 문구,
## 층 철거 완료·보너스 문구, 좌상단 [상태] 버튼(캠프에서만 보임, 누르면 status_requested).
## 층 철거 완료·보너스 문구를 띄우는 순간 화면 반응(ScreenFeedbackPlayer)도 함께 재생한다.

signal status_requested

const LOG_LINES := 5
const LOG_LIFETIME := 6.0
const LOG_WIDTH := 340.0  # 하단 중앙 에너지 바(420px)와 겹치지 않는 폭
const OVERCLOCK_TEXT := "UI_HUD_OVERCLOCK"
const OVERCLOCK_TEXT_SECONDS := 1.5  # 문구 유지 시간 (이후 0.5초 동안 사라짐)
const LEFTOVER_TEXT := "UI_HUD_LEFTOVER"
const STAIR_LOBBY_TEXT := "UI_HUD_STAIR_LOBBY" # 로비(1층) 계단 앞
const STAIR_WORK_TEXT := "UI_HUD_STAIR_WORK" # 그 밖의 층 계단 앞
const FLOOR_CLEARED_TEXT := "UI_HUD_FLOOR_CLEARED" # 층 100% 철거 후 내려갈 때까지
const FLOOR_BONUS_TEXT := "UI_HUD_FLOOR_BONUS" # 아래층으로 내려선 순간
const FLOOR_BONUS_TEXT_SECONDS := 2.5
## 문구와 함께 재생하는 화면 반응
const FLOOR_CLEARED_FEEDBACK := preload("res://resources/feedback/screen_floor_cleared.tres")
const FLOOR_BONUS_FEEDBACK := preload("res://resources/feedback/screen_floor_bonus.tres")

var player: Player
var building: Building
var hint_text := ""

var _root: Control
var _screen_feedback: ScreenFeedbackPlayer
var _crosshair: Crosshair
var _energy_bar: ProgressBar
var _energy_label: Label
var _info_label: Label
var _status_btn: Button
var _res_label: Label
var _prompt_label: Label
var _hint_label: Label
var _first_hint_label: Label
var _first_hint_tween: Tween
var _overclock_label: Label
var _overclock_tween: Tween
var _leftover_label: Label
var _stair_label: Label
var _floor_label: Label   # 층 철거 완료 / 보너스 문구 (같은 자리, 하나씩)
var _floor_tween: Tween
var _log_box: VBoxContainer


func _ready() -> void:
	layer = 1
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# 화면 반응 (가장자리 빛 등): 다른 HUD 요소보다 뒤에 깔린다
	_screen_feedback = ScreenFeedbackPlayer.new()
	_root.add_child(_screen_feedback)
	_screen_feedback.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_crosshair = Crosshair.new()
	_root.add_child(_crosshair)

	var top_left := VBoxContainer.new()
	top_left.add_theme_constant_override("separation", 8)
	top_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_btn = UiKit.button("UI_HUD_STATUS_BUTTON", func() -> void: status_requested.emit())
	_status_btn.custom_minimum_size = Vector2(120, 36)
	_status_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_status_btn.focus_mode = Control.FOCUS_NONE
	_status_btn.visible = false
	top_left.add_child(_status_btn)
	_info_label = UiKit.label("", 16)
	top_left.add_child(_info_label)
	# 캠프 조작 안내: 상태 줄 아래에 둔다 (화면 중앙 위에 두면 긴 문구가 상태 줄과 겹친다)
	_hint_label = UiKit.label("", 16, UiKit.YELLOW)
	top_left.add_child(_hint_label)
	_root.add_child(top_left)
	top_left.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 16)

	_res_label = UiKit.label("", 16)
	_res_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_res_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_root.add_child(_res_label)
	_res_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)

	var bottom := VBoxContainer.new()
	bottom.custom_minimum_size.x = 420
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_prompt_label = UiKit.label("", 18, UiKit.YELLOW)
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom.add_child(_prompt_label)
	_energy_label = UiKit.label("", 14)
	_energy_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom.add_child(_energy_label)
	_energy_bar = ProgressBar.new()
	_energy_bar.custom_minimum_size = Vector2(420, 18)
	_energy_bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = UiKit.GREEN
	_energy_bar.add_theme_stylebox_override("fill", fill)
	_energy_bar.add_theme_stylebox_override("background", UiKit.terminal_box(Color.BLACK, 0))
	bottom.add_child(_energy_bar)
	_root.add_child(bottom)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 24)

	_first_hint_label = UiKit.label("", 20, UiKit.YELLOW)
	_first_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_first_hint_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_first_hint_label.visible = false
	_root.add_child(_first_hint_label)
	_first_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 120)

	_log_box = VBoxContainer.new()
	_log_box.custom_minimum_size.x = LOG_WIDTH
	_log_box.alignment = BoxContainer.ALIGNMENT_END
	_log_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_log_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_log_box)
	_log_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 16)

	EventBus.adjutant_message.connect(push_log)
	_overclock_label = UiKit.label(OVERCLOCK_TEXT, 34, UiKit.RED)
	_overclock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overclock_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_overclock_label.visible = false
	_root.add_child(_overclock_label)
	_overclock_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 170)

	# 남은 잔해 안내 (LeftoverGuide): 화면 중상단, 안내가 켜져 있는 동안 계속
	_leftover_label = UiKit.label(LEFTOVER_TEXT, 28, UiKit.YELLOW)
	_leftover_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_leftover_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_leftover_label.visible = false
	_root.add_child(_leftover_label)
	_leftover_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 220)

	EventBus.weak_spot_revealed.connect(_on_weak_spot_revealed)
	EventBus.leftover_reveal_changed.connect(_on_leftover_reveal_changed)

	# 계단 막이 안내 (BuildingCore): 화면 중상단, 계단 앞 구역에 있는 동안
	_stair_label = UiKit.label("", 28, UiKit.YELLOW)
	_stair_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stair_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_stair_label.visible = false
	_root.add_child(_stair_label)
	_stair_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 265)
	EventBus.stair_block_changed.connect(_on_stair_block_changed)

	# 층 철거 완료 안내 (남은 잔해 문구와 같은 자리, 철거 완료 시점에는 남은 잔해 문구가 꺼진다)
	_floor_label = UiKit.label("", 28, UiKit.GREEN)
	_floor_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_floor_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_floor_label.visible = false
	_root.add_child(_floor_label)
	_floor_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 220)
	EventBus.floor_cleared.connect(_on_floor_cleared)
	EventBus.floor_descended.connect(_on_floor_descended)
	EventBus.overclock_started.connect(_on_overclock_started)


func bind(p: Player, b: Building) -> void:
	player = p
	building = b
	_crosshair.player = p


## 좌상단 [상태] 버튼 표시 (캠프 = 아파트에 들어가기 전에만 켠다)
func set_status_button_visible(on: bool) -> void:
	_status_btn.visible = on


func is_status_button_visible() -> bool:
	return _status_btn.visible


## [상태] 버튼 누르기 (테스트용)
func press_status_button() -> void:
	if _status_btn.visible:
		_status_btn.pressed.emit()


func push_log(text: String) -> void:
	if text.is_empty():
		return
	var panel := UiKit.panel(Color.BLACK, 8)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var line := UiKit.label(tr("UI_HUD_LOG") % text, 15, UiKit.WHITE)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(line)
	_log_box.add_child(panel)
	while _log_box.get_child_count() > LOG_LINES:
		_log_box.get_child(0).free()
	var tween := panel.create_tween()
	tween.tween_interval(LOG_LIFETIME)
	tween.tween_property(panel, "modulate:a", 0.0, 1.0)
	tween.tween_callback(panel.queue_free)


## 처음 보는 힌트면 잠시 띄운다. 이미 본 힌트는 무시한다.
func show_first_hint(id: String) -> void:
	var hint := HintDB.get_hint(id)
	if hint.is_empty() or not GameState.mark_hint_seen(id):
		return
	_first_hint_label.text = HintDB.text(id)
	_first_hint_label.modulate.a = 1.0
	_first_hint_label.visible = true
	if _first_hint_tween != null:
		_first_hint_tween.kill()
	_first_hint_tween = _first_hint_label.create_tween()
	_first_hint_tween.tween_interval(float(hint.get("duration", 5.0)))
	_first_hint_tween.tween_property(_first_hint_label, "modulate:a", 0.0, 1.0)
	_first_hint_tween.tween_callback(_first_hint_label.hide)


func is_first_hint_visible() -> bool:
	return _first_hint_label.visible


func is_overclock_text_visible() -> bool:
	return _overclock_label.visible


func is_leftover_text_visible() -> bool:
	return _leftover_label.visible


## 계단 막이 안내 문구 (보이지 않으면 ""). 라벨에는 키가 들어 있고 화면에는 자동 번역된 글이 보인다.
func stair_text() -> String:
	return tr(_stair_label.text) if _stair_label.visible else ""


func _process(_delta: float) -> void:
	if not visible:
		return
	var emax := GameState.stat("energy_max")
	_energy_bar.max_value = emax
	_energy_bar.value = GameState.energy
	_energy_label.text = tr("UI_HUD_ENERGY") % [GameState.energy, emax, GameState.stat("energy_drain"), GameState.stat("energy_per_attack")]

	var floor_text := tr("UI_HUD_BUILDING_DONE")
	if GameState.current_floor >= 0 and building != null:
		floor_text = tr("UI_HUD_FLOOR_PROGRESS") % [GameState.current_floor + 1,
			int(building.floor_progress(GameState.current_floor) * 100.0), int(Balance.FLOOR_CLEAR_RATIO * 100.0)]
	var day_text := (tr("UI_HUD_DAY") % GameState.day) if player != null and player.working \
		else (tr("UI_HUD_CAMP_DAY") % (GameState.day + 1))
	_info_label.text = tr("UI_HUD_INFO") % [
		day_text, floor_text, GameState.demolition_total, GameState.next_card_threshold(),
		GameState.demolition_xp, WeaponDB.weapon_name(GameState.equipped_weapon)]

	var lines: PackedStringArray = []
	for id in Res.ALL:
		var v := GameState.get_res(id)
		if v > 0 or Res.COMMON.has(id):
			lines.append("%s %d" % [Res.res_name(id), v])
	_res_label.text = "\n".join(lines)

	var prompt := ""
	if player != null and player.aim_clickable != null:
		prompt = player.aim_clickable.click_prompt()
	elif player != null and player.nearby_interactable != null and player.nearby_interactable.has_method("prompt_text"):
		prompt = player.nearby_interactable.prompt_text()
	_prompt_label.text = prompt
	_hint_label.text = hint_text
	_hint_label.visible = not hint_text.is_empty()


## 층 철거 완료 / 보너스 문구 (보이지 않으면 "")
func floor_text() -> String:
	return tr(_floor_label.text) if _floor_label.visible else ""


## 화면 반응 재생기 (테스트용)
func screen_feedback() -> ScreenFeedbackPlayer:
	return _screen_feedback


## 아래층으로 내려가기를 기다리는 안내를 지운다 (하루가 끝날 때 등)
func clear_floor_text() -> void:
	if _floor_tween != null:
		_floor_tween.kill()
	_floor_label.visible = false


func _on_floor_cleared(_floor_index: int) -> void:
	if not GameState.floor_clear_pending:   # 마지막 층(건물 철거 완료)은 엔딩으로 간다
		return
	if _floor_tween != null:
		_floor_tween.kill()
	_floor_label.text = FLOOR_CLEARED_TEXT
	_floor_label.modulate.a = 1.0
	_floor_label.visible = true
	_screen_feedback.play(FLOOR_CLEARED_FEEDBACK)


func _on_floor_descended(_floor_index: int) -> void:
	if _floor_tween != null:
		_floor_tween.kill()
	_floor_label.text = FLOOR_BONUS_TEXT
	_floor_label.modulate.a = 1.0
	_floor_label.visible = true
	_screen_feedback.play(FLOOR_BONUS_FEEDBACK)
	_floor_tween = _floor_label.create_tween()
	_floor_tween.tween_interval(FLOOR_BONUS_TEXT_SECONDS)
	_floor_tween.tween_property(_floor_label, "modulate:a", 0.0, 0.5)
	_floor_tween.tween_callback(_floor_label.hide)


func _on_stair_block_changed(floor_index: int, inside: bool) -> void:
	_stair_label.text = STAIR_LOBBY_TEXT if floor_index == 0 else STAIR_WORK_TEXT
	_stair_label.visible = inside


func _on_leftover_reveal_changed(active: bool) -> void:
	_leftover_label.visible = active


func _on_overclock_started(_duration: float) -> void:
	_overclock_label.modulate.a = 1.0
	_overclock_label.visible = true
	if _overclock_tween != null:
		_overclock_tween.kill()
	_overclock_tween = _overclock_label.create_tween()
	_overclock_tween.tween_interval(OVERCLOCK_TEXT_SECONDS)
	_overclock_tween.tween_property(_overclock_label, "modulate:a", 0.0, 0.5)
	_overclock_tween.tween_callback(_overclock_label.hide)


func _on_weak_spot_revealed(_piece: Node) -> void:
	show_first_hint(HintDB.WEAK_SPOT)
