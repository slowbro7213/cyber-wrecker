extends Node
## 자원 픽업 렌더링 벤치마크 본체. 진입점·옵션은 run_pickup_bench.gd 참조.
## 바닥 위 20m × 20m 영역에 골재 픽업 N개를 깔고 1인칭 높이 카메라로 바라보며 프레임을 잰다.

const FIELD_SCRIPT := "res://scripts/world/pickup_field.gd"
const MESHES_SCRIPT := "res://scripts/world/pickup_meshes.gd"
const WARMUP_FRAMES := 60
const AREA := 20.0
const CAMERA_HEIGHT := 1.7

var _counts: Array[int] = [100, 300, 1000]
var _variants: Array[String] = ["nodes", "nodes_shadow", "multimesh"]
var _measure_frames := 180
var _with_player := false

var _field_script: GDScript
var _meshes_script: GDScript
var _cases: Array = []   # [variant, count]
var _case_index := -1
var _frame := 0
var _case_root: Node3D
var _last_usec := 0
var _frame_ms: Array[float] = []
var _draw_calls: Array[float] = []
var _objects: Array[float] = []
var _primitives: Array[float] = []
var _rows: Array[String] = []


func _ready() -> void:
	_parse_args()
	_field_script = load(FIELD_SCRIPT)
	_meshes_script = load(MESHES_SCRIPT)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_build_stage()
	for variant in _variants:
		for count in _counts:
			_cases.append([variant, count])
	_next_case()


func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.trim_prefix("--").split("=", true, 1)
		if kv.size() != 2:
			continue
		match kv[0]:
			"counts":
				_counts.clear()
				for c in kv[1].split(","):
					_counts.append(int(c))
			"variants":
				_variants.clear()
				for v in kv[1].split(","):
					_variants.append(v)
			"frames":
				_measure_frames = int(kv[1])
			"player":
				_with_player = kv[1] == "1"


func _build_stage() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.5, 0.55, 0.6)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-50, 30, 0)
	add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(AREA * 2, AREA * 2)
	floor_mesh.mesh = plane
	add_child(floor_mesh)
	var cam := Camera3D.new()
	cam.position = Vector3(0, CAMERA_HEIGHT, -AREA * 0.5 - 1.0)
	add_child(cam)
	cam.look_at(Vector3(0, 0, 0))
	cam.current = true
	if _with_player:
		# 습득 반경 밖의 가짜 플레이어 (픽업이 매 프레임 거리·습득 스탯을 확인하는 실제 조건)
		var player := Node3D.new()
		player.position = Vector3(0, 0, -AREA)
		player.add_to_group("player")
		add_child(player)


func _next_case() -> void:
	if is_instance_valid(_case_root):
		_case_root.queue_free()
	_case_index += 1
	if _case_index >= _cases.size():
		_finish()
		return
	var variant: String = _cases[_case_index][0]
	var count: int = _cases[_case_index][1]
	_case_root = Node3D.new()
	add_child(_case_root)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var positions: Array[Vector3] = []
	for i in count:
		positions.append(Vector3(rng.randf_range(-AREA * 0.5, AREA * 0.5), 0.0,
			rng.randf_range(-AREA * 0.5, AREA * 0.5)))
	if variant == "multimesh":
		_spawn_multimesh(positions)
	else:
		_spawn_nodes(positions, variant == "nodes_shadow")
	_frame = 0
	_frame_ms.clear()
	_draw_calls.clear()
	_objects.clear()
	_primitives.clear()
	_last_usec = Time.get_ticks_usec()


func _spawn_nodes(positions: Array[Vector3], shadow: bool) -> void:
	var field: Node3D = _field_script.new()
	_case_root.add_child(field)
	for p in positions:
		field.call("spawn", "aggregate", 1, p + Vector3(0, 0.12, 0), 0.0)
	if shadow:
		for c in field.get_children():
			(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _spawn_multimesh(positions: Array[Vector3]) -> void:
	var size: float = _meshes_script.get("PICKUP_SIZE")
	var models: Array = _meshes_script.get("AGGREGATE_MODELS")
	var kinds := models.size()
	for k in kinds:
		var mesh: Mesh = _meshes_script.call("mesh_for", "aggregate")
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		var mine: Array[Vector3] = []
		for i in range(k, positions.size(), kinds):
			mine.append(positions[i])
		mm.instance_count = mine.size()
		var lift := -mesh.get_aabb().get_center().y * size + 0.12
		for i in mine.size():
			var basis := Basis(Vector3.UP, randf() * TAU).scaled(Vector3.ONE * size)
			mm.set_instance_transform(i, Transform3D(basis, mine[i] + Vector3(0, lift, 0)))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_case_root.add_child(mmi)


func _process(_delta: float) -> void:
	if _case_index >= _cases.size():
		return
	var now := Time.get_ticks_usec()
	var dt_ms := (now - _last_usec) / 1000.0
	_last_usec = now
	_frame += 1
	if _frame <= WARMUP_FRAMES:
		return
	_frame_ms.append(dt_ms)
	_draw_calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_objects.append(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	_primitives.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	if _frame >= WARMUP_FRAMES + _measure_frames:
		_record_case()
		_next_case()


func _record_case() -> void:
	var variant: String = _cases[_case_index][0]
	var count: int = _cases[_case_index][1]
	_rows.append("| %s | %d | %.2f | %.2f | %d | %d | %d |" % [variant, count,
		_avg(_frame_ms), _frame_ms.max(), int(_avg(_draw_calls)),
		int(_avg(_objects)), int(_avg(_primitives))])


func _avg(values: Array[float]) -> float:
	var total := 0.0
	for v in values:
		total += v
	return total / maxf(1.0, values.size())


func _finish() -> void:
	print("PICKUP_BENCH %s / %s" % [RenderingServer.get_video_adapter_name(),
		RenderingServer.get_current_rendering_method()])
	print("| 변형 | 개수 | 평균 프레임(ms) | 최대 프레임(ms) | 드로우 콜 | 오브젝트 | 프리미티브 |")
	print("|---|---|---|---|---|---|---|")
	for row in _rows:
		print(row)
	get_tree().quit()
