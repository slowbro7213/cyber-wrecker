extends GutTest
## 자원 픽업 에셋 예산 검증 (AGENTS.md §5 대량 반복 오브젝트, §9.3 소형 소품 텍스처).
## 골재 돌 GLB 의 재질·텍스처는 tools/pickups/build_pickup_assets.gd 가 만든 외부 MAT_/T_ 파일이다.

## 소형 소품 텍스처 한 변 상한 (AGENTS.md §9.3)
const SMALL_PROP_TEXTURE_MAX := 512
const MATERIAL_DIR := "res://assets/materials/pickups/MAT_"
const TEXTURE_DIR := "res://assets/textures/pickups/T_"
const TEXTURE_SLOTS := [BaseMaterial3D.TEXTURE_ALBEDO, BaseMaterial3D.TEXTURE_NORMAL,
	BaseMaterial3D.TEXTURE_ORM, BaseMaterial3D.TEXTURE_ROUGHNESS,
	BaseMaterial3D.TEXTURE_AMBIENT_OCCLUSION]


func test_aggregate_models_are_opaque_with_small_textures() -> void:
	for scene: PackedScene in Pickup.AGGREGATE_MODELS:
		var root := scene.instantiate()
		var mi := root.get_child(0) as MeshInstance3D
		assert_not_null(mi, "골재 모델 %s 의 첫 자식은 메쉬" % scene.resource_path)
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


func test_pickups_do_not_cast_shadows() -> void:
	for res_id: String in Res.ALL:
		var pk := Pickup.new()
		add_child_autofree(pk)
		pk.setup(res_id, 1, 0.0)
		var mi: MeshInstance3D = null
		for c in pk.get_children():
			if c is MeshInstance3D:
				mi = c
		assert_not_null(mi, "%s 픽업 메쉬" % res_id)
		if mi != null:
			assert_eq(mi.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				"%s 픽업은 그림자를 드리우지 않는다" % res_id)
