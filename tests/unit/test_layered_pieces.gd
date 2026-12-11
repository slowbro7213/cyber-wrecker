extends GutTest
## 벽·천장 겹 구조: 겹 수·두께·HP·몫, 벽 종류 판정, 표면 skin, 드러난 겹 판정과 남은 피해 이월.


func _stacks(layout: Array) -> Dictionary:
	var out := {}
	for e: Dictionary in layout:
		if not out.has(e["stack"]):
			out[e["stack"]] = []
		(out[e["stack"]] as Array).append(e)
	return out


func test_skin_tables_match_layer_counts() -> void:
	assert_eq((Building.WALL_SKINS["exterior"] as Array).size(), Balance.EXTERIOR_WALL_LAYERS)
	assert_eq((Building.WALL_SKINS["core"] as Array).size(), Balance.EXTERIOR_WALL_LAYERS, "코어쪽 벽 = 외벽 취급")
	assert_eq((Building.WALL_SKINS["interior"] as Array).size(), Balance.INTERIOR_WALL_LAYERS)
	assert_eq(Building.CEILING_SKINS.size(), Balance.CEILING_LAYERS)


func test_wall_layers_by_kind() -> void:
	var kinds := {}
	for stack: Array in _stacks(Building.wall_layout()).values():
		var first: Dictionary = stack[0]
		var kind: String = first["kind"]
		kinds[kind] = true
		var expected := 1
		if Balance.LAYERED_MATERIALS.has(first["mat"]):
			expected = Balance.INTERIOR_WALL_LAYERS if kind == "interior" else Balance.EXTERIOR_WALL_LAYERS
		assert_eq(stack.size(), expected, "%s (%s, %s) 겹 수" % [first["stack"], kind, first["mat"]])
		var thick := 0.0
		var share := 0.0
		for e: Dictionary in stack:
			thick += float(e["thick"])
			share += 1.0 / int(e["layers"])
		assert_almost_eq(thick, Balance.WALL_THICKNESS, 0.0001, "겹 두께 합 = 벽 두께")
		assert_almost_eq(share, 1.0, 0.0001, "몫 합 = 1")
	for k in ["exterior", "core", "interior"]:
		assert_true(kinds.has(k), "%s 벽이 있다" % k)


func test_ceiling_layers_cover_slab() -> void:
	for stack: Array in _stacks(Building.ceiling_layout()).values():
		assert_eq(stack.size(), Balance.CEILING_LAYERS)
		var lo := INF
		var hi := -INF
		for e: Dictionary in stack:
			lo = minf(lo, float(e["y0"]))
			hi = maxf(hi, float(e["y1"]))
			assert_eq(e["skin"], Building.CEILING_SKINS[int(e["layer"])])
		assert_almost_eq(lo, 0.0, 0.0001, "아래 겹 = 천장면")
		assert_almost_eq(hi, Balance.SLAB_THICKNESS, 0.0001, "위 겹 = 슬래브 윗면")


func test_piece_keys_unique_and_end_with_layer() -> void:
	var seen := {}
	var all := Building.ceiling_layout()
	all.append_array(Building.wall_layout())
	for e: Dictionary in all:
		assert_false(seen.has(e["key"]), "key 중복 없음: %s" % e["key"])
		seen[e["key"]] = true
		assert_eq(e["key"], "%s_%d" % [e["stack"], int(e["layer"])], "key = 묶음 + 겹 번호")


func test_facade_faces_outside_and_finish_faces_unit() -> void:
	for e: Dictionary in Building.wall_layout():
		if e["skin"] != "facade" and e["skin"] != "finish":
			continue
		var unit := BuildingPlanDB.get_unit(e["unit"])
		var dir: Vector3 = e["face_dir"]
		var c: Vector2 = e["center"]
		var probe := c + Vector2(dir.x, dir.z) * Balance.WALL_THICKNESS * 1.25
		var inside := false
		for r in BuildingPlanDB.unit_footprint(unit):
			inside = inside or r.has_point(probe)
		if e["skin"] == "facade":
			assert_false(inside, "%s 외벽 마감은 세대 바깥을 향한다" % e["key"])
		else:
			assert_true(inside, "%s 내장 마감은 세대 안을 향한다" % e["key"])


func test_surface_materials_build_all_skins() -> void:
	var sm := SurfaceMaterials.new()
	for skin in ["bare_wall", "facade", "finish", "slab_bare", "slab_floor", "slab_ceiling",
			"facade_all", "core_wall", "core_facade", "core_slab"]:
		for damaged in [false, true]:
			var m := sm.get_material(skin, Vector3.RIGHT, damaged) as ShaderMaterial
			assert_not_null(m, skin)
	var facade := sm.get_material("facade", Vector3.BACK, false) as ShaderMaterial
	assert_true(facade.get_shader_parameter("face_enabled"))
	assert_eq(facade.get_shader_parameter("face_dir"), Vector3.BACK)
	assert_not_null(facade.get_shader_parameter("face_albedo"), "외벽 텍스처")
	var core := sm.get_material("core_facade", Vector3.BACK, false) as ShaderMaterial
	assert_false(core.get_shader_parameter("trim_on_face"), "코어 외벽: 징두리는 홀 쪽 도장에")
	assert_not_null(core.get_shader_parameter("face_albedo"), "코어 외벽: 바깥면 외벽 마감")
	var shell := sm.get_material("facade_all", Vector3.ZERO, false) as ShaderMaterial
	assert_eq(shell.get_shader_parameter("side_albedo"), facade.get_shader_parameter("face_albedo"), "외피 옆면 = 외벽 마감")
	assert_same(sm.get_material("finish", Vector3.LEFT, true), sm.get_material("finish", Vector3.LEFT, true), "캐시 공유")
	var floor_mat := sm.get_material("slab_floor", Vector3.ZERO, false) as ShaderMaterial
	var unit_slab := load(SurfaceMaterials.UNIT_SLAB) as ShaderMaterial
	assert_eq(floor_mat.get_shader_parameter("top_albedo"), unit_slab.get_shader_parameter("top_albedo"), "윗면 = 바닥 마감")


# ---------------------------------------------------------------- 드러난 겹 / 피해 이월
## 축 +x 방향으로 겹 0, 1, 2 (HP 20/30/20) 를 0.1m 간격으로 놓는다
func _make_stack() -> Array[Destructible]:
	var stack: Array[Destructible] = []
	var out: Array[Destructible] = []
	var box := Vector3(0.066, 1, 1)
	var mesh := BoxMesh.new()
	var shape := BoxShape3D.new()
	var mat := StandardMaterial3D.new()
	for i in 3:
		var d := Destructible.new()
		d.setup("t_%d" % i, GameState.current_floor, "wall", box, mesh, shape, mat, mat, mat, mat, SphereMesh.new())
		d.set_layer(stack, i, Vector3.RIGHT, Balance.layer_hp("wall", i, 3), 1.0 / 3.0)
		d.position = Vector3(0.1 * i, 0, 0)
		add_child_autofree(d)
		out.append(d)
	return out


func test_only_front_layer_is_exposed() -> void:
	var s := _make_stack()
	var left := Vector3(-5, 0, 0)
	var right := Vector3(5, 0, 0)
	assert_true(s[0].is_exposed_from(left))
	assert_false(s[1].is_exposed_from(left))
	assert_false(s[2].is_exposed_from(left))
	assert_true(s[2].is_exposed_from(right))
	assert_false(s[0].is_exposed_from(right))
	s[0].break_piece(false)
	assert_true(s[1].is_exposed_from(left), "앞 겹이 깨지면 다음 겹이 드러난다")


func test_layers_behind_nearest_first() -> void:
	var s := _make_stack()
	var left := Vector3(-5, 0, 0)
	assert_eq(s[0].layers_behind(left), [s[1], s[2]] as Array[Destructible], "왼쪽에서 보면 겹 0 뒤 = 1, 2")
	assert_eq(s[2].layers_behind(Vector3(5, 0, 0)), [s[1], s[0]] as Array[Destructible], "오른쪽에서 = 1, 0")
	assert_eq(s[2].layers_behind(left), [] as Array[Destructible], "맨 뒤 겹 뒤에는 없다")
	s[1].break_piece(false)
	assert_eq(s[0].layers_behind(left), [s[2]] as Array[Destructible], "깨진 겹은 뺀다")


func test_overflow_damage_carries_to_next_layer() -> void:
	var s := _make_stack()
	assert_eq([s[0].hp, s[1].hp, s[2].hp], [20, 30, 20], "겉면 20, 가운데 30")
	s[2].take_hit(55, false, s[2].global_position, true)
	assert_true(s[2].is_broken(), "20 → 깨짐")
	assert_true(s[1].is_broken(), "남은 35 → 다음 겹 30 깨짐")
	assert_eq(s[0].hp, 15, "남은 5 → 마지막 겹 20 - 5")
	assert_false(s[0].is_broken())


func test_layer_hp_by_position() -> void:
	assert_eq([Balance.layer_hp("wall", 0, 3), Balance.layer_hp("wall", 1, 3), Balance.layer_hp("wall", 2, 3)],
		[Balance.SURFACE_LAYER_HP, Balance.INNER_LAYER_HP, Balance.SURFACE_LAYER_HP], "3겹: 겉면/가운데/겉면")
	assert_eq([Balance.layer_hp("ceiling", 0, 3), Balance.layer_hp("ceiling", 1, 3)], [20, 30], "천장도 같다")
	assert_eq([Balance.layer_hp("wall", 0, 2), Balance.layer_hp("wall", 1, 2)], [20, 20], "2겹: 둘 다 겉면")
	assert_eq(Balance.layer_hp("window", 0, 1), Balance.piece_hp("window"), "1겹 = 재질 HP")
