extends GutTest
## 영감 카드: 임계치 증가와 3장 제시.


func test_thresholds_strictly_increase() -> void:
	var prev := 0.0
	for i in 10:
		var t := Balance.card_threshold(i)
		assert_gt(t, prev, "임계치 %d 단조 증가" % i)
		prev = t


func test_offer_three_distinct_cards() -> void:
	var offer := CardDB.roll_offer(GameState.rng, 3)
	assert_eq(offer.size(), 3)
	assert_ne(offer[0], offer[1])
	assert_ne(offer[1], offer[2])
	assert_ne(offer[0], offer[2])
