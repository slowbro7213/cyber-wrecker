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
