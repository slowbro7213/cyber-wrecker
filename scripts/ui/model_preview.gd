class_name ModelPreview
extends SubViewportContainer
## UI 안에 3D 모델(PackedScene)을 돌려 보여 주는 미리보기 칸. 자기 월드(own_world_3d)에 카메라·조명을 따로 두므로
## 게임 장면의 조명과 섞이지 않는다. 모델의 경계 상자에 맞춰 카메라 거리를 잡고, 세로축으로 천천히 돈다.
## 배경은 투명이라 뒤에 깔린 색(ItemCard 미리보기 바탕)이 보인다. 무엇을 보여 줄지는 호출부가 정한다.

## 초당 회전 (라디안)
const SPIN_SPEED := 0.6
const FOV := 30.0
## 화면에 맞출 때의 여유 (1 = 꽉 참)
const FIT_MARGIN := 1.1

var _viewport: SubViewport
var _turntable: Node3D
var _camera: Camera3D
## 돌아도 변하지 않는 크기: 세로 반높이, 세로축에서 가장 먼 거리
var _half_height := 0.5
var _radius := 0.5


## tilt = 모델을 턴테이블에 올리기 전 기울기 (예: 길쭉한 무기를 비스듬히 눕힌다).
func _init(scene: PackedScene, tilt := Basis.IDENTITY) -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_viewport)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	_viewport.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, 35, 0)
	key.light_energy = 1.3
	_viewport.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 200, 0)
	rim.light_energy = 0.5
	_viewport.add_child(rim)

	_turntable = Node3D.new()
	_viewport.add_child(_turntable)
	var model := scene.instantiate() as Node3D
	if model != null:
		var holder := Node3D.new()
		holder.basis = tilt
		holder.add_child(model)
		_turntable.add_child(holder)
		# 모델 경계 상자의 중심을 턴테이블 축에 맞춘다
		var box := _local_aabb(holder, holder.transform)
		holder.position = -box.get_center()
		_half_height = maxf(box.size.y * 0.5, 0.01)
		_radius = maxf(Vector2(box.size.x, box.size.z).length() * 0.5, 0.01)

	_camera = Camera3D.new()
	_camera.fov = FOV
	_viewport.add_child(_camera)
	resized.connect(_frame_camera)
	_frame_camera()


func _process(delta: float) -> void:
	_turntable.rotate_y(SPIN_SPEED * delta)


## 미리보기 안의 모델 (테스트용)
func turntable() -> Node3D:
	return _turntable


## 세로축으로 돌아도 화면에 들어오게 거리를 잡는다: 세로는 반높이, 가로는 회전 반경 기준.
## 모델 앞면이 카메라 쪽으로 radius 만큼 다가올 수 있으므로 그만큼 더 물러선다.
func _frame_camera() -> void:
	var tan_v := tan(deg_to_rad(FOV) * 0.5)
	var aspect := size.x / size.y if size.y > 0.0 else 1.0
	var tan_h := tan_v * aspect
	var dist := maxf(_half_height / tan_v, _radius / tan_h) * FIT_MARGIN + _radius
	_camera.position = Vector3(0, 0, dist)
	_camera.near = maxf(dist - _radius * 2.0, 0.01)
	_camera.far = dist + _radius * 2.0


## node 아래 모든 메쉬의 경계 상자 (xform = node 기준 좌표로의 변환)
static func _local_aabb(node: Node3D, xform: Transform3D) -> AABB:
	var result := AABB()
	var first := true
	var vi := node as VisualInstance3D
	if vi != null:
		var b := xform * vi.get_aabb()
		result = b
		first = false
	for child in node.get_children():
		var n := child as Node3D
		if n == null:
			continue
		var b := _local_aabb(n, xform * n.transform)
		if b.size == Vector3.ZERO:
			continue
		if first:
			result = b
			first = false
		else:
			result = result.merge(b)
	return result
