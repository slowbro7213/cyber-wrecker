@warning_ignore_start("unused_signal")
extends Node
## 전역 시그널 허브. 시스템 간 직접 참조를 줄이기 위해 사용.

# 상태 변화
signal resources_changed
signal stats_changed
signal energy_changed(current: float, maximum: float)
signal energy_depleted
signal demolition_changed(total: float, xp: float)
signal progression_changed  # 스킬/아이템/무기/카드 구매·획득

# 월드
signal piece_destroyed(piece: Node, with_drops: bool)
signal floor_cleared(floor_index: int)   # 층 100% 철거 (마지막 층이 아니면 이제 아래층으로 직접 내려간다)
signal floor_descended(floor_index: int)   # 철거한 층에서 아래층(floor_index)으로 내려섬 → 위층 코어 파괴 + 보너스
signal weak_spot_revealed(piece: Node)  # 조각에 약점이 처음 나타남 (이동은 해당 없음)
signal building_demolished
signal stair_block_changed(floor_index: int, inside: bool)   # 플레이어가 계단 막이 앞 구역에 들어옴/나감
signal leftover_reveal_changed(active: bool)   # 남은 잔해 안내(하이라이트 + 문구)가 켜짐/꺼짐

# 흐름/UI
signal card_offer_requested
signal adjutant_message(text: String)
signal lore_opened(entry: Dictionary)
signal damage_dealt(world_pos: Vector3, amount: int, crit: bool, from_drone: bool)
signal hit_missed(world_pos: Vector3)   # 조각 하나에 대한 타격이 빗나감
signal shockwave_triggered(world_pos: Vector3, radius: float)   # 치명타 충격파 발동
signal overclock_started(duration: float)   # 오버클럭 발동
signal overclock_ended
signal weak_chain_triggered(origin: Vector3, targets: Array[Vector3])   # 약점 연쇄: 조준점 → 연쇄로 맞은 약점들
signal execute_triggered(world_pos: Vector3)   # 일격: 조각이 피해량과 상관없이 즉시 파괴됨
signal luck_triggered(world_pos: Vector3, yield_mult: float)   # 행운: 부서진 조각의 습득 자원 × yield_mult
signal settings_applied   # 설정 화면에서 [적용] — 밝기 등 설정값을 읽는 노드가 다시 적용한다
