class_name HintDB
extends RefCounted
## 처음 한 번만 보여 주는 HUD 힌트. 본 기록은 GameState.hints_seen 에 저장된다.

const WEAK_SPOT := "weak_spot"

const HINTS := {
	WEAK_SPOT: {
		"text": "약점 발견 — 조준점을 약점에 맞추면 확정 치명타",
		"duration": 5.0,
	},
}


static func get_hint(id: String) -> Dictionary:
	return HINTS.get(id, {})
