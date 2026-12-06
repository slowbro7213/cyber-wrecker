class_name LoreDB
extends RefCounted
## 건물 내 남겨진 기록물.
## type "note"   : 종이 노트. 바로 열람.
## type "tablet" : 아이패드. 에너지를 공급(Balance.TABLET_POWER_COST)해야 열람.
## floor: 0 = 1층. unit: 세대 id (BuildingPlanDB.UNITS). pos: 그 세대 평면(UnitPlanDB) 로컬 (x, z) — 평면 안쪽이어야 한다.

const ENTRIES := [
	{
		"id": "note_eviction_notice",
		"floor": 34,  # 최상층
		"unit": "B",
		"pos": Vector2(-4.5, -3.3),  # 침실3
		"type": "note",
		"title": "구겨진 고지서",
		"body": "[퇴거 최종 통보]\n본 단지는 (주)뉴헤이븐 리얼티의 '스카이라인 2100' 재개발 구역으로 확정되었습니다.\n점유자는 고지일로부터 7일 이내 퇴거하십시오.\n이주 지원금: 해당 없음 (무단 점유자)\n\n— 여백에 연필 글씨: '여기서 30년 살았는데 무단이래.'",
	},
	{
		"id": "tablet_board_minutes",
		"floor": 24,
		"unit": "B",
		"pos": Vector2(4.5, 3.3),  # 침실2
		"type": "tablet",
		"title": "업무용 태블릿 — 투자 심의 요약",
		"body": "안건: A-7동 철거 방식\n- 외부 인력 투입 시 예상 비용 대비 수익률 4.1%p 감소.\n- 단일 자율 철거 유닛 + 현장 자원 재활용 시 비용 최소화.\n- 거주권 분쟁 리스크: 법무팀 '무시 가능' 판정.\n- 녹지/공공보행로 설계안: 분양가 영향 없음 → 삭제.\n결론: 수익성 극대화 안 채택.",
	},
	{
		"id": "note_child_drawing",
		"floor": 12,
		"unit": "A",
		"pos": Vector2(-1.5, 3.5),  # 거실
		"type": "note",
		"title": "크레파스 그림",
		"body": "삐뚤빼뚤한 아파트 그림. 창문마다 사람 얼굴이 그려져 있다.\n아래에 적힌 글씨: '우리 집. 엘리베이터는 고장났지만 옥상에서 별이 보임.'",
	},
]


static func get_entry(id: String) -> Dictionary:
	for e in ENTRIES:
		if e["id"] == id:
			return e
	return {}
