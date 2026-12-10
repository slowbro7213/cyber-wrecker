extends SceneTree
## 자원 픽업 돌 GLB(외부 제공, 이미지 내장)를 프로젝트 에셋 규칙(AGENTS.md §9.2·§9.3)에 맞춘다.
##   G="C:/Program Files/Godot/Godot.exe"
##   "$G" --headless --path . -s res://tools/pickups/build_pickup_assets.gd
##   "$G" --headless --path . --import
##   "$G" --headless --path . -s res://tools/pickups/build_pickup_assets.gd   # 텍스처 .import 3D 설정
##   "$G" --headless --path . --import
## (멱등. GLB를 바꾸거나 추가하면 STONES 를 고치고 위 순서로 다시 실행한다.)
##
## 하는 일 (GLB 원본은 고치지 않는다):
##   * GLB 내장 기본색 이미지 → assets/textures/pickups/T_<이름>_BC.png (TEXTURE_SIZE², 소형 소품 예산)
##   * 재질 → assets/materials/pickups/MAT_<이름>.tres (GLB 재질 값 복사 + 위 텍스처)
##   * <glb>.import: 내장 이미지 버림(embedded_image_handling=0), GLB 재질(이름이 자동 생성 UUID)을
##     MAT_<이름>.tres 로 연결(use_external). tools/blender/common/godot_import.py 는 재질 이름이
##     .tres 이름과 같아야 해서 이 GLB들에는 쓰지 않는다.
##   * T_*.png.import 가 있으면 3D 설정(VRAM 압축 + 밉맵). 헤드리스 가져오기는 3D 용도를 감지하지 못한다.

const STONES := [
	{"glb": "res://assets/models/pickups/SM_Stone01.glb", "name": "Stone01"},
	{"glb": "res://assets/models/pickups/SM_Stone02.glb", "name": "Stone02"},
	{"glb": "res://assets/models/pickups/SM_Stone03.glb", "name": "Stone03"},
]
const TEXTURE_DIR := "res://assets/textures/pickups/"
const MATERIAL_DIR := "res://assets/materials/pickups/"
## 소형 소품 텍스처 한 변 (AGENTS.md §9.3 예산 512² 이하)
const TEXTURE_SIZE := 512


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEXTURE_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MATERIAL_DIR))
	var failed := false
	for stone: Dictionary in STONES:
		failed = not _build(stone["glb"], stone["name"]) or failed
	quit(1 if failed else 0)


func _build(glb: String, asset_name: String) -> bool:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path(glb), state) != OK:
		push_error("GLB를 읽지 못함: %s" % glb)
		return false
	var materials := state.get_materials()
	var images := state.get_images()
	if materials.size() != 1 or images.size() != 1:
		push_error("%s: 재질·이미지가 1개씩이어야 함 (재질 %d, 이미지 %d)" % [glb, materials.size(),
			images.size()])
		return false
	var source := materials[0] as BaseMaterial3D
	var texture_path := TEXTURE_DIR + "T_%s_BC.png" % asset_name
	var material_path := MATERIAL_DIR + "MAT_%s.tres" % asset_name

	var image := images[0].get_image()
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGB8)
	image.resize(TEXTURE_SIZE, TEXTURE_SIZE, Image.INTERPOLATE_LANCZOS)
	image.save_png(ProjectSettings.globalize_path(texture_path))
	_write_text(material_path, _material_text(asset_name, source, texture_path))
	_patch_scene_import(glb + ".import", source.resource_name, material_path)
	_patch_texture_import(texture_path + ".import")
	print("%s → %s, %s" % [glb, texture_path, material_path])
	return true


func _material_text(asset_name: String, source: BaseMaterial3D, texture_path: String) -> String:
	var c := source.albedo_color
	return "\n".join([
		"[gd_resource type=\"StandardMaterial3D\" format=3]",
		"",
		"[ext_resource type=\"Texture2D\" path=\"%s\" id=\"1_bc\"]" % texture_path,
		"",
		"[resource]",
		"resource_name = \"MAT_%s\"" % asset_name,
		"cull_mode = %d" % source.cull_mode,
		"albedo_color = Color(%.3f, %.3f, %.3f, 1)" % [c.r, c.g, c.b],
		"albedo_texture = ExtResource(\"1_bc\")",
		"metallic = %.3f" % source.metallic,
		"metallic_specular = %.3f" % source.metallic_specular,
		"roughness = %.3f" % source.roughness,
		"",
	])


func _patch_scene_import(import_path: String, gltf_material: String, material_path: String) -> void:
	var text := _read_text(import_path)
	text = _set_param(text, "gltf/embedded_image_handling", "0")
	var block := "\n".join([
		"_subresources={",
		"\"materials\": {",
		"\"%s\": {" % gltf_material,
		"\"use_external/enabled\": true,",
		"\"use_external/fallback_path\": \"%s\"," % material_path,
		"\"use_external/path\": \"%s\"" % material_path,
		"}",
		"}",
		"}",
	])
	var re := RegEx.create_from_string("(?s)_subresources=\\{.*?\\n\\}(?=\\ngltf/)|_subresources=\\{\\}")
	text = re.sub(text, block)
	_write_text(import_path, text)


func _patch_texture_import(import_path: String) -> void:
	if not FileAccess.file_exists(import_path):
		print("  %s 없음: --import 후 다시 실행" % import_path)
		return
	var text := _read_text(import_path)
	text = _set_param(text, "compress/mode", "2")
	text = _set_param(text, "compress/normal_map", "0")
	text = _set_param(text, "mipmaps/generate", "true")
	text = _set_param(text, "detect_3d/compress_to", "0")
	_write_text(import_path, text)


func _set_param(text: String, key: String, value: String) -> String:
	var re := RegEx.create_from_string("(?m)^%s=.*$" % key.replace("/", "\\/"))
	return re.sub(text, "%s=%s" % [key, value])


func _read_text(path: String) -> String:
	return FileAccess.get_file_as_string(path)


func _write_text(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()
