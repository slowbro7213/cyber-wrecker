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


func test_shake_rotates_camera_and_moves_canvas_then_settles() -> void:
	var layer: CanvasLayer = autofree(CanvasLayer.new())
	add_child(layer)
	_shake.bind_canvas(layer)
	_shake.add_trauma(5.0)
	assert_eq(_shake.trauma, 1.0, "세기는 1까지")
	_shake._process(0.02)
	var deg := _shake.angles()
	assert_false(deg.is_zero_approx(), "카메라가 돈다")
	assert_lte(deg.length(), CameraShake.MAX_ANGLE * sqrt(2.0) + CameraShake.KICK_ANGLE)
	var expected := CameraShake.screen_offset(deg, _camera.fov, _camera.get_viewport().get_visible_rect().size.y)
	assert_almost_eq(layer.offset, expected, Vector2(0.01, 0.01), "화면 레이어는 월드가 움직인 만큼 옮긴다")
	for i in 60:
		_shake._process(1.0 / 30.0)
	assert_eq(_shake.trauma, 0.0)
	assert_eq(_camera.rotation, Vector3.ZERO, "흔들림이 끝나면 제자리")
	assert_eq(layer.offset, Vector2.ZERO)


func test_screen_offset_follows_rotation_direction() -> void:
	var h := 1080.0
	assert_eq(CameraShake.screen_offset(Vector2.ZERO, 80.0, h), Vector2.ZERO)
	var left := CameraShake.screen_offset(Vector2(0.0, 1.0), 80.0, h)
	assert_gt(left.x, 0.0, "왼쪽으로 돌면 앞의 점은 화면 오른쪽으로")
	var up := CameraShake.screen_offset(Vector2(1.0, 0.0), 80.0, h)
	assert_gt(up.y, 0.0, "위로 돌면 앞의 점은 화면 아래로")
	# 1도 ≈ 초점거리 × tan(1°)
	assert_almost_eq(left.x, h * 0.5 / tan(deg_to_rad(40.0)) * tan(deg_to_rad(1.0)), 0.001)


func test_canvas_offset_keeps_crosshair_on_aim_point() -> void:
	_camera.current = true
	_camera.global_position = Vector3.ZERO
	var aim_point := Vector3(0.0, 0.0, -10.0)   # 흔들림 없는 시점의 화면 중앙
	_camera.rotation_degrees = Vector3(1.5, -2.0, 0.0)
	var size := _camera.get_viewport().get_visible_rect().size
	var on_screen := _camera.unproject_position(aim_point)
	var offset := CameraShake.screen_offset(Vector2(1.5, -2.0), _camera.fov, size.y)
	assert_almost_eq(on_screen, size * 0.5 + offset, Vector2(0.5, 0.5), "옮긴 조준점 = 실제 조준 방향이 화면에 비친 곳")
