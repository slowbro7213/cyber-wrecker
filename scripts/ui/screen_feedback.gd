class_name ScreenFeedback
extends Resource
## 게임 사건(층 철거 완료, 철거 완료 보너스 …)의 화면 반응 데이터. ScreenFeedbackPlayer 가 재생한다.
## 인스턴스는 resources/feedback/screen_*.tres. 효과음 등이 생기면 이 리소스에 필드를 추가하고
## ScreenFeedbackPlayer.play 에서 재생한다 (사건을 늘릴 때는 .tres 만 추가).

@export_group("Edge flash")
## 가장자리 빛 색. 알파 0이면 빛을 쓰지 않는다.
@export var flash_color := Color(1.0, 0.9, 0.25, 1.0)
## 점멸 횟수
@export_range(1, 10) var flash_count := 1
## 한 번 점멸: 밝아지기 → 유지 → 사라지기 (초), 점멸 사이 간격 (초)
@export_range(0.0, 2.0, 0.01) var flash_fade_in := 0.1
@export_range(0.0, 2.0, 0.01) var flash_hold := 0.2
@export_range(0.0, 2.0, 0.01) var flash_fade_out := 0.5
@export_range(0.0, 2.0, 0.01) var flash_gap := 0.0
## 가장 밝을 때 세기 (0~1)
@export_range(0.0, 1.0, 0.01) var flash_peak := 0.8
## 빛이 들어오는 깊이 (화면 짧은 변 대비 비율)
@export_range(0.01, 0.5, 0.01) var flash_width := 0.12


## 가장자리 빛을 쓰는지
func has_flash() -> bool:
	return flash_color.a > 0.0 and flash_peak > 0.0


## 점멸 전체 길이 (초)
func flash_duration() -> float:
	var one := flash_fade_in + flash_hold + flash_fade_out
	return one * flash_count + flash_gap * (flash_count - 1)
