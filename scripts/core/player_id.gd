class_name PlayerId
extends RefCounted
## 플레이어 ID 규칙. 형식은 "ID-" + 무작위 숫자 DIGITS 자리 (예: ID-042917, 앞자리 0 허용).
## 새 게임을 시작할 때 한 번 만들고 그 판 동안 바뀌지 않는다 (GameState 가 소유·저장).

const PREFIX := "ID-"
const DIGITS := 6


## 새 ID를 만든다.
static func generate(rng: RandomNumberGenerator) -> String:
	var id := PREFIX
	for i in DIGITS:
		id += str(rng.randi_range(0, 9))
	return id


## 형식에 맞는 ID인가.
static func is_valid(id: String) -> bool:
	if id.length() != PREFIX.length() + DIGITS or not id.begins_with(PREFIX):
		return false
	for c in id.substr(PREFIX.length()):
		if c < "0" or c > "9":
			return false
	return true
