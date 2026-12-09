extends GutTest
## 아파트 외관 모듈 키트(assets/models/apartment) 무결성 검증.
## 키트는 tools/blender/apartment_kit/build_kit.py 가 만든다. 게임 격자(Balance)가 바뀌었는데
## 키트를 다시 만들지 않았거나, GLB 재질이 외부 .tres 로 연결되지 않았으면 실패한다.

const KIT_PATH := "res://assets/models/apartment/apartment_kit.glb"
const MATERIAL_DIR := "res://assets/materials/apartment/"
const EPS := 0.011
## 한 층 높이, 모듈 폭(2.8m)을 쓰는 모듈 (이름 접두사)
const FLOOR_TALL := ["SM_Apt_Facade_", "SM_Apt_Podium_", "SM_Apt_Lobby_Wall",
	"SM_Apt_Lobby_Storefront", "SM_Apt_Lobby_Entrance", "SM_Apt_Lobby_Louver",
	"SM_Apt_Lobby_Column", "SM_Apt_Lobby_Corner"]

var _meshes: Dictionary = {}


func before_all() -> void:
	var scene: PackedScene = load(KIT_PATH)
	var root: Node = scene.instantiate()
	for c in root.get_children():
		var mi := c as MeshInstance3D
		if mi != null:
			_meshes[String(mi.name)] = mi.mesh
	root.free()


func test_kit_has_lobby_podium_typical_and_roof_modules() -> void:
	for name: String in ["SM_Apt_Facade_Wall_2p8m", "SM_Apt_Facade_WindowLarge_2p8m",
			"SM_Apt_Facade_WindowBay_2p8m", "SM_Apt_Facade_ACLouver_2p8m",
			"SM_Apt_Facade_BandJoint", "SM_Apt_Podium_Wall_2p8m", "SM_Apt_Podium_Window_2p8m",
			"SM_Apt_Podium_Terrace_2p8m", "SM_Apt_Podium_Overhang_2p8m",
			"SM_Apt_Lobby_EntrancePortal_2p8m", "SM_Apt_Lobby_Louver_2p8m",
			"SM_Apt_Facade_Corner", "SM_Apt_Lobby_Wall_2p8m", "SM_Apt_Lobby_Entrance_2p8m",
			"SM_Apt_Lobby_Cornice_2p8m", "SM_Apt_Roof_Parapet_2p8m", "SM_Apt_Roof_Crown_2p8m"]:
		assert_true(_meshes.has(name), "모듈 %s" % name)


func test_modules_follow_game_grid() -> void:
	for name: String in _meshes:
		var aabb: AABB = (_meshes[name] as Mesh).get_aabb()
		var floor_tall := FLOOR_TALL.any(func(p: String) -> bool: return name.begins_with(p))
		if floor_tall and not name.contains("Pilaster"):
			assert_almost_eq(aabb.size.y, Balance.FLOOR_HEIGHT, EPS, "%s 높이 = 층고" % name)
		if name.ends_with("_2p8m") and not name.contains("Entrance"):
			assert_almost_eq(aabb.size.x, Balance.WALL_SEG_MAX, EPS, "%s 폭 = 벽 조각 최대 폭" % name)
		assert_almost_eq(aabb.position.y, 0.0, EPS, "%s 기준점은 바닥" % name)
		if not name.contains("MachineRoom"):  # 옥탑 기계실만 중심 기준
			assert_true(aabb.position.z > -0.5, "%s 는 바깥(+Z)으로 돌출" % name)


func test_materials_are_shared_external_resources() -> void:
	for name: String in _meshes:
		var mesh: Mesh = _meshes[name]
		for i in mesh.get_surface_count():
			var mat := mesh.surface_get_material(i)
			assert_not_null(mat, "%s 표면 %d 재질" % [name, i])
			if mat != null:
				assert_true(mat.resource_path.begins_with(MATERIAL_DIR),
					"%s 표면 %d 는 %s 의 .tres 를 쓴다 (%s)" % [name, i, MATERIAL_DIR, mat.resource_path])
