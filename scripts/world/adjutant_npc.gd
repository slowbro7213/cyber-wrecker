class_name AdjutantNpc
extends StaticBody3D
## 캠프의 AI 부관 로봇. 조준 후 좌클릭하면 clicked 발신 → 캠프 메뉴(스킬트리/청구/상태)를 연다.
## 좌클릭 대상 공통 규약: Layers.CLICKABLE 레이어 + click() + click_prompt().

signal clicked

var _head: Node3D
var _time := 0.0


func _ready() -> void:
	collision_layer = Layers.WORLD | Layers.CLICKABLE
	collision_mask = 0

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.8, 2.0, 0.8)
	col.shape = shape
	col.position.y = 1.0
	add_child(col)

	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.82, 0.84, 0.86)
	body_mat.metallic = 0.5
	body_mat.roughness = 0.4
	add_child(_box(Vector3(0.6, 1.0, 0.4), Vector3(0, 0.95, 0), body_mat))
	add_child(_box(Vector3(0.18, 0.5, 0.18), Vector3(-0.15, 0.25, 0), body_mat))
	add_child(_box(Vector3(0.18, 0.5, 0.18), Vector3(0.15, 0.25, 0), body_mat))

	_head = Node3D.new()
	_head.position.y = 1.7
	add_child(_head)
	_head.add_child(_box(Vector3(0.42, 0.34, 0.36), Vector3.ZERO, body_mat))
	var eye_mat := StandardMaterial3D.new()
	eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eye_mat.albedo_color = Color(0.3, 0.9, 1.0)
	# -Z 가 정면
	_head.add_child(_box(Vector3(0.32, 0.06, 0.02), Vector3(0, 0.03, -0.185), eye_mat))

	var label := Label3D.new()
	label.text = tr("UI_ADJUTANT_LABEL")
	label.font = UiKit.font()
	label.font_size = 48
	label.outline_size = 8
	label.pixel_size = 0.005
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color(0.6, 0.9, 1.0)
	label.position.y = 2.35
	add_child(label)


func _process(delta: float) -> void:
	_time += delta
	_head.position.y = 1.7 + sin(_time * 2.0) * 0.02


func click() -> void:
	clicked.emit()


func click_prompt() -> String:
	return tr("UI_ADJUTANT_PROMPT")


static func _box(box_size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = box_size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	return mi
