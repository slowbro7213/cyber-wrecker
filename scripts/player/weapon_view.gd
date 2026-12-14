class_name WeaponView
extends Node3D
## 1인칭 장착 무기 표시. Player.head에 붙고 장착 무기가 바뀌면 모양을 다시 만든다.
## WeaponDB 항목에 "model"(GLB 경로)이 있으면 그 메쉬를, 없으면 임시 상자를 그린다.
## 무기 모델 규약: 원점 = 손잡이 끝, 손잡이 = +Y, 머리 = 위쪽 끝, 머리 긴 축 = X, 길이 1 기준 ("model_scale"로 조정).

## 모델 축 → 화면 축: 손잡이(+Y)는 앞(-Z), 머리 긴 축(X)은 위(+Y)라서 내려치면 머리 면이 맞는다.
const MODEL_BASIS := Basis(Vector3(0, 1, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0))
## 손이 쥐는 지점(손잡이 끝에서 모델 길이 비율). 이 점이 이 노드 원점에 온다.
const GRIP := 0.12
## 공격 동작은 AttackMotion 리소스 (SwingMotion 휘두르기 / ThrustMotion 찌르기, WeaponDB "attack_motion",
## 없으면 세로 내려치기). 동작이 무엇이든 자세 목록(AttackMotion.poses)을 차례로 재생만 한다.
const DEFAULT_MOTION := "res://resources/attack_motion/swing_vertical.tres"
## 화면 오른쪽으로 옮기는 양 (공격 반경 기준).
const CONTACT_RIGHT_RATIO := 1.5

var _visual: Node3D = null
var _bob: WeaponBob
var _pivot: Node3D
var _roll: Node3D   # 손잡이 축 굴림 (AttackMotion.hold_roll, 동작하는 동안 고정)
var _tween: Tween = null
var _rest_position := Vector3.ZERO
var _motion: AttackMotion
## 앞 공격 동작이 아직 이어지는 중인지 (찌르기: 박힌 채). 이때 오는 공격은 AttackMotion.chain_poses 로 잇는다.
var _is_engaged := false
var _contact_rng := RandomNumberGenerator.new()
var _contact_pose: AttackMotion.Pose
var _contact_tip := Vector3.UP
var _contact_sample := Vector2.ZERO
## 박혀 있는 동안에는 첫 타격의 원과 표본을 사용한다.
var _contact_scale := 0.0
var _is_chained_contact := false
var _previous_offset := Vector3.ZERO
var _contact_offset := Vector3.ZERO
var _pose_position := Vector3.ZERO:
	set(value):
		_pose_position = value
		_apply_position()
var _offset_mix := Vector2.ZERO:
	set(value):
		_offset_mix = value
		_apply_position()


func _ready() -> void:
	_rest_position = position
	_pose_position = position
	_bob = WeaponBob.new()
	add_child(_bob)
	_pivot = Node3D.new()
	_bob.add_child(_pivot)
	_roll = Node3D.new()
	_pivot.add_child(_roll)
	refresh()
	EventBus.progression_changed.connect(refresh)


## 장착 무기에 맞게 모양을 다시 만든다.
func refresh() -> void:
	if _visual != null:
		_visual.queue_free()
		_visual = null
	var w := WeaponDB.get_weapon(GameState.equipped_weapon)
	var motion_path: String = w.get("attack_motion", DEFAULT_MOTION)
	_motion = load(motion_path) as AttackMotion
	_is_engaged = false
	_roll.rotation_degrees = Vector3(0.0, 0.0, _motion.hold_roll)
	var path: String = w.get("model", "")
	var scene: PackedScene = null
	if path != "":
		scene = load(path) as PackedScene
	if scene != null:
		_visual = _make_model(scene, float(w.get("model_scale", 1.0)))
		_contact_tip = w.get("model_contact", Vector3.UP)
		_pivot.rotation_degrees = _motion.hold_rotation   # 쥐는 자세 (동작마다 다름)
	else:
		_visual = _make_box(int(w["tier"]), w["color"])
		_contact_tip = Vector3.FORWARD * ((_visual as MeshInstance3D).mesh as BoxMesh).size.z * 0.5
		_pivot.rotation = Vector3.ZERO
	_roll.add_child(_visual)


## 공격 동작 1회 (cycle = 공격 주기, 초). 자세 목록의 치기 끝 = 피해 시점 (Balance.swing_impact_delay).
## 앞 공격 동작이 이어지는 중이면 chain_poses, 아니면 poses. 끝나면 release_poses 로 제자리 (다음 공격이 오면 끊긴다).
func play_attack(cycle: float, radius := 0.0, distance := 1.0) -> void:
	var is_chained := _is_engaged
	var poses := _motion.chain_poses(cycle) if is_chained else _motion.poses(cycle)
	var release := _motion.release_poses()
	_kill_tween()
	_previous_offset = position - _pose_position
	_offset_mix = Vector2.RIGHT
	_is_chained_contact = is_chained
	if not is_chained:
		_contact_sample = Vector2.from_angle(_contact_rng.randf() * TAU) * sqrt(_contact_rng.randf())
		_contact_scale = radius / maxf(distance, 0.1)
	for pose in poses:
		if pose.is_impact:
			_contact_pose = pose
			break
	_contact_offset = _offset_at_contact(false)
	_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	var is_contact_phase := is_chained
	for pose in poses:
		is_contact_phase = is_contact_phase or pose.is_impact
		var is_rest := pose.rotation.is_zero_approx() and pose.offset.is_zero_approx()
		_tween_pose(pose, Vector2.DOWN if is_contact_phase and not is_rest else Vector2.ZERO)
		if pose.is_impact and not release.is_empty():   # 마무리가 없으면(휘두르기) 매번 처음부터
			_tween.tween_callback(_set_engaged.bind(true))
	for i in release.size():
		if i == release.size() - 1:   # 마지막 = 쉬는 자세로 빠지기 시작
			_tween.tween_callback(_set_engaged.bind(false))
		_tween_pose(release[i], Vector2.ZERO if i == release.size() - 1 else Vector2.DOWN)


## 치명타 여부를 반영하고, 새 동작은 첫 타격 순간의 조준 거리로 원을 확정한다.
func resolve_contact(is_crit: bool, radius: float, distance: float) -> void:
	if _contact_pose == null or not is_attacking():
		return
	if not _is_chained_contact:
		_contact_scale = radius / maxf(distance, 0.1)
	_contact_offset = _offset_at_contact(is_crit)
	rotation_degrees = _contact_pose.rotation
	_pose_position = _rest_position + _contact_pose.offset
	_offset_mix = Vector2.DOWN


func _offset_at_contact(is_crit: bool) -> Vector3:
	if _contact_scale <= 0.0:
		return Vector3.ZERO
	var tip := _pivot.transform * _roll.transform * _visual.transform * _contact_tip
	var strike_basis := Basis.from_euler(_contact_pose.rotation * (PI / 180.0))
	var contact := _rest_position + _contact_pose.offset + strike_basis * (_bob.transform * tip)
	# 같은 화면 크기가 되도록 무기 끝과 조준점의 깊이 비율을 곱한다.
	var projected_radius := _contact_scale * maxf(-contact.z, 0.0)
	var sample := Vector2.RIGHT * CONTACT_RIGHT_RATIO
	if not is_crit:
		sample += _contact_sample
	var target := sample * projected_radius
	return Vector3(target.x - contact.x, target.y - contact.y, 0.0)


## 장착 무기의 공격 동작 (테스트용)
func attack_motion() -> AttackMotion:
	return _motion


## 손잡이 축 굴림 (도, 테스트용)
func handle_roll() -> float:
	return _roll.rotation_degrees.z


## 이번 프레임의 수평 이동 속도 (m/s, 공중이면 0). 이동 중 들썩임에 쓴다.
func set_motion(speed: float) -> void:
	_bob.set_motion(speed)


## 공격 동작을 멈추고 바로 쉬는 자세로 (작업 중단 시). 트윈을 쓰지 않아 일시정지 중에도 즉시 적용된다.
func reset_pose() -> void:
	_kill_tween()
	rotation_degrees = Vector3.ZERO
	_contact_pose = null
	_offset_mix = Vector2.ZERO
	_pose_position = _rest_position


## 쉬는 자세가 아닌지 (테스트용)
func is_attacking() -> bool:
	return _tween != null and _tween.is_running()


## 쉬는 자세에 있는지 (테스트용)
func is_at_rest() -> bool:
	return rotation_degrees.is_zero_approx() and position.is_equal_approx(_rest_position)


## 앞 공격 동작이 이어지는 중인지 (테스트용)
func is_engaged() -> bool:
	return _is_engaged


## 자세 하나로 옮겨 간다.
func _tween_pose(pose: AttackMotion.Pose, mix: Vector2) -> void:
	_tween.tween_property(self, "rotation_degrees", pose.rotation, pose.time) \
		.set_trans(pose.trans).set_ease(pose.ease_type)
	_tween.parallel().tween_property(self, "_pose_position", _rest_position + pose.offset, pose.time) \
		.set_trans(pose.trans).set_ease(pose.ease_type)
	_tween.parallel().tween_property(self, "_offset_mix", mix, pose.time) \
		.set_trans(pose.trans).set_ease(pose.ease_type)


func _apply_position() -> void:
	position = _pose_position + _previous_offset * _offset_mix.x + _contact_offset * _offset_mix.y


func _set_engaged(value: bool) -> void:
	_is_engaged = value


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
	_is_engaged = false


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
