extends GutTest
## 외피 외관(FacadeShell, FacadeLayout, FacadeDB) 검증.
## 외피 외벽은 작업층 외벽 조각과 경계·띠 색·창 자리가 같아야 하고, 외관 키트 메쉬·재질이 있어야 한다.


func test_every_exterior_piece_has_an_existing_band_material() -> void:
	var exterior := 0
	for e: Dictionary in Building.wall_layout():
		if e["kind"] == "exterior":
			exterior += 1
			assert_true(ResourceLoader.exists(FacadeDB.MATERIAL_DIR + String(e["band"]) + ".tres"),
				"%s 띠 재질 %s" % [e["key"], e["band"]])
		else:
			assert_eq(e["band"], "", "%s 는 외벽이 아니라 띠가 없다" % e["key"])
	assert_gt(exterior, 0, "외벽 조각이 있다")


func test_sliding_bays_use_accent_band() -> void:
	var bay := 0
	for f: Dictionary in FacadeLayout.wall_faces():
		if f["span"] == "sliding":
			assert_eq(f["band"], FacadeDB.BAY_BAND, "전창 조각은 강조 띠")
			bay += 1
	assert_gt(bay, 0, "평면에 거실 전창이 있다")


func test_wall_faces_lie_on_the_outer_face_of_exterior_walls() -> void:
	var faces := FacadeLayout.wall_faces()
	var layer0 := Building.wall_layout().filter(
		func(e: Dictionary) -> bool: return e["kind"] == "exterior" and int(e["layer"]) == 0)
	assert_eq(faces.size(), layer0.size(), "외벽 바깥 겹 조각과 1:1")
	for f: Dictionary in faces:
		var c: Vector2 = f["face_center"]
		var out: Vector2 = f["out"]
		assert_true(BuildingPlanDB.is_inside_building(c - out * 0.15), "%s 안쪽은 건물" % f["key"])
		assert_false(BuildingPlanDB.is_inside_building(c + out * 0.05), "%s 바깥쪽은 건물 밖" % f["key"])


func test_window_slots_match_opening_pieces_and_kit_meshes() -> void:
	var openings := FacadeLayout.wall_faces().filter(
		func(f: Dictionary) -> bool: return f["mat"] != "wall")
	var slots := FacadeShell.window_slots()
	var count := 0
	for n: String in slots:
		assert_not_null(InteriorDressing.mesh(n), "내피 키트에 %s" % n)
		count += (slots[n] as Array).size()
	assert_eq(count, openings.size(), "창 조각마다 메쉬 하나 (외벽 창에는 문틀이 없다)")


func test_facade_kit_meshes_exist() -> void:
	for n: String in [FacadeDB.CORNICE, FacadeDB.CORNICE_CORNER, FacadeDB.BAND_JOINT, FacadeDB.PORTAL]:
		assert_not_null(FacadeShell.kit_mesh(n), "외관 키트에 %s" % n)


func test_portal_fits_the_core_lobby_door() -> void:
	var door := FacadeLayout.lobby_door()
	assert_false(door.is_empty(), "1층 코어 로비문이 있다")
	assert_true(FacadeDB.PORTAL_CLEAR_HALF * 2.0 >= float(door["w"]), "포털 안쪽 폭 >= 로비문 폭")
	var aabb := FacadeShell.kit_mesh(FacadeDB.PORTAL).get_aabb()
	assert_almost_eq(aabb.size.x, FacadeDB.MODULE_WIDTH, 0.011, "포털 폭 = 모듈 폭")
	assert_almost_eq(aabb.end.z, FacadeDB.PORTAL_DEPTH, 0.05, "포털 돌출 깊이")


func test_convex_corners_are_outward_quadrants() -> void:
	var corners := FacadeLayout.convex_corners()
	assert_gte(corners.size(), 4, "외곽 모서리")
	for c: Dictionary in corners:
		var p: Vector2 = c["p"]
		var a: Vector2 = c["a"]
		var b: Vector2 = c["b"]
		assert_true(FacadeLayout.to3(a).cross(Vector3.UP).is_equal_approx(FacadeLayout.to3(b)), "a × UP = b")
		assert_true(BuildingPlanDB.is_inside_building(p - (a + b) * 0.05), "%s 안쪽 사분면은 건물" % p)
		assert_false(BuildingPlanDB.is_inside_building(p + (a + b) * 0.05), "%s 바깥 사분면은 밖" % p)


func test_band_joints_sit_on_exterior_faces() -> void:
	var joints := FacadeLayout.band_joints()
	assert_gt(joints.size(), 0, "띠가 바뀌는 곳이 있다")
	for j: Dictionary in joints:
		var p: Vector2 = j["p"]
		var out: Vector2 = j["out"]
		assert_false(BuildingPlanDB.is_inside_building(p + out * 0.05), "%s 는 바깥 면 위" % p)


func test_stretched_modules_cover_the_segment() -> void:
	var xfs := FacadeLayout.stretched_modules(Vector2(0, 0), Vector2(6.72, 0), Vector2(0, 1), 1.0, 2.8, 0.1)
	assert_eq(xfs.size(), 2, "6.92m / 2.8m → 2개")
	var total := 0.0
	for xf in xfs:
		total += xf.basis.x.length() * 2.8
		assert_almost_eq(xf.origin.z, Balance.WALL_THICKNESS * 0.5, 0.001, "바깥 면 위")
		assert_true(xf.basis.z.is_equal_approx(Vector3(0, 0, 1)), "+Z = 바깥")
	assert_almost_eq(total, 6.92, 0.001, "양 끝까지 덮는다")


func test_floor_meshes_use_stone_below_and_bands_above() -> void:
	var lobby := _surface_materials(FacadeShell.floor_mesh(0))
	assert_has(lobby, FacadeDB.STONE, "1층 석재")
	assert_has(lobby, FacadeDB.PLINTH, "1층 걸레받이")
	assert_has(_surface_materials(FacadeShell.floor_mesh(1)), FacadeDB.STONE, "2층 석재")
	var typical := _surface_materials(FacadeShell.floor_mesh(FacadeDB.STONE_FLOORS))
	assert_does_not_have(typical, FacadeDB.STONE, "일반층은 석재가 아니다")
	assert_has(typical, FacadeDB.BAY_BAND, "일반층 띠 색")


func test_rebuild_places_floors_and_clears() -> void:
	var shell := FacadeShell.new()
	add_child_autofree(shell)
	shell.rebuild(5)
	var typical_instances := -1
	var typical := FacadeShell.floor_mesh(FacadeDB.STONE_FLOORS)
	for c in shell.get_children():
		var mmi := c as MultiMeshInstance3D
		if mmi != null and mmi.multimesh.mesh == typical:
			typical_instances = mmi.multimesh.instance_count
	assert_eq(typical_instances, 5 - FacadeDB.STONE_FLOORS, "일반층 외벽은 외피 층마다 하나")
	assert_not_null(shell.find_child("PortalCollision", false, false), "1층이 외피면 공동현관 포털")
	shell.rebuild(0)
	assert_eq(shell.get_child_count(), 0, "외피가 없으면 비운다")


func test_surface_material_band_tints_facade() -> void:
	var sm := SurfaceMaterials.new()
	var m := sm.get_material("facade", Vector3.BACK, false, FacadeDB.CORE_BAND) as ShaderMaterial
	var band := load(FacadeDB.MATERIAL_DIR + FacadeDB.CORE_BAND + ".tres") as BaseMaterial3D
	assert_eq(m.get_shader_parameter("face_tint"), band.albedo_color, "외벽 마감 색 = 띠 재질 색")
	assert_ne(sm.get_material("facade", Vector3.BACK, false, FacadeDB.BAY_BAND), m, "띠마다 다른 재질")


func _surface_materials(mesh: ArrayMesh) -> Array[String]:
	var out: Array[String] = []
	for i in mesh.get_surface_count():
		out.append(mesh.surface_get_material(i).resource_path.get_file().get_basename())
	return out
