class_name ImpactFeedbackPlayer
extends Node
## 플레이어 공격의 화면 반응을 재생한다. AttackController 의 로컬 시그널만 받으므로 드론·로봇개 타격에는 반응하지 않는다.
## 어떤 타격에 어떤 반응을 쓸지는 ImpactFeedback 리소스로 바꾼다.

## 피해를 준 타격 (치명타 없음)
@export var hit: ImpactFeedback = preload("res://resources/feedback/impact_hit.tres")
## 피해를 준 타격 중 치명타가 하나라도 있음
@export var crit: ImpactFeedback = preload("res://resources/feedback/impact_crit.tres")
## 치명타 충격파 발동 (치명타 반응에 더해진다)
@export var shockwave: ImpactFeedback = preload("res://resources/feedback/impact_shockwave.tres")

var _shake: CameraShake


func setup(attack: AttackController, shake: CameraShake) -> void:
	_shake = shake
	attack.struck.connect(_on_attack_struck)
	attack.shockwave_fired.connect(_on_attack_shockwave_fired)


## 반응 하나를 world_pos 에서 재생한다.
func play(feedback: ImpactFeedback, _world_pos: Vector3) -> void:
	if feedback == null:
		return
	if _shake != null and feedback.shake > 0.0:
		_shake.add_trauma(feedback.shake)


func _on_attack_struck(point: Vector3, is_crit: bool) -> void:
	play(crit if is_crit else hit, point)


func _on_attack_shockwave_fired(center: Vector3, _radius: float) -> void:
	play(shockwave, center)
