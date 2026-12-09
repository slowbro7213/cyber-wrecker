class_name HintDB
extends RefCounted
## 처음 한 번만 보여 주는 HUD 힌트. 본 기록은 GameState.hints_seen 에 저장된다.

const WEAK_SPOT := "weak_spot"

const HINTS := {
	WEAK_SPOT: {
		"duration": 5.0,
	},
}


static func get_hint(id: String) -> Dictionary:
	return HINTS.get(id, {})


## 번역 키 (localization/ui.csv)
static func text_key(id: String) -> String:
	return "HINT_%s" % id.to_upper()


## 현재 언어의 힌트 문구
static func text(id: String) -> String:
	return Loc.t(text_key(id))
