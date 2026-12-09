class_name ThrustMotion
extends AttackMotion
## 찌르기 동작 (해머드릴, 브레이커: 창으로 찌르듯). 형제: SwingMotion.
## 첫 공격: 쉬는 자세(끝이 앞을 향함) → draw(몸 쪽으로 당기기) → thrust(조준점으로 곧게 내지르기, 끝 = 피해 시점)
## → 박힌 채 떨기. 공격이 이어지면 빼지 않고 박힌 채 계속 떤다 (chain_poses, 피해 시점은 같다).
## 공격이 끊기면 release_delay 동안 더 떨다가 return_time 에 걸쳐 쉬는 자세로 빠진다 (release_poses).

## 뒤로 당긴 자세 (offset z + 가 몸 쪽).
@export var draw_rotation := Vector3.ZERO
@export var draw_offset := Vector3(0.0, 0.0, 0.12)
## 내지른 자세 (끝 = 피해 시점). 끝이 화면 중앙(조준점)을 향하도록 맞춘다.
@export var thrust_rotation := Vector3.ZERO
@export var thrust_offset := Vector3(0.0, 0.0, -0.3)
## 박힌 채 앞뒤로 떠는 최대 폭 (m)과 빠르기 (초당 왕복 수, 드릴·브레이커의 타격 떨림). 폭 0이면 떨지 않는다.
@export var chatter_amplitude := 0.0
@export_range(1.0, 40.0, 0.5) var chatter_rate := 16.0
## 떨림의 불규칙함 (0 = 일정, 1 = 튕길 때마다 폭·시간이 크게 다름).
@export_range(0.0, 1.0, 0.05) var chatter_irregularity := 0.0
## 튕길 때 옆·위아래로 흔들리는 최대 폭 (m)과 기울어지는 최대 각 (도).
@export var chatter_sway := 0.0
@export var chatter_tilt := 0.0

## 공격이 끊긴 뒤 박힌 채 기다리는 시간 (초). 그 안에 다음 공격이 시작되면 빼지 않고 이어 떤다.
## 다음 공격은 앞 공격이 끝난 다음 물리 프레임에 시작되므로 한두 프레임보다 길어야 한다.
@export_range(0.03, 0.5, 0.01) var release_delay := 0.1
## 쉬는 자세로 빠지는 시간 (초).
@export_range(0.05, 0.6, 0.01) var return_time := 0.18

## 떨림 무작위 (연출 전용, 게임 판정 난수 GameState.rng 와 따로).
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()


func chain_poses(cycle: float) -> Array[AttackMotion.Pose]:
	var t := phase_times(cycle)
	var out := _chatter(t.x + t.y)
	out[-1].is_impact = true   # 떨림 한 번이 박힌 자리로 돌아오는 순간 = 피해 시점
	out.append_array(_chatter(t.z))
	return out


func release_poses() -> Array[AttackMotion.Pose]:
	var out := _chatter(release_delay)
	out.append(AttackMotion.Pose.new(Vector3.ZERO, Vector3.ZERO, return_time, Tween.TRANS_SINE, Tween.EASE_IN_OUT))
	return out


func _windup_poses(time: float) -> Array[AttackMotion.Pose]:
	return [AttackMotion.Pose.new(draw_rotation, draw_offset, time, Tween.TRANS_SINE, Tween.EASE_IN_OUT)]


func _strike_poses(time: float) -> Array[AttackMotion.Pose]:
	return [AttackMotion.Pose.new(thrust_rotation, thrust_offset, time, Tween.TRANS_EXPO, Tween.EASE_IN)]


func _recover_poses(time: float) -> Array[AttackMotion.Pose]:
	return _chatter(time)


## 박힌 자리에서 뒤(+z)로 튕겼다가 돌아오기를 time 동안 되풀이한다. 박힌 자리에서 끝난다.
## 튕길 때마다 폭·옆 흔들림·기울기·걸리는 시간을 무작위로 정하고, 돌아오는 자세는 박힌 자세 그대로다.
func _chatter(time: float) -> Array[AttackMotion.Pose]:
	if chatter_amplitude <= 0.0:
		return [AttackMotion.Pose.new(thrust_rotation, thrust_offset, time, Tween.TRANS_LINEAR, Tween.EASE_IN_OUT)]
	var steps := maxi(1, roundi(time * chatter_rate)) * 2
	var weights: Array[float] = []
	var total := 0.0
	for i in steps:
		var w := 1.0 + _rng.randf_range(-0.5, 0.5) * chatter_irregularity
		weights.append(w)
		total += w
	var out: Array[AttackMotion.Pose] = []
	for i in steps:
		var rot := thrust_rotation
		var offset := thrust_offset
		if i % 2 == 0:   # 튕기기
			var depth := chatter_amplitude * (1.0 - _rng.randf() * 0.6 * chatter_irregularity)
			offset += Vector3(_rng.randf_range(-1.0, 1.0) * chatter_sway,
				_rng.randf_range(-1.0, 1.0) * chatter_sway, depth)
			rot += Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), 0.0) * chatter_tilt
		out.append(AttackMotion.Pose.new(rot, offset, time * weights[i] / total, Tween.TRANS_SINE, Tween.EASE_IN_OUT))
	return out
