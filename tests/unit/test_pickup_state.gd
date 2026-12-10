extends GutTest
## 자원 픽업 규칙(PickupState) 검증: 낙하·착지, 습득 반경, 자동 회수, homing, 플레이어 없음.

const DT := 1.0 / 60.0
const FAR := Vector3(100, 0, 100)


func _make(homing := false, launch := Vector3(0, 2, 0)) -> PickupState:
	return PickupState.create(Res.AGGREGATE, 3, Vector3(0, 1, 0), 0.0, homing, launch)


## 습득될 때까지(또는 frames 소진) 진행. 습득된 프레임 번호, 안 되면 -1
func _run(s: PickupState, frames: int, has_player: bool, player_pos: Vector3,
		radius: float, auto := false) -> int:
	for i in frames:
		if s.advance(DT, has_player, player_pos, radius, auto):
			return i
	return -1


func test_create_keeps_resource_and_rest_height() -> void:
	var s := _make()
	assert_eq(s.res_id, Res.AGGREGATE)
	assert_eq(s.amount, 3)
	assert_almost_eq(s.rest_y, PickupState.GROUND_OFFSET, 0.0001)
	assert_lt(s.homing_delay, 0.0, "homing 아님")


func test_falls_and_lands_on_rest_height() -> void:
	var s := _make()
	assert_eq(_run(s, 180, true, FAR, 2.0), -1, "멀리 있으면 습득되지 않는다")
	assert_true(s.is_landed, "착지")
	assert_almost_eq(s.position.y, s.rest_y, 0.0001, "착지 높이에 멈춤")
	assert_false(s.is_collecting)


func test_collected_when_player_within_radius() -> void:
	var s := _make()
	var frame := _run(s, 120, true, Vector3(1.0, 0, 0), 2.0)
	assert_gt(frame, -1, "반경 안이면 날아와 습득된다")
	assert_true(s.is_collecting)


func test_not_collected_outside_radius() -> void:
	var s := _make()
	assert_eq(_run(s, 120, true, Vector3(3.0, 0, 0), 2.0), -1, "반경 밖이면 그대로")


func test_auto_collect_ignores_distance() -> void:
	var s := _make()
	assert_gt(_run(s, 240, true, Vector3(20, 0, 0), 0.5, true), -1, "자동 회수는 거리와 무관")


func test_homing_waits_then_flies_regardless_of_radius() -> void:
	var s := _make(true)
	var wait_frames := int(PickupState.HOMING_DELAY / DT) - 2
	for i in wait_frames:
		assert_false(s.advance(DT, true, Vector3(20, 0, 0), 0.0, false))
	assert_false(s.is_collecting, "대기 중에는 날아가지 않는다")
	assert_gt(_run(s, 240, true, Vector3(20, 0, 0), 0.0), -1, "대기 후 반경 0 이어도 날아와 습득")


func test_no_player_never_collects() -> void:
	var s := _make(true)
	assert_eq(_run(s, 240, false, Vector3.ZERO, 100.0, true), -1, "플레이어가 없으면 습득 없음")
	assert_true(s.is_landed, "그 자리에 떨어진다")


func test_random_launch_goes_up() -> void:
	for i in 20:
		var v := PickupState.random_launch()
		assert_true(v.y >= 1.0 and v.y <= 3.0, "위로 튀어 오른다")
