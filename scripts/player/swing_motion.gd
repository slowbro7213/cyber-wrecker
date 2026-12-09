class_name SwingMotion
extends AttackMotion
## 휘두르기 동작 (세로 내려치기, 가로 휘두르기 …). 형제: ThrustMotion.
## 쉬는 자세 → raise(들기) → strike(치기, 끝 = 피해 시점) → [follow(밀어 치기, 되돌리기 시간 × follow_ratio)] → 쉬는 자세.

@export var raise_rotation := Vector3.ZERO
@export var raise_offset := Vector3.ZERO
## 치는 자세 (끝 = 피해 시점). 가로 휘두르기는 머리가 화면 중앙(조준점)에 오도록 맞춘다.
@export var strike_rotation := Vector3.ZERO
@export var strike_offset := Vector3.ZERO
## 치고 나서 조금 더 밀어 치는 자세. follow_ratio = 0 이면 쓰지 않고 바로 되돌린다.
@export var follow_rotation := Vector3.ZERO
@export var follow_offset := Vector3.ZERO
@export_range(0.0, 0.9, 0.01) var follow_ratio := 0.0


func _windup_poses(time: float) -> Array[AttackMotion.Pose]:
	return [AttackMotion.Pose.new(raise_rotation, raise_offset, time, Tween.TRANS_SINE, Tween.EASE_IN_OUT)]


func _strike_poses(time: float) -> Array[AttackMotion.Pose]:
	return [AttackMotion.Pose.new(strike_rotation, strike_offset, time, Tween.TRANS_CUBIC, Tween.EASE_IN)]


func _recover_poses(time: float) -> Array[AttackMotion.Pose]:
	var out: Array[AttackMotion.Pose] = []
	var follow := time * follow_ratio
	if follow > 0.0:
		out.append(AttackMotion.Pose.new(follow_rotation, follow_offset, follow, Tween.TRANS_SINE, Tween.EASE_OUT))
	out.append(AttackMotion.Pose.new(Vector3.ZERO, Vector3.ZERO, time - follow, Tween.TRANS_SINE, Tween.EASE_IN_OUT))
	return out
