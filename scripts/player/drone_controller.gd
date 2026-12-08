class_name DroneController
extends Node3D
## 자동화: 궤도 파쇄 드론 + 커터 드론. drone_count + cutter_drone_count 기가 한 궤도에 섞여 로봇 주위를 돌며,
## 주기적으로 작업 반경(drone_range) 안의 현재 층 조각을 자동 타격한다.
## 두 드론은 피해·반경·빗맞음·주기·에너지가 같고, 커터 드론의 타격으로 부서진 조각만 철근 드랍 가산을 받는다.
## 레이더 드론(radar_drone)은 때리지 않고 로봇 어깨 위에 떠 있는 표시용이다 (효과는 LeftoverReveal).

var enabled := false

var _player: Player
var _visuals: Array[MeshInstance3D] = []
var _is_cutter: Array[bool] = []
var _timers: Array[float] = []
var _angle := 0.0
var _orbital_mesh: SphereMesh
var _cutter_mesh: PrismMesh
var _radar: MeshInstance3D


func setup(player: Player) -> void:
	_player = player
	_orbital_mesh = SphereMesh.new()
	_orbital_mesh.radius = 0.12
	_orbital_mesh.height = 0.24
	_orbital_mesh.material = _glow_material(Color(0.3, 0.85, 1.0), Color(0.2, 0.7, 1.0))
	_cutter_mesh = PrismMesh.new()   # 날 모양 삼각기둥
	_cutter_mesh.size = Vector3(0.28, 0.2, 0.08)
	_cutter_mesh.material = _glow_material(Color(1.0, 0.45, 0.15), Color(1.0, 0.35, 0.05))
	_radar = MeshInstance3D.new()
	var dish := CylinderMesh.new()   # 납작한 접시 모양
	dish.top_radius = 0.16
	dish.bottom_radius = 0.06
	dish.height = 0.06
	dish.material = _glow_material(Color(0.4, 1.0, 0.5), Color(0.2, 0.9, 0.35))
	_radar.mesh = dish
	_radar.visible = false
	add_child(_radar)
	EventBus.stats_changed.connect(_sync_count)
	_sync_count()


func _process(delta: float) -> void:
	_angle += delta * 1.5
	var n := _visuals.size()
	for i in n:
		var a := _angle + TAU * i / n
		var v := _visuals[i]
		v.position = Vector3(cos(a) * 1.2, 2.1 + sin(_angle * 2.0 + i) * 0.1, sin(a) * 1.2)
		if _is_cutter[i]:
			v.rotation = Vector3(0.0, -a, _angle * 6.0)   # 궤도 방향으로 날을 세우고 회전
		v.visible = _player.working
	_radar.visible = _player.working and GameState.stat("radar_drone") > 0.0
	if _radar.visible:
		_radar.position = Vector3(0.55, 2.3 + sin(_angle * 1.7) * 0.06, 0.2)
		_radar.rotation.y = _angle * 2.0
	if not enabled:
		return
	for i in n:
		_timers[i] -= delta
		if _timers[i] <= 0.0:
			_timers[i] += Balance.DRONE_INTERVAL
			_drone_strike(i)


## 배치된 드론 수 (x = 궤도 파쇄, y = 커터)
func counts() -> Vector2i:
	var cutters := _is_cutter.count(true)
	return Vector2i(_is_cutter.size() - cutters, cutters)


func _sync_count() -> void:
	var want := Vector2i(int(GameState.stat("drone_count")), int(GameState.stat("cutter_drone_count")))
	if want == counts():
		return
	for v in _visuals:
		v.queue_free()
	_visuals.clear()
	_is_cutter.clear()
	_timers.clear()
	# 두 종류를 번갈아 놓아 궤도에 고르게 섞는다
	var left := want
	while left.x + left.y > 0:
		if left.x > 0:
			_add_drone(false)
			left.x -= 1
		if left.y > 0:
			_add_drone(true)
			left.y -= 1


func _add_drone(cutter: bool) -> void:
	var m := MeshInstance3D.new()
	if cutter:
		m.mesh = _cutter_mesh
	else:
		m.mesh = _orbital_mesh
	add_child(m)
	_visuals.append(m)
	_is_cutter.append(cutter)
	_timers.append(Balance.DRONE_INTERVAL * randf())


func _drone_strike(i: int) -> void:
	if GameState.energy <= 0.0:
		return
	var eye := _player.global_position + Vector3(0, 1.2, 0)
	var candidates := AttackController.query_pieces(_player, eye, GameState.stat("drone_range"), 64, eye)
	if candidates.is_empty():
		return
	var target: Destructible = candidates[GameState.rng.randi_range(0, candidates.size() - 1)]
	GameState.consume_energy(Balance.DRONE_ENERGY_PER_HIT)
	_draw_beam(_visuals[i].global_position, target.global_position, _is_cutter[i])
	if Combat.roll_drone_miss(GameState.stats, GameState.rng):   # 빗맞아도 에너지는 소모
		target.take_miss(target.global_position, false)
		return
	var hit := Combat.roll_hit(GameState.stats, GameState.rng, false, GameState.stat("drone_damage_ratio"))
	var bonus := Combat.cutter_drop_bonus(GameState.stats) if _is_cutter[i] else {}
	target.take_hit(hit["amount"], hit["crit"], target.global_position, false, true, false, bonus)


func _draw_beam(from: Vector3, to: Vector3, cutter: bool) -> void:
	var mesh := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.55, 0.2) if cutter else Color(0.4, 0.9, 1.0)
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


static func _glow_material(albedo: Color, glow: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.emission_enabled = true
	mat.emission = glow
	return mat
