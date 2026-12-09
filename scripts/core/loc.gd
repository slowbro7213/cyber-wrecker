class_name Loc
extends RefCounted
## 번역 조회. 정적 함수·RefCounted 에서 쓴다 (노드에서는 tr()).
## 원본은 localization/*.csv (AGENTS.md §4.6).


## key 의 현재 언어 문구. 키가 없으면 key 를 그대로 돌려준다.
static func t(key: String) -> String:
	return String(TranslationServer.translate(key))
