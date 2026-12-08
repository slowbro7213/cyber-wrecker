class_name AdjutantLines
extends RefCounted
## AI 부관 대사. 상부(기업) 지침에 충실, 효율/최적화만 말한다.

const LINES := {
	"day_start": [
		"충전 완료. 오늘의 목표: 단위 에너지당 철거량 극대화.",
		"작업을 개시하십시오. 지연 1초당 프로젝트 IRR 이 하락합니다.",
	],
	"enter_building": [
		"최상단 미철거 층으로 이동합니다. 천장 → 벽 순서를 권장합니다.",
		"현장 진입 확인. 잔존 가재도구는 회수 가치 없음으로 분류됩니다.",
	],
	"low_energy": [
		"에너지 잔량 경고. 남은 출력으로 최대한 처리하십시오.",
	],
	"floor_cleared": [
		"층 철거 완료. 계단이나 엘리베이터로 아래층에 내려가십시오. 일정 대비 양호.",
		"층 구조물 제거 확인. 아래층으로 직접 이동하십시오. 이동 시간도 비용입니다.",
	],
	"day_end": [
		"에너지 고갈. 캠프로 회수합니다. 오늘 실적을 상부에 보고하겠습니다.",
		"작업 종료. 내일은 오늘보다 효율적이길 기대합니다.",
	],
	"purchase": [
		"청구 승인. 비용은 현장 회수 자원에서 차감됩니다.",
	],
	"cannot_afford": [
		"자원 부족. 청구를 반려합니다.",
	],
	"crafted": [
		"제조 완료. 장비 교체 비용은 현장 회수 자원에서 차감됐습니다.",
	],
	"craft_cannot_afford": [
		"자원 부족. 제조를 진행할 수 없습니다.",
	],
	"fabricator_locked": [
		"제조 공정 미습득. 스킬 '제조술'을 먼저 습득하십시오.",
	],
	"lore_found": [
		"비업무 데이터 열람 감지. 작업 효율에 영향 없도록 하십시오.",
		"해당 기록물은 철거 일정과 무관합니다.",
	],
	"tablet_no_power": [
		"태블릿 구동에 필요한 에너지가 부족합니다.",
	],
	"card": [
		"현장 경험이 축적되었습니다. 작업 방식을 최적화하십시오.",
	],
	"building_done": [
		"A-7동 철거 완료. 상부 평가를 대기합니다.",
	],
}


static func pick(event: String, rng: RandomNumberGenerator) -> String:
	var arr: Array = LINES.get(event, [])
	if arr.is_empty():
		return ""
	return arr[rng.randi_range(0, arr.size() - 1)]
