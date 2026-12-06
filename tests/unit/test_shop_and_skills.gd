extends GutTest
## GameState 구매 규칙: 무기, 부관 청구 아이템, 스킬트리 층 개방.


func before_each() -> void:
	GameState.reset_new_game()


func test_weapon_purchase() -> void:
	assert_false(GameState.buy_weapon("morningstar"), "자원 부족 시 무기 구매 실패")
	GameState.add_resource(Res.AGGREGATE, 1000)
	assert_true(GameState.buy_weapon("morningstar"), "무기 구매 성공")
	assert_eq(GameState.equipped_weapon, "morningstar", "구매 시 자동 장착")
	assert_almost_eq(GameState.stat("damage"), 4.0, 0.0001, "모닝스타 피해량 4 (기본 0 + 4)")
	assert_eq(GameState.get_res(Res.AGGREGATE), 850, "비용 차감")


func test_item_level_up_raises_cost() -> void:
	GameState.add_resource(Res.AGGREGATE, 1000)
	assert_true(GameState.buy_item("weapon_reinforce"), "아이템 구매")
	assert_eq(GameState.item_level("weapon_reinforce"), 1, "아이템 레벨업")
	assert_gt(int(GameState.item_next_cost("weapon_reinforce")["aggregate"]),
		int(ShopDB.cost_for("weapon_reinforce", 0)["aggregate"]), "비용 증가")


func test_skill_tiers_unlock_upward() -> void:
	assert_false(GameState.is_tier_unlocked(1), "2F 잠김")
	GameState.add_demolition(5.0)
	assert_false(GameState.buy_skill("overclock"), "잠긴 층 스킬 불가")
	assert_true(GameState.buy_skill("grip"), "1F 스킬 습득")
	assert_true(GameState.is_tier_unlocked(1), "1F 습득 후 2F 개방")
