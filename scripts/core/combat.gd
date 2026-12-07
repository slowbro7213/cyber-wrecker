class_name Combat
extends RefCounted
## 타격 1회의 피해 계산. 순수 함수 → 테스트 가능.


## ratio: 드론 등 파생 공격의 피해 비율. force_crit: 약점 적중 시 확정 치명타.
static func roll_hit(stats: StatBlock, rng: RandomNumberGenerator, force_crit := false, ratio := 1.0) -> Dictionary:
	var base_dmg := stats.get_value("damage") * ratio
	var crit := force_crit or rng.randf() < stats.get_value("crit_chance")
	var raw := base_dmg * (stats.get_value("crit_mult") if crit else 1.0)
	var amount := 0
	if base_dmg > 0.0:
		amount = maxi(1, roundi(raw))
	return {"amount": amount, "crit": crit}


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
