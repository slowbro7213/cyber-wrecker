class_name Pickup
extends Node3D
## 바닥에 떨어진 자원. 플레이어가 습득 반경 안에 오면(또는 자동 회수 시) 빨려 들어가 습득된다.
## homing 이면 습득 스탯과 무관하게 잠깐 튀어 오른 뒤 플레이어에게 날아간다 (층 철거 완료 보너스).

const FLY_SPEED := 14.0
const COLLECT_DIST := 0.6
const HOMING_DELAY := 0.35   # homing 자원이 튀어 오른 뒤 날아가기 시작할 때까지(초)

const AGGREGATE_MODELS: Array[PackedScene] = [
	preload("res://assets/models/pickups/SM_Stone01.glb"),
	preload("res://assets/models/pickups/SM_Stone02.glb"),
	preload("res://assets/models/pickups/SM_Stone03.glb"),
]
const PICKUP_SIZE := 0.22

static var _meshes := {}
static var _aggregate_meshes: Array[Mesh] = []
static var _next_aggregate_mesh := 0

var res_id := Res.AGGREGATE
var amount := 1
var _ground_y := 0.0
var _vel := Vector3.ZERO
var _landed := false
var _collecting := false
var _mesh: MeshInstance3D
var _homing_delay := -1.0   # >= 0 이면 homing (남은 대기 시간)


func setup(resource_id: String, count: int, ground_y: float, homing := false) -> void:
	if homing:
		_homing_delay = HOMING_DELAY
	res_id = resource_id
	amount = count
	_ground_y = ground_y + 0.12
	_vel = Vector3(randf_range(-1.5, 1.5), randf_range(1.0, 3.0), randf_range(-1.5, 1.5))
	_mesh = MeshInstance3D.new()
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # 작은 대량 개체 (AGENTS.md §5)
	if res_id == Res.AGGREGATE:
		_mesh.mesh = _get_aggregate_mesh()
		_mesh.scale = Vector3.ONE * PICKUP_SIZE
		_mesh.position.y = -_mesh.mesh.get_aabb().get_center().y * PICKUP_SIZE
	else:
		_mesh.mesh = _get_mesh(res_id)
	add_child(_mesh)
	rotation.y = randf() * TAU


func _process(delta: float) -> void:
	_mesh.rotate_y(delta * 2.5)
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if _homing_delay >= 0.0 and not _collecting:
		_homing_delay -= delta
		if _homing_delay <= 0.0:
			_collecting = true
	if player != null and not _collecting:
		var radius := GameState.stat("pickup_radius")
		var auto: bool = GameState.stat("auto_collect") > 0.0 and player.get("working") == true
		if auto or global_position.distance_to(player.global_position) <= radius:
			_collecting = true

	if _collecting and player != null:
		var target := player.global_position + Vector3(0, 0.9, 0)
		var to := target - global_position
		if to.length() <= COLLECT_DIST:
			GameState.add_resource(res_id, amount)
			queue_free()
			return
		global_position += to.normalized() * minf(to.length(), FLY_SPEED * delta)
		return

	if not _landed:
		_vel.y -= 14.0 * delta
		global_position += _vel * delta
		if global_position.y <= _ground_y:
			global_position.y = _ground_y
			_landed = true


static func _get_aggregate_mesh() -> Mesh:
	if _aggregate_meshes.is_empty():
		for model_scene in AGGREGATE_MODELS:
			var model := model_scene.instantiate()
			var stone := model.get_child(0) as MeshInstance3D
			_aggregate_meshes.append(stone.mesh)
			model.free()
	var mesh := _aggregate_meshes[_next_aggregate_mesh]
	_next_aggregate_mesh = (_next_aggregate_mesh + 1) % _aggregate_meshes.size()
	return mesh


static func _get_mesh(id: String) -> Mesh:
	if not _meshes.has(id):
		var m := BoxMesh.new()
		m.size = Vector3.ONE * PICKUP_SIZE
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Res.COLORS[id]
		mat.emission_enabled = true
		mat.emission = Res.COLORS[id] * 0.35
		m.material = mat
		_meshes[id] = m
	return _meshes[id]
