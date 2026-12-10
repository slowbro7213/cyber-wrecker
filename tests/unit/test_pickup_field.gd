extends GutTest
## PickupField 흐름: 생성 → 진행 → 습득 시 GameState 자원 증가 + 목록·표현(MultiMesh 인스턴스)에서 제거.

const DT := 1.0 / 60.0

var _field: PickupField
var _player: Node3D


func before_each() -> void:
	GameState.reset_new_game()
	_field = PickupField.new()
	add_child_autofree(_field)


## 그룹 "player" 의 가짜 플레이어. working = 작업 중(자동 회수 조건)
func _add_player(pos: Vector3, working := false) -> Node3D:
	var script := GDScript.new()
	script.source_code = "extends Node3D\nvar working := false\n"
	script.reload()
	_player = script.new()
	_player.set("working", working)
	add_child_autofree(_player)
	_player.global_position = pos
	_player.add_to_group("player")
	return _player


## 모든 묶음의 표시 인스턴스 수
func _visible_instances() -> int:
	var total := 0
	for c in _field.get_children():
		total += (c as MultiMeshInstance3D).multimesh.visible_instance_count
	return total


func _step(frames: int) -> void:
	for i in frames:
		_field.step(DT)


func test_spawn_adds_state_and_view() -> void:
	_field.spawn(Res.AGGREGATE, 2, Vector3(0, 1, 0), 0.0)
	_field.spawn(Res.REBAR, 1, Vector3(1, 1, 0), 0.0)
	assert_eq(_field.count(), 2)
	assert_eq(_field.get_child_count(), 2, "돌과 상자는 다른 묶음")
	assert_eq(_visible_instances(), 2, "픽업마다 인스턴스 하나")
	assert_true(_field.is_processing(), "픽업이 있으면 진행한다")


func test_collects_into_game_state_and_removes() -> void:
	_add_player(Vector3(0.5, 0, 0))
	var before := GameState.get_res(Res.AGGREGATE)
	_field.spawn(Res.AGGREGATE, 4, Vector3(0, 1, 0), 0.0)
	_field.spawn(Res.AGGREGATE, 3, Vector3(50, 1, 0), 0.0)   # 반경 밖
	_step(120)
	assert_eq(GameState.get_res(Res.AGGREGATE), before + 4, "가까운 것만 습득")
	assert_eq(_field.count(), 1, "습득한 것은 목록에서 빠진다")
	assert_eq(_visible_instances(), 1, "표현도 빠진다")


func test_auto_collect_only_while_working() -> void:
	GameState.stats.add_modifiers({"add": {"auto_collect": 1.0}})
	GameState.stats.recompute()
	var player := _add_player(Vector3(50, 0, 0), false)
	_field.spawn(Res.GLASS, 1, Vector3(0, 1, 0), 0.0)
	_step(120)
	assert_eq(_field.count(), 1, "작업 중이 아니면 자동 회수 없음")
	player.set("working", true)
	_step(400)
	assert_eq(_field.count(), 0, "작업 중이면 거리와 무관하게 회수")
	assert_eq(GameState.get_res(Res.GLASS), 1)


func test_homing_flies_to_player_outside_radius() -> void:
	_add_player(Vector3(15, 0, 0))   # 습득 반경(기본 2m) 밖
	_field.spawn(Res.AGGREGATE, 5, Vector3(0, 1, 0), 0.0, true)
	_step(240)
	assert_eq(_field.count(), 0, "homing 은 반경과 무관하게 습득")


func test_stops_processing_when_empty() -> void:
	_add_player(Vector3(0.3, 0, 0))
	_field.spawn(Res.AGGREGATE, 1, Vector3(0, 1, 0), 0.0)
	_step(120)
	assert_eq(_field.count(), 0)
	assert_false(_field.is_processing(), "남은 픽업이 없으면 처리를 끈다")


func test_clear_removes_all_without_collecting() -> void:
	var before := GameState.get_res(Res.AGGREGATE)
	for i in 5:
		_field.spawn(Res.AGGREGATE, 1, Vector3(i, 1, 0), 0.0)
	_field.clear()
	assert_eq(_field.count(), 0)
	await wait_process_frames(1)   # queue_free 반영
	assert_eq(_field.get_child_count(), 0, "묶음도 지운다")
	assert_eq(GameState.get_res(Res.AGGREGATE), before, "지우기는 습득이 아니다")


func test_batches_by_cell_and_kind() -> void:
	_field.spawn(Res.REBAR, 1, Vector3(1, 1, 1), 0.0)
	_field.spawn(Res.GLASS, 1, Vector3(2, 1, 2), 0.0)   # 같은 구역, 같은 상자 메쉬
	assert_eq(_field.get_child_count(), 1, "같은 구역·메쉬는 한 묶음")
	_field.spawn(Res.REBAR, 1, Vector3(1 + PickupField.CELL_SIZE * 3, 1, 1), 0.0)
	assert_eq(_field.get_child_count(), 2, "다른 구역은 다른 묶음 (컬링 단위)")
	for c in _field.get_children():
		var view := c as MultiMeshInstance3D
		assert_eq(view.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		assert_true(view.material_override is ShaderMaterial, "회전·색 셰이더")


## 헤드리스(더미 렌더러)는 MultiMesh 인스턴스 값을 저장하지 않으므로, 인스턴스를 쓰는 원본인
## 묶음의 states·angles 순서와 표시 개수로 확인한다.
func test_remove_moves_last_instance_into_slot() -> void:
	_add_player(Vector3(0.0, 0, 0.0))
	_field.spawn(Res.REBAR, 1, Vector3(0.1, 0.12, 0.1), 0.0)   # 플레이어 옆 → 먼저 습득
	_field.spawn(Res.GLASS, 1, Vector3(6, 0.12, 6), 0.0)
	_field.spawn(Res.COPPER, 1, Vector3(7, 0.12, 7), 0.0)
	var batch: PickupField.Batch = _field._batches[0]
	var copper_angle := batch.angles[2]
	_step(60)
	assert_eq(_field.count(), 2)
	assert_eq(batch.multimesh.visible_instance_count, 2)
	assert_eq(batch.states[0].res_id, Res.COPPER, "마지막(구리) 픽업이 빈 자리로 옮겨진다")
	assert_eq(batch.states[1].res_id, Res.GLASS)
	assert_almost_eq(batch.angles[0], copper_angle, 0.0001, "시작 각도도 같이 옮겨진다")
	assert_eq(batch.angles.size(), 2)


func test_grow_keeps_existing_instances() -> void:
	var n := PickupField.INITIAL_CAPACITY + 5
	for i in n:
		_field.spawn(Res.REBAR, 1, Vector3(0.1 * i, 0.12, 0), 0.0)
	var batch: PickupField.Batch = _field._batches[0]
	assert_true(batch.multimesh.instance_count >= n, "버퍼가 늘어난다")
	assert_eq(batch.multimesh.visible_instance_count, n)
	assert_eq(batch.states.size(), n)
	assert_eq(batch.angles.size(), n)
	assert_almost_eq(batch.states[3].position.x, 0.3, 0.001, "늘린 뒤에도 순서 유지")
