class_name PickupField
extends Node3D
## 바닥에 떨어진 자원 픽업 전체를 관리하는 컴포넌트 (Building 의 자식).
## 규칙은 PickupState 가 맡고, 이 노드는 매 프레임 플레이어·습득 스탯을 한 번만 읽어 전체를 진행한 뒤
## 습득된 것을 GameState 에 더하고 지운다. 좌표는 전역이다.
## 표현은 _view_add / _view_remove 와 step() 안의 표현 갱신 블록에만 있다 (지금은 픽업마다 MeshInstance3D,
## 측정으로 필요해지면 이 세 곳만 MultiMesh 로 바꾼다 — AGENTS.md §5 대량 반복 오브젝트).

const SPIN_SPEED := 2.5   # 픽업이 제자리에서 도는 속도(rad/s)

var _states: Array[PickupState] = []
var _views: Array[MeshInstance3D] = []
var _lifts := PackedFloat32Array()   # 픽업 원점 → 메쉬 원점 높이 (생성 때 한 번 계산)


func _init() -> void:
	# 부모 변환과 무관하게 지역 좌표 = 전역 좌표 (표현 갱신에 global_transform 계산을 쓰지 않는다)
	top_level = true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	global_transform = Transform3D.IDENTITY
	set_process(not _states.is_empty())


## 자원 픽업 하나를 world_pos 에 만든다. ground_y = 떨어질 바닥면 높이(전역).
## homing 이면 습득 스탯과 무관하게 플레이어에게 날아온다.
func spawn(res_id: String, amount: int, world_pos: Vector3, ground_y: float,
		homing := false) -> void:
	var state := PickupState.create(res_id, amount, world_pos, ground_y, homing)
	_states.append(state)
	_view_add(state)
	set_process(true)


## 남아 있는 픽업 수
func count() -> int:
	return _states.size()


## 모든 픽업을 지운다 (습득 없음)
func clear() -> void:
	for i in range(_states.size() - 1, -1, -1):
		_remove(i)
	set_process(false)


func _process(delta: float) -> void:
	step(delta)


## delta 초 진행 (테스트는 직접 부른다)
func step(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var has_player := player != null
	var player_pos := player.global_position if has_player else Vector3.ZERO
	var radius := 0.0
	var auto := false
	if has_player:
		radius = GameState.stat("pickup_radius")
		auto = GameState.stat("auto_collect") > 0.0 and player.get("working") == true
	var spin := SPIN_SPEED * delta
	# 뒤에서부터: 지울 때 마지막 항목을 그 자리로 옮기므로 (이미 처리한 항목)
	for i in range(_states.size() - 1, -1, -1):
		var state := _states[i]
		if state.advance(delta, has_player, player_pos, radius, auto):
			GameState.add_resource(state.res_id, state.amount)
			_remove(i)
			continue
		# 표현 갱신 (_view_update). 픽업 수천 개를 도는 루프라 함수 호출 비용을 피해 풀어 쓴다.
		# 멈춘 픽업은 회전만. rotation.y 대입은 오일러 분해·재조립이라 rotate_y 를 쓴다.
		var view := _views[i]
		view.rotate_y(spin)
		if not (state.is_landed and not state.is_collecting):
			view.position = state.position + Vector3(0, _lifts[i], 0)
	if _states.is_empty():
		set_process(false)


func _remove(i: int) -> void:
	_view_remove(i)
	var last := _states.size() - 1
	_states[i] = _states[last]
	_states.remove_at(last)


# ---------------------------------------------------------------- 표현
func _view_add(state: PickupState) -> void:
	var view := MeshInstance3D.new()
	view.mesh = PickupMeshes.mesh_for(state.res_id)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # 작은 대량 개체 (AGENTS.md §5)
	view.scale = Vector3.ONE * PickupMeshes.scale_for(state.res_id)
	add_child(view)
	_views.append(view)
	_lifts.append(PickupMeshes.lift_for(state.res_id, view.mesh))
	view.rotate_y(randf() * TAU)
	view.position = state.position + Vector3(0, _lifts[-1], 0)


func _view_remove(i: int) -> void:
	_views[i].queue_free()
	var last := _views.size() - 1
	_views[i] = _views[last]
	_views.remove_at(last)
	_lifts[i] = _lifts[last]
	_lifts.remove_at(last)
