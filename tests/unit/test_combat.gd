extends GutTest
## Combat: 피해 판정과 드랍.

var _rng: RandomNumberGenerator


func before_each() -> void:
	_rng = RandomNumberGenerator.new()
	_rng.seed = 1


func test_zero_damage_deals_nothing() -> void:
	var s := StatBlock.new()
	assert_eq(int(Combat.roll_hit(s, _rng)["amount"]), 0, "피해량 0이면 0 피해")


func test_weak_spot_is_guaranteed_crit() -> void:
	var s := _stats_with_damage(5)
	var hit := Combat.roll_hit(s, _rng, true)
	assert_true(hit["crit"], "약점 = 확정 치명타")
	assert_eq(int(hit["amount"]), 10, "5 × 치명타 배수 2.0")


func test_derived_hit_minimum_one() -> void:
	var s := _stats_with_damage(5)
	assert_eq(int(Combat.roll_hit(s, _rng, false, 0.01)["amount"]), 1, "파생 공격 최소 1 피해")


func test_drops_respect_harvest_list() -> void:
	var drops := Combat.roll_drops("wall", ["aggregate"], 1.0, _rng)
	assert_has(drops, "aggregate")
	assert_does_not_have(drops, "rebar", "채취 불가 자원은 드랍 안 됨")


func test_weak_spot_chance_default_and_roll() -> void:
	var s := StatBlock.new()
	assert_almost_eq(s.get_value("weak_spot_chance"), 0.05, 0.0001, "약점 발생 기본 확률 5%")
	var n := 0
	for i in 2000:
		if Combat.roll_weak_spot(s, _rng):
			n += 1
	assert_between(n, 60, 140, "2000회 중 약 5%% (%d회)" % n)
	s.add_modifiers({"add": {"weak_spot_chance": -1.0}})
	s.recompute()
	assert_false(Combat.roll_weak_spot(s, _rng), "확률 0 이면 생기지 않음 (하한 0)")
	s.add_modifiers({"add": {"weak_spot_chance": 2.0}})
	s.recompute()
	assert_true(Combat.roll_weak_spot(s, _rng), "확률 1 이상이면 항상 생김")


func _stats_with_damage(amount: int) -> StatBlock:
	var s := StatBlock.new()
	s.add_modifiers({"add": {"damage": amount}})
	s.recompute()
	return s
