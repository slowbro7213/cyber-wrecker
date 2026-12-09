class_name CampMenu
extends CanvasLayer
## 캠프 메뉴 (AI 부관 좌클릭 시 열림): 최근 보고 + 탭 2개 — 스킬트리(노드 그래프), 청구(아이템 구매).
## 청구 탭은 ShopDB.TABS 서브탭(장비 / 모듈 / 장치)으로 나뉘고, 항목은 행렬(ItemCard)로 놓는다.
## 카드에는 미리보기 + 이름표 + [청구(비용) / 최대] 버튼, 상세 설명은 마우스를 올리면 설명창에 뜬다.
## 무기는 여기서 다루지 않는다 (캠프 제조기의 WeaponCraftMenu). 상태(스탯)는 StatusPopup 으로 뺐다.
## 작업 개시는 메뉴가 아니라 로비 엘리베이터 앞 진입으로 한다.

signal closed
signal reset_requested

const SHOP_COLUMNS := 4
## TODO(기획): 미리보기 이미지/메시가 나오기 전 임시 색 (서브탭별)
const TAB_PREVIEW_COLORS := {
	"equipment": Color(0.3, 0.45, 0.55),
	"module": Color(0.45, 0.4, 0.3),
	"device": Color(0.35, 0.5, 0.35),
}

var _summary: Label
var _xp_label: Label
var _skill_graph: SkillTreeGraph
var _skill_tooltip: SkillTooltip
var _skill_view: SkillTreeView
var _shop_tabs: TabContainer
var _shop_cards := {}   # 아이템 id → ItemCard
var _hover_id := ""
var _close_btn: Button


func _ready() -> void:
	layer = 5
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.55)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	add_child(margin)

	var p := UiKit.panel()
	margin.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)

	v.add_child(UiKit.label("UI_CAMP_TITLE", 26, Color(1, 0.85, 0.3)))
	_summary = UiKit.label("", 15, Color(0.75, 0.9, 1.0))
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_summary)

	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(tabs)

	# 스킬트리: 스크롤 대신 휠/오른쪽 막대로 확대·축소, 확대 상태에서 드래그로 이동 (SkillTreeView).
	# Level 1 이 맨 아래 → 안내 문구도 아래에 두고, 열 때는 최대 축소(트리 전체)로 보여 준다.
	var skill_box := VBoxContainer.new()
	skill_box.name = "UI_CAMP_TAB_SKILLS"
	skill_box.add_theme_constant_override("separation", 8)
	tabs.add_child(skill_box)
	_skill_view = SkillTreeView.new()
	_skill_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	skill_box.add_child(_skill_view)
	_skill_graph = _skill_view.graph
	var guide := UiKit.label("UI_CAMP_SKILL_GUIDE", 14, Color(0.7, 0.7, 0.7))
	guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # 고정폭 글꼴이라 한 줄이면 화면보다 넓다
	skill_box.add_child(guide)
	# 탭 전환 시 노드·카드가 마우스 아래에서 사라지므로 설명창을 닫는다
	tabs.tab_changed.connect(func(_t: int) -> void: _hide_tooltips())

	_shop_tabs = TabContainer.new()
	_shop_tabs.name = "UI_CAMP_TAB_SHOP"
	tabs.add_child(_shop_tabs)
	for tab: String in ShopDB.TABS:
		_shop_tabs.add_child(_build_shop_tab(tab))
	# 서브탭을 다 넣은 뒤 연결 (첫 탭 추가 때도 tab_changed 가 나므로)
	_shop_tabs.tab_changed.connect(func(_t: int) -> void: _hide_tooltips())

	var bottom := HBoxContainer.new()
	v.add_child(bottom)
	_xp_label = UiKit.label("", 16)
	_xp_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(_xp_label)
	bottom.add_child(UiKit.button("UI_CAMP_RESET_SAVE", func() -> void: reset_requested.emit()))
	_close_btn = UiKit.button("UI_CLOSE_ESC", close)
	_close_btn.custom_minimum_size = Vector2(180, 40)
	bottom.add_child(_close_btn)

	# 설명창은 스크롤 영역에 잘리지 않도록 메뉴 맨 위에 둔다 (스킬 노드·청구 카드가 같이 쓴다)
	_skill_tooltip = SkillTooltip.new()
	add_child(_skill_tooltip)
	_skill_graph.setup(_skill_tooltip)

	EventBus.resources_changed.connect(_refresh_if_visible)
	EventBus.progression_changed.connect(_refresh_if_visible)
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


## 메뉴 상단에 표시할 최근 보고(하루 결산 등)
func set_summary(summary_text: String) -> void:
	_summary.text = summary_text


func open() -> void:
	visible = true
	refresh()
	_reset_skill_view()


## 스킬트리 보기 창 (테스트용)
func skill_view() -> SkillTreeView:
	return _skill_view


## 청구 서브탭 이름 목록 (테스트용, 표시 순서)
func shop_tab_titles() -> PackedStringArray:
	var out: PackedStringArray = []
	for i in _shop_tabs.get_tab_count():
		out.append(tr(_shop_tabs.get_tab_title(i)))   # 제목은 키, 화면에는 번역문
	return out


## 청구 카드 (테스트용)
func shop_card(id: String) -> ItemCard:
	return _shop_cards.get(id)


## 설명창 (테스트용)
func tooltip() -> SkillTooltip:
	return _skill_tooltip


func is_open() -> bool:
	return visible


func close() -> void:
	if not visible:
		return
	visible = false
	_hide_tooltips()
	closed.emit()


func refresh() -> void:
	var res_parts: PackedStringArray = []
	for id in Res.ALL:
		res_parts.append("%s %d" % [Res.res_name(id), GameState.get_res(id)])
	_xp_label.text = tr("UI_CAMP_XP") % [GameState.demolition_xp, "  ".join(res_parts)]
	_skill_graph.refresh()
	for id: String in _shop_cards:
		_update_shop_card(id)
	if not _hover_id.is_empty():
		_show_shop_tooltip(_shop_cards[_hover_id])


## 스킬트리 보기를 처음 상태(최대 축소, 트리 전체)로. 보이게 된 뒤 레이아웃이 잡힌 다음 프레임에 맞춘다.
func _reset_skill_view() -> void:
	await get_tree().process_frame
	if not is_instance_valid(_skill_view):
		return
	_skill_view.reset_view()


func _refresh_if_visible() -> void:
	if visible:
		refresh()


func _hide_tooltips() -> void:
	_skill_graph.hide_tooltip()
	_hover_id = ""
	_skill_tooltip.visible = false


# ---------------------------------------------------------------- 청구
## 서브탭 하나: 항목 카드 행렬. 항목이 없으면 안내 문구.
func _build_shop_tab(tab: String) -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = ShopDB.tab_key(tab)   # 탭 제목은 번역 키 (TabContainer 자동 번역)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var ids := ShopDB.items_in_tab(tab)
	if ids.is_empty():
		scroll.add_child(UiKit.label("UI_SHOP_EMPTY", 16, Color(0.6, 0.6, 0.6)))
		return scroll
	var grid := GridContainer.new()
	grid.columns = SHOP_COLUMNS
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)
	for id in ids:
		var card := ItemCard.new(id, false)
		card.set_preview_color(TAB_PREVIEW_COLORS.get(tab, Color(0.3, 0.3, 0.35)))
		card.hovered.connect(_on_shop_card_hovered)
		card.unhovered.connect(_on_shop_card_unhovered)
		grid.add_child(card)
		_shop_cards[id] = card
	return scroll


## 이름표(이름 + 레벨) + [청구(비용) / 최대] 버튼
func _update_shop_card(id: String) -> void:
	var card: ItemCard = _shop_cards[id]
	var item := ShopDB.get_item(id)
	card.set_title("%s\nLv.%d/%d" % [ShopDB.item_name(id), GameState.item_level(id), int(item["max_level"])])
	if GameState.is_item_maxed(id):
		card.set_action(tr("UI_SHOP_MAX"), Callable(), true)
	elif not GameState.is_item_unlocked(id):
		card.set_action(tr("UI_SHOP_REQUIRES") % ShopDB.item_name(ShopDB.required_item(id)), Callable(), true)
	else:
		var cost := GameState.item_next_cost(id)
		card.set_action(tr("UI_SHOP_BUY") % Res.format_cost(cost), func() -> void: _purchase(GameState.buy_item(id)),
			not GameState.can_afford(cost))


func _purchase(ok: bool) -> void:
	EventBus.adjutant_message.emit(AdjutantLines.pick("purchase" if ok else "cannot_afford", GameState.rng))


func _on_shop_card_hovered(card: ItemCard) -> void:
	_hover_id = card.item_id
	_show_shop_tooltip(card)


func _on_shop_card_unhovered(card: ItemCard) -> void:
	if _hover_id == card.item_id:
		_hover_id = ""
		_skill_tooltip.visible = false


func _show_shop_tooltip(card: ItemCard) -> void:
	var id := card.item_id
	var item := ShopDB.get_item(id)
	var lvl := GameState.item_level(id)
	var sub := "%s  ·  Lv.%d/%d" % [ShopDB.tab_name(item["tab"]), lvl, int(item["max_level"])]
	var effects := tr("UI_SHOP_PER_LEVEL") % UiKit.format_mods(item["mods"])
	var cost := ""
	var hint := tr("UI_SHOP_MAX_LEVEL")
	var hint_color := Color(0.5, 1.0, 0.6)
	if not GameState.is_item_maxed(id):
		var next := GameState.item_next_cost(id)
		cost = tr("UI_SHOP_COST") % Res.format_cost(next)
		if not GameState.is_item_unlocked(id):
			hint = tr("UI_SHOP_REQUIRES_FIRST") % ShopDB.item_name(ShopDB.required_item(id))
			hint_color = Color(1.0, 0.5, 0.45)
		elif GameState.can_afford(next):
			hint = tr("UI_SHOP_CLICK_TO_BUY")
		else:
			hint = tr("UI_NOT_ENOUGH_RES")
			hint_color = Color(1.0, 0.5, 0.45)
	_skill_tooltip.show_at(card.get_global_rect(), ShopDB.item_name(id), sub, ShopDB.item_desc(id), effects, cost, hint, hint_color)
