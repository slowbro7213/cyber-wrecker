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
## 공격 동작 (Balance.SWING_* 비율로 공격 주기를 나눈다): 뒤로 높이 들어 올렸다가(천천히) 앞 아래로 내려치고(빠르게) 제자리로.
## 각도는 이 노드의 x 회전(도, +는 들어 올림), 위치는 손이 따라 움직이는 양(카메라 기준 m).
const RAISE_ANGLE := 60.0
const RAISE_OFFSET := Vector3(0.04, 0.16, 0.12)
const STRIKE_ANGLE := -55.0
const STRIKE_OFFSET := Vector3(-0.04, -0.08, -0.12)
const CANCEL_TIME := 0.15

var _visual: Node3D = null
var _bob: WeaponBob
var _pivot: Node3D
var _tween: Tween = null
var _rest_position := Vector3.ZERO


func _ready() -> void:
	_rest_position = position
	_bob = WeaponBob.new()
	add_child(_bob)
	_pivot = Node3D.new()
	_bob.add_child(_pivot)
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


## 공격 동작 1회 (cycle = 공격 주기, 초). 들어 올리기 → 내려치기(끝 = 피해 시점) → 되돌리기.
func play_swing(cycle: float) -> void:
	var windup := cycle * Balance.SWING_WINDUP_RATIO
	var strike := cycle * Balance.SWING_STRIKE_RATIO
	var recover := maxf(cycle - windup - strike, 0.01)
	_kill_tween()
	_tween = create_tween()
	_tween_pose(RAISE_ANGLE, RAISE_OFFSET, windup, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	_tween_pose(STRIKE_ANGLE, STRIKE_OFFSET, strike, Tween.TRANS_CUBIC, Tween.EASE_IN)
	_tween_pose(0.0, Vector3.ZERO, recover, Tween.TRANS_SINE, Tween.EASE_OUT)


## 이번 프레임의 수평 이동 속도 (m/s, 공중이면 0). 이동 중 들썩임에 쓴다.
func set_motion(speed: float) -> void:
	_bob.set_motion(speed)


## 휘두르기를 멈추고 제자리로.
func cancel_swing() -> void:
	_kill_tween()
	_tween = create_tween()
	_tween_pose(0.0, Vector3.ZERO, CANCEL_TIME, Tween.TRANS_SINE, Tween.EASE_OUT)


## 쉬는 자세가 아닌지 (테스트용)
func is_swinging() -> bool:
	return _tween != null and _tween.is_running()


func _tween_pose(angle: float, offset: Vector3, time: float, trans: Tween.TransitionType,
		ease_type: Tween.EaseType) -> void:
	_tween.tween_property(self, "rotation:x", deg_to_rad(angle), time).set_trans(trans).set_ease(ease_type)
	_tween.parallel().tween_property(self, "position", _rest_position + offset, time) 		.set_trans(trans).set_ease(ease_type)


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null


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
