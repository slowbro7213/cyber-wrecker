class_name ImpactFeedback
extends Resource
## 타격 한 종류(일반 타격, 치명타, 충격파 …)의 화면 반응 데이터. ImpactFeedbackPlayer 가 재생한다.
## 인스턴스는 resources/feedback/*.tres. 효과음·이펙트가 생기면 이 리소스에 필드를 추가하고
## ImpactFeedbackPlayer.play 에서 재생한다 (종류를 늘릴 때는 .tres 만 추가).

## 더할 화면 흔들림 세기 (CameraShake.add_trauma, 0~1)
@export_range(0.0, 1.0, 0.01) var shake := 0.6
