class_name CameraShake
extends Node
## 화면 흔들림 컴포넌트. 대상 카메라를 조금 회전시켜 화면 전체(월드·1인칭 무기)를 고르게 흔들고,
## 묶은 CanvasLayer(HUD)도 같은 화면 이동량만큼 옮긴다. 그래서 조준점은 늘 실제 조준 방향 위에 있다.
## 조준 레이는 흔들리지 않는 부모(Player.head) 기준이므로 흔들림이 조준에 영향을 주지 않는다.
## 세기(trauma, 0~1)를 더하면 초당 DECAY 만큼 줄어든다. 더할 때마다 한 방향으로 튀고(kick) 떨림(noise)이 이어진다.

## 세기 1일 때 떨림 최대 각 (도)
const MAX_ANGLE := 3.0
## 더한 세기 1당 처음 튀는 각 (도)
const KICK_ANGLE := 1.5
## 초당 줄어드는 세기
const DECAY := 2.0
## 튄 각이 잦아드는 빠르기 (1/초, 지수 감쇠)
const KICK_DECAY := 14.0
## 떨림 빠르기 (노이즈 주파수, 초당)
const NOISE_SPEED := 18.0

var trauma := 0.0

var _camera: Camera3D
var _canvases: Array[CanvasLayer] = []
var _kick := Vector2.ZERO   # (pitch, yaw) 도
var _time := 0.0
var _noise := FastNoiseLite.new()


func _ready() -> void:
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 1.0
	_noise.seed = randi()


func setup(camera: Camera3D) -> void:
	_camera = camera


## 함께 흔들 화면 레이어 (HUD). 화면에서 월드가 움직인 만큼 offset 을 옮긴다.
func bind_canvas(layer: CanvasLayer) -> void:
	if not _canvases.has(layer):
		_canvases.append(layer)


## 흔들림 세기를 더한다 (최대 1). 더한 만큼 무작위 방향(아래쪽 위주)으로 한 번 튄다.
func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)
	var dir := Vector2(randf_range(-1.0, -0.4), randf_range(-0.6, 0.6)).normalized()
	_kick = (_kick + dir * amount * KICK_ANGLE).limit_length(KICK_ANGLE)


## 지금 흔들린 각 (pitch, yaw, 도)
func angles() -> Vector2:
	return Vector2(_camera.rotation_degrees.x, _camera.rotation_degrees.y) if _camera != null else Vector2.ZERO


func _process(delta: float) -> void:
	if _camera == null:
		return
	if trauma <= 0.0 and _kick.is_zero_approx():
		_apply(Vector2.ZERO)
		return
	_time += delta
	trauma = maxf(0.0, trauma - delta * DECAY)
	_kick *= exp(-KICK_DECAY * delta)
	if _kick.length() < 0.01:
		_kick = Vector2.ZERO
	var t := _time * NOISE_SPEED
	var wobble := Vector2(_noise.get_noise_2d(t, 0.0), _noise.get_noise_2d(0.0, t)).clampf(-1.0, 1.0)
	_apply(_kick + wobble * trauma * MAX_ANGLE)


## 카메라를 (pitch, yaw) 도만큼 돌리고, 묶은 레이어를 그 화면 이동량만큼 옮긴다.
func _apply(deg: Vector2) -> void:
	_camera.rotation_degrees = Vector3(deg.x, deg.y, 0.0)
	if _canvases.is_empty():
		return
	var offset := screen_offset(deg, _camera.fov, _camera.get_viewport().get_visible_rect().size.y)
	for layer in _canvases:
		if is_instance_valid(layer):
			layer.offset = offset


## 카메라가 (pitch, yaw) 도 돌았을 때 원래 화면 중앙에 있던 점이 화면에서 옮겨 간 양 (px, 세로 시야각 기준).
static func screen_offset(deg: Vector2, fov: float, height: float) -> Vector2:
	if deg.is_zero_approx():
		return Vector2.ZERO
	var focal := height * 0.5 / tan(deg_to_rad(fov) * 0.5)
	return Vector2(tan(deg_to_rad(deg.y)), tan(deg_to_rad(deg.x))) * focal
