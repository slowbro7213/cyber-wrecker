class_name PickupState
extends RefCounted
## 바닥에 떨어진 자원 하나의 상태와 규칙 (노드 비의존, 표현은 PickupField).
## 튀어 올랐다가 착지 높이에 멈추고, 플레이어가 습득 반경 안에 오면(또는 자동 회수 시) 날아가 습득된다.
## homing 이면 습득 스탯과 무관하게 HOMING_DELAY 뒤 플레이어에게 날아간다 (층 철거 완료 보너스).
## 플레이어가 없으면 날아가지 않는다 (날아가던 중이면 그 자리에서 다시 떨어진다).

const FLY_SPEED := 14.0
const COLLECT_DIST := 0.6
const HOMING_DELAY := 0.35   # homing 자원이 튀어 오른 뒤 날아가기 시작할 때까지(초)
const GRAVITY := 14.0
const GROUND_OFFSET := 0.12  # 바닥면 위로 띄우는 높이
const TARGET_OFFSET := Vector3(0, 0.9, 0)   # 플레이어 원점(발) 기준 빨려 들어가는 지점

var res_id := ""
var amount := 1
var position := Vector3.ZERO
var velocity := Vector3.ZERO
var rest_y := 0.0            # 착지 높이 (바닥면 + GROUND_OFFSET)
var is_landed := false
var is_collecting := false
var homing_delay := -1.0     # >= 0 이면 homing (남은 대기 시간)


## ground_y = 떨어질 바닥면 높이(전역). velocity 를 주지 않으면 무작위로 튀어 오른다.
static func create(resource_id: String, count: int, world_pos: Vector3, ground_y: float,
		homing := false, launch: Variant = null) -> PickupState:
	var s := PickupState.new()
	s.res_id = resource_id
	s.amount = count
	s.position = world_pos
	s.rest_y = ground_y + GROUND_OFFSET
	s.velocity = launch if launch is Vector3 else random_launch()
	if homing:
		s.homing_delay = HOMING_DELAY
	return s


## 처음 튀어 오르는 속도 (무작위)
static func random_launch() -> Vector3:
	return Vector3(randf_range(-1.5, 1.5), randf_range(1.0, 3.0), randf_range(-1.5, 1.5))


## delta 초 진행. has_player 가 false 면 player_pos 는 무시한다.
## radius = 습득 반경, auto = 거리 무관 자동 회수 중. 습득되면 true (호출자가 자원을 더하고 지운다).
func advance(delta: float, has_player: bool, player_pos: Vector3, radius: float, auto: bool) -> bool:
	if homing_delay >= 0.0 and not is_collecting:
		homing_delay -= delta
		if homing_delay <= 0.0:
			is_collecting = true
	if has_player and not is_collecting:
		if auto or position.distance_to(player_pos) <= radius:
			is_collecting = true

	if is_collecting and has_player:
		var to := player_pos + TARGET_OFFSET - position
		if to.length() <= COLLECT_DIST:
			return true
		position += to.normalized() * minf(to.length(), FLY_SPEED * delta)
		return false

	if not is_landed:
		velocity.y -= GRAVITY * delta
		position += velocity * delta
		if position.y <= rest_y:
			position.y = rest_y
			is_landed = true
	return false
