extends Node
## 게임의 모든 영속 상태 + 규칙(구매/소모/진행). 저장/로드 담당.
## 월드(씬)는 이 상태를 읽어 구성되고, 변경은 반드시 이 API를 통한다.

const DEFAULT_SAVE_PATH := "user://save.json"
const SAVE_VERSION := 6  # 이력은 DESIGN.md §5. v6: 전고 벽과 새 셀 배치.
## v4 조각 하나 → v5 겹 조각 id 로 옮길 때 붙일 겹 번호 수 (가장 많은 겹 수. 없는 겹 id 는 무시된다)
const V4_LAYER_SUFFIXES := 3
const LEGACY_FLOOR_COUNT := 6  # v2 이하 세이브의 층수

var save_path := DEFAULT_SAVE_PATH  # 테스트에서 교체 가능

# ---------------------------------------------------------------- 영속 상태
## 플레이어 ID (PlayerId 형식). 새 게임 시작 때 한 번 만들고 그 판 동안 바뀌지 않는다. 읽기는 player_id().
var _player_id := ""
var day := 0
var resources := {}
var demolition_total := 0.0   # 누적 철거량 (영감 카드 임계치 판정)
var demolition_xp := 0.0      # 소모 가능한 철거 경험치 (스킬트리)
var cards_taken: Array[String] = []
var cards_claimed := 0
var skills: Array[String] = []
var owned_weapons: Array[String] = []
var equipped_weapon := WeaponDB.DEFAULT_WEAPON
var item_levels := {}
var current_floor := Balance.FLOOR_COUNT - 1  # 현재 철거 중인 층 (0 = 1층, -1 = 완료)
var destroyed_ids := {}                       # 현재 층에서 파괴된 조각 id
var _fracture_states: Dictionary = {}
var lore_read: Array[String] = []
var hints_seen: Array[String] = []          # 한 번 보여 준 HUD 힌트 id (HintDB)
var building_done := false
## 현재 층을 100% 철거했고 플레이어가 아직 아래층으로 내려가지 않음 (계단·엘리베이터로 직접 내려간다)
var floor_clear_pending := false

# ---------------------------------------------------------------- 런타임 상태
var energy := 0.0
var stats := StatBlock.new()
var day_stats := {}
var reroll_count := 0
## 오버클럭 지속 중 (OverclockController 가 켜고 끈다, 저장하지 않음)
var overclock_active := false
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	reset_new_game()
	load_game()


func reset_new_game() -> void:
	_player_id = PlayerId.generate(rng)
	day = 0
	resources = {}
	for id in Res.ALL:
		resources[id] = 0
	demolition_total = 0.0
	demolition_xp = 0.0
	cards_taken = []
	cards_claimed = 0
	skills = []
	owned_weapons = [WeaponDB.DEFAULT_WEAPON]
	equipped_weapon = WeaponDB.DEFAULT_WEAPON
	item_levels = {}
	current_floor = Balance.FLOOR_COUNT - 1
	destroyed_ids = {}
	_fracture_states = {}
	lore_read = []
	hints_seen = []
	building_done = false
	floor_clear_pending = false
	reroll_count = 0
	overclock_active = false
	_reset_day_stats()
	recalc_stats()
	energy = stat("energy_max")


## 이 판의 플레이어 ID. 바꾸는 API는 없다 (새 게임에서만 새로 만든다).
func player_id() -> String:
	return _player_id


# ================================================================ 스탯
func recalc_stats() -> void:
	stats.clear_modifiers()
	stats.add_modifiers(WeaponDB.get_weapon(equipped_weapon)["mods"])
	for id in skills:
		stats.add_modifiers(SkillTreeDB.get_node_def(id).get("mods", {}))
	for id in cards_taken:
		stats.add_modifiers(CardDB.get_card(id).get("mods", {}))
	for id in item_levels:
		stats.add_modifiers(ShopDB.get_item(id).get("mods", {}), int(item_levels[id]))
	stats.recompute()
	if overclock_active:
		stats.add_modifiers(Overclock.active_mods(stats))
		stats.recompute()
	energy = minf(energy, stat("energy_max"))
	EventBus.stats_changed.emit()
	EventBus.energy_changed.emit(energy, stat("energy_max"))


## 오버클럭 켜기/끄기 → 스탯 재계산
func set_overclock_active(active: bool) -> void:
	if overclock_active == active:
		return
	overclock_active = active
	recalc_stats()


func stat(key: String) -> float:
	return stats.get_value(key)


# ================================================================ 자원
func get_res(id: String) -> int:
	return int(resources.get(id, 0))


func add_resource(id: String, amount: int) -> void:
	resources[id] = get_res(id) + amount
	var gained: Dictionary = day_stats["resources"]
	gained[id] = int(gained.get(id, 0)) + amount
	EventBus.resources_changed.emit()


func can_afford(cost: Dictionary) -> bool:
	for id in cost:
		if get_res(id) < int(cost[id]):
			return false
	return true


func spend(cost: Dictionary) -> bool:
	if not can_afford(cost):
		return false
	for id in cost:
		resources[id] = get_res(id) - int(cost[id])
	EventBus.resources_changed.emit()
	return true


# ================================================================ 에너지
func refill_energy() -> void:
	energy = stat("energy_max")
	EventBus.energy_changed.emit(energy, stat("energy_max"))


## 에너지 소모. 0 도달 시 energy_depleted 발신.
func consume_energy(amount: float) -> void:
	if energy <= 0.0 or amount <= 0.0:
		return
	energy = maxf(0.0, energy - amount)
	EventBus.energy_changed.emit(energy, stat("energy_max"))
	if energy <= 0.0:
		EventBus.energy_depleted.emit()


# ================================================================ 철거량 / 영감 카드
func add_demolition(amount: float) -> void:
	demolition_total += amount
	demolition_xp += amount
	day_stats["demolition"] = float(day_stats["demolition"]) + amount
	day_stats["xp"] = float(day_stats["xp"]) + amount
	EventBus.demolition_changed.emit(demolition_total, demolition_xp)
	if pending_card_offers() > 0:
		EventBus.card_offer_requested.emit()


## 철거 경험치만 더한다 (누적 철거량·영감 카드·하루 결산에는 넣지 않음). 개발자 도구용.
func grant_xp(amount: float) -> void:
	demolition_xp += amount
	EventBus.demolition_changed.emit(demolition_total, demolition_xp)


func pending_card_offers() -> int:
	var n := 0
	while demolition_total >= Balance.card_threshold(cards_claimed + n):
		n += 1
	return n


func next_card_threshold() -> float:
	return Balance.card_threshold(cards_claimed)


func roll_card_offer() -> Array[String]:
	return CardDB.roll_offer(rng, 3)


func current_reroll_cost() -> Dictionary:
	return Balance.reroll_cost(reroll_count)


func try_reroll() -> bool:
	if not spend(current_reroll_cost()):
		return false
	reroll_count += 1
	return true


func take_card(id: String) -> void:
	cards_taken.append(id)
	cards_claimed += 1
	reroll_count = 0
	recalc_stats()
	EventBus.progression_changed.emit()


# ================================================================ 스킬트리
func has_skill(id: String) -> bool:
	return skills.has(id)


## 스킬 개방 여부: 루트이거나 부모 노드를 습득했으면 개방 (SkillTreeDB.is_unlocked)
func is_skill_unlocked(id: String) -> bool:
	return SkillTreeDB.is_unlocked(id, skills)


func can_buy_skill(id: String) -> bool:
	var node := SkillTreeDB.get_node_def(id)
	if node.is_empty() or has_skill(id):
		return false
	if not is_skill_unlocked(id):
		return false
	return demolition_xp >= float(node["cost"])


func buy_skill(id: String) -> bool:
	if not can_buy_skill(id):
		return false
	demolition_xp -= float(SkillTreeDB.get_node_def(id)["cost"])
	skills.append(id)
	recalc_stats()
	EventBus.demolition_changed.emit(demolition_total, demolition_xp)
	EventBus.progression_changed.emit()
	return true


# ================================================================ 무기 / 아이템 (AI 부관 청구)
func owns_weapon(id: String) -> bool:
	return owned_weapons.has(id)


## 스킬로 해금된 기능 (SkillTreeDB.FEATURE_*)
func has_feature(feature: String) -> bool:
	return SkillTreeDB.has_feature(skills, feature)


## 무기 제조 가능 여부: 제조술(무기 제조 해금) 습득 + 미보유 + 자원 충분
func can_craft_weapon(id: String) -> bool:
	if not has_feature(SkillTreeDB.FEATURE_WEAPON_CRAFTING):
		return false
	if owns_weapon(id) or not WeaponDB.WEAPONS.has(id):
		return false
	return can_afford(WeaponDB.get_weapon(id)["cost"])


## 캠프 제조기에서 무기 제조 (자원 소모, 만들면 바로 장착)
func craft_weapon(id: String) -> bool:
	if not can_craft_weapon(id):
		return false
	if not spend(WeaponDB.get_weapon(id)["cost"]):
		return false
	owned_weapons.append(id)
	equip_weapon(id)
	return true


func equip_weapon(id: String) -> void:
	if not owns_weapon(id):
		return
	equipped_weapon = id
	recalc_stats()
	EventBus.progression_changed.emit()


func harvestable() -> Array:
	return WeaponDB.get_weapon(equipped_weapon)["harvest"]


func item_level(id: String) -> int:
	return int(item_levels.get(id, 0))


func item_next_cost(id: String) -> Dictionary:
	return ShopDB.cost_for(id, item_level(id))


func is_item_maxed(id: String) -> bool:
	return item_level(id) >= int(ShopDB.get_item(id).get("max_level", 0))


## 선행 아이템(ShopDB requires)을 갖춰 청구할 수 있는가
func is_item_unlocked(id: String) -> bool:
	return ShopDB.is_unlocked(id, item_levels)


func buy_item(id: String) -> bool:
	if is_item_maxed(id) or not is_item_unlocked(id):
		return false
	if not spend(item_next_cost(id)):
		return false
	item_levels[id] = item_level(id) + 1
	recalc_stats()
	EventBus.progression_changed.emit()
	return true


# ================================================================ 엔딩 축
func automation_ratio() -> float:
	return EndingResolver.automation_ratio(item_levels)


func weapon_ratio() -> float:
	return EndingResolver.weapon_ratio(equipped_weapon, item_levels)


func lore_ratio() -> float:
	return float(lore_read.size()) / maxf(1.0, LoreDB.ENTRIES.size())


func resolve_ending() -> String:
	return EndingResolver.resolve(automation_ratio(), weapon_ratio(), lore_ratio())


# ================================================================ 건물 진행
## 현재 층 조각 파괴 기록 (+ 하루 통계: 조각 수, 재질별 수)
func mark_destroyed(piece_id: String, material_id := "") -> void:
	destroyed_ids[piece_id] = true
	_fracture_states.erase(piece_id)
	day_stats["pieces"] = int(day_stats["pieces"]) + 1
	if not material_id.is_empty():
		var broken: Dictionary = day_stats["broken"]
		broken[material_id] = int(broken.get(material_id, 0)) + 1


## 현재 층에서 부분 파괴된 벽·천장 겹의 상태를 기록한다.
func record_fracture(piece_id: String, state: Dictionary) -> void:
	_fracture_states[piece_id] = state


## 다시 만드는 겹에 적용할 셀 배치와 HP를 반환한다.
func saved_fracture(piece_id: String) -> Dictionary:
	return _fracture_states.get(piece_id, {})


## 현재 층 철거 완료: 아래층으로 내려가기를 기다린다 (advance_floor 는 내려선 뒤에)
func mark_floor_cleared() -> void:
	floor_clear_pending = true


func advance_floor() -> void:
	current_floor -= 1
	floor_clear_pending = false
	destroyed_ids = {}
	_fracture_states = {}
	if current_floor < 0:
		building_done = true
		save_game()
		EventBus.building_demolished.emit()


func mark_lore_read(id: String) -> void:
	if not lore_read.has(id):
		lore_read.append(id)


## 힌트를 본 것으로 기록. 처음 본 것이면 true (호출부는 이때만 힌트를 띄운다).
func mark_hint_seen(id: String) -> bool:
	if hints_seen.has(id):
		return false
	hints_seen.append(id)
	return true


# ================================================================ 하루 흐름
func start_day() -> void:
	day += 1
	_reset_day_stats()
	refill_energy()


func end_day() -> void:
	save_game()


## 하루(라운드) 결과: 결과 팝업에 표시한다. 누적·잔여 값은 지금 시점 기준.
func day_report() -> Dictionary:
	return {
		"day": day,
		"demolition": float(day_stats["demolition"]),
		"demolition_total": demolition_total,
		"xp_gained": float(day_stats["xp"]),
		"xp_total": demolition_xp,
		"pieces": int(day_stats["pieces"]),
		"broken": (day_stats["broken"] as Dictionary).duplicate(),
		"resources": (day_stats["resources"] as Dictionary).duplicate(),
		"resources_total": resources.duplicate(),
	}


func _reset_day_stats() -> void:
	day_stats = {"pieces": 0, "demolition": 0.0, "xp": 0.0, "resources": {}, "broken": {}}


# ================================================================ 저장 / 로드
func to_dict() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"player_id": _player_id,
		"day": day,
		"resources": resources,
		"demolition_total": demolition_total,
		"demolition_xp": demolition_xp,
		"cards_taken": cards_taken,
		"cards_claimed": cards_claimed,
		"skills": skills,
		"owned_weapons": owned_weapons,
		"equipped_weapon": equipped_weapon,
		"item_levels": item_levels,
		"current_floor": current_floor,
		"destroyed_ids": destroyed_ids.keys(),
		"fractures": _fracture_states.duplicate(true),
		"lore_read": lore_read,
		"hints_seen": hints_seen,
		"building_done": building_done,
		"floor_clear_pending": floor_clear_pending,
	}


func from_dict(d: Dictionary) -> void:
	# ID가 없는 옛 세이브나 형식이 깨진 세이브는 지금 한 번 만들고, 다음 저장부터 고정된다
	var saved_id := str(d.get("player_id", ""))
	_player_id = saved_id if PlayerId.is_valid(saved_id) else PlayerId.generate(rng)
	day = int(d.get("day", 0))
	var res_in: Dictionary = d.get("resources", {})
	for id in Res.ALL:
		resources[id] = int(res_in.get(id, 0))
	demolition_total = float(d.get("demolition_total", 0.0))
	demolition_xp = float(d.get("demolition_xp", 0.0))
	cards_taken.assign(d.get("cards_taken", []))
	cards_claimed = int(d.get("cards_claimed", 0))
	skills = SkillTreeDB.migrate_ids(d.get("skills", []))   # 옛 id(grip 등) → 현재 id
	owned_weapons.assign(d.get("owned_weapons", [WeaponDB.DEFAULT_WEAPON]))
	equipped_weapon = str(d.get("equipped_weapon", WeaponDB.DEFAULT_WEAPON))
	item_levels = {}
	var items_in: Dictionary = d.get("item_levels", {})
	for id in items_in:
		var lvl := int(items_in[id])
		var item := ShopDB.get_item(id)
		if not item.is_empty():
			lvl = mini(lvl, int(item["max_level"]))   # 상한이 내려간 아이템은 옛 세이브 레벨을 깎는다
		item_levels[id] = lvl
	var version := int(d.get("version", 1))
	current_floor = int(d.get("current_floor", Balance.FLOOR_COUNT - 1))
	destroyed_ids = {}
	# v1 은 옛 격자 평면의 조각 id → 현재 층을 온전한 상태로 다시 시작 (층 진행은 유지)
	if version >= 2:
		for id in d.get("destroyed_ids", []):
			destroyed_ids[str(id)] = true
	# v2 이하는 6층 건물 → 철거한 층 수를 유지한 채 35층 기준으로 옮기고 조각 id 의 층 번호도 바꾼다
	if version < 3 and current_floor >= 0:
		var old_floor := current_floor
		current_floor = old_floor + Balance.FLOOR_COUNT - LEGACY_FLOOR_COUNT
		var remapped := {}
		for id: String in destroyed_ids:
			remapped[id.replace("f%d_" % old_floor, "f%d_" % current_floor)] = true
		destroyed_ids = remapped
	# v3 이하는 1세대/층 평면의 조각 id → 현재 층을 온전한 상태로 다시 시작 (층 진행은 유지)
	if version < 4:
		destroyed_ids = {}
	# v4 는 겹 구조 이전 → 부서진 자리의 모든 겹을 부서진 것으로 옮긴다 (현재 층 진행 유지)
	if version == 4:
		var layered := {}
		for id: String in destroyed_ids:
			for layer in V4_LAYER_SUFFIXES:
				layered["%s_%d" % [id, layer]] = true
		destroyed_ids = layered
	_fracture_states = d.get("fractures", {}) if version >= 6 else {}
	if version in [4, 5] and not destroyed_ids.is_empty():
		_migrate_solid_walls()
	lore_read.assign(d.get("lore_read", []))
	hints_seen.assign(d.get("hints_seen", []))
	building_done = bool(d.get("building_done", false))
	floor_clear_pending = bool(d.get("floor_clear_pending", false))
	recalc_stats()
	energy = stat("energy_max")


## 옛 상·하부가 모두 없어진 겹만 전고 벽이 완전히 철거된 것으로 이전한다.
func _migrate_solid_walls() -> void:
	for entry: Dictionary in Building.wall_layout():
		if entry["span"] != "solid":
			continue
		var whole := "f%d_%s" % [current_floor, entry["key"]]
		var column := String(entry["stack"]).trim_suffix("_0")
		var upper := "f%d_%s_1_%d" % [current_floor, column, entry["layer"]]
		if not destroyed_ids.has(upper):
			destroyed_ids.erase(whole)
		destroyed_ids.erase(upper)


func save_game() -> void:
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f == null:
		push_error("save failed: %s" % FileAccess.get_open_error())
		return
	f.store_string(JSON.stringify(to_dict(), "\t"))


func load_game() -> bool:
	if not FileAccess.file_exists(save_path):
		return false
	var text := FileAccess.get_file_as_string(save_path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("save file corrupted, starting new game")
		return false
	from_dict(parsed)
	return true


func delete_save() -> void:
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	reset_new_game()
