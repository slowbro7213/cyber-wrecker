class_name Balance
extends RefCounted
## 모든 밸런스 수치의 단일 출처. 기획 수치 조정은 이 파일과 scripts/data/*_db.gd 에서만 한다.

# ---------------------------------------------------------------- 스탯
## 플레이어(로봇) 기본 스탯. 무기/스킬/카드/아이템 모디파이어가 이 위에 쌓인다.
## 합산값 = (base + Σadd) * (1 + Σmul)
const BASE_STATS := {
	"damage": 0.0,             # 피해량 (정수로 반올림되어 적용)
	"crit_chance": 0.01,       # 치명타 확률 1.0%
	"crit_mult": 2.0,          # 치명타 배수
	# 빗맞을 확률 10%. 함께 맞는 조각마다 따로 판정한다. 약점 적중이면 WEAK_SPOT_MISS_MULT 배.
	# 장비별 증감은 WeaponDB 각 무기의 mods.add.miss_chance.
	"miss_chance": 0.10,
	# 빗나간 조각에도 기본 피해량 × 이 비율의 피해 (최소 1, 치명타 없음). 기본 0 (스킬 '빗맞음 충격 전달' 계열로 개방)
	"miss_damage_ratio": 0.0,
	# 일격: 플레이어 타격이 조각에 맞을 때(빗나감 제외) 이 확률로 피해량과 상관없이 즉시 파괴. 기본 0 (스킬 '응력 집중 일격' 계열)
	"execute_chance": 0.0,
	# 관통: 맞은 겹 바로 뒤 겹(같은 자리 겹 묶음, 보는 쪽 기준)에 이번 타격 피해 × 비율 (최소 1). 빗나간 조각은 관통하지 않는다.
	# pierce_ratio = 바로 뒤 겹 비율. pierce_falloff > 0 이면 뒤에 남은 모든 겹을 관통하고, 한 겹 멀어질 때마다 비율 × pierce_falloff
	# (0 이면 바로 뒤 한 겹만). 규칙은 Combat.pierce_ratio. 기본 0 (스킬 '관통 공명 타격' 계열, 해머드릴, 브레이커)
	"pierce_ratio": 0.0,
	"pierce_falloff": 0.0,
	# 약점이 없는 조각을 직접 때렸을 때 약점이 생길 확률 5%. TODO(기획): 스킬트리 등으로 확률을 올리는 노드/카드 추가
	"weak_spot_chance": 0.05,
	"attack_speed": 1.2,       # 초당 공격 횟수
	# 공격 반경(반지름, m). 최종 배율 적용 후 오함마 기준 0.2m.
	"attack_radius": 0.4,
	"attack_range": 5.0,       # 사거리(m)
	"move_speed": 5.5,         # 이동 속도(m/s)
	"energy_per_attack": 3.0,  # 공격 1회당 에너지 소모
	"energy_max": 100.0,       # 최대 에너지
	"energy_drain": 2.0,       # 초당 상시 에너지 소모
	"pickup_radius": 2.0,      # 자원 자동 습득 반경(m)
	"auto_collect": 0.0,       # >0 이면 거리 무관 자동 습득
	# 자동화: 궤도 파쇄 드론. 로봇 주위를 궤도 비행하며 작업 반경 안의 현재 층 구조물을 주기적으로 때린다.
	"drone_count": 0.0,        # 궤도 파쇄 드론 수
	"drone_damage_ratio": 0.5, # 드론 1타 피해 = 로봇 피해량 * 비율 (스킬 '드론 출력 동기화' 계열로 증가)
	"drone_range": 8.0,        # 드론 작업 반경(m, 로봇 기준). 이 안의 조각을 표적으로 고른다
	# 커터 드론: 궤도 파쇄 드론과 같이 돌고 같은 피해·반경·빗맞음으로 때리지만, 커터 드론의 타격으로 부서진 조각은
	# 철근 드랍 확률에 cutter_drone_rebar_bonus 를 더한다 (철근을 못 캐는 무기여도 가산만큼 드랍).
	"cutter_drone_count": 0.0,
	"cutter_drone_rebar_bonus": 0.3,
	"drone_miss_chance": 0.15, # 드론 타격이 빗맞을 확률 15% (플레이어 miss_chance 와 별개, 로봇개도 같이 쓴다)
	# 레이더 드론: > 0 이면 층의 LEFTOVER_REVEAL_RATIO 이상을 부순 즉시(지연 없이) 남은 조각 위치를 표시한다
	"radar_drone": 0.0,
	# 로봇개: 작업층을 혼자 돌아다니며 사거리 안의 아무 조각이나 ROBOT_DOG_INTERVAL 마다 때린다 (플레이어 주위를 돌지 않음).
	# 1타 피해 = 로봇 피해량 × robot_dog_damage_ratio. 빗맞을 확률은 drone_miss_chance. 장비 청구에서 강화한다.
	"robot_dog_count": 0.0,
	"robot_dog_damage_ratio": 0.6,
	"robot_dog_speed": 3.0,    # 이동 속도(m/s)
	"robot_dog_range": 2.5,    # 사거리(m, 로봇개 머리 기준). 기본값이 천장 아랫면에 닿는 길이
	"resource_yield": 1.0,     # 자원 획득 배율
	# 충격파: 플레이어 타격이 치명타일 때 shockwave_chance 확률로 발동. 기본 0 (스킬 '고압 충격파'로 개방).
	# 범위(반지름) = 공격 반경 × shockwave_radius_mult, 피해 = 기본 피해량 × shockwave_damage_ratio (최소 1).
	"shockwave_chance": 0.0,
	"shockwave_radius_mult": 10.0,
	"shockwave_damage_ratio": 0.05,
	# 충격파 관통: 충격파가 맞힌 겹 바로 뒤 한 겹에 충격파 피해 × 비율 (최소 1). 기본 0 (스킬 '응력 관통파')
	"shockwave_pierce_ratio": 0.0,
	# 자원별 드랍 확률 가산(%p). 드랍 테이블에 그 자원이 있는 재질에만 적용한다.
	# 무기가 채취할 수 있는 자원이면 표 확률 + 가산, 채취할 수 없는 자원이면 0 + 가산 (Combat.drop_chance).
	"drop_chance_rebar": 0.0,
	"drop_chance_wood": 0.0,
	"drop_chance_copper": 0.0,
	"drop_chance_glass": 0.0,
	"drop_chance_rubber": 0.0,
	# 행운: 조각이 타격으로 부서질 때 luck_chance 확률로 발동, 그 조각의 습득 자원량 × luck_yield_mult.
	# 기본 확률 0 (스킬 '쿼크의 행운'으로 개방). 규칙은 Combat.roll_luck.
	"luck_chance": 0.0,
	"luck_yield_mult": 2.0,
	# 오버클럭 (규칙은 Overclock): overclock_chance 기본 0 (스킬 '오버클럭'으로 개방).
	# OVERCLOCK_MIN_HITS 번째 공격부터 매 공격 발동 판정, OVERCLOCK_RAMP_HITS 번마다 overclock_chance_ramp 만큼 확률 증가.
	# 발동하면 overclock_duration 초 동안 공격 속도 ×(1 + overclock_attack_speed), 공격 반경 + overclock_attack_radius,
	# 공격당 에너지 + overclock_energy_per_attack.
	"overclock_chance": 0.0,
	"overclock_chance_ramp": 0.0,
	"overclock_duration": 5.0,
	"overclock_attack_speed": 0.25,
	"overclock_attack_radius": 0.0,
	"overclock_energy_per_attack": 0.5,
	# 약점 적중 성공(약점 조준 + 빗맞지 않음) 시 그 공격의 공격 반경 가산(m). 기본 0 (스킬 '약점 파열').
	"weak_hit_radius_bonus": 0.0,
	# 약점 연쇄: 약점 적중 성공 시 조준점에서 weak_chain_radius(m) 안의 다른 약점 중 가까운 것부터
	# 최대 weak_chain_count 개에 기본 피해량 × weak_chain_damage_ratio (최소 1, 치명타·빗맞음 없음).
	# 반경 기본 0 = 연쇄 없음 (스킬 '약점 연쇄 타격'으로 개방).
	"weak_chain_radius": 0.0,
	"weak_chain_damage_ratio": 0.5,
	"weak_chain_count": 2.0,
}

## 자원 id → 드랍 확률 가산 스탯 키
const DROP_CHANCE_STATS := {
	"rebar": "drop_chance_rebar",
	"wood": "drop_chance_wood",
	"copper": "drop_chance_copper",
	"glass": "drop_chance_glass",
	"rubber": "drop_chance_rubber",
}

## 조각 재질의 결과 화면 표시 순서. 표시 이름은 material_label()
const MATERIAL_ORDER := ["ceiling", "wall", "window", "door"]


## 스탯 표시 이름 (localization/stats.csv 의 STAT_<키>). 번역이 없으면 키 그대로.
static func stat_label(key: String) -> String:
	return Loc.t("STAT_%s" % key.to_upper())


## 조각 재질 표시 이름 (localization/stats.csv 의 MATERIAL_<재질>)
static func material_label(material: String) -> String:
	return Loc.t("MATERIAL_%s" % material.to_upper())


## 하한 적용 후 플레이어 공격 스탯에 곱하는 배율. 사거리와 자동화 스탯은 별도다.
const STAT_SCALE := {
	"attack_radius": 0.25,
	"attack_range": 0.5,
	"attack_speed": 1.0 / 1.5,
}

## 스탯 하한 (디버프 누적으로 0/음수가 되는 것 방지)
const STAT_MIN := {
	"damage": 0.0,
	"crit_chance": 0.0,
	"crit_mult": 1.0,
	"miss_chance": 0.0,
	"miss_damage_ratio": 0.0,
	"execute_chance": 0.0,
	"pierce_ratio": 0.0,
	"pierce_falloff": 0.0,
	"drone_miss_chance": 0.0,
	"drone_damage_ratio": 0.0,
	"robot_dog_damage_ratio": 0.0,
	"robot_dog_speed": 0.5,
	"robot_dog_range": 0.5,
	"drone_range": 1.0,
	"cutter_drone_rebar_bonus": 0.0,
	"shockwave_chance": 0.0,
	"shockwave_radius_mult": 1.0,
	"shockwave_damage_ratio": 0.0,
	"shockwave_pierce_ratio": 0.0,
	"weak_spot_chance": 0.0,
	"attack_speed": 0.2,
	"attack_radius": 0.2,
	"attack_range": 1.0,
	"move_speed": 1.0,
	"energy_per_attack": 0.0,
	"energy_max": 10.0,
	"energy_drain": 0.1,
	"pickup_radius": 0.5,
	"resource_yield": 0.1,
	"drop_chance_rebar": 0.0,
	"drop_chance_wood": 0.0,
	"drop_chance_copper": 0.0,
	"drop_chance_glass": 0.0,
	"drop_chance_rubber": 0.0,
	"luck_chance": 0.0,
	"luck_yield_mult": 1.0,
	"overclock_chance": 0.0,
	"overclock_chance_ramp": 0.0,
	"overclock_duration": 0.5,
	"overclock_attack_speed": 0.0,
	"overclock_attack_radius": 0.0,
	"overclock_energy_per_attack": 0.0,
	"weak_hit_radius_bonus": 0.0,
	"weak_chain_radius": 0.0,
	"weak_chain_damage_ratio": 0.0,
	"weak_chain_count": 0.0,
}

const PERCENT_STATS := ["crit_chance", "miss_chance", "miss_damage_ratio", "execute_chance", "weak_spot_chance", "drone_miss_chance", "cutter_drone_rebar_bonus",
	"shockwave_chance", "shockwave_damage_ratio", "shockwave_pierce_ratio", "pierce_ratio", "pierce_falloff",
	"drop_chance_rebar", "drop_chance_wood", "drop_chance_copper", "drop_chance_glass", "drop_chance_rubber",
	"overclock_chance", "overclock_chance_ramp", "overclock_attack_speed", "weak_chain_damage_ratio", "luck_chance"]
## 행운 스탯 (행운을 개방하기 전에는 상태 팝업에 보이지 않는다)
const LUCK_STATS := ["luck_chance", "luck_yield_mult"]
## 드론 스탯 (상태 팝업에서 로봇 스탯과 따로 묶어 보여 준다)
const DRONE_STATS := ["drone_count", "cutter_drone_count", "cutter_drone_rebar_bonus", "drone_damage_ratio",
	"drone_range", "drone_miss_chance", "radar_drone"]
## 로봇개 스탯 (상태 팝업에서 따로 묶어 보여 준다)
const ROBOT_DOG_STATS := ["robot_dog_count", "robot_dog_damage_ratio", "robot_dog_speed", "robot_dog_range"]
## 충격파 스탯 (상태 팝업에서 따로 묶어 보여 준다)
const SHOCKWAVE_STATS := ["shockwave_chance", "shockwave_radius_mult", "shockwave_damage_ratio", "shockwave_pierce_ratio"]
## 관통 스탯 (얻었을 때만 상태 팝업에 보인다)
const PIERCE_STATS := ["pierce_ratio", "pierce_falloff"]
## 오버클럭 스탯 (상태 팝업에서 따로 묶어 보여 준다)
const OVERCLOCK_STATS := ["overclock_chance", "overclock_chance_ramp", "overclock_duration",
	"overclock_attack_speed", "overclock_attack_radius", "overclock_energy_per_attack"]
## 약점 스탯 (상태 팝업에서 따로 묶어 보여 준다)
const WEAK_STATS := ["weak_spot_chance", "weak_hit_radius_bonus", "weak_chain_radius",
	"weak_chain_damage_ratio", "weak_chain_count"]
## 오버클럭: 대기 중 이 번째 공격부터 발동 판정
const OVERCLOCK_MIN_HITS := 5
## 오버클럭: 이 공격 수마다 발동 확률이 overclock_chance_ramp 만큼 오른다
const OVERCLOCK_RAMP_HITS := 5
## 충격파 한 번이 찾는 조각 수 상한 (물리 질의 max_results)
const SHOCKWAVE_MAX_PIECES := 512

# ---------------------------------------------------------------- 건물
const FLOOR_COUNT := 35           # 층수 (현재 층 + 아래층만 조각으로 생성, 그 아래는 외피)
## 평면은 BuildingPlanDB(계단식 동: 코어 + 2세대/층) · UnitPlanDB(세대 유형). 여기에는 단면 치수와 분할 규칙만 둔다.
## 게임용 과장 배율. 평면 데이터는 실제 32평형 치수(m)로 두고, 월드에 놓을 때 배율을 곱한다.
## 수평 배율은 BuildingPlanDB(세대 배치·코어) 가 적용한다. 1.4² ≈ 2 → 바닥 면적 약 2배.
## 조각 분할 기준(CEILING_TILE_MAX, WALL_SEG_MAX)도 같은 배율이라 조각 수와 조각 id 는 배율과 무관하다.
const PLAN_SCALE := 1.4
const HEIGHT_SCALE := 1.25        # 세로 배율: 천장고 2.3m → 2.875m
const CEILING_HEIGHT := 2.3 * HEIGHT_SCALE  # 바닥 → 천장 (천장고)
const SLAB_THICKNESS := 0.2
const FLOOR_HEIGHT := CEILING_HEIGHT + SLAB_THICKNESS  # 층고
const WALL_THICKNESS := 0.2
const DOOR_HEIGHT := 2.1 * HEIGHT_SCALE   # 문/큰 창 높이 (위는 인방 벽)
const SILL_HEIGHT := 0.9 * HEIGHT_SCALE   # 허리창 창대 높이
const CEILING_TILE_MAX := 2.0 * PLAN_SCALE  # 천장 타일 최대 한 변
const WALL_SEG_MAX := 2.0 * PLAN_SCALE      # 벽 조각 최대 폭
const FULL_SURFACE_CELLS := 16    # 연속벽·천장 겹당 파쇄 셀
const OPENING_WALL_CELLS := 4     # 개구부 위·아래의 벽 겹당 파쇄 셀
const WINDOW_PANE_CELLS := 25    # 유리판 한 장의 파쇄 셀, 셀당 유리 단계 HP 적용
const WINDOW_PANES_PER_OPENING := 2
## 떨어진 셀이 바닥에 닿으면 다시 쪼개는 파편 수 (연출 전용, 진행 속도와 무관). 사용자 결정 4~6
const DEBRIS_FRAGMENTS_MIN := 4
const DEBRIS_FRAGMENTS_MAX := 6
const DEBRIS_FRAGMENT_MIN_AREA := 0.01   # m². 이보다 작은 셀은 덜 쪼개고, 작은 파편은 버린다
const DEBRIS_SCATTER := Vector2(0.1, 0.4)   # 착지 파편이 흩어지는 거리 (m, 최소~최대)
## 겹 구조: 벽·천장 조각은 두께 방향으로 여러 겹이다 (전체 두께는 WALL_THICKNESS / SLAB_THICKNESS 그대로).
## 겹 HP 는 겹 위치로 정한다 (layer_hp: 양쪽 겉면 SURFACE_LAYER_HP, 가운데 INNER_LAYER_HP, 사용자 결정).
## 철거량·자원은 겹 수로 나눠, 한 자리의 총량은 1겹일 때와 같다.
## 범위 타격은 보는 쪽에서 드러난 겹에만 들어가고, 겹을 깨고 남은 피해는 바로 뒤 겹으로 넘어간다 (Destructible).
const LAYERED_MATERIALS := ["ceiling", "wall"]   # 겹으로 나누는 재질 (문·창은 1겹)
const CEILING_LAYERS := 3
const EXTERIOR_WALL_LAYERS := 3   # 건물 바깥·계단홀에 닿는 벽
const INTERIOR_WALL_LAYERS := 2   # 세대 안 칸막이벽
const ELEVATOR_SPEED := 10.0       # 엘리베이터 속도 (m/s). 1층 → 35층 약 10.5초 (작업 시작 시에는 작업층으로 바로 이동하므로 출근 이동에는 안 씀)
const PIECE_HP := 10
## 재질별 1겹 조각 HP (없으면 PIECE_HP. 창은 아래 PIECE_STAGES). 이전 값: 문 5
const PIECE_HP_BY_MATERIAL := {"door": 15}
## 단계 조각: 재질 → 단계별 HP (앞 단계부터 깎이고, 깨고 남은 피해는 다음 단계로 넘어간다. 마지막 단계가 깨지면 조각 파괴).
## 창 = 유리 1 → 틀 5 (사용자 결정). drops: 그 단계가 깨질 때 굴리는 드랍 표 항목의 자원
## (DROP_TABLES 에서 앞 단계가 가져간 자원을 뺀 나머지와 철거량은 조각이 부서질 때 준다. drop_table).
## 단계 이름은 표현 쪽(InteriorModelDB.STAGE_MATERIALS)이 그 단계에서 숨길 표면을 찾는 데 쓴다.
const PIECE_STAGES := {"window": [{"name": "glass", "hp": 1, "drops": ["glass"]}, {"name": "frame", "hp": 5}]}
## 겹 조각 HP (사용자 결정). 이전에는 자리 HP 10 을 겹 수로 나눴다 (4/3/3, 5/5)
const SURFACE_LAYER_HP := 20   # 겹 묶음의 양쪽 겉면 겹 (2겹 칸막이벽은 두 겹 모두)
const INNER_LAYER_HP := 30     # 3겹 묶음의 가운데 겹
## 현재 층의 이 비율 이상을 부수면 나머지는 붕괴 처리되고 아래층으로 이동.
## 1.0 = 조각을 모두 부숴야 내려간다 (사용자 결정, 붕괴 없음). 이전 값 0.95
const FLOOR_CLEAR_RATIO := 1.0
## 남은 잔해 안내: 층의 이 비율 이상을 부수고 LEFTOVER_REVEAL_DELAY 초가 지나면 남은 조각 위치를 표시하고
## 화면 중상단에 문구를 띄운다. 레이더 드론(radar_drone)이 있으면 지연 없이 바로. 규칙은 LeftoverReveal
const LEFTOVER_REVEAL_RATIO := 0.9
## 층 철거 완료 후 플레이어가 계단·엘리베이터로 아래층에 내려서면 위층(철거한 층)의 코어(홀·벽·계단·지붕)를 부수고
## 이 보너스를 준다 (자원 획득 배율·무기 채취와 무관, 습득 스탯 없이도 플레이어에게 날아와 자동 습득).
## TODO(기획): 보너스 수량은 임시값 (층 하나 기대 드랍의 약 1할)
const FLOOR_CLEAR_BONUS := {"aggregate": 60, "rebar": 6}
## 보너스 자원 덩어리 하나에 담는 양 (골재). 철근은 1개씩
const FLOOR_CLEAR_BONUS_CHUNK := 5
const LEFTOVER_REVEAL_DELAY := 5.0

## 재질별 철거량(= 스킬 경험치 획득량)
const DEMOLITION_PER_PIECE := {
	"ceiling": 1.0,
	"wall": 1.0,
	"window": 1.2,
	"door": 0.8,
}
## 층 붕괴로 자동 처리된 조각은 철거량만 이 비율로 지급 (자원 없음)
const COLLAPSE_DEMOLITION_RATIO := 0.5

## 재질별 드랍 테이블. 무기의 harvest 목록에 없는 자원은 드랍되지 않는다
## (단, 드랍 확률 가산 스탯 DROP_CHANCE_STATS 가 있으면 그 확률만큼 드랍된다).
const DROP_TABLES := {
	"ceiling": [
		{"res": "aggregate", "min": 2, "max": 4, "chance": 1.0},
		{"res": "rebar", "min": 1, "max": 1, "chance": 0.5},
	],
	"wall": [
		{"res": "aggregate", "min": 1, "max": 3, "chance": 1.0},
		{"res": "rebar", "min": 1, "max": 1, "chance": 0.35},
	],
	"window": [
		{"res": "aggregate", "min": 1, "max": 2, "chance": 1.0},
		{"res": "glass", "min": 1, "max": 1, "chance": 0.3},
		{"res": "rubber", "min": 1, "max": 1, "chance": 0.05},
	],
	"door": [
		{"res": "wood", "min": 1, "max": 2, "chance": 0.8},
		{"res": "copper", "min": 1, "max": 1, "chance": 0.1},
	],
}

# ---------------------------------------------------------------- 전투/실력 요소
## 약점: 약점이 없는 조각을 직접 때리면 weak_spot_chance 확률로 표면에 약점이 생긴다.
## 조준점이 약점 반경 안이면 확정 치명타. 약점이 있는 조각은 맞을 때마다 약점이 이동한다.
const WEAK_SPOT_RADIUS := 0.35
## 약점을 맞힐 때 빗맞을 확률 배율 (총 빗맞을 확률 10% → 5%)
const WEAK_SPOT_MISS_MULT := 0.5

# ---------------------------------------------------------------- 공격 동작
## 플레이어 공격 1회 주기(1 / attack_speed)를 들어 올리기 → 내려치기 → 되돌리기로 나눈 비율 (나머지 = 되돌리기).
## 피해는 내려친 순간(주기 × (WINDUP + STRIKE))에 들어간다. 주기 자체는 그대로라 초당 타격 수는 attack_speed 와 같다.
## 조준을 시작하고 첫 타격까지 그만큼 늦다. 시뮬레이터는 이 지연을 work_efficiency 에 포함된 것으로 본다.
const SWING_WINDUP_RATIO := 0.65   # 천천히 들어 올린다
const SWING_STRIKE_RATIO := 0.15   # 빠르게 내려친다

# ---------------------------------------------------------------- 자동화
const DRONE_INTERVAL := 1.5       # 드론 1기당 타격 주기(초)
const DRONE_ENERGY_PER_HIT := 0.5    # 드론 타격 1회당 에너지 (빗맞아도 소모)
const ROBOT_DOG_INTERVAL := 1.0      # 로봇개 타격 주기(초)
const ROBOT_DOG_ENERGY_PER_HIT := 0.5  # 로봇개 타격 1회당 에너지 (빗맞아도 소모)

# ---------------------------------------------------------------- 기타
const TABLET_POWER_COST := 15.0   # 태블릿 열람 시 에너지 공급량
const LOW_ENERGY_RATIO := 0.25

# ---------------------------------------------------------------- 영감 카드
## 목표: 약 3일마다 1장. 하루 철거량은 초반엔 하루 약 1.7배씩, 성장이 포화되는 후반엔 약 1.2배씩 늘어난다.
## 그래서 카드 간 필요 철거량의 배율을 GROWTH 에서 시작해 장마다 GROWTH_DECAY 씩 줄인다 (하한 GROWTH_MIN).
## 카드 간 필요량 = BASE, BASE × GROWTH, … (장마다 배율이 GROWTH_DECAY 씩 줄고 GROWTH_MIN 에서 멈춘다)
## 진행 속도가 바뀌는 변경 뒤에는 밸런스 시뮬레이터(--mode=sweep)로 다시 맞춘다 (AGENTS.md §8).
## 목표 간격 2~4일은 tests/unit/test_card_pacing.gd 가 검증한다.
const CARD_THRESHOLD_BASE := 22.0
const CARD_THRESHOLD_GROWTH := 3.6
const CARD_THRESHOLD_GROWTH_DECAY := 1.0
const CARD_THRESHOLD_GROWTH_MIN := 1.5

## n번째(0부터) 영감 카드가 지급되는 누적 철거량
static func card_threshold(index: int) -> float:
	return card_threshold_with(index, CARD_THRESHOLD_BASE, CARD_THRESHOLD_GROWTH,
		CARD_THRESHOLD_GROWTH_DECAY, CARD_THRESHOLD_GROWTH_MIN)


## 임계치 공식 본체. 밸런스 시뮬레이터가 후보값을 비교할 때도 이 함수를 쓴다.
static func card_threshold_with(index: int, base: float, growth: float, decay: float, growth_min: float) -> float:
	var total := 0.0
	var step := base
	for k in index + 1:
		total += step
		step *= maxf(growth_min, growth - decay * k)
	return total

## 같은 제안에서 n번째 리롤 비용
static func reroll_cost(reroll_index: int) -> Dictionary:
	return {"aggregate": 10 * (reroll_index + 1)}


## 공격 1회 주기(초)
static func swing_cycle(attack_speed: float) -> float:
	return 1.0 / maxf(attack_speed, 0.01)


## 공격을 시작하고 내려친 순간(피해 시점)까지 걸리는 시간(초)
static func swing_impact_delay(attack_speed: float) -> float:
	return swing_cycle(attack_speed) * (SWING_WINDUP_RATIO + SWING_STRIKE_RATIO)


## 재질별 조각 HP (단계 조각이면 단계 HP 합)
static func piece_hp(mat_id: String) -> int:
	var stages := stage_hps(mat_id)
	if stages.size() > 1:
		var total := 0
		for v in stages:
			total += v
		return total
	return int(PIECE_HP_BY_MATERIAL.get(mat_id, PIECE_HP))


## stage 단계가 깨질 때 굴리는 드랍 표. 단계가 없는 재질이나 마지막 단계는 앞 단계가 가져간 자원을 뺀 나머지.
static func drop_table(mat_id: String, stage: int) -> Array:
	var table: Array = DROP_TABLES.get(mat_id, [])
	var stages: Array = PIECE_STAGES.get(mat_id, [])
	if stages.size() <= 1:
		return table
	var out := []
	if stage < stages.size() - 1:
		var own: Array = stages[stage].get("drops", [])
		for e: Dictionary in table:
			if own.has(e["res"]):
				out.append(e)
		return out
	var taken := []
	for k in stages.size() - 1:
		taken.append_array(stages[k].get("drops", []))
	for e: Dictionary in table:
		if not taken.has(e["res"]):
			out.append(e)
	return out


## 1겹 조각의 단계별 HP. 단계가 없는 재질은 [piece HP] 하나.
static func stage_hps(mat_id: String) -> Array[int]:
	var out: Array[int] = []
	for s: Dictionary in PIECE_STAGES.get(mat_id, []):
		out.append(int(s["hp"]))
	if out.is_empty():
		out.append(int(PIECE_HP_BY_MATERIAL.get(mat_id, PIECE_HP)))
	return out


## 겹 조각 HP: 1겹이면 piece_hp, 여러 겹이면 양쪽 겉면(0번·마지막) SURFACE_LAYER_HP, 그 사이 INNER_LAYER_HP
## (예: 3겹 20/30/20, 2겹 20/20).
static func layer_hp(mat_id: String, layer: int, layers: int) -> int:
	if layers <= 1:
		return piece_hp(mat_id)
	if layer == 0 or layer == layers - 1:
		return SURFACE_LAYER_HP
	return INNER_LAYER_HP
