class_name WeaponView
extends Node3D
## 1인칭 장착 무기 표시. 카메라 자식으로 붙고, 장착 무기가 바뀌면(progression_changed) 모양을 다시 만든다.
## WeaponDB 항목에 "model"(GLB 경로)이 있으면 그 메쉬를, 없으면 임시 상자를 그린다.
## 무기 모델 규약: 원점 = 손잡이 끝, 손잡이 = +Y, 머리 = 위쪽 끝, 머리 긴 축 = X, 길이 1 기준 ("model_scale"로 조정).

## 모델 축 → 화면 축: 손잡이(+Y)는 앞(-Z), 머리 긴 축(X)은 위(+Y)라서 내려치면 머리 면이 맞는다.
const MODEL_BASIS := Basis(Vector3(0, 1, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0))
## 쥐는 자세: 앞이 살짝 들리고 화면 중앙 쪽으로 기운다.
const HOLD_ROTATION := Vector3(0.61, 0.1, 0.0)  # 라디안 (약 35°, 6°)
## 손이 쥐는 지점(손잡이 끝에서 모델 길이 비율). 이 점이 이 노드 원점에 온다.
const GRIP := 0.12
const SWING_ANGLE := -70.0

var _visual: Node3D = null
var _pivot: Node3D


func _ready() -> void:
	_pivot = Node3D.new()
	add_child(_pivot)
	refresh()
	EventBus.progression_changed.connect(refresh)


## 장착 무기에 맞게 모양을 다시 만든다.
func refresh() -> void:
	if _visual != null:
		_visual.queue_free()
		_visual = null
	var w := WeaponDB.get_weapon(GameState.equipped_weapon)
	var path: String = w.get("model", "")
	var scene: PackedScene = null
	if path != "":
		scene = load(path) as PackedScene
	if scene != null:
		_visual = _make_model(scene, float(w.get("model_scale", 1.0)))
		_pivot.rotation = HOLD_ROTATION
	else:
		_visual = _make_box(int(w["tier"]), w["color"])
		_pivot.rotation = Vector3.ZERO
	_pivot.add_child(_visual)


## 내려치기 연출.
func play_swing() -> void:
	var tw := create_tween()
	rotation = Vector3.ZERO
	tw.tween_property(self, "rotation:x", deg_to_rad(SWING_ANGLE), 0.05)
	tw.tween_property(self, "rotation:x", 0.0, 0.12)


func _make_model(scene: PackedScene, scale_factor: float) -> Node3D:
	var model := scene.instantiate() as Node3D
	model.basis = MODEL_BASIS.scaled(Vector3.ONE * scale_factor)
	model.position = MODEL_BASIS.y * (-GRIP * scale_factor)
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return model


## TODO(기획): 모델이 없는 무기의 임시 표시.
func _make_box(tier: int, color: Color) -> Node3D:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.1 + tier * 0.03, 0.12 + tier * 0.03, 0.5 + tier * 0.08)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = 0.6
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	return mi
