class_name Fabricator
extends StaticBody3D
## 캠프의 제조기 (AI 부관 옆). 조준 후 좌클릭하면 clicked 발신 → 무기 제조 UI 를 연다.
## 무기 제조는 스킬 '제조술'(SkillTreeDB.FEATURE_WEAPON_CRAFTING)을 습득해야 해금된다. 잠금 판단과 처리는 main 이 한다.
## 좌클릭 대상 공통 규약: Layers.CLICKABLE 레이어 + click() + click_prompt().

signal clicked

const BODY_SIZE := Vector3(1.4, 1.2, 0.9)

var _lamp_mat: StandardMaterial3D


func _ready() -> void:
	collision_layer = Layers.WORLD | Layers.CLICKABLE
	collision_mask = 0

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(BODY_SIZE.x, 1.8, BODY_SIZE.z)
	col.shape = shape
	col.position.y = 0.9
	add_child(col)

	var body_mat := StaticGeo.material(Color(0.32, 0.34, 0.36))
	var trim_mat := StaticGeo.material(Color(0.85, 0.6, 0.15))
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.25, 0.4, 0.45, 0.6)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_lamp_mat = StandardMaterial3D.new()
	_lamp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# -Z 가 정면 (작업창·램프 쪽)
	add_child(_box(BODY_SIZE, Vector3(0, BODY_SIZE.y * 0.5, 0), body_mat))                       # 본체
	add_child(_box(Vector3(1.0, 0.5, 0.05), Vector3(0, 0.75, -BODY_SIZE.z * 0.5 - 0.01), glass_mat))  # 작업창
	add_child(_box(Vector3(1.5, 0.08, 1.0), Vector3(0, BODY_SIZE.y + 0.04, 0), trim_mat))         # 상판
	add_child(_box(Vector3(0.12, 0.6, 0.12), Vector3(-0.45, BODY_SIZE.y + 0.38, 0.2), body_mat))  # 로봇 팔 기둥
	add_child(_box(Vector3(0.6, 0.1, 0.1), Vector3(-0.2, BODY_SIZE.y + 0.68, 0.2), body_mat))     # 로봇 팔
	add_child(_box(Vector3(0.12, 0.12, 0.05), Vector3(0.5, 1.05, -BODY_SIZE.z * 0.5 - 0.01), _lamp_mat))  # 상태 램프

	var label := Label3D.new()
	label.text = tr("UI_FABRICATOR_LABEL")
	label.font = UiKit.font()
	label.font_size = 48
	label.outline_size = 8
	label.pixel_size = 0.005
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color(1.0, 0.8, 0.4)
	label.position.y = 2.2
	add_child(label)

	EventBus.progression_changed.connect(_update_lamp)
	_update_lamp()


func click() -> void:
	clicked.emit()


func click_prompt() -> String:
	if is_unlocked():
		return tr("UI_FABRICATOR_PROMPT")
	return tr("UI_FABRICATOR_LOCKED") % SkillTreeDB.feature_skill_name(SkillTreeDB.FEATURE_WEAPON_CRAFTING)


func is_unlocked() -> bool:
	return GameState.has_feature(SkillTreeDB.FEATURE_WEAPON_CRAFTING)


## 상태 램프: 해금되면 초록, 잠겨 있으면 빨강
func _update_lamp() -> void:
	_lamp_mat.albedo_color = Color(0.3, 1.0, 0.45) if is_unlocked() else Color(1.0, 0.25, 0.2)


static func _box(box_size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = box_size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	return mi
