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


## 약점이 없는 조각을 직접 때렸을 때 약점이 생기는지.
static func roll_weak_spot(stats: StatBlock, rng: RandomNumberGenerator) -> bool:
	return rng.randf() < stats.get_value("weak_spot_chance")


## 드랍 테이블 굴림. harvest 에 없는 자원은 제외. 반환: {res_id: amount}
static func roll_drops(material_id: String, harvest: Array, yield_mult: float, rng: RandomNumberGenerator) -> Dictionary:
	var out := {}
	var table: Array = Balance.DROP_TABLES.get(material_id, [])
	for entry in table:
		var res_id: String = entry["res"]
		if not harvest.has(res_id):
			continue
		if rng.randf() >= float(entry["chance"]):
			continue
		var base_amount := rng.randi_range(int(entry["min"]), int(entry["max"]))
		var scaled := base_amount * yield_mult
		var amount := int(floor(scaled))
		if rng.randf() < scaled - amount: # 소수점 부분은 확률로
			amount += 1
		if amount > 0:
			out[res_id] = int(out.get(res_id, 0)) + amount
	return out
