class_name Overclock
extends RefCounted
## 오버클럭 발동 규칙 (게임·시뮬레이터 공용). 순수 로직, 노드 비의존.
## - 발동 확률 스탯 overclock_chance 가 0보다 커야(스킬 '오버클럭') 발동한다.
## - 대기 중에는 플레이어 공격(스윙) 횟수를 센다. Balance.OVERCLOCK_MIN_HITS 번째 공격부터 매 공격 발동 판정.
## - 발동 확률 = overclock_chance + overclock_chance_ramp × 단계.
##   단계는 OVERCLOCK_MIN_HITS 번째부터 OVERCLOCK_RAMP_HITS 번마다 1씩 오른다 (5~9번째 0, 10~14번째 1, …).
## - 발동하면 overclock_duration 초 동안 active_mods 가 스탯에 더해진다. 지속 중 공격은 세지 않는다.
## - 지속시간이 끝나면 횟수를 0으로 되돌리고, 그 다음 공격부터 다시 센다.

## 이번 대기에서 센 공격 횟수
var hits := 0
var active := false
## 남은 지속시간(초)
var remaining := 0.0


## 대기 중 공격 1회를 센다. 이번 공격으로 발동하면 true (active 가 된다). 지속 중이면 세지 않는다.
func register_attack(stats: StatBlock, rng: RandomNumberGenerator) -> bool:
	if active:
		return false
	hits += 1
	var chance := trigger_chance(stats, hits)
	if chance <= 0.0 or rng.randf() >= chance:
		return false
	active = true
	remaining = stats.get_value("overclock_duration")
	return true


## 지속시간을 줄인다. 이번 호출로 끝나면 true (횟수도 0으로 돌아간다).
func tick(delta: float) -> bool:
	if not active:
		return false
	remaining -= delta
	if remaining > 0.0:
		return false
	reset()
	return true


func reset() -> void:
	hits = 0
	active = false
	remaining = 0.0


## 대기 중 hits 번째 공격의 발동 확률 (0~1)
static func trigger_chance(stats: StatBlock, hit_count: int) -> float:
	var base := stats.get_value("overclock_chance")
	if base <= 0.0 or hit_count < Balance.OVERCLOCK_MIN_HITS:
		return 0.0
	@warning_ignore("integer_division")
	var steps := (hit_count - Balance.OVERCLOCK_MIN_HITS) / Balance.OVERCLOCK_RAMP_HITS
	return clampf(base + stats.get_value("overclock_chance_ramp") * steps, 0.0, 1.0)


## 오버클럭 지속 중 스탯에 더하는 모디파이어 (발동 전 스탯 기준)
static func active_mods(stats: StatBlock) -> Dictionary:
	return {
		"mul": {"attack_speed": stats.get_value("overclock_attack_speed")},
		"add": {"attack_radius": stats.get_value("overclock_attack_radius"),
			"energy_per_attack": stats.get_value("overclock_energy_per_attack")},
	}


## 대기 시작부터 발동까지 필요한 공격 수의 기댓값 (발동한 공격 포함). 발동 불가면 INF.
static func expected_wait_attacks(stats: StatBlock) -> float:
	if stats.get_value("overclock_chance") <= 0.0:
		return INF
	var expected := 0.0
	var survive := 1.0   # n번째 공격까지 발동하지 않고 도달할 확률
	var n := 1
	while survive > 1e-6 and n <= 100000:
		expected += survive
		survive *= 1.0 - trigger_chance(stats, n)
		n += 1
	return expected


## 작업 시간 중 오버클럭이 켜져 있는 비율 (시뮬레이터용).
## attacks_per_second = 대기 중 실제 공격 빈도 (공격 속도 × 실제 타격 비율)
static func uptime(stats: StatBlock, attacks_per_second: float) -> float:
	var wait := expected_wait_attacks(stats)
	if is_inf(wait) or attacks_per_second <= 0.0:
		return 0.0
	var d := stats.get_value("overclock_duration")
	return d / (d + wait / attacks_per_second)
