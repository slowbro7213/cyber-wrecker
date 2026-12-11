extends GutTest
## 세대 평면(UnitPlanDB: 판상형·타워형), 동 평면(BuildingPlanDB: 계단식 코어 + 2세대), Building 분할 규칙 검증.

const TYPE_IDS := ["flat", "tower_l"]


func test_room_program_per_type() -> void:
	for t in TYPE_IDS:
		assert_eq(UnitPlanDB.rooms_of_type(t, "bedroom").size(), 3, "%s 방 3개" % t)
		assert_eq(UnitPlanDB.rooms_of_type(t, "bathroom").size(), 2, "%s 화장실 2개" % t)
		assert_eq(UnitPlanDB.rooms_of_type(t, "living").size(), 1, "%s 거실" % t)
		assert_eq(UnitPlanDB.rooms_of_type(t, "kitchen").size(), 1, "%s 주방" % t)
		assert_eq(UnitPlanDB.rooms_of_type(t, "evacuation").size(), 1, "%s 화재 대피공간" % t)


func test_master_has_balcony_and_ensuite() -> void:
	for t in TYPE_IDS:
		var types: Array = []
		for r: Dictionary in UnitPlanDB.rooms(t):
			if r.get("attached_to", "") == "master":
				types.append(r["type"])
		assert_has(types, "balcony", "%s 안방 발코니" % t)
		assert_has(types, "bathroom", "%s 안방 욕실" % t)
		assert_eq(UnitPlanDB.get_room(t, "common_bath").get("attached_to", ""), "living", "%s 공용 욕실은 거실에서" % t)
		assert_eq(UnitPlanDB.get_room(t, "kitchen").get("attached_to", ""), "living", "%s 거실~주방" % t)
		assert_eq(UnitPlanDB.get_room(t, "evacuation").get("attached_to", ""), "kitchen", "%s 주방~대피공간" % t)


func test_unit_shapes_and_area() -> void:
	for t in TYPE_IDS:
		var area := UnitPlanDB.floor_area(t)
		assert_between(area, 84.0, 110.0, "%s 도면은 32평형 규모 (전용 84㎡ + 발코니/대피공간): %.1f㎡" % [t, area])
	assert_eq(UnitPlanDB.footprint("flat").size(), 1, "판상형 = 직사각형 1개 (1자)")
	assert_eq(UnitPlanDB.footprint("tower_l").size(), 2, "타워형 = 직사각형 2개 (ㄴ자)")
	assert_lt(UnitPlanDB.floor_area("tower_l"), UnitPlanDB.bounds("tower_l").get_area(), "ㄴ자는 외곽 사각형보다 작음")
	var flat := UnitPlanDB.bounds("flat")
	assert_gt(flat.size.x, flat.size.y, "판상형은 남향(가로)으로 긴 1자")
	var south_rooms := 0
	for r: Dictionary in UnitPlanDB.rooms("flat"):
		if r["type"] in ["bedroom", "living"] and (r["rects"][0] as Rect2).end.y >= flat.end.y - 1.3:
			south_rooms += 1
	assert_eq(south_rooms, 3, "판상형 3베이: 안방·거실·침실2 가 남쪽 면에 접함")


func test_world_plan_is_exaggerated() -> void:
	# 게임용 과장: 도면(32평형) 대비 월드 바닥 면적 약 2배, 천장고 1.25배
	for u in BuildingPlanDB.UNITS:
		var world_area := 0.0
		for r in BuildingPlanDB.unit_footprint(u):
			world_area += r.get_area()
		var ratio := world_area / UnitPlanDB.floor_area(u["type"])
		assert_between(ratio, 1.9, 2.1, "%s 세대 면적 배율 %.2f" % [u["id"], ratio])
	assert_almost_eq(Balance.CEILING_HEIGHT, 2.3 * 1.25, 0.0001, "천장고 2.3m × 1.25")


func test_ceiling_height() -> void:
	assert_almost_eq(Balance.FLOOR_HEIGHT - Balance.SLAB_THICKNESS, Balance.CEILING_HEIGHT, 0.0001, "바닥~천장 = 천장고")
	for piece in Building.wall_layout():
		var capped: bool = piece["top_row"] and piece["kind"] != "interior" and piece["mat"] == "wall"
		if capped:
			# 외벽·코어쪽 벽 맨 윗줄은 슬래브 두께까지 올라가 위층 바닥에 닿는다 (슬래브 옆 틈 막기)
			assert_almost_eq(float(piece["y1"]), Balance.FLOOR_HEIGHT, 0.0001, "%s 위층 바닥까지" % piece["key"])
		else:
			assert_true(piece["y1"] <= Balance.CEILING_HEIGHT + 0.0001, "%s 벽이 천장 위로 나가지 않음" % piece["key"])


func test_rooms_spawn_and_lore_inside_footprint() -> void:
	for t in TYPE_IDS:
		assert_true(UnitPlanDB.is_inside(t, UnitPlanDB.get_type(t)["spawn"]), "%s 스폰 위치가 평면 안" % t)
		for room: Dictionary in UnitPlanDB.rooms(t):
			for r: Rect2 in room["rects"]:
				assert_true(UnitPlanDB.is_inside(t, r.get_center()), "%s/%s 이 평면 안" % [t, room["id"]])
	for e in LoreDB.ENTRIES:
		var unit := BuildingPlanDB.get_unit(e.get("unit", ""))
		assert_false(unit.is_empty(), "기록물 %s 의 세대 id 유효" % e["id"])
		if not unit.is_empty():
			assert_true(UnitPlanDB.is_inside(unit["type"], e["pos"]), "기록물 %s 이 세대 평면 안" % e["id"])


func test_walls_axis_aligned_and_openings_fit() -> void:
	var bad: Array = []
	for t in TYPE_IDS:
		bad.append_array(_check_walls(t, UnitPlanDB.walls(t)))
	for u in BuildingPlanDB.UNITS:
		bad.append_array(_check_walls("건물좌표 " + u["id"], BuildingPlanDB.unit_walls(u)))
	assert_eq(bad, [], "벽/개구부 데이터 유효 (반전 배치 후에도)")


func test_solid_wall_layers_span_the_full_height() -> void:
	for piece: Dictionary in Building.wall_layout():
		if piece["span"] == "solid":
			assert_eq(piece["y0"], 0.0, piece["key"])
			assert_true(piece["top_row"], piece["key"])


func test_fracture_cell_counts_follow_the_layout() -> void:
	for piece: Dictionary in Building.wall_layout():
		var count := 0
		if piece["mat"] == "wall":
			count = 16 if piece["span"] == "solid" else 4
		assert_eq(int(piece.get("cells", 0)), count, piece["key"])
	for piece: Dictionary in Building.ceiling_layout():
		assert_eq(int(piece.get("cells", 0)), 16, piece["key"])


func test_piece_ids_unique_and_sizes_bounded() -> void:
	var keys := {}
	var dup := 0
	for p in Building.ceiling_layout():
		var r: Rect2 = p["rect"]
		assert_true(r.size.x <= Balance.CEILING_TILE_MAX + 0.001 and r.size.y <= Balance.CEILING_TILE_MAX + 0.001)
		dup += 1 if keys.has(p["key"]) else 0
		keys[p["key"]] = true
	for p in Building.wall_layout():
		assert_true(p["len"] <= Balance.WALL_SEG_MAX + 0.001)
		dup += 1 if keys.has(p["key"]) else 0
		keys[p["key"]] = true
	assert_eq(dup, 0, "조각 id 중복 없음")
	gut.p("층당 조각 수: %d (2세대)" % keys.size())


# ---------------------------------------------------------------- 동 평면 (계단식)
func test_two_units_flat_and_tower() -> void:
	assert_eq(BuildingPlanDB.UNITS.size(), 2, "한 층에 2세대")
	var types := BuildingPlanDB.UNITS.map(func(u: Dictionary) -> String: return u["type"])
	assert_has(types, "flat", "한 집은 판상형")
	assert_has(types, "tower_l", "한 집은 타워형 ㄴ자")


func test_units_and_core_do_not_overlap() -> void:
	var zones: Array[Rect2] = []
	zones.append_array(BuildingPlanDB.hall())
	zones.append(BuildingPlanDB.shaft())
	zones.append(BuildingPlanDB.stair())
	zones.append_array(BuildingPlanDB.footprint())
	var overlaps := []
	for i in zones.size():
		for j in range(i + 1, zones.size()):
			var a := zones[i].grow(-0.01)
			if a.intersects(zones[j].grow(-0.01)):
				overlaps.append("%s ∩ %s" % [zones[i], zones[j]])
	assert_eq(overlaps, [], "세대·홀·승강기·계단실이 겹치지 않음")


func test_unit_front_doors_open_onto_core_hall() -> void:
	# 계단과 엘리베이터를 가운데 두고 양옆 두 집의 현관문이 계단홀로 난다
	var hall_center_x := BuildingPlanDB.hall()[0].get_center().x
	for u in BuildingPlanDB.UNITS:
		var found := false
		var entry := UnitPlanDB.get_room(u["type"], "entry")
		for w: Dictionary in BuildingPlanDB.unit_walls(u):
			var a: Vector2 = w["a"]
			if not is_equal_approx(a.x, (w["b"] as Vector2).x):
				continue
			for o: Dictionary in w["openings"]:
				if o["type"] != "door":
					continue
				var door := Vector2(a.x, o["at"])
				var toward := signf(hall_center_x - a.x)
				var hall_side := door + Vector2(0.3 * toward, 0)
				var unit_side := door - Vector2(0.3 * toward, 0)
				if BuildingPlanDB.is_in_hall(hall_side) and BuildingPlanDB.unit_at(unit_side) == u["id"]:
					var local := _to_local(u, unit_side)
					found = (entry["rects"][0] as Rect2).has_point(local)
		assert_true(found, "%s 세대 현관문이 계단홀 ↔ 현관으로 연결" % u["id"])
	var spawn := BuildingPlanDB.hall_spawn()
	assert_true(BuildingPlanDB.is_in_hall(spawn), "작업층 도착 지점은 계단홀")


func test_stair_flights_climb_one_floor_walkable() -> void:
	var fls := BuildingCore.flights()
	assert_eq(fls.size(), 2, "반 층마다 꺾이는 2단 계단")
	assert_almost_eq(float(fls[0][4]), 0.0, 0.001, "층 바닥에서 시작")
	assert_almost_eq(float(fls[-1][5]), Balance.FLOOR_HEIGHT, 0.001, "다음 층 바닥에서 끝")
	assert_almost_eq(float(fls[0][5]), float(fls[1][4]), 0.001, "중간 참 높이에서 이어짐")
	assert_almost_eq(float(fls[0][3]), float(fls[1][2]), 0.001, "중간 참 경계에서 꺾임")
	for fl: Array in fls:
		var slope := rad_to_deg(atan2(float(fl[5]) - float(fl[4]), absf(float(fl[3]) - float(fl[2]))))
		assert_lt(slope, 40.0, "경사로 %.1f° — 플레이어가 오를 수 있음 (floor_max_angle 45°)" % slope)
		assert_gt(float(fl[1]) - float(fl[0]), 1.2, "계단 폭")


func test_outline_is_closed_and_faces_outward() -> void:
	# 플레이어 이탈 차단용 외곽선: 닫힌 다각형이고, 법선 바깥은 건물 밖·안쪽은 건물 안
	var segs := BuildingPlanDB.outline()
	assert_gt(segs.size(), 4, "ㄴ자·코어가 섞인 외곽 (직사각형보다 꺾임이 많음)")
	var ends := {}
	var bad := []
	for seg: Dictionary in segs:
		for k in ["a", "b"]:
			var key := str((seg[k] as Vector2).snapped(Vector2(0.001, 0.001)))
			ends[key] = int(ends.get(key, 0)) + 1
		var m: Vector2 = ((seg["a"] as Vector2) + (seg["b"] as Vector2)) * 0.5
		var n: Vector2 = seg["out"]
		if BuildingPlanDB.is_inside_building(m + n * 0.05) or not BuildingPlanDB.is_inside_building(m - n * 0.05):
			bad.append(seg)
	assert_eq(bad, [], "법선 방향 = 바깥")
	assert_true(ends.values().all(func(c: int) -> bool: return c == 2), "모든 꼭짓점이 두 선분에 이어짐 (닫힘)")


func test_opening_hp() -> void:
	assert_eq(Balance.piece_hp("door"), 15, "문은 HP 15")
	assert_eq(Balance.stage_hps("window"), [1, 5] as Array[int], "창은 유리 1 → 틀 5")


# ---------------------------------------------------------------- 세이브 마이그레이션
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
	assert_true(GameState.destroyed_ids.is_empty(), "1세대/층 평면의 파괴 기록 폐기 (v4)")
	GameState.reset_new_game()


func test_v3_save_keeps_floor_drops_single_unit_ids() -> void:
	var d := GameState.to_dict()
	d["version"] = 3
	d["current_floor"] = 30
	d["destroyed_ids"] = ["f30_w_0_0_0", "f30_c_0_1_1"]
	GameState.from_dict(d)
	assert_eq(GameState.current_floor, 30, "층 진행 유지")
	assert_true(GameState.destroyed_ids.is_empty(), "옛 조각 id(세대 없음) 폐기 → 그 층을 온전한 2세대로 다시 시작")
	GameState.reset_new_game()


func test_v4_save_marks_all_layers_of_broken_pieces() -> void:
	var d := GameState.to_dict()
	d["version"] = 4
	d["current_floor"] = 30
	d["destroyed_ids"] = ["f30_A_w_0_0_0", "f30_A_w_0_0_1", "f30_B_c_0_1_1"]
	GameState.from_dict(d)
	assert_eq(GameState.current_floor, 30, "층 진행 유지")
	for layer in Balance.CEILING_LAYERS:
		assert_true(GameState.destroyed_ids.has("f30_A_w_0_0_0_%d" % layer), "부서진 벽 자리의 겹 %d" % layer)
		assert_true(GameState.destroyed_ids.has("f30_B_c_0_1_1_%d" % layer), "부서진 천장 자리의 겹 %d" % layer)
	GameState.reset_new_game()


func test_current_save_keeps_piece_ids() -> void:
	var d := GameState.to_dict()
	d["current_floor"] = 30
	d["destroyed_ids"] = ["f30_A_w_0_0_0_2", "f30_B_c_0_1_1_0"]
	GameState.from_dict(d)
	assert_eq(GameState.destroyed_ids.size(), 2, "현재 버전 세이브는 파괴 기록 유지")
	GameState.reset_new_game()


# ---------------------------------------------------------------- helpers
func _check_walls(label: String, walls: Array) -> Array:
	var bad: Array = []
	for i in walls.size():
		var w: Dictionary = walls[i]
		var a: Vector2 = w["a"]
		var b: Vector2 = w["b"]
		var on_x := is_equal_approx(a.y, b.y)
		if not on_x and not is_equal_approx(a.x, b.x):
			bad.append("%s wall %d 대각선" % [label, i])
			continue
		var s0 := a.x if on_x else a.y
		var s1 := b.x if on_x else b.y
		if s1 <= s0:
			bad.append("%s wall %d a<b 아님" % [label, i])
		for o in w["openings"]:
			if o["at"] - o["w"] * 0.5 < s0 - 0.001 or o["at"] + o["w"] * 0.5 > s1 + 0.001:
				bad.append("%s wall %d 개구부 %.2f 범위 밖" % [label, i, o["at"]])
	return bad


## 건물 좌표 → 세대 로컬 (to_world 의 역변환)
func _to_local(unit: Dictionary, p: Vector2) -> Vector2:
	var q := p / Balance.PLAN_SCALE - (unit["offset"] as Vector2)
	return Vector2(-q.x, q.y) if unit["mirror_x"] else q
