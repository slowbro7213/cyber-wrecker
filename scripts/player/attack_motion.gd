class_name AttackMotion
extends Resource
## 1인칭 공격 동작의 공통 틀 (추상). 형제 구현: SwingMotion(휘두르기), ThrustMotion(찌르기). WeaponView 가 재생한다.
## 인스턴스는 resources/attack_motion/*.tres, 무기별 선택은 WeaponDB 의 "attack_motion"(없으면 WeaponView.DEFAULT_MOTION).
## 공격 주기를 Balance.SWING_* 비율로 준비(windup) → 치기(strike, 끝 = 피해 시점) → 되돌리기(recover)로 나누는 것은
## 여기서만 한다 (phase_times). 구현은 구간마다 자세 목록(Pose)을 정하고, 구간 안 자세 시간의 합은 받은 구간 길이와 같아야 한다.
## 연속 공격 연출은 chain_poses(이어지는 공격)와 release_poses(공격이 끊긴 뒤 제자리로)로 정한다.
## 자세 = rotation(손(그립) 기준 오일러 각, 도, Godot YXZ 순서: z 화면 앞 축 기울기 → x 들기 → y 세로 축 돌기)
## + offset(손이 쉬는 자리에서 움직이는 양, 카메라 기준 m, +x 오른쪽, +y 위, +z 뒤).
## 무기는 동작하는 동안 손잡이 축으로 돌지 않는다 (치는 면이 바뀌지 않게).

## 쉬는 자세의 무기 기울기 (도, x + 손잡이 앞이 들림 / y + 화면 중앙 쪽). 동작하는 동안에도 그대로 (그 위에 자세를 더한다).
@export var hold_rotation := Vector3(34.95, 5.73, 0.0)
## 손잡이 축 굴림 (도, 쉴 때 포함 항상). 0이면 머리 아래쪽 끝(-X)이 앞면.
@export var hold_roll := 0.0


## 자세 하나로 옮겨 가는 구간.
class Pose:
	var rotation: Vector3
	var offset: Vector3
	var time: float
	var trans: Tween.TransitionType
	var ease_type: Tween.EaseType
	## 이 자세에 닿는 순간이 피해 시점이다 (치기 구간의 마지막 자세).
	var is_impact := false

	func _init(rotation_deg: Vector3, offset_m: Vector3, duration: float,
			transition: Tween.TransitionType, easing: Tween.EaseType) -> void:
		rotation = rotation_deg
		offset = offset_m
		time = duration
		trans = transition
		ease_type = easing


## 공격 1회의 자세 목록 (cycle = 공격 주기, 초). 시간 합 = cycle. 치기 구간의 마지막 자세가 피해 시점이다.
## 휘두르기는 쉬는 자세(0, 0)로 끝나고, 찌르기는 박힌 자세로 끝난다 (그 뒤는 release_poses).
func poses(cycle: float) -> Array[AttackMotion.Pose]:
	var t := phase_times(cycle)
	var out: Array[AttackMotion.Pose] = []
	out.append_array(_windup_poses(t.x))
	var strike_poses := _strike_poses(t.y)
	strike_poses[-1].is_impact = true
	out.append_array(strike_poses)
	out.append_array(_recover_poses(t.z))
	return out


## 앞 공격 동작이 아직 이어지는 중(박힌 채)에 다음 공격이 시작될 때의 자세 목록. 규약은 poses 와 같다.
## 기본은 poses 그대로 (매번 같은 동작).
func chain_poses(cycle: float) -> Array[AttackMotion.Pose]:
	return poses(cycle)


## 공격 1회가 끝난 뒤 다음 공격이 이어지지 않을 때 재생할 자세 목록. 마지막은 쉬는 자세(0, 0)다.
## 마지막 자세 전까지는 아직 이어지는 중으로 본다 (그 사이 다음 공격이 오면 chain_poses).
## 비어 있으면 poses 가 이미 쉬는 자세로 끝난다.
func release_poses() -> Array[AttackMotion.Pose]:
	return []


## 공격 주기를 (준비, 치기, 되돌리기) 시간으로 나눈다 (Balance.SWING_* 비율).
static func phase_times(cycle: float) -> Vector3:
	var windup := cycle * Balance.SWING_WINDUP_RATIO
	var strike := cycle * Balance.SWING_STRIKE_RATIO
	return Vector3(windup, strike, maxf(cycle - windup - strike, 0.01))


## 준비 구간 자세들 (구현이 정한다).
func _windup_poses(_time: float) -> Array[AttackMotion.Pose]:
	push_error("AttackMotion._windup_poses 는 구현이 정한다")
	return []


## 치기 구간 자세들. 마지막 자세에 닿는 순간 피해가 들어간다.
func _strike_poses(_time: float) -> Array[AttackMotion.Pose]:
	push_error("AttackMotion._strike_poses 는 구현이 정한다")
	return []


## 되돌리기 구간 자세들 (구현이 정한다).
func _recover_poses(_time: float) -> Array[AttackMotion.Pose]:
	push_error("AttackMotion._recover_poses 는 구현이 정한다")
	return []
