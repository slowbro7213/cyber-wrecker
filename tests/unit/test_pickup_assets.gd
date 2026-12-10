extends GutTest
## 자원 픽업 에셋 예산 검증 (AGENTS.md §5 대량 반복 오브젝트, §9.3 소형 소품 텍스처).
## 골재와 철근 GLB 의 재질·텍스처는 tools/external_models/build_external_models.gd 가 만든 외부 MAT_/T_ 파일이다.

## 소형 소품 텍스처 한 변 상한 (AGENTS.md §9.3)
const SMALL_PROP_TEXTURE_MAX := 512
const MATERIAL_DIR := "res://assets/materials/pickups/MAT_"
const TEXTURE_DIR := "res://assets/textures/pickups/T_"
const TEXTURE_SLOTS := [BaseMaterial3D.TEXTURE_ALBEDO, BaseMaterial3D.TEXTURE_NORMAL,
	BaseMaterial3D.TEXTURE_ORM, BaseMaterial3D.TEXTURE_ROUGHNESS,
	BaseMaterial3D.TEXTURE_AMBIENT_OCCLUSION]


func test_pickup_models_are_opaque_with_small_textures() -> void:
	for scene: PackedScene in PickupMeshes.AGGREGATE_MODELS + PickupMeshes.REBAR_MODELS:
		var root := scene.instantiate()
		var mi := root.get_child(0) as MeshInstance3D
		assert_not_null(mi, "픽업 모델 %s 의 첫 자식은 메쉬" % scene.resource_path)
		if mi == null:
			root.free()
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as BaseMaterial3D
			assert_not_null(mat, "%s 표면 %d 재질" % [scene.resource_path, s])
			if mat == null:
				continue
			assert_true(mat.resource_path.begins_with(MATERIAL_DIR),
				"%s 재질은 외부 %s*.tres (지금 %s)" % [scene.resource_path, MATERIAL_DIR,
					mat.resource_path])
			assert_not_null(mat.albedo_texture, "%s 기본색 텍스처" % scene.resource_path)
			assert_eq(mat.transparency, BaseMaterial3D.TRANSPARENCY_DISABLED,
				"%s 는 불투명" % scene.resource_path)
			for slot: int in TEXTURE_SLOTS:
				var tex := mat.get_texture(slot)
				if tex == null:
					continue
				assert_true(tex.resource_path.begins_with(TEXTURE_DIR),
					"%s 텍스처는 %s*.png (지금 %s)" % [scene.resource_path, TEXTURE_DIR,
						tex.resource_path])
				assert_true(tex.get_width() <= SMALL_PROP_TEXTURE_MAX
					and tex.get_height() <= SMALL_PROP_TEXTURE_MAX,
					"%s 텍스처 %dx%d <= %d" % [scene.resource_path, tex.get_width(),
						tex.get_height(), SMALL_PROP_TEXTURE_MAX])
		root.free()


func test_pickup_materials_are_opaque_single_pass() -> void:
	assert_eq(PickupMeshes.STONE_COUNT, PickupMeshes.AGGREGATE_MODELS.size(), "돌 메쉬 수")
	for kind in PickupMeshes.KIND_COUNT:
		var mat := PickupMeshes.material(kind)
		assert_null(mat.next_pass, "추가 패스 없음")
		var code := mat.shader.code
		assert_false(code.contains("ALPHA"), "알파 블렌딩·클립 없음")
		assert_false(code.contains("blend_add") or code.contains("depth_draw_never"), "불투명")


func test_pickups_do_not_cast_shadows() -> void:
	var field := PickupField.new()
	add_child_autofree(field)
	for res_id: String in Res.ALL:
		field.spawn(res_id, 1, Vector3.ZERO, 0.0)
	field.spawn(Res.REBAR, 1, Vector3.ZERO, 0.0)
	assert_eq(field.get_child_count(), 4, "골재, 철근 두 종, 나머지 자원 상자")
	var rebar_meshes: Array[Mesh] = []
	for idx in range(PickupMeshes.REBAR_START, PickupMeshes.BOX):
		rebar_meshes.append(PickupMeshes.mesh(idx))
	for idx in [1, 3]:
		var view := field.get_child(idx) as MultiMeshInstance3D
		assert_has(rebar_meshes, view.multimesh.mesh)
	assert_ne((field.get_child(1) as MultiMeshInstance3D).multimesh.mesh,
		(field.get_child(3) as MultiMeshInstance3D).multimesh.mesh, "철근 두 종을 번갈아 선택")
	for c in field.get_children():
		assert_eq((c as GeometryInstance3D).cast_shadow,
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "픽업은 그림자를 드리우지 않는다")
