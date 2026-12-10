extends GutTest
## 에셋 폴더·이름 규칙 (AGENTS.md §9.2) 과 외부 GLB 무기 텍스처 예산 (§9.3).

const MODELS_ROOT := "res://assets/models/"
const TEXTURES_ROOT := "res://assets/textures/"
const MATERIALS_ROOT := "res://assets/materials/"
## 1인칭 무기 텍스처 한 변 상한 (AGENTS.md §9.3)
const WEAPON_TEXTURE_MAX := 2048
const SKIP_EXT := ["import", "uid"]


## dir 바로 아래 파일 이름 (가져오기 부속 파일 제외)
func _files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		if not SKIP_EXT.has(f.get_extension()):
			out.append(f)
	return out


func test_models_are_named_sm_or_set_kit() -> void:
	var mesh_name := RegEx.create_from_string("^SM_[A-Z][A-Za-z0-9]*\\.glb$")
	for set_name in DirAccess.get_directories_at(MODELS_ROOT):
		var dir := MODELS_ROOT + set_name + "/"
		for f in _files(dir):
			assert_true(f == "%s_kit.glb" % set_name or mesh_name.search(f) != null,
				"%s%s: 모델은 <세트>_kit.glb 또는 SM_<이름>.glb (이미지·기타 파일 금지)" % [dir, f])
		var source := dir + "source/"
		if DirAccess.dir_exists_absolute(source):
			for f in _files(source):
				if f.get_extension() != "blend":
					continue
				assert_true(f == "%s_kit.blend" % set_name or f.begins_with("SM_"),
					"%s%s: 원본은 <세트>_kit.blend 또는 SM_<이름>.blend" % [source, f])


func test_textures_are_named_t_suffix() -> void:
	var re := RegEx.create_from_string("^T_[A-Z][A-Za-z0-9]*(_[A-Za-z0-9]+)*_(BC|N|ORM|Mask)\\.png$")
	for set_name in DirAccess.get_directories_at(TEXTURES_ROOT):
		for f in _files(TEXTURES_ROOT + set_name):
			assert_not_null(re.search(f),
				"%s%s/%s: 텍스처는 T_<이름>_{BC,N,ORM,Mask}.png" % [TEXTURES_ROOT, set_name, f])


func test_materials_are_named_mat() -> void:
	var re := RegEx.create_from_string("^MAT_[A-Z][A-Za-z0-9_]*\\.tres$")
	for set_name in DirAccess.get_directories_at(MATERIALS_ROOT):
		for f in _files(MATERIALS_ROOT + set_name):
			assert_not_null(re.search(f),
				"%s%s/%s: 재질은 MAT_<이름>.tres" % [MATERIALS_ROOT, set_name, f])


func test_weapon_models_use_external_materials_within_budget() -> void:
	for id: String in WeaponDB.ORDER:
		var path: String = WeaponDB.get_weapon(id).get("model", "")
		if path.is_empty():
			continue
		assert_true(path.get_file().begins_with("SM_"), "%s 모델 이름 SM_ (지금 %s)" % [id, path])
		var root := (load(path) as PackedScene).instantiate()
		var meshes := root.find_children("*", "MeshInstance3D", true, false)
		assert_gt(meshes.size(), 0, "%s 메쉬" % id)
		for node in meshes:
			var mesh := (node as MeshInstance3D).mesh
			for s in mesh.get_surface_count():
				var mat := mesh.surface_get_material(s) as BaseMaterial3D
				assert_not_null(mat, "%s 표면 %d 재질" % [id, s])
				if mat == null:
					continue
				assert_true(mat.resource_path.begins_with(MATERIALS_ROOT + "weapons/MAT_"),
					"%s 재질은 외부 MAT_ (지금 %s)" % [id, mat.resource_path])
				var tex := mat.albedo_texture
				assert_not_null(tex, "%s 기본색 텍스처" % id)
				if tex == null:
					continue
				assert_true(tex.resource_path.begins_with(TEXTURES_ROOT + "weapons/T_"),
					"%s 텍스처 경로 (지금 %s)" % [id, tex.resource_path])
				assert_true(maxi(tex.get_width(), tex.get_height()) <= WEAPON_TEXTURE_MAX,
					"%s 텍스처 %dx%d <= %d" % [id, tex.get_width(), tex.get_height(),
						WEAPON_TEXTURE_MAX])
		root.free()
