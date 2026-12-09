extends GutTest
## 공격 화면 반응: CameraShake, ImpactFeedback, ImpactFeedbackPlayer

var _camera: Camera3D
var _shake: CameraShake
var _attack: AttackController
var _player: ImpactFeedbackPlayer


func before_each() -> void:
	_camera = autofree(Camera3D.new())
	add_child(_camera)
	_shake = autofree(CameraShake.new())
	add_child(_shake)
	_shake.setup(_camera)
	_attack = autofree(AttackController.new())   # setup 없이 시그널만 쓴다
	_player = autofree(ImpactFeedbackPlayer.new())
	add_child(_player)
	_player.setup(_attack, _shake)


func test_feedback_strength_order() -> void:
	assert_gt(_player.hit.shake, 0.0, "일반 타격도 약간 흔든다")
	assert_gt(_player.crit.shake, _player.hit.shake, "치명타는 더 크게")
	assert_gt(_player.shockwave.shake, _player.crit.shake, "충격파는 더 크게")


func test_struck_adds_hit_or_crit_shake() -> void:
	_attack.struck.emit(Vector3.ZERO, false)
	assert_almost_eq(_shake.trauma, _player.hit.shake, 0.0001)
	_shake.trauma = 0.0
	_attack.struck.emit(Vector3.ZERO, true)
	assert_almost_eq(_shake.trauma, _player.crit.shake, 0.0001)


func test_shockwave_adds_on_top_of_crit() -> void:
	_attack.struck.emit(Vector3.ZERO, true)
	_attack.shockwave_fired.emit(Vector3.ZERO, 1.0)
	assert_almost_eq(_shake.trauma, minf(1.0, _player.crit.shake + _player.shockwave.shake), 0.0001)


func test_drone_damage_does_not_shake() -> void:
	EventBus.damage_dealt.emit(Vector3.ZERO, 10, true, true)
	EventBus.shockwave_triggered.emit(Vector3.ZERO, 1.0)   # 플레이어 공격 시그널이 아니면 무시
	assert_eq(_shake.trauma, 0.0)


func test_shake_offsets_camera_then_settles() -> void:
	_shake.add_trauma(5.0)
	assert_eq(_shake.trauma, 1.0, "세기는 1까지")
	_shake._process(0.01)
	assert_true(absf(_camera.h_offset) <= CameraShake.MAX_OFFSET)
	assert_true(absf(_camera.v_offset) <= CameraShake.MAX_OFFSET)
	for i in 30:
		_shake._process(1.0 / 30.0)
	assert_eq(_shake.trauma, 0.0)
	assert_eq(_camera.h_offset, 0.0, "흔들림이 끝나면 제자리")
	assert_eq(_camera.v_offset, 0.0)
