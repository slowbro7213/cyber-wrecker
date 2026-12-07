class_name OverclockController
extends Node
## 오버클럭 컴포넌트: 플레이어 공격을 세어 발동시키고 지속시간을 관리한다.
## 규칙은 Overclock(순수 로직), 지속 중 스탯은 GameState.set_overclock_active 가 반영한다.
## 부모(Player)가 AttackController.attacked 를 on_attacked 에 연결하고, 작업 중일 때만 enabled 로 켠다.

## 작업 중일 때만 true. 끄면 진행 중인 오버클럭도 끝낸다.
var enabled := false:
	set(value):
		enabled = value
		if not value:
			stop()

var _state := Overclock.new()


func _physics_process(delta: float) -> void:
	if _state.tick(delta):
		GameState.set_overclock_active(false)
		EventBus.overclock_ended.emit()


## 플레이어 공격 1회 (빗맞음 포함)
func on_attacked() -> void:
	if not enabled:
		return
	if _state.register_attack(GameState.stats, GameState.rng):
		GameState.set_overclock_active(true)
		EventBus.overclock_started.emit(_state.remaining)


func is_active() -> bool:
	return _state.active


## 대기 중 센 공격 횟수
func hit_count() -> int:
	return _state.hits


## 오버클럭을 끝내고 횟수를 처음부터 다시 센다 (하루 종료 등)
func stop() -> void:
	var was_active := _state.active
	_state.reset()
	if was_active:
		GameState.set_overclock_active(false)
		EventBus.overclock_ended.emit()
