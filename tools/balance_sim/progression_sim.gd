class_name ProgressionSim
extends RefCounted
## 밸런스 시뮬레이터 — 한 판(캠페인) 진행 모델. 순수 로직, 노드 비의존.
## 실제 게임 규칙(StatBlock, *DB 비용·모디파이어, Balance 임계치, EndingResolver)을 그대로 쓰고,
## "플레이"만 평균값 모델로 근사한다. 여러 시드/플레이어 유형 비교는 SimSuite, 실행은 run_sim.gd.
##
## 하루 모델 (WORKING):
## - 에너지를 다 쓸 때까지 작업. 작업 시간 T = 에너지 / (상시 소모 + 공격 속도 × 공격당 소모 + 드론·로봇개 소모).
## - 그중 profile.work_efficiency 비율만 실제 타격 (이동, 조준, 층 이동 손실, 조준 후 첫 내려치기까지의 지연 Balance.swing_impact_delay).
## - 1타당 함께 맞는 조각 수 = PIECES_PER_HIT (반경별 실측 표, HitCalibrator 로 재측정).
## - 조각 파괴 수 = 총 기대 피해 / 조각 HP. 층의 FLOOR_CLEAR_RATIO 를 넘으면 나머지는 붕괴 (1.0 이면 붕괴 없이 모두 부숴야 한다).
## - 조각 = 겹 하나. 겹 HP·철거량·자원은 겹 수로 나뉘고, 남은 피해는 뒤 겹으로 넘어가므로 피해를 고르게 나누는 근사가 그대로 맞다.
## - 조각 수, 재질 구성비, 기대 드랍, 조각당 철거량은 실제 평면(Building 레이아웃)과 Balance 에서 계산한다.
## 캠프 모델: profile 의 스킬/구매/카드 선택 정책 (SimProfiles 참고).
##
## - 충격파: 공격 1회에 치명타가 하나라도 나면(빗맞음 반영) shockwave_chance 확률로 SHOCKWAVE_PIECES 만큼 조각에 피해.
## - 오버클럭: 켜져 있는 시간 비율(Overclock.uptime, 기대 대기 공격 수 기준)만큼 '지속 중 스탯'으로 작업한다고 보고
##   피해·에너지 소모를 시간 가중 평균한다.
## - 플레이어 타격은 빗맞을 확률(Combat.miss_chance, 약점 아님 기준), 드론은 Combat.drone_miss_chance 만큼 피해가 줄어든다.
## - 일격: 맞은 조각 중 execute_chance 비율이 남은 HP 를 한 번에 잃는다. 남은 HP 는 조각 HP × EXECUTE_REMAINING_HP_RATIO 로 근사.
## - 관통: 맞은 조각(빗맞음 제외)마다 뒤 겹에 Combat.pierce_amount 피해. 뒤 겹 수는 평면의 겹 묶음에서 평균으로 센다
##   (floor_model 의 pierce_behind[d] = 앞 겹 하나당 d 번째 뒤 겹(0 = 바로 뒤)이 있는 비율, 겹마다 한 번씩 앞 겹이 된다고 본다).
##   충격파 관통도 충격파가 맞힌 조각 × pierce_behind[0] 만큼. 일격의 관통은 무시한다.
## - 행운: 조각당 습득 자원에 평균 배율 Combat.expected_luck_mult 를 곱한다.
## - 커터 드론: 피해는 궤도 파쇄 드론과 같고, 부서지는 조각 중 커터 드론 피해 비율만큼 철근 드랍 가산을 받는다고 본다.
## - 철거 완료 보너스: 마지막 층이 아닌 층을 다 부수면 Balance.FLOOR_CLEAR_BONUS 를 바로 받는다 (내려가는 이동 시간은 모른다).
## - 로봇개: 드론처럼 늘 표적이 있다고 보고 ROBOT_DOG_INTERVAL 마다 피해량 × robot_dog_damage_ratio (드론 빗맞음 반영).
## 이 모델이 모르는 것: 약점 치명타(실력)와 약점 적중 시 빗맞을 확률 절반·약점 치명타로 터지는 충격파,
## 약점 계열 스킬(발생 확률, 적중 시 반경, 약점 연쇄), 드론 작업 반경(drone_range, 드론은 늘 표적이 있다고 본다),
## 로봇개 이동 속도·사거리(robot_dog_speed/range, 표적까지 걷는 시간), 층 마지막 잔해를 찾아다니는 시간(남은 잔해 안내·레이더 드론), 이동 속도(move_speed)·공격 사거리(attack_range) (이동·조준 손실은 work_efficiency 고정), 기록물 아이패드 에너지, 카드 리롤, 자원 줍기 실패.
## 출근(로비 → 계단/엘리베이터 → 작업층)은 에너지를 쓰지 않으므로 모델에 없다. 두 세대 사이 이동 손실은 work_efficiency 에 포함된다.
## 무기는 WeaponDB.upgrade_path 순서로만 만든다. 곁가지 무기(side, 예: 매시브 브레이커)는 고르지 않는다.
## 새 시스템이 진행 속도에 영향을 주면 이 모델에 반영해야 시뮬레이션 결과를 믿을 수 있다.

## 공격 반경(m) → 1타당 함께 맞는 조각 수 평균 (벽 조준). HitCalibrator 실측값.
## 평면(BuildingPlanDB/UnitPlanDB)이나 조각 분할 규칙을 바꾸면 `run_sim.gd -- --mode=calibrate` 로 다시 재서 갱신한다.
const PIECES_PER_HIT := [
	[0.3, 2.1], [0.4, 2.6], [0.5, 3.0], [0.75, 4.0], [1.0, 5.2], [1.5, 8.4],
]

## 충격파 반지름(m) → 한 번에 맞는 조각 수 평균 (질의 상한 Balance.SHOCKWAVE_MAX_PIECES). HitCalibrator 실측값.
const SHOCKWAVE_PIECES := [
	[2.0, 13.0], [4.0, 35.1], [6.0, 63.5], [8.0, 93.1], [12.0, 111.4], [16.0, 108.5], [24.0, 108.1],
]

## 일격이 터질 때 조각에 남아 있던 HP 비율 (평균 근사)
const EXECUTE_REMAINING_HP_RATIO := 0.5

## 카드 임계치 기본 파라미터 (Balance 값). params 로 덮어써 후보값을 비교한다.
static var default_params := {
	"card_base": Balance.CARD_THRESHOLD_BASE,
	"card_growth": Balance.CARD_THRESHOLD_GROWTH,
	"card_decay": Balance.CARD_THRESHOLD_GROWTH_DECAY,
	"card_min": Balance.CARD_THRESHOLD_GROWTH_MIN,
}

static var _floor_model := {}

var profile: Dictionary
var params: Dictionary

var day := 0
var current_floor := Balance.FLOOR_COUNT - 1
var floor_broken := 0.0
var done := false
var demolition_total := 0.0
var demolition_xp := 0.0
var resources := {}
var cards_claimed := 0
var weapon := WeaponDB.DEFAULT_WEAPON
var skills: Array[String] = []
var cards: Array[String] = []
var items := {}
var stats := StatBlock.new()
## 오버클럭 지속 중 스탯 (발동 스킬이 없으면 null)
var _oc_stats: StatBlock = null
## 일자별 기록: {day, demolition, total, cards, floor, work_seconds}
var days_log: Array[Dictionary] = []
## 무기 id -> 획득한 날
var weapon_days := {}
var ending := ""

var _rng := RandomNumberGenerator.new()


func _init(seed_value := 1, profile_data: Dictionary = {}, param_overrides: Dictionary = {}) -> void:
	_rng.seed = seed_value
	profile = SimProfiles.get_profile("standard").duplicate()
	profile.merge(profile_data, true)
	params = default_params.duplicate()
	params.merge(param_overrides, true)
	for id in Res.ALL:
		resources[id] = 0.0
	_recalc()


## 건물이 끝나거나 max_days 가 될 때까지 진행
func run(max_days: int) -> ProgressionSim:
	while day < max_days and not done:
		simulate_day()
	return self


func card_threshold(index: int) -> float:
	return Balance.card_threshold_with(index, params["card_base"], params["card_growth"],
		params["card_decay"], params["card_min"])


## 카드를 받은 날 목록 (같은 날 2장이면 두 번 들어간다)
func card_days() -> Array[int]:
	var out: Array[int] = []
	for rec in days_log:
		for i in int(rec["cards"]):
			out.append(int(rec["day"]))
	return out


func simulate_day() -> void:
	day += 1
	var seconds := _work_seconds()
	var gained := _work(seconds)
	var cards_today := 0
	while demolition_total >= card_threshold(cards_claimed):
		cards.append(_pick_card(CardDB.roll_offer(_rng, 3)))
		cards_claimed += 1
		cards_today += 1
	_recalc()
	_camp()
	days_log.append({"day": day, "demolition": gained, "total": demolition_total,
		"cards": cards_today, "floor": current_floor, "work_seconds": seconds})
	if done:
		ending = EndingResolver.resolve(EndingResolver.automation_ratio(items),
			EndingResolver.weapon_ratio(weapon, items), 1.0 if profile["reads_lore"] else 0.0)


static func pieces_per_hit(radius: float) -> float:
	return _lookup(PIECES_PER_HIT, radius)


## 충격파 반지름 → 맞는 조각 수 (표 사이 선형 보간)
static func shockwave_pieces(radius: float) -> float:
	return _lookup(SHOCKWAVE_PIECES, radius)


static func _lookup(t: Array, radius: float) -> float:
	if radius <= t[0][0]:
		return t[0][1]
	for i in range(1, t.size()):
		if radius <= t[i][0]:
			var w: float = (radius - t[i - 1][0]) / (t[i][0] - t[i - 1][0])
			return lerpf(t[i - 1][1], t[i][1], w)
	return t[-1][1]


## 실제 평면에서 계산한 층 모델: 조각(겹) 수, 조각당 평균 철거량·HP, 재질별 조각 수와 몫 합.
## 겹 조각은 HP 가 Balance.layer_hp, 철거량·자원이 1/겹 수 (몫 = share). weights[재질] = 그 재질 조각 몫의 합.
static func floor_model() -> Dictionary:
	if _floor_model.is_empty():
		var mats := {}
		var weights := {}
		var n := 0
		var demo := 0.0
		var hp := 0.0
		var behind: Array[float] = []
		var entries := Building.ceiling_layout()
		entries.append_array(Building.wall_layout())
		for p: Dictionary in entries:
			var m: String = p["mat"]
			var layers := int(p["layers"])
			var share := 1.0 / layers
			n += 1
			mats[m] = int(mats.get(m, 0)) + 1
			weights[m] = float(weights.get(m, 0.0)) + share
			demo += float(Balance.DEMOLITION_PER_PIECE.get(m, 1.0)) * share
			hp += Balance.layer_hp(m, int(p["layer"]), layers)
			# 겹 L개 묶음에서 앞 겹이 될 때 뒤에 남은 겹 수 = L-1, L-2, …, 0
			# → d 번째 뒤 겹이 있는 경우는 L-1-d 번, 이 겹 몫은 (L-1-d) / L
			for d in layers - 1:
				if behind.size() <= d:
					behind.append(0.0)
				behind[d] += (layers - 1.0 - d) / layers
		for d in behind.size():
			behind[d] /= n
		_floor_model = {"pieces": n, "demo_per_piece": demo / n, "hp_per_piece": hp / n, "materials": mats,
			"weights": weights, "pierce_behind": behind}
	return _floor_model


## 조각 1개당 기대 드랍 (자원 id -> 수량). 채취 가능 목록, 획득 배율, 드랍 확률 가산 반영.
static func expected_drops_per_piece(harvest: Array, yield_mult: float, drop_bonus: Dictionary = {}) -> Dictionary:
	var fm := floor_model()
	var out := {}
	for m in fm["weights"]:
		var share := float(fm["weights"][m]) / int(fm["pieces"])   # 조각 1개당 이 재질의 몫
		for e in Balance.DROP_TABLES.get(m, []):
			var chance := Combat.drop_chance(e, harvest, drop_bonus)
			if chance <= 0.0:
				continue
			var avg := chance * (int(e["min"]) + int(e["max"])) * 0.5 * yield_mult
			out[e["res"]] = float(out.get(e["res"], 0.0)) + avg * share
	return out


func _work_seconds() -> float:
	var u := _overclock_uptime()
	var drain := _drain(stats) * (1.0 - u)
	if u > 0.0:
		drain += _drain(_oc_stats) * u
	return stats.get_value("energy_max") / maxf(0.01, drain)


## 작업 1초당 에너지 소모
static func _drain(s: StatBlock) -> float:
	return s.get_value("energy_drain") + s.get_value("attack_speed") * s.get_value("energy_per_attack") \
		+ _drone_total(s) * Balance.DRONE_ENERGY_PER_HIT / Balance.DRONE_INTERVAL \
		+ s.get_value("robot_dog_count") * Balance.ROBOT_DOG_ENERGY_PER_HIT / Balance.ROBOT_DOG_INTERVAL


## 작업 시간 중 오버클럭이 켜져 있는 비율
func _overclock_uptime() -> float:
	if _oc_stats == null:
		return 0.0
	return Overclock.uptime(stats, stats.get_value("attack_speed") * float(profile["work_efficiency"]))


## 작업 1초당 기대 피해 (플레이어 + 충격파 + 드론 + 로봇개)
func _damage_rate(s: StatBlock) -> float:
	var attacks := float(profile["work_efficiency"]) * s.get_value("attack_speed")
	var per_hit := pieces_per_hit(s.get_value("attack_radius"))
	var damage := attacks * per_hit * _expected_hit(s, 1.0) * (1.0 - Combat.miss_chance(s))
	damage += attacks * per_hit * Combat.miss_chance(s) * Combat.miss_damage(s)   # 빗나가도 주는 피해
	# 일격: 맞은 조각 중 execute_chance 만큼은 남은 HP(평균 조각 HP 의 절반으로 근사)를 한 번에 잃는다
	var execute := clampf(s.get_value("execute_chance"), 0.0, 1.0)
	if execute > 0.0:
		damage += attacks * per_hit * (1.0 - Combat.miss_chance(s)) * execute \
			* float(floor_model()["hp_per_piece"]) * EXECUTE_REMAINING_HP_RATIO
	damage += attacks * per_hit * (1.0 - Combat.miss_chance(s)) * _expected_pierce(s)
	damage += attacks * _expected_shockwave(s, per_hit)
	damage += _drone_total(s) * _drone_damage_each(s)
	damage += s.get_value("robot_dog_count") * _robot_dog_damage_each(s)
	return damage


## 로봇개 1마리의 작업 1초당 기대 피해
static func _robot_dog_damage_each(s: StatBlock) -> float:
	return _expected_hit(s, s.get_value("robot_dog_damage_ratio")) * (1.0 - Combat.drone_miss_chance(s)) \
		/ Balance.ROBOT_DOG_INTERVAL


## 배치된 드론 수 (궤도 파쇄 + 커터)
static func _drone_total(s: StatBlock) -> float:
	return s.get_value("drone_count") + s.get_value("cutter_drone_count")


## 드론 1기의 작업 1초당 기대 피해
static func _drone_damage_each(s: StatBlock) -> float:
	return _expected_hit(s, s.get_value("drone_damage_ratio")) * (1.0 - Combat.drone_miss_chance(s)) \
		/ Balance.DRONE_INTERVAL


## 부서지는 조각 중 커터 드론이 마지막 타격을 하는 비율 ≈ 커터 드론 피해 / 전체 피해
func _cutter_share(s: StatBlock) -> float:
	var total := _damage_rate(s)
	if total <= 0.0:
		return 0.0
	return clampf(s.get_value("cutter_drone_count") * _drone_damage_each(s) / total, 0.0, 1.0)


## 하루 작업 → 오늘 얻은 철거량
func _work(seconds: float) -> float:
	var s := stats
	var u := _overclock_uptime()
	var damage := seconds * _damage_rate(s) * (1.0 - u)
	if u > 0.0:
		damage += seconds * _damage_rate(_oc_stats) * u
	var fm := floor_model()
	var broken := damage / float(fm["hp_per_piece"])   # 피해가 조각에 고르게 간다고 보고 재질별 HP 평균을 쓴다
	var per_floor := float(fm["pieces"])
	var clear_at := per_floor * Balance.FLOOR_CLEAR_RATIO
	var harvest: Array = WeaponDB.get_weapon(weapon)["harvest"]
	var yield_mult := s.get_value("resource_yield") * Combat.expected_luck_mult(s)   # 행운은 평균 배율로
	var drops := expected_drops_per_piece(harvest, yield_mult, Combat.drop_bonuses(s))
	var cutter := _cutter_share(s)
	if cutter > 0.0:   # 커터 드론이 부순 몫만 철근 가산 드랍
		var cut_drops := expected_drops_per_piece(harvest, yield_mult,
			Combat.drop_bonuses(s, Combat.cutter_drop_bonus(s)))
		for r in cut_drops:
			drops[r] = float(drops.get(r, 0.0)) * (1.0 - cutter) + float(cut_drops[r]) * cutter
	var gained := 0.0
	while broken > 0.0 and not done:
		var take := minf(broken, clear_at - floor_broken)
		floor_broken += take
		broken -= take
		gained += take * float(fm["demo_per_piece"])
		for r in drops:
			resources[r] = float(resources[r]) + take * float(drops[r])
		if floor_broken >= clear_at - 0.0001:
			gained += (per_floor - clear_at) * float(fm["demo_per_piece"]) * Balance.COLLAPSE_DEMOLITION_RATIO
			if current_floor > 0:   # 아래층으로 내려서면 철거 완료 보너스 (마지막 층은 바로 끝)
				for r: String in Balance.FLOOR_CLEAR_BONUS:
					resources[r] = float(resources.get(r, 0.0)) + float(Balance.FLOOR_CLEAR_BONUS[r])
			current_floor -= 1
			floor_broken = 0.0
			done = current_floor < 0
	demolition_total += gained
	demolition_xp += gained
	return gained


## 공격 1회당 충격파 기대 피해: P(치명타 1개 이상) × 발동 확률 × 맞는 조각 수 × 조각당 피해
static func _expected_shockwave(s: StatBlock, pieces_hit: float) -> float:
	var chance := clampf(s.get_value("shockwave_chance"), 0.0, 1.0)
	if chance <= 0.0:
		return 0.0
	var crit_per_piece := clampf(s.get_value("crit_chance"), 0.0, 1.0) * (1.0 - Combat.miss_chance(s))
	var any_crit := 1.0 - pow(1.0 - crit_per_piece, pieces_hit)
	var per_piece := Combat.shockwave_damage(s) \
		+ _pierce_behind(0) * Combat.shockwave_pierce_damage(s)   # 충격파 관통
	return any_crit * chance * shockwave_pieces(Combat.shockwave_radius(s)) * per_piece


## 맞은 조각 하나당 관통 기대 피해: Σ d 번째 뒤 겹이 있는 비율 × 그 겹 관통 기대 피해
static func _expected_pierce(s: StatBlock) -> float:
	var total := 0.0
	for d in (floor_model()["pierce_behind"] as Array).size():
		total += _pierce_behind(d) * _expected_pierce_hit(s, Combat.pierce_ratio(s, d))
	return total


## 앞 겹 하나당 d 번째 뒤 겹(0 = 바로 뒤)이 있는 비율
static func _pierce_behind(depth: int) -> float:
	var behind: Array = floor_model()["pierce_behind"]
	return float(behind[depth]) if depth < behind.size() else 0.0


## 앞 겹 1타(치명타 확률 반영)를 기준으로 한 관통 1회 기대 피해 (Combat.pierce_amount 반올림 규칙)
static func _expected_pierce_hit(s: StatBlock, ratio: float) -> float:
	if ratio <= 0.0:
		return 0.0
	var cc := clampf(s.get_value("crit_chance"), 0.0, 1.0)
	return Combat.pierce_amount(Combat.hit_amount(s), ratio) * (1.0 - cc) \
		+ Combat.pierce_amount(Combat.hit_amount(s, 1.0, true), ratio) * cc


## 1타당 기대 피해 (Combat.roll_hit 와 같은 반올림 규칙)
static func _expected_hit(s: StatBlock, ratio: float) -> float:
	var base := s.get_value("damage") * ratio
	if base <= 0.0:
		return 0.0
	var normal := maxf(1.0, roundf(base))
	var crit := maxf(1.0, roundf(base * s.get_value("crit_mult")))
	var cc := clampf(s.get_value("crit_chance"), 0.0, 1.0)
	return normal * (1.0 - cc) + crit * cc


func _pick_card(offer: Array[String]) -> String:
	if profile["cards"] == "priority":
		for id in profile["card_order"]:
			if offer.has(id):
				return id
	return offer[0]


# ---------------------------------------------------------------- 캠프 (구매 정책)
func _camp() -> void:
	if profile["skills"] == "cheapest":
		_buy_skills_cheapest()
	match profile["shop"]:
		"cheapest":
			_shop_cheapest()
		"ordered":
			_shop_ordered(false)
		"strict":
			_shop_ordered(true)
	_recalc()


func _buy_skills_cheapest() -> void:
	while true:
		var best := ""
		var best_cost := INF
		for node in SkillTreeDB.all_nodes():
			var c := float(node["cost"])
			if not skills.has(node["id"]) and SkillTreeDB.is_unlocked(node["id"], skills) \
					and c <= demolition_xp and c < best_cost:
				best = node["id"]
				best_cost = c
		if best.is_empty():
			return
		demolition_xp -= best_cost
		skills.append(best)


## 살 수 있는 후보 중 골재 환산 비용이 가장 싼 것부터
func _shop_cheapest() -> void:
	while true:
		var best := ""
		var best_value := INF
		for target in _all_targets():
			var cost := _target_cost(target)
			var v := _cost_value(cost)
			if v < best_value and _can_afford(cost):
				best = target
				best_value = v
		if best.is_empty():
			return
		_buy(best)


## shop_order 순서대로. strict 면 앞 항목을 살 수 없을 때 멈추고 모은다.
func _shop_ordered(strict: bool) -> void:
	var bought := true
	while bought:
		bought = false
		for target: String in profile["shop_order"]:
			if not _target_available(target):
				continue
			if _can_afford(_target_cost(target)):
				_buy(target)
				bought = true
				break
			if strict:
				return


func _all_targets() -> Array:
	var out := ["weapon"] if _target_available("weapon") else []
	for id in ShopDB.ORDER:
		if _target_available(id):
			out.append(id)
	return out


func _target_available(target: String) -> bool:
	if target == "weapon":   # 무기 제조는 제조술(무기 제조 해금) 습득 후
		return not _next_weapon().is_empty() and SkillTreeDB.has_feature(skills, SkillTreeDB.FEATURE_WEAPON_CRAFTING)
	return int(items.get(target, 0)) < int(ShopDB.get_item(target)["max_level"]) and ShopDB.is_unlocked(target, items)


func _target_cost(target: String) -> Dictionary:
	if target == "weapon":
		return WeaponDB.get_weapon(_next_weapon())["cost"]
	return ShopDB.cost_for(target, int(items.get(target, 0)))


func _buy(target: String) -> void:
	var cost := _target_cost(target)
	for r in cost:
		resources[r] = float(resources[r]) - float(cost[r])
	if target == "weapon":
		weapon = _next_weapon()
		weapon_days[weapon] = day
	else:
		items[target] = int(items.get(target, 0)) + 1
	_recalc()


func _can_afford(cost: Dictionary) -> bool:
	for r in cost:
		if float(resources.get(r, 0.0)) < float(cost[r]):
			return false
	return true


static func _cost_value(cost: Dictionary) -> float:
	var v := 0.0
	for r in cost:
		v += float(cost[r]) * float(Res.VALUE.get(r, 1))
	return v


func _next_weapon() -> String:
	var path := WeaponDB.upgrade_path()   # 곁가지 무기(매시브 브레이커 등)는 만들지 않는다
	var i := path.find(weapon)
	return path[i + 1] if i + 1 < path.size() else ""


func _recalc() -> void:
	_apply_mods(stats)
	_oc_stats = null
	if stats.get_value("overclock_chance") > 0.0:
		_oc_stats = StatBlock.new()
		_apply_mods(_oc_stats)
		_oc_stats.add_modifiers(Overclock.active_mods(_oc_stats))
		_oc_stats.recompute()


## 무기·스킬·카드·아이템 모디파이어를 s 에 다시 쌓는다 (GameState.recalc_stats 와 같은 순서)
func _apply_mods(s: StatBlock) -> void:
	s.clear_modifiers()
	s.add_modifiers(WeaponDB.get_weapon(weapon)["mods"])
	for id in skills:
		s.add_modifiers(SkillTreeDB.get_node_def(id).get("mods", {}))
	for id in cards:
		s.add_modifiers(CardDB.get_card(id).get("mods", {}))
	for id in items:
		s.add_modifiers(ShopDB.get_item(id).get("mods", {}), int(items[id]))
	s.recompute()
