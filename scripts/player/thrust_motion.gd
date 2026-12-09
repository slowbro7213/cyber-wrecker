class_name ThrustMotion
extends AttackMotion
## 찌르기 동작 (해머드릴, 매시브 브레이커: 창으로 찌르듯). 형제: SwingMotion.
## 쉬는 자세(끝이 앞을 향함) → draw(손잡이 축으로 뒤로 당기기) → thrust(조준점으로 곧게 내지르기, 끝 = 피해 시점)
## → hold(박힌 채 떨림, 되돌리기 시간 × hold_ratio) → 쉬는 자세로 빠지기.

## 뒤로 당긴 자세 (offset z + 가 몸 쪽).
@export var draw_rotation := Vector3.ZERO
@export var draw_offset := Vector3(0.0, 0.0, 0.12)
## 내지른 자세 (끝 = 피해 시점). 끝이 화면 중앙(조준점)을 향하도록 맞춘다.
@export var thrust_rotation := Vector3.ZERO
@export var thrust_offset := Vector3(0.0, 0.0, -0.3)
## 내지른 채 머무는 시간 (되돌리기 구간 비율). 0이면 바로 빠진다.
@export_range(0.0, 0.9, 0.01) var hold_ratio := 0.0
## 머무는 동안 앞뒤로 떠는 폭 (m)과 왕복 횟수 (드릴·브레이커의 타격 떨림). 0이면 떨지 않는다.
@export var chatter_amplitude := 0.0
@export_range(0, 12) var chatter_count := 0


func _windup_poses(time: float) -> Array[AttackMotion.Pose]:
	return [AttackMotion.Pose.new(draw_rotation, draw_offset, time, Tween.TRANS_SINE, Tween.EASE_IN_OUT)]


func _strike_poses(time: float) -> Array[AttackMotion.Pose]:
	return [AttackMotion.Pose.new(thrust_rotation, thrust_offset, time, Tween.TRANS_EXPO, Tween.EASE_IN)]


func _recover_poses(time: float) -> Array[AttackMotion.Pose]:
	var out: Array[AttackMotion.Pose] = []
	var hold := time * hold_ratio
	if hold > 0.0:
		var steps := chatter_count * 2 if chatter_amplitude > 0.0 else 0
		if steps == 0:
			out.append(AttackMotion.Pose.new(thrust_rotation, thrust_offset, hold, Tween.TRANS_LINEAR, Tween.EASE_IN_OUT))
		else:
			# 박힌 자리에서 뒤(+z)로 튕겼다가 돌아오기를 되풀이한다
			var back := Vector3(0.0, 0.0, chatter_amplitude)
			for i in steps:
				var offset := thrust_offset + (back if i % 2 == 0 else Vector3.ZERO)
				out.append(AttackMotion.Pose.new(thrust_rotation, offset, hold / steps, Tween.TRANS_SINE, Tween.EASE_IN_OUT))
	out.append(AttackMotion.Pose.new(Vector3.ZERO, Vector3.ZERO, time - hold, Tween.TRANS_SINE, Tween.EASE_IN_OUT))
	return out
