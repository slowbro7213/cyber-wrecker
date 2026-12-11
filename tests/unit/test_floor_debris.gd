extends GutTest
## 떨어진 셀이 착지하면 파편으로 쪼개지고, 깨지기 전 월드 좌표로 표면을 투영하는지 확인한다.

const WALL_MATERIAL := "res://assets/materials/interior/MAT_Int_Wall_Wallpaper.tres"


func _make_surface(parent: Node3D, material: Material) -> FractureSurface:
	var body := StaticBody3D.new()
	parent.add_child(body)
	var surface := FractureSurface.new()
	surface.setup(Vector3(2.8, 3.0, 0.1), Vector3.BACK, 4)
	body.add_child(surface)
	surface.build(body, material, 20, 99, Vector3.ZERO, {})
	return surface


func test_debris_material_turns_on_baked_projection_without_touching_source() -> void:
	var debris := FloorDebris.new()
	add_child_autofree(debris)
	var source := load(WALL_MATERIAL) as ShaderMaterial
	var baked := debris.debris_material(source) as ShaderMaterial
	assert_ne(baked, source, "공유 재질은 고치지 않고 복제")
	assert_true(baked.get_shader_parameter("baked_projection"), "복제본은 원래 좌표 투영")
	assert_ne(source.get_shader_parameter("baked_projection"), true, "원본은 그대로")
	assert_eq(debris.debris_material(source), baked, "원본당 한 번만 복제")
	var plain := StandardMaterial3D.new()
	assert_eq(debris.debris_material(plain), plain, "월드 투영이 아닌 재질은 그대로")
	assert_not_null(debris.debris_material(null))


func test_cell_fragments_rebuild_the_cell() -> void:
	var root := Node3D.new()
	add_child_autofree(root)
	var surface := _make_surface(root, null)
	var fragments := surface.cell_fragments(0, 5)
	assert_between(fragments.size(), Balance.DEBRIS_FRAGMENTS_MIN, Balance.DEBRIS_FRAGMENTS_MAX)
	for fragment in fragments:
		assert_eq(fragment.size() % 3, 0, "삼각형 목록")
		for vertex in fragment:
			assert_almost_eq(absf(vertex.z), 0.05, 0.0001, "두께는 셀과 같음")


func test_landed_cell_splits_and_keeps_original_world_projection() -> void:
	var root := Node3D.new()
	root.position = Vector3(3.0, 2.0, 1.0)
	add_child_autofree(root)
	var debris := FloorDebris.new()
	add_child_autofree(debris)
	var material := load(WALL_MATERIAL) as Material
	var surface := _make_surface(root, material)
	var origin := surface.global_transform
	var shard := surface.detached_mesh(0)
	var fragments := surface.cell_fragments(0, 5)
	var expected := PackedVector3Array()
	for fragment in fragments:
		for vertex in fragment:
			expected.append(origin * vertex)
	debris.drop(shard, fragments, Vector3.BACK, Color.GRAY, 0.0)
	assert_eq(shard.material_override, debris.debris_material(material), "떨어지는 동안에도 원래 좌표 투영")
	await get_tree().create_timer(1.0).timeout
	var vertex_count := 0
	var origins := PackedVector3Array()
	for batch: FloorDebris.Batch in debris._regions.values():
		assert_not_null(batch.node.mesh, "착지 묶음 메쉬")
		assert_eq(batch.node.material_override, debris.debris_material(material))
		var geometry := batch.geometry
		vertex_count += geometry.vertices.size()
		for i in geometry.vertices.size():
			assert_gte(geometry.vertices[i].y, -0.001, "바닥 위")
			origins.append(Vector3(geometry.origins[i * 4], geometry.origins[i * 4 + 1],
				geometry.origins[i * 4 + 2]))
			var q := Quaternion(geometry.rotations[i * 4], geometry.rotations[i * 4 + 1],
				geometry.rotations[i * 4 + 2], geometry.rotations[i * 4 + 3])
			assert_almost_eq(q.length(), 1.0, 0.001)
	assert_eq(vertex_count, expected.size(), "모든 파편이 착지")
	assert_eq(origins.size(), expected.size())
	for i in expected.size():
		if not origins[i].is_equal_approx(expected[i]):
			fail_test("원래 월드 좌표 %s != %s" % [origins[i], expected[i]])
			break
	assert_false(is_instance_valid(shard), "착지한 통짜 셀은 지운다")


func test_rotation_maps_landed_normals_back_to_original_face() -> void:
	var geometry := FloorDebris.Geometry.new()
	var tri := PackedVector3Array([Vector3(0, 0, 0.05), Vector3(0, 1, 0.05), Vector3(1, 0, 0.05)])
	var pose := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5) * Basis(Vector3.UP, 0.7), Vector3(1, 0, 2))
	var origin := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(5, 3, 0))
	geometry.add(tri, pose, origin)
	var q := Quaternion(geometry.rotations[0], geometry.rotations[1], geometry.rotations[2],
		geometry.rotations[3])
	var original_normal := (origin.basis * Vector3.BACK).normalized()
	assert_true((q * geometry.normals[0]).is_equal_approx(original_normal),
		"회전이 지금 법선을 깨지기 전 법선으로 돌린다 (%s)" % (q * geometry.normals[0]))
