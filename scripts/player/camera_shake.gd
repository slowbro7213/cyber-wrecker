class_name CameraShake
extends Node
## 카메라 흔들림 컴포넌트. 대상 카메라의 h_offset/v_offset 만 움직이므로 조준 레이(카메라 변환 기준)는 흔들리지 않는다.
## 세기(trauma, 0~1)를 더하면 초당 DECAY 만큼 줄어들고, 화면 이동량은 세기에 비례한다.

## 세기 1일 때 화면 이동량 (m, 카메라 기준)
const MAX_OFFSET := 0.05
## 초당 줄어드는 세기
const DECAY := 3.0

var trauma := 0.0

var _camera: Camera3D


func setup(camera: Camera3D) -> void:
	_camera = camera


## 흔들림 세기를 더한다 (최대 1).
func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)


func _process(delta: float) -> void:
	if _camera == null:
		return
	if trauma <= 0.0:
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0
		return
	trauma = maxf(0.0, trauma - delta * DECAY)
	_camera.h_offset = randf_range(-1.0, 1.0) * trauma * MAX_OFFSET
	_camera.v_offset = randf_range(-1.0, 1.0) * trauma * MAX_OFFSET
