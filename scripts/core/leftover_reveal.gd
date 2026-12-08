class_name LeftoverReveal
extends RefCounted
## 남은 잔해 안내 규칙. 층은 조각을 모두 부숴야 내려가므로(Balance.FLOOR_CLEAR_RATIO = 1.0),
## 층의 LEFTOVER_REVEAL_RATIO 이상을 부순 뒤 delay 초가 지나면 남은 조각 위치를 알려 준다.
## 표시(하이라이트·문구)는 LeftoverGuide 가 맡는다.


## 기준 비율을 넘은 뒤 안내까지 기다리는 시간(초). 레이더 드론이 있으면 0
static func delay(stats: StatBlock) -> float:
	if stats.get_value("radar_drone") > 0.0:
		return 0.0
	return Balance.LEFTOVER_REVEAL_DELAY


## progress: 층 철거 비율(0~1), waited: 기준 비율을 넘은 뒤 흐른 작업 시간(초)
static func should_reveal(progress: float, waited: float, stats: StatBlock) -> bool:
	if progress < Balance.LEFTOVER_REVEAL_RATIO or progress >= 1.0:
		return false
	return waited >= delay(stats)
