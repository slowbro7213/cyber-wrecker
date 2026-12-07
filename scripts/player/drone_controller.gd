class_name DroneController
extends Node3D
## 자동화: 궤도 파쇄 드론. drone_count 기만큼 로봇 주위를 궤도 비행하며,
## 주기적으로 작업 반경(drone_range) 안의 현재 층 조각을 자동 타격한다.

var enabled := false

var _player: Player
var _visuals: Array[MeshInstance3D] = []
var _timers: Array[float] = []
var _angle := 0.0
var _mesh: SphereMesh


func setup(player: Player) -> void:
	_player = player
	_mesh = SphereMesh.new()
	_mesh.radius = 0.12
	_mesh.height = 0.24
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.85, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.2, 0.7, 1.0)
	_mesh.material = mat
	EventBus.stats_changed.connect(_sync_count)
	_sync_count()


func _sync_count() -> void:
	var n := int(GameState.stat("drone_count"))
	while _visuals.size() < n:
		var m := MeshInstance3D.new()
		m.mesh = _mesh
		add_child(m)
		_visuals.append(m)
		_timers.append(Balance.DRONE_INTERVAL * randf())
	while _visuals.size() > n:
		_visuals.pop_back().queue_free()
		_timers.pop_back()


func _process(delta: float) -> void:
	_angle += delta * 1.5
	var n := _visuals.size()
	for i in n:
		var a := _angle + TAU * i / n
		_visuals[i].position = Vector3(cos(a) * 1.2, 2.1 + sin(_angle * 2.0 + i) * 0.1, sin(a) * 1.2)
		_visuals[i].visible = _player.working
	if not enabled:
		return
	for i in n:
		_timers[i] -= delta
		if _timers[i] <= 0.0:
			_timers[i] += Balance.DRONE_INTERVAL
			_drone_strike(i)


func _drone_strike(i: int) -> void:
	if GameState.energy <= 0.0:
		return
	var candidates := AttackController.query_pieces(_player, _player.global_position + Vector3(0, 1.2, 0), GameState.stat("drone_range"))
	if candidates.is_empty():
		return
	var target: Destructible = candidates[GameState.rng.randi_range(0, candidates.size() - 1)]
	GameState.consume_energy(Balance.DRONE_ENERGY_PER_HIT)
	_draw_beam(_visuals[i].global_position, target.global_position)
	if Combat.roll_drone_miss(GameState.stats, GameState.rng):   # 빗맞아도 에너지는 소모
		target.take_miss(target.global_position, false)
		return
	var hit := Combat.roll_hit(GameState.stats, GameState.rng, false, GameState.stat("drone_damage_ratio"))
	target.take_hit(hit["amount"], hit["crit"], target.global_position, false, true)


func _draw_beam(from: Vector3, to: Vector3) -> void:
	var mesh := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.4, 0.9, 1.0)
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	mesh.surface_add_vertex(from)
	mesh.surface_add_vertex(to)
	mesh.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.top_level = true
	add_child(mi)
	mi.global_transform = Transform3D.IDENTITY
	get_tree().create_timer(0.08).timeout.connect(mi.queue_free)
