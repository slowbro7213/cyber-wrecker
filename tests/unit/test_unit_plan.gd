extends GutTest
## 32평형 평면 데이터(UnitPlanDB)와 Building 분할 규칙 검증.


func test_room_program() -> void:
	assert_eq(UnitPlanDB.rooms_of_type("bedroom").size(), 3, "방 3개")
	assert_eq(UnitPlanDB.rooms_of_type("bathroom").size(), 2, "화장실 2개")
	assert_eq(UnitPlanDB.rooms_of_type("living").size(), 1, "거실")
	assert_eq(UnitPlanDB.rooms_of_type("kitchen").size(), 1, "주방")
	assert_eq(UnitPlanDB.rooms_of_type("evacuation").size(), 1, "화재 대피공간")


func test_master_has_balcony_and_ensuite() -> void:
	var attached := UnitPlanDB.ROOMS.filter(func(r: Dictionary) -> bool:
		return r.get("attached_to", "") == "master")
	var types := attached.map(func(r: Dictionary) -> String: return r["type"])
	assert_has(types, "balcony", "안방 발코니")
	assert_has(types, "bathroom", "안방 욕실")
	assert_eq(UnitPlanDB.get_room("common_bath").get("attached_to", ""), "living", "공용 욕실은 거실에서")
	assert_eq(UnitPlanDB.get_room("kitchen").get("attached_to", ""), "living", "거실~주방")
	assert_eq(UnitPlanDB.get_room("evacuation").get("attached_to", ""), "kitchen", "주방~대피공간")


func test_l_shape_and_area() -> void:
	assert_eq(UnitPlanDB.FOOTPRINT.size(), 2, "ㄴ자 = 직사각형 2개")
	var area := UnitPlanDB.floor_area()
	assert_between(area, 84.0, 110.0, "32평형 규모 (전용 84㎡ + 발코니/대피공간): %.1f㎡" % area)
	var b := UnitPlanDB.bounds()
	assert_lt(area, b.get_area(), "외곽 사각형보다 작음 (ㄴ자)")


func test_ceiling_height() -> void:
	assert_almost_eq(Balance.CEILING_HEIGHT, 2.3, 0.0001)
	assert_almost_eq(Balance.FLOOR_HEIGHT - Balance.SLAB_THICKNESS, 2.3, 0.0001, "바닥~천장 2.3m")
	for piece in Building.wall_layout():
		assert_true(piece["y1"] <= Balance.CEILING_HEIGHT + 0.0001, "벽이 천장 위로 나가지 않음")


func test_rooms_and_spawn_inside_footprint() -> void:
	assert_true(UnitPlanDB.is_inside(UnitPlanDB.SPAWN), "스폰 위치가 평면 안")
	for room in UnitPlanDB.ROOMS:
		for r: Rect2 in room["rects"]:
			assert_true(UnitPlanDB.is_inside(r.get_center()), "%s 이 평면 안" % room["id"])
	for e in LoreDB.ENTRIES:
		assert_true(UnitPlanDB.is_inside(e["pos"]), "기록물 %s 이 평면 안" % e["id"])


func test_walls_axis_aligned_and_openings_fit() -> void:
	var bad: Array = []
	for i in UnitPlanDB.WALLS.size():
		var w: Dictionary = UnitPlanDB.WALLS[i]
		var a: Vector2 = w["a"]
		var b: Vector2 = w["b"]
		var on_x := is_equal_approx(a.y, b.y)
		if not on_x and not is_equal_approx(a.x, b.x):
			bad.append("wall %d 대각선" % i)
			continue
		var s0 := a.x if on_x else a.y
		var s1 := b.x if on_x else b.y
		if s1 <= s0:
			bad.append("wall %d a<b 아님" % i)
		for o in w["openings"]:
			if o["at"] - o["w"] * 0.5 < s0 - 0.001 or o["at"] + o["w"] * 0.5 > s1 + 0.001:
				bad.append("wall %d 개구부 %.2f 범위 밖" % [i, o["at"]])
	assert_eq(bad, [], "벽/개구부 데이터 유효")


func test_piece_ids_unique_and_sizes_bounded() -> void:
	var keys := {}
	var dup := 0
	for p in Building.ceiling_layout():
		var r: Rect2 = p["rect"]
		assert_true(r.size.x <= Balance.CEILING_TILE_MAX + 0.001 and r.size.y <= Balance.CEILING_TILE_MAX + 0.001)
		dup += 1 if keys.has("c" + p["key"]) else 0
		keys["c" + p["key"]] = true
	for p in Building.wall_layout():
		assert_true(p["len"] <= Balance.WALL_SEG_MAX + 0.001)
		dup += 1 if keys.has("w" + p["key"]) else 0
		keys["w" + p["key"]] = true
	assert_eq(dup, 0, "조각 id 중복 없음")
	gut.p("층당 조각 수: %d" % keys.size())


func test_v1_save_drops_old_piece_ids() -> void:
	var d := GameState.to_dict()
	d["version"] = 1
	d["destroyed_ids"] = ["f5_w_3_1"]
	d["current_floor"] = 4
	GameState.from_dict(d)
	assert_true(GameState.destroyed_ids.is_empty(), "옛 평면의 파괴 기록 폐기")
	assert_eq(GameState.current_floor, 4 + Balance.FLOOR_COUNT - GameState.LEGACY_FLOOR_COUNT, "철거한 층 수는 유지 (35층 기준으로 이동)")
	GameState.reset_new_game()


func test_v2_save_maps_six_floors_to_thirty_five() -> void:
	var d := GameState.to_dict()
	d["version"] = 2
	d["current_floor"] = 3  # 6층 건물에서 2개 층 철거
	d["destroyed_ids"] = ["f3_w_0_0_0", "f3_c_0_1_1"]
	GameState.from_dict(d)
	assert_eq(GameState.current_floor, Balance.FLOOR_COUNT - 3, "철거한 층 수(2) 유지")
	assert_has(GameState.destroyed_ids, "f%d_w_0_0_0" % (Balance.FLOOR_COUNT - 3), "조각 id 층 번호 변경")
	assert_eq(GameState.destroyed_ids.size(), 2)
	GameState.reset_new_game()
