class_name Combat
extends RefCounted
## 타격 1회의 피해 계산. 순수 함수 → 테스트 가능.


## ratio: 드론 등 파생 공격의 피해 비율. force_crit: 약점 적중 시 확정 치명타.
static func roll_hit(stats: StatBlock, rng: RandomNumberGenerator, force_crit := false, ratio := 1.0) -> Dictionary:
	var crit := force_crit or rng.randf() < stats.get_value("crit_chance")
	return {"amount": hit_amount(stats, ratio, crit), "crit": crit}


## 1타 피해량 (정수). 기본 피해가 0보다 크면 최소 1.
static func hit_amount(stats: StatBlock, ratio := 1.0, crit := false) -> int:
	var base_dmg := stats.get_value("damage") * ratio
	if base_dmg <= 0.0:
		return 0
	return maxi(1, roundi(base_dmg * (stats.get_value("crit_mult") if crit else 1.0)))


## 조각 하나를 때릴 때 빗맞을 확률 (0~1). weak_hit: 약점 적중이면 합산값의 WEAK_SPOT_MISS_MULT 배.
## 절반은 0~1 로 자르기 전 합산값에 적용한다 (합산 150% → 약점 75%). 시뮬레이터(ProgressionSim)도 이 함수를 쓴다.
static func miss_chance(stats: StatBlock, weak_hit := false) -> float:
	var c := stats.get_value("miss_chance")
	if weak_hit:
		c *= Balance.WEAK_SPOT_MISS_MULT
	return clampf(c, 0.0, 1.0)


## 빗맞음 판정. 범위 안의 조각마다 따로 부른다.
static func roll_miss(stats: StatBlock, rng: RandomNumberGenerator, weak_hit := false) -> bool:
	return rng.randf() < miss_chance(stats, weak_hit)


## 일격 판정: 플레이어 타격이 조각에 맞을 때(빗나감 제외) 조각마다 부른다. true 면 피해량과 상관없이 즉시 파괴.
static func roll_execute(stats: StatBlock, rng: RandomNumberGenerator) -> bool:
	var chance := clampf(stats.get_value("execute_chance"), 0.0, 1.0)
	return chance > 0.0 and rng.randf() < chance


## 빗나간 조각 하나에 주는 피해 (기본 피해량 × miss_damage_ratio, 최소 1, 치명타 없음). 비율이 0 이면 0.
static func miss_damage(stats: StatBlock) -> int:
	var ratio := stats.get_value("miss_damage_ratio")
	if ratio <= 0.0:
		return 0
	return hit_amount(stats, ratio)


## 관통 피해 비율: 맞은 겹 뒤 depth 번째 겹(0 = 바로 뒤)에 주는 비율.
## 바로 뒤 겹 = pierce_ratio, 그 뒤 겹 = pierce_ratio × pierce_falloff^depth (falloff 0 이면 바로 뒤 겹만).
## 스킬로 얻은 pierce_ratio 도 같은 규칙이라 감쇠가 있는 장비(브레이커)를 들면 뒤 모든 겹에 적용된다.
static func pierce_ratio(stats: StatBlock, depth: int) -> float:
	var r := maxf(0.0, stats.get_value("pierce_ratio"))
	if depth > 0:
		r *= pow(clampf(stats.get_value("pierce_falloff"), 0.0, 1.0), depth)
	return r


## 관통 피해량 (정수): 앞 겹에 준 피해 × 비율, 최소 1. 피해나 비율이 0 이면 0.
static func pierce_amount(amount: int, ratio: float) -> int:
	if amount <= 0 or ratio <= 0.0:
		return 0
	return maxi(1, roundi(amount * ratio))


## 충격파 관통: 충격파가 맞힌 겹 바로 뒤 한 겹에 주는 피해
static func shockwave_pierce_damage(stats: StatBlock) -> int:
	return pierce_amount(shockwave_damage(stats), stats.get_value("shockwave_pierce_ratio"))


## 드론 타격 1회가 빗맞을 확률 (0~1). 플레이어 miss_chance 와 별개 스탯.
static func drone_miss_chance(stats: StatBlock) -> float:
	return clampf(stats.get_value("drone_miss_chance"), 0.0, 1.0)


static func roll_drone_miss(stats: StatBlock, rng: RandomNumberGenerator) -> bool:
	return rng.randf() < drone_miss_chance(stats)


## 충격파 발동 판정 (치명타가 난 공격에서 호출)
static func roll_shockwave(stats: StatBlock, rng: RandomNumberGenerator) -> bool:
	return rng.randf() < clampf(stats.get_value("shockwave_chance"), 0.0, 1.0)


## 충격파 반지름(m) = 공격 반경 × 배율
static func shockwave_radius(stats: StatBlock) -> float:
	return stats.get_value("attack_radius") * stats.get_value("shockwave_radius_mult")


## 충격파가 조각 하나에 주는 피해 (기본 피해량 × 비율, 최소 1)
static func shockwave_damage(stats: StatBlock) -> int:
	return hit_amount(stats, stats.get_value("shockwave_damage_ratio"))


## 이번 공격의 공격 반경. weak_success = 약점 적중 성공(약점 조준 + 주 타격이 빗맞지 않음)이면 weak_hit_radius_bonus 가산.
static func attack_radius(stats: StatBlock, weak_success: bool) -> float:
	var r := stats.get_value("attack_radius")
	if weak_success:
		r += stats.get_value("weak_hit_radius_bonus")
	return r


## 약점 연쇄가 개방됐는지 (반경과 최대 개수가 모두 있어야 한다)
static func weak_chain_enabled(stats: StatBlock) -> bool:
	return stats.get_value("weak_chain_radius") > 0.0 and int(stats.get_value("weak_chain_count")) >= 1


## 약점 연쇄가 약점 하나에 주는 피해 (기본 피해량 × 비율, 최소 1)
static func weak_chain_damage(stats: StatBlock) -> int:
	return hit_amount(stats, stats.get_value("weak_chain_damage_ratio"))


## 연쇄 대상 고르기: origin 에서 radius 안의 지점 중 가까운 순으로 최대 count 개의 인덱스
static func pick_chain_targets(origin: Vector3, points: Array[Vector3], radius: float, count: int) -> Array[int]:
	var inside: Array[int] = []
	for i in points.size():
		if origin.distance_to(points[i]) <= radius:
			inside.append(i)
	inside.sort_custom(func(a: int, b: int) -> bool:
		return origin.distance_squared_to(points[a]) < origin.distance_squared_to(points[b]))
	return inside.slice(0, maxi(0, count))


## 약점이 없는 조각을 직접 때렸을 때 약점이 생기는지.
static func roll_weak_spot(stats: StatBlock, rng: RandomNumberGenerator) -> bool:
	return rng.randf() < stats.get_value("weak_spot_chance")


## 드랍 테이블 굴림. 반환: {res_id: amount}
## drop_bonus = {res_id: 확률 가산} (drop_bonuses). 확률 규칙은 drop_chance.
## stage: 단계 조각에서 깨진 단계 (Balance.drop_table). 단계가 없는 재질은 무시된다.
static func roll_drops(material_id: String, harvest: Array, yield_mult: float, rng: RandomNumberGenerator,
		drop_bonus: Dictionary = {}, stage := -1) -> Dictionary:
	var out := {}
	var table: Array = Balance.DROP_TABLES.get(material_id, []) if stage < 0 \
		else Balance.drop_table(material_id, stage)
	for entry: Dictionary in table:
		var res_id: String = entry["res"]
		var chance := drop_chance(entry, harvest, drop_bonus)
		if chance <= 0.0 or rng.randf() >= chance:
			continue
		var base_amount := rng.randi_range(int(entry["min"]), int(entry["max"]))
		var scaled := base_amount * yield_mult
		var amount := int(floor(scaled))
		if rng.randf() < scaled - amount: # 소수점 부분은 확률로
			amount += 1
		if amount > 0:
			out[res_id] = int(out.get(res_id, 0)) + amount
	return out


## 드랍 표 항목 하나의 실제 드랍 확률 (게임·시뮬레이터 공용).
## 채취 가능한 자원 = 표 확률 + 가산, 채취 불가 자원 = 0 + 가산. 0~1 로 자른다.
static func drop_chance(entry: Dictionary, harvest: Array, drop_bonus: Dictionary = {}) -> float:
	var res_id: String = entry["res"]
	var base: float = float(entry["chance"]) if harvest.has(res_id) else 0.0
	return clampf(base + float(drop_bonus.get(res_id, 0.0)), 0.0, 1.0)


## 스탯의 자원별 드랍 확률 가산 {res_id: 가산} (0 인 자원은 뺀다).
## extra: 마지막 타격 출처가 주는 추가 가산 (예: 커터 드론 → cutter_drop_bonus). 같은 자원이면 더한다.
static func drop_bonuses(stats: StatBlock, extra: Dictionary = {}) -> Dictionary:
	var out := {}
	for res_id: String in Balance.DROP_CHANCE_STATS:
		var v := stats.get_value(Balance.DROP_CHANCE_STATS[res_id])
		if v > 0.0:
			out[res_id] = v
	for res_id: String in extra:
		var add := float(extra[res_id])
		if add > 0.0:
			out[res_id] = float(out.get(res_id, 0.0)) + add
	return out


## 행운 판정: 타격으로 부서진 조각 하나마다 부른다. 반환 = 그 조각의 습득 자원 배율 (행운이면 luck_yield_mult, 아니면 1).
static func roll_luck(stats: StatBlock, rng: RandomNumberGenerator) -> float:
	var chance := clampf(stats.get_value("luck_chance"), 0.0, 1.0)
	if chance <= 0.0 or rng.randf() >= chance:
		return 1.0
	return stats.get_value("luck_yield_mult")


## 행운을 평균한 습득 자원 배율 (시뮬레이터용): 1 + 확률 × (배율 - 1)
static func expected_luck_mult(stats: StatBlock) -> float:
	var chance := clampf(stats.get_value("luck_chance"), 0.0, 1.0)
	return 1.0 + chance * (stats.get_value("luck_yield_mult") - 1.0)


## 커터 드론의 타격으로 부서진 조각에 붙는 추가 드랍 가산
static func cutter_drop_bonus(stats: StatBlock) -> Dictionary:
	var v := stats.get_value("cutter_drone_rebar_bonus")
	return {"rebar": v} if v > 0.0 else {}
