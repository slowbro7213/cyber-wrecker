class_name SurfaceMaterials
extends RefCounted
## 벽·천장 겹 조각의 표면 머티리얼. assets/materials 의 .tres 를 바탕으로 표면 종류(skin)별 머티리얼을 만들어 캐시한다.
## 모두 interior_surface 셰이더(월드 투영)를 쓰므로 조각 크기와 무관하게 공유된다.
## skin:
##   "bare_wall"    모든 면 내장 안 된 벽면
##   "facade"       face_dir 쪽 면만 외벽 마감, 나머지 내장 안 된 벽면
##   "finish"       face_dir 쪽 면만 내장(벽지·걸레받이), 나머지 내장 안 된 벽면
##   "slab_bare"    내장 안 된 슬래브 (윗면 맨바닥, 아랫면 맨천장, 옆면 노출 콘크리트)
##   "slab_floor"   slab_bare + 윗면 바닥 마감
##   "slab_ceiling" slab_bare + 아랫면 천장 마감
##   "facade_all"   모든 옆면 외벽 마감 (외피)
##   "core_wall"    계단홀 벽 (도장 + 징두리)
##   "core_facade"  core_wall + face_dir 쪽 면만 외벽 마감 (건물 바깥에 닿는 코어 벽)
##   "core_slab"    계단홀 슬래브·계단 (윗면 테라조, 아랫면 천장 마감)

const MAT_DIR := "res://assets/materials/"
const BARE_WALL := MAT_DIR + "interior/MAT_Int_Bare_Wall.tres"
const BARE_SLAB := MAT_DIR + "interior/MAT_Int_Bare_Slab.tres"
## 손상 머티리얼 = 같은 이름 + 접미사 (각 .tres 옆에 있다)
const DAMAGED_SUFFIX := "_Damaged"
## 내장 벽 마감 (셰이더 머티리얼의 side 세트를 face 세트로 옮긴다)
const FINISH_WALL := MAT_DIR + "interior/MAT_Int_Wall_Wallpaper.tres"
## 세대 슬래브 (top = 바닥 마감, bottom = 천장 마감)
const UNIT_SLAB := MAT_DIR + "interior/MAT_Int_Slab_Unit.tres"
## 계단홀(코어) 벽·바닥
const CORE_WALL := MAT_DIR + "interior/MAT_Int_Wall_PlasterMint.tres"
const CORE_SLAB := MAT_DIR + "interior/MAT_Int_Floor_Terrazzo.tres"
## 외벽 마감 (외관 키트 ORM 머티리얼의 텍스처를 face 세트로 쓴다). 색은 띠 재질(band)의 albedo_color
const FACADE := MAT_DIR + "apartment/MAT_Panel_Cream.tres"
const FACADE_DIR := MAT_DIR + "apartment/"
## 외벽 텍스처 한 장의 월드 크기 (외관 키트 모듈 폭 × 층고, tools/blender/apartment_kit/texgen.py)
const FACADE_TILE := Vector2(2.8, 3.075)

const SET_PARAMS := ["albedo", "normal", "orm", "tile", "tint"]
## 내장 마감에서 함께 옮길 걸레받이·징두리 설정 (셰이더는 face 세트에만 적용한다)
const FINISH_TRIM_PARAMS := ["baseboard_color", "baseboard_height", "dado_enabled", "dado_tint",
	"dado_height", "dado_line_color", "dado_line_width"]

var _cache := {}


## skin 머티리얼. face_dir 는 facade/finish 의 마감 면이 향하는 월드 방향 (그 외 skin 은 무시).
## band 는 외벽 마감(facade, facade_all, core_facade)의 색 띠 재질 이름 (FacadeDB, 빈 값 = FACADE 색).
func get_material(skin: String, face_dir: Vector3, damaged: bool, band: String = "") -> Material:
	var key := "%s|%s|%s|%s" % [skin, str(face_dir), str(damaged), band]
	if not _cache.has(key):
		_cache[key] = _build(skin, face_dir, damaged, band)
	return _cache[key]


func _build(skin: String, face_dir: Vector3, damaged: bool, band: String) -> Material:
	match skin:
		"bare_wall":
			return _load(BARE_WALL, damaged)
		"slab_bare":
			return _load(BARE_SLAB, damaged)
		"facade":
			var m := _dup(BARE_WALL, damaged)
			_set_facade(m, "face", band)
			_enable_face(m, face_dir)
			return m
		"facade_all":
			var m := _dup(BARE_WALL, damaged)
			_set_facade(m, "side", band)
			return m
		"core_wall":
			return load(CORE_WALL) as ShaderMaterial
		"core_facade":
			var m := (load(CORE_WALL) as ShaderMaterial).duplicate() as ShaderMaterial
			_set_facade(m, "face", band)
			_enable_face(m, face_dir)
			m.set_shader_parameter("trim_on_face", false)   # 징두리·걸레받이는 홀 쪽(도장)에
			return m
		"core_slab":
			return load(CORE_SLAB) as ShaderMaterial
		"finish":
			var m := _dup(BARE_WALL, damaged)
			var src := load(FINISH_WALL) as ShaderMaterial
			_copy_set(m, src, "side", "face")
			for p: String in FINISH_TRIM_PARAMS:
				var v: Variant = src.get_shader_parameter(p)
				if v != null:
					m.set_shader_parameter(p, v)
			_enable_face(m, face_dir)
			return m
		"slab_floor":
			var m := _dup(BARE_SLAB, damaged)
			_copy_set(m, load(UNIT_SLAB) as ShaderMaterial, "top", "top")
			return m
		"slab_ceiling":
			var m := _dup(BARE_SLAB, damaged)
			_copy_set(m, load(UNIT_SLAB) as ShaderMaterial, "bottom", "bottom")
			return m
	push_error("SurfaceMaterials: 알 수 없는 skin '%s'" % skin)
	return _load(BARE_WALL, damaged)


static func _load(path: String, damaged: bool) -> ShaderMaterial:
	return load(path.replace(".tres", DAMAGED_SUFFIX + ".tres") if damaged else path) as ShaderMaterial


static func _dup(path: String, damaged: bool) -> ShaderMaterial:
	return _load(path, damaged).duplicate() as ShaderMaterial


static func _copy_set(dst: ShaderMaterial, src: ShaderMaterial, from_set: String, to_set: String) -> void:
	for p: String in SET_PARAMS:
		var v: Variant = src.get_shader_parameter("%s_%s" % [from_set, p])
		if v != null:
			dst.set_shader_parameter("%s_%s" % [to_set, p], v)


## 외벽 마감 텍스처를 to_set 세트(side 또는 face)에 넣는다. 색은 band 재질(없으면 FACADE)의 albedo_color
static func _set_facade(m: ShaderMaterial, to_set: String, band: String = "") -> void:
	var src := load(FACADE) as BaseMaterial3D
	m.set_shader_parameter(to_set + "_albedo", src.albedo_texture)
	m.set_shader_parameter(to_set + "_normal", src.normal_texture)
	m.set_shader_parameter(to_set + "_orm", (src as ORMMaterial3D).orm_texture if src is ORMMaterial3D else null)
	var tint := src.albedo_color
	if not band.is_empty():
		tint = (load(FACADE_DIR + band + ".tres") as BaseMaterial3D).albedo_color
	m.set_shader_parameter(to_set + "_tint", tint)
	m.set_shader_parameter(to_set + "_tile", FACADE_TILE)


static func _enable_face(m: ShaderMaterial, face_dir: Vector3) -> void:
	m.set_shader_parameter("face_enabled", true)
	m.set_shader_parameter("face_dir", face_dir)
