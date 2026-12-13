extends GutTest


func test_full_height_cells_cover_the_wall_and_cross_its_midline() -> void:
	var half := Vector2(1.4, 1.4375)
	var impact := Vector2(0.2, 0.0)
	var cells := VoronoiCells.split(half, impact, 123, 16)
	assert_eq(cells.size(), 16)
	assert_true(Geometry2D.is_point_in_polygon(impact, cells[0]))
	var area := 0.0
	for cell in cells:
		assert_false(Geometry2D.triangulate_polygon(cell).is_empty())
		for i in cell.size():
			area += cell[i].cross(cell[(i + 1) % cell.size()]) * 0.5
	assert_almost_eq(area, half.x * half.y * 4.0, 0.0001)
	assert_true(Geometry2D.is_point_in_polygon(impact + Vector2(0, 0.01), cells[0]))
	assert_true(Geometry2D.is_point_in_polygon(impact - Vector2(0, 0.01), cells[0]))


func test_v5_solid_wall_migration_requires_both_halves() -> void:
	var original := GameState.to_dict()
	var legacy := original.duplicate(true)
	legacy["version"] = 5
	legacy["current_floor"] = 34
	legacy["destroyed_ids"] = [
		"f34_A_w_0_0_0_0", "f34_A_w_0_0_1_0",
		"f34_A_w_0_0_0_1", "f34_A_w_0_0_1_2", "f34_A_c_0_0_0_0",
	]
	legacy["fractures"] = {"f34_A_c_0_0_0_1": {"origin": [0, 0], "hp": [0, 20]}}
	GameState.from_dict(legacy)
	assert_eq(GameState.destroyed_ids, {"f34_A_w_0_0_0_0": true, "f34_A_c_0_0_0_0": true})
	assert_eq(GameState.saved_fracture("f34_A_c_0_0_0_1"), {})
	GameState.from_dict(original)


func _make_piece(id: String, axis: Vector3, state := {},
		stack: Array[Destructible] = [], index := 0) -> Destructible:
	var piece := Destructible.new()
	var dimensions := Vector3(2, 2, 2) - axis.abs() * 1.9
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var shape := BoxShape3D.new()
	shape.size = dimensions
	piece.setup(id, GameState.current_floor, "wall", dimensions, mesh, shape, null, null, null, null, null)
	piece.set_layer(stack, index, axis, 20, 1.0)
	add_child_autofree(piece)
	piece.enable_fracture(axis, state, 4)
	return piece


func test_wall_cell_hp_and_saved_hole() -> void:
	var piece := _make_piece("wall", Vector3.BACK)
	var hit := Vector3(0.2, 0.2, 0.05)
	piece.take_hit(7, false, hit, true)
	assert_eq(piece.fracture_state()["hp"], [13, 20, 20, 20])
	assert_true(piece.has_solid_at(hit))
	piece.take_hit(13, false, hit, true)
	assert_eq(piece.fracture_state()["hp"], [0, 20, 20, 20])
	assert_false(piece.has_solid_at(hit))
	assert_false(piece.is_broken())
	var state := GameState.to_dict()
	GameState.record_fracture(piece.piece_id, piece.fracture_state())
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(GameState.to_dict()))
	GameState.from_dict(loaded)
	var restored := _make_piece("wall", Vector3.BACK, GameState.saved_fracture("wall"))
	GameState.from_dict(state)
	assert_eq(restored.fracture_state()["hp"], [0, 20, 20, 20])
	assert_false(restored.has_solid_at(hit))
	piece.queue_free()
	await wait_physics_frames(2)
	var space := restored.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(hit + Vector3.BACK, hit + Vector3.FORWARD,
		Layers.DESTRUCTIBLE)
	assert_true(space.intersect_ray(ray).is_empty(), "레이가 저장된 벽 구멍을 통과")
	ray.from = Vector3(-0.9, -0.9, 1.0)
	ray.to = Vector3(-0.9, -0.9, -1.0)
	assert_false(space.intersect_ray(ray).is_empty(), "남은 셀은 계속 충돌")


func test_wall_reports_actual_damage_before_and_on_break() -> void:
	var piece := _make_piece("wall_grit", Vector3.BACK)
	var hit := Vector3(0.2, 0.2, 0.05)
	watch_signals(piece)
	piece.take_hit(7, false, hit, true, false, false, {}, 0)
	var first: Array = get_signal_parameters(piece, "cell_damaged")
	assert_eq(first[1], hit)
	assert_eq(first[2], Vector3.BACK)
	assert_eq(first[3], 7)
	assert_eq(first[5], false)
	assert_signal_not_emitted(piece, "cell_broken")
	piece.take_hit(19, true, hit, true, false, false, {}, 0)
	var last: Array = get_signal_parameters(piece, "cell_damaged")
	assert_eq(last[3], 13)
	assert_eq(last[5], true)
	assert_signal_emit_count(piece, "cell_damaged", 2)
	assert_signal_emit_count(piece, "cell_broken", 1)
	assert_eq(ConcreteGrit.grains_for_damage(0), 0)
	assert_lt(ConcreteGrit.grains_for_damage(7), ConcreteGrit.grains_for_damage(13))
	assert_eq(ConcreteGrit.grains_for_damage(999), ConcreteGrit.MAX_GRAINS_PER_CELL)
	assert_eq(ConcreteGrit.grains_for_damage(0, true), 0)
	assert_eq(ConcreteGrit.grains_for_damage(1, true), 42)
	assert_gt(ConcreteGrit.grains_for_damage(1, true), ConcreteGrit.grains_for_damage(7))


func test_grit_budget_reaches_all_cells_across_ticks() -> void:
	assert_eq(ConcreteGrit.batch_counts([18, 42]), [18, 42])
	var same_tick := ConcreteGrit.batch_counts([120, 120, 42, 18])
	assert_gt(same_tick[0], same_tick[2])
	assert_gt(same_tick[2], same_tick[3])
	assert_gte(same_tick[3], ConcreteGrit.MIN_GRAINS_PER_SPILL)
	var requested: Array[int] = []
	requested.resize(55)
	requested.fill(42)
	var first := ConcreteGrit.batch_counts(requested)
	var next := ConcreteGrit.batch_counts(requested.slice(first.size()))
	assert_eq(first.size() + next.size(), 55)
	assert_eq(first.size(), 28)
	assert_gte(first.min(), ConcreteGrit.MIN_GRAINS_PER_SPILL)
	assert_lte(int(next.max()) - int(first.min()), 2)
	assert_lte(int(next.max()) - int(next.min()), 1)
	assert_gt(next.min(), ConcreteGrit.MIN_GRAINS_PER_SPILL)


func test_airborne_dust_scales_with_cell_damage_and_keeps_a_puff_under_load() -> void:
	assert_eq(ConcreteDust.puffs_for_damage(0, 30), 0)
	assert_eq(ConcreteDust.puffs_for_damage(1, 18), 3)
	assert_eq(ConcreteDust.puffs_for_damage(18, 69), 8)
	assert_eq(ConcreteDust.puffs_for_damage(30, 96), ConcreteDust.MAX_PUFFS_PER_HIT)
	assert_gt(ConcreteDust.puffs_for_damage(30, ConcreteGrit.MIN_GRAINS_PER_SPILL), 0)


func test_crack_centers_survive_repeat_hits_and_save_round_trip() -> void:
	var piece := _make_piece("wall", Vector3.BACK)
	var first := Vector3(-0.25, 0.125, 0.05)
	var second := Vector3(0.5, -0.25, 0.05)
	piece.take_hit(3, false, first, true, false, false, {}, 0)
	piece.take_hit(4, false, second, false, false, false, {}, 1)
	piece.take_hit(5, false, Vector3(0.625, 0.25, 0.05), false, false, false, {}, 1)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(piece.fracture_state()))
	var restored := _make_piece("wall", Vector3.BACK, saved)
	var centers: Array = restored.fracture_state()["crack_centers"]
	assert_eq(centers[0], [first.x, first.y])
	assert_eq(centers[1], [second.x, second.y])
	saved.erase("crack_centers")
	var legacy := _make_piece("wall", Vector3.BACK, saved)
	assert_eq(legacy.fracture_state()["crack_centers"][1], saved["origin"])


func test_ceiling_impact_opens_a_hole_before_layer_completion() -> void:
	var piece := _make_piece("ceiling", Vector3.DOWN)
	var hit := Vector3(0.2, -0.05, 0.2)
	piece.take_hit(20, false, hit, true)
	assert_false(piece.has_solid_at(hit))
	assert_false(piece.is_broken())
	for i in range(1, 4):
		piece.take_hit(20, false, hit, true, false, false, {}, i)
	assert_true(piece.is_broken())


func test_tenth_two_damage_hit_breaks_only_the_targeted_surface_cell() -> void:
	var piece := _make_piece("ten_hits", Vector3.BACK)
	var hit := Vector3(0.2, 0.2, 0.05)
	for i in 9:
		piece.take_hit(2, false, hit, true)
		assert_eq(piece.remaining_hp(hit), 20 - (i + 1) * 2)
		assert_true(piece.has_solid_at(hit))
	piece.take_hit(2, false, hit, true)
	assert_eq(piece.fracture_state()["hp"], [0, 20, 20, 20])
	assert_false(piece.has_solid_at(hit))
	assert_false(piece.is_broken())


func test_overflow_and_aim_reach_the_layer_through_a_hole() -> void:
	var stack: Array[Destructible] = []
	var front := _make_piece("front", Vector3.FORWARD, {}, stack, 0)
	var back := _make_piece("back", Vector3.FORWARD, {}, stack, 1)
	back.position.z = -0.1
	var eye := Vector3(0.2, 0.2, 1.0)
	var impact := Vector3(0.2, 0.2, 0.05)
	assert_false(back.is_exposed_from(eye, impact))
	front.take_hit(23, false, impact, true)
	assert_eq(back.fracture_state()["hp"], [17, 20, 20, 20])
	assert_true(back.is_exposed_from(eye, impact))
	assert_false(back.is_exposed_from(Vector3(-0.9, -0.9, 1.0), Vector3(-0.9, -0.9, 0.05)))
	await wait_physics_frames(2)
	var ray := PhysicsRayQueryParameters3D.create(eye, Vector3(0.2, 0.2, -1.0),
		Layers.DESTRUCTIBLE)
	var hit := front.get_world_3d().direct_space_state.intersect_ray(ray)
	assert_eq(hit.get("collider"), back, "레이가 열린 위치에서 뒤 겹을 조준")


func test_range_damages_all_front_cells_then_reaches_the_open_part_of_back() -> void:
	var stack: Array[Destructible] = []
	var front := _make_piece("front", Vector3.FORWARD, {}, stack, 0)
	var back := _make_piece("back", Vector3.FORWARD, {}, stack, 1)
	back.position.z = -0.1
	var point := Vector3(0.2, 0.2, 0.05)
	var eye := Vector3(0.2, 0.2, 3.0)
	await wait_physics_frames(2)
	var hits := AttackController.query_cell_hits(front, point, 3.0, eye)
	assert_eq(hits.size(), 4)
	for hit in hits:
		var piece: Destructible = hit["piece"]
		piece.take_cell_hit(2, false, hit)
	assert_eq(front.fracture_state()["hp"], [18, 18, 18, 18])
	assert_eq(back.fracture_state(), {})
	front.take_hit(18, false, point, true)
	await wait_physics_frames(2)
	hits = AttackController.query_cell_hits(front, point, 0.18, eye)
	assert_eq(hits.size(), 1)
	if not hits.is_empty():
		assert_eq(hits[0]["piece"], back)
		back.take_cell_hit(2, false, hits[0])
		assert_eq(back.fracture_state()["hp"], [18, 20, 20, 20])
	var blocked := Vector3(-0.9, -0.9, 0.05)
	hits = AttackController.query_cell_hits(front, blocked, 0.18, eye)
	assert_eq(hits.size(), 1)
	if not hits.is_empty():
		assert_eq(hits[0]["piece"], front)


func test_split_polygon_keeps_area_and_stays_inside() -> void:
	var cell := PackedVector2Array([
		Vector2(-0.4, -0.3), Vector2(0.5, -0.35), Vector2(0.45, 0.4), Vector2(-0.3, 0.35),
	])
	var parts := VoronoiCells.split_polygon(cell, 11, 5, 0.0001)
	assert_eq(parts.size(), 5, "충분히 큰 셀은 요청한 수로 쪼갠다")
	var total := 0.0
	for part in parts:
		total += VoronoiCells.area(part)
		for point in part:
			assert_true(Geometry2D.is_point_in_polygon(point, cell) or _on_boundary(point, cell),
				"파편은 셀 안에 있음")
	assert_almost_eq(total, VoronoiCells.area(cell), 0.0001, "파편을 합치면 셀 넓이")


func test_split_polygon_limits_small_cells() -> void:
	var tiny := PackedVector2Array([Vector2(0, 0), Vector2(0.1, 0), Vector2(0.1, 0.1), Vector2(0, 0.1)])
	var parts := VoronoiCells.split_polygon(tiny, 3, 6, 0.004)
	assert_between(parts.size(), 1, 2, "넓이 0.01m² 셀은 최소 넓이 0.004 기준 2조각 이하")
	for part in parts:
		assert_gte(VoronoiCells.area(part), 0.004)
	assert_eq(VoronoiCells.split_polygon(tiny, 3, 6, 0.02), [tiny], "최소 넓이보다 작으면 그대로")


func _on_boundary(point: Vector2, polygon: PackedVector2Array) -> bool:
	for i in polygon.size():
		var edge := Geometry2D.get_closest_point_to_segment(point, polygon[i],
			polygon[(i + 1) % polygon.size()])
		if edge.distance_to(point) < 0.0001:
			return true
	return false
