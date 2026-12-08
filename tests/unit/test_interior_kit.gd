extends GutTest
## 아파트 내피 키트(assets/models/interior, assets/materials/interior) 무결성 검증.
## 키트는 tools/blender/interior_kit/build_kit.py 가 만든다. 벽 텍스처의 세로 구성(바닥 → 천장,
## 걸레받이·징두리)은 층고에 맞춰 그렸으므로, 게임 격자(Balance)가 바뀌었는데 키트를 다시
## 만들지 않았으면 실패한다.

const PROPS_PATH := "res://assets/models/interior/interior_props.glb"
const MATERIAL_DIR := "res://assets/materials/interior/"
const SHADER_PATH := "res://assets/shader/interior_surface.gdshader"
const EPS := 0.011
## 조각 표면 재질 (월드 투영 셰이더). 모두 _Damaged 변형이 있다.
const SURFACES := ["MAT_Int_Wall_Plaster", "MAT_Int_Wall_PlasterMint", "MAT_Int_Wall_Wallpaper",
	"MAT_Int_Wall_Concrete", "MAT_Int_Slab_Unit", "MAT_Int_Slab_Corridor",
	"MAT_Int_Floor_Terrazzo", "MAT_Int_Door_Steel", "MAT_Int_Door_Wood",
	"MAT_Int_Bare_Wall", "MAT_Int_Bare_Concrete", "MAT_Int_Bare_Slab"]
## 층 높이 하나에 맞춰 그린 벽 텍스처를 쓰는 재질
const FLOOR_TALL := ["MAT_Int_Wall_Plaster", "MAT_Int_Wall_PlasterMint", "MAT_Int_Wall_Wallpaper",
	"MAT_Int_Bare_Wall"]


func _surface(name: String) -> ShaderMaterial:
	return load(MATERIAL_DIR + name + ".tres") as ShaderMaterial


func test_surface_materials_use_interior_shader() -> void:
	for name: String in SURFACES:
		for variant: String in [name, name + "_Damaged"]:
			var mat := _surface(variant)
			assert_not_null(mat, "재질 %s" % variant)
			if mat != null:
				assert_eq(mat.shader.resource_path, SHADER_PATH, "%s 셰이더" % variant)
				assert_not_null(mat.get_shader_parameter("side_albedo"), "%s 텍스처" % variant)


func test_surfaces_follow_game_grid() -> void:
	for name: String in SURFACES:
		var mat := _surface(name)
		assert_almost_eq(float(mat.get_shader_parameter("floor_height")), Balance.FLOOR_HEIGHT,
			EPS, "%s floor_height = 층고" % name)
	for name: String in FLOOR_TALL:
		var tile: Vector2 = _surface(name).get_shader_parameter("side_tile")
		assert_almost_eq(tile.x, Balance.WALL_SEG_MAX, EPS, "%s 타일 폭 = 벽 조각 최대 폭" % name)
		assert_almost_eq(tile.y, Balance.FLOOR_HEIGHT, EPS, "%s 타일 높이 = 층고" % name)


func test_damaged_variants_show_cracks() -> void:
	for name: String in SURFACES:
		var intact: Variant = _surface(name).get_shader_parameter("damage")
		var damaged := float(_surface(name + "_Damaged").get_shader_parameter("damage"))
		assert_true(intact == null or float(intact) == 0.0, "%s 는 균열 없음" % name)
		assert_gt(damaged, 0.0, "%s_Damaged 는 균열 표시" % name)


func test_props_use_shared_external_materials() -> void:
	var scene: PackedScene = load(PROPS_PATH)
	var root: Node = scene.instantiate()
	var names: Array[String] = []
	for c in root.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		names.append(String(mi.name))
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i)
			assert_not_null(mat, "%s 표면 %d 재질" % [mi.name, i])
			if mat != null:
				assert_true(mat.resource_path.begins_with(MATERIAL_DIR),
					"%s 표면 %d 는 %s 의 .tres 를 쓴다 (%s)" % [mi.name, i, MATERIAL_DIR, mat.resource_path])
	root.free()
	for name: String in ["SM_Int_Conduit_2p8m", "SM_Int_PipeRiser", "SM_Int_Light_Fluorescent",
			"SM_Int_MeterBox", "SM_Int_FireExtinguisher", "SM_Int_Handrail_2p8m",
			"SM_Int_WindowGrille_1p4m", "SM_Int_CableTray_2p8m", "SM_Int_Sprinkler_2p8m",
			"SM_Int_Duct_2p8m", "SM_Int_StudTrack", "SM_Int_OutletBox",
			"SM_Int_Molding_Crown_2p8m", "SM_Int_Molding_Base_2p8m",
			"SM_Int_Door_Bath_1p12m", "SM_Int_Door_Wood_1p26m", "SM_Int_Door_Fire_1p26m",
			"SM_Int_Door_Entrance_1p4m", "SM_Int_DoorFrame_Wood_1p12m", "SM_Int_DoorFrame_Wood_1p26m",
			"SM_Int_DoorFrame_Steel_1p26m", "SM_Int_DoorFrame_Steel_1p4m",
			"SM_Int_Window_1p68m", "SM_Int_SlidingDoor_2p52m"]:
		assert_has(names, name, "소품 %s" % name)


## 모든 문·창 조각(Building.wall_layout)에 조각 폭에 맞는 키트 메쉬가 있어야 한다.
## 평면 개구부 폭을 바꾸면 build_kit.py 의 DOOR_WIDTHS / WINDOW_WIDTHS / SLIDING_WIDTHS 와
## InteriorModelDB.DOORS 도 바꾼다.
func test_opening_pieces_have_kit_meshes() -> void:
	var scene: PackedScene = load(PROPS_PATH)
	var root: Node = scene.instantiate()
	var names: Array[String] = []
	for c in root.find_children("*", "MeshInstance3D", true, false):
		names.append(String(c.name))
	root.free()
	var checked := 0
	for entry: Dictionary in Building.wall_layout():
		if entry["mat"] == "wall":
			continue
		var models := InteriorModelDB.opening_models(entry["span"], entry["len"])
		assert_false(models.is_empty(), "%s (%s %.2fm) 메쉬 정의" % [entry["key"], entry["span"], entry["len"]])
		for m: String in models:
			assert_has(names, m, "%s 메쉬 %s" % [entry["key"], m])
		checked += 1
	assert_gt(checked, 0, "문·창 조각이 있다")
	for m: String in [InteriorModelDB.CROWN_MOLDING]:
		assert_has(names, m, "몰딩 %s" % m)
	for src: String in InteriorModelDB.DAMAGED_SWAPS:
		for mat_name: String in [src, InteriorModelDB.DAMAGED_SWAPS[src]]:
			assert_true(ResourceLoader.exists(MATERIAL_DIR + mat_name + ".tres"), "손상 교체 재질 %s" % mat_name)


func test_width_tag_matches_kit_names() -> void:
	assert_eq(InteriorModelDB.width_tag(0.9 * Balance.PLAN_SCALE), "1p26m")
	assert_eq(InteriorModelDB.width_tag(1.0 * Balance.PLAN_SCALE), "1p4m")
	assert_eq(InteriorModelDB.width_tag(2.8), "2p8m")


func test_window_glass_is_transparent_and_world_projected() -> void:
	for name: String in ["MAT_Int_Window_Glass", "MAT_Int_Window_Glass_Damaged"]:
		var mat := load(MATERIAL_DIR + name + ".tres") as BaseMaterial3D
		assert_not_null(mat, name)
		if mat != null:
			assert_eq(mat.transparency, BaseMaterial3D.TRANSPARENCY_ALPHA, "%s 투명" % name)
			assert_true(mat.uv1_triplanar and mat.uv1_world_triplanar, "%s 월드 투영" % name)
			assert_not_null(mat.albedo_texture, "%s 텍스처" % name)
