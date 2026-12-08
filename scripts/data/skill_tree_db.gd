class_name SkillTreeDB
extends RefCounted
## 스킬트리: 레벨(Level 1 ~ MAX_LEVEL) 단위의 트리 노드 그래프.
## - LEVELS[0] = Level 1. Level 1 은 루트 스킬 1개뿐이다.
## - 각 노드는 parents(선행 노드 id 목록)를 가진다. 선행을 **모두** 습득해야 개방된다 (루트는 parents = []).
##   parents[0] 은 선행 중 가장 높은 레벨이어야 한다 (그래프 배치 기준, 보통 바로 아래 레벨). 나머지 선행은 더 아래 아무 레벨이어도 된다.
## - 각 노드는 1회 습득, 비용은 철거 경험치(demolition_xp). 효과(mods)는 노드마다 독립이다 (부모 효과를 물려받지 않음).
## - desc 는 툴팁에 보이는 짧은 설명, 상세 능력치는 mods 에서 만든다.
## - unlocks(선택): 습득하면 열리는 기능 id (FEATURE_*). 표시 문구는 FEATURE_LABELS.
## TODO(기획): Level 11~12 는 약점·행운 계열, 충격파 관통(L11), 일부 공격/이동 속도 노드만 있다. 다른 계열의 Level 11~12 는 미정 (UI 에는 잠긴 빈 칸으로 표시).
## 에너지 계열(최대 에너지): 보조 배터리 셀(L2) → 고밀도 셀 팩(L3) → 전고체 전지(L4) → 슈퍼커패시터 뱅크(L5) → 마이크로 융합 셀(L6).
## 절전 계열(초당 에너지 소모 감소): 보조 배터리 셀(L2) → 저전력 회로(L3) → 폐열 회수 회로(L4) → 적응형 전력 관리(L5).
## 타격 절전 계열(공격당 에너지 감소): 반동 회수(L5, 선행 폐열 회수 회로 + 충격파 확산) → L6 → L7 → L8.
## 충격파 계열: 역장 충격파(L5, 선행 중타격 + 구조 해석) → 역장 위상 동기화(L6, 확률) → 확률(L7) / 범위(L7~9) / 피해(L7~10).
## 회수 계열(자원 획득 배율): 분광 선별 회수(L4) → 나노 분쇄 회수기(L5) → 원자 분리막(L6) → 플라스마 정련로(L7) → 물질 재합성기(L8).
## 드랍 계열(자원별 드랍 확률 가산, 채취 못 하는 무기도 가산만큼 드랍): 나노 분쇄 회수기(L5) →
##   철근(L6) → 목재(L7) → 구리(L8) → 유리(L9) → 고무(L10). 골재 환산 가치가 낮은 자원부터.
## 오버클럭(L5): 자동 실행이 아니라 발동형 (규칙은 Overclock). 오버클럭에서 네 갈래가 L6 → L9 로 이어진다:
##   발동 확률 증가(5타마다 가산) / 발동 시 공격 속도 / 발동 시 공격 반경 / 지속시간.
## 약점 계열: 응력 지도 작성(L7, 선행 운동에너지 버퍼 + 스윙 리듬 + 적응형 전력 관리) → L8 → L9 → L10 (약점 발생 확률).
##   L9 초음파 탐상에서 약점 연쇄 타격(L10) → 반경 / 피해 비율 / 최대 개수(각 L11 → L12),
##   약점 파열(L10, 약점 적중 시 공격 반경) → L11 → L12 로 갈라진다.
## 중타격 + 운동에너지 버퍼 → L7 타격점 예측 연산(치명타 확률) / 관절 가속 모듈(공격 속도).
## 행운 계열: 쿼크의 행운(L10, 선행 인공 지진파 + 전도체 추적기, 파괴 시 0.5% 확률로 자원 ×2)
##   → 불확정성 증폭기(L11, ×3) → 다세계 수확(L12, ×5) / 양자 요동 포착(L12, +0.25%p) / 확률장 편향(L12, +0.25%p).
## 공격 속도: 템포 조속기(L4, 선행 저전력 회로 + 스윙 리듬) / 타격 스케줄러(L9, 선행 전도체 추적기 + 타격점 예측 연산)
##   / 붕괴 박자 동조(L11, 선행 붕괴 예측 모델 + 관절 가속 모듈).
## 이동 속도(move_speed, 곱연산): 융합 각부 구동기(L7, 선행 마이크로 융합 셀) / 과급 보행 프로토콜(L10, 선행
##   리미터 해제 프로토콜 + 플라스마 정련로) / 군집 기동 벡터(L11, 선행 군집 궤도 관제 + 붕괴 예측 모델).
## 빗나감 확률 감소: 서보 궤적 보정(L9, 선행 서보 과급기 + 서보 정밀 튜닝) / 중력 고정 조준(L10, 선행 중력 왜곡 타격
##   + 무손실 구동계) / 확률 붕괴 조준(L11, 선행 쿼크의 행운 + 타격 스케줄러).
## 빗나감 시 피해(miss_damage_ratio): 빗맞음 충격 전달(L6, 선행 반동 회수 + 템포 조속기) → 잔류 충격 유도(L7)
##   → 스침 공명(L9, 선행 장거리 파동 + 잔류 충격 유도). 각 기본 피해량의 10%.
## 공격 반경: 하중 경로 타격(L4, 선행 구조 해석 + 충격파 확산) / 융합 충격장(L10, 선행 초음파 탐상 + 마이크로 융합 셀)
##   → 플라스마 충격 외피(L11).
## 일격(execute_chance, 피해량 무관 즉시 파괴): 특이점 일격(L8, 선행 역장 축전 코일 + 융합 각부 구동기, 3%)
##   → 임계 파단 연산(L9, +2%p) → 구조 소멸 타격(L10, +3%p).
## 관통(맞은 겹 뒤 겹에 피해, 규칙은 Combat.pierce_ratio): 관통 공명 타격(L7, 선행 출력 증폭 헤드 + 자기 공명 탐지, 바로 뒤 겹 10%)
##   → 고조파 관통(L8, +5%p) → 심층 공명 구동(L9, +10%p).
##   역장 관통파(L9, 선행 특이점 일격, 충격파가 맞힌 겹 바로 뒤 겹에 충격파 피해 15%) → 집속 관통파(L10, +10%p) → 특이점 관통파(L11, +15%p).
## 만물 회수 프로토콜(L12, 선행 과급 보행 프로토콜 + 고분자 회수 촉매, 둘 다 L10): 모든 자원 드랍 확률 +5%p.
## 광역 연타 알고리즘(L10, 선행 타격 스케줄러 + 하중 경로 타격): 공격 속도 + 공격 반경.
## 수거 신호 증폭기(L3, 선행 수거 센서): 자원 습득 반경 +1.5m.
## 공격 사거리: 텔레스코픽 팔 관절(L4, 선행 수거 신호 증폭기) / 도약 타격 예측(L10, 선행 양자 타이밍 코어 + 융합 각부 구동기)
##   / 역장 연장 해머(L11, 선행 광역 연타 알고리즘).
## 궤도 파쇄 드론 계열: 드론 출력 동기화(L6, 선행 적응형 전력 관리 + 역장 충격파, 드론 피해 50% → 75%)
##   → 드론 피해 L7 → L8 → L9. L7 드론 충격 코어 + 역장 위상 동기화 → 드론 작업 반경 L8 → L9 → L10.
## TODO(기획): Level 3 이상 노드의 부모 배정은 임시안.

const MAX_LEVEL := 12

## 스킬로 해금되는 기능
const FEATURE_WEAPON_CRAFTING := "weapon_crafting"
const FEATURE_LABELS := {
	FEATURE_WEAPON_CRAFTING: "'무기 제조' 해금 (캠프의 제조기)",
}

## 이름이 바뀐 스킬 id (옛 세이브 호환). 옛 id → 새 id
const RENAMED := {"grip": "actuator_stability"}

const LEVELS := [
	{   # Level 1 (루트)
		"nodes": [
			{"id": "actuator_stability", "name": "액츄에이터 안정성 강화", "parents": [], "cost": 5,
				"desc": "관절 액츄에이터의 떨림을 억제해 타격 에너지를 손실 없이 전달한다.",
				"mods": {"add": {"damage": 1}}},
		],
	},
	{   # Level 2
		"nodes": [
			{"id": "battery_cell", "name": "보조 배터리 셀", "parents": ["actuator_stability"], "cost": 5,
				"desc": "규격 외 보조 셀을 증설해 한 번 충전으로 더 오래 작업한다.",
				"mods": {"add": {"energy_max": 20}}},
			{"id": "swing_rhythm", "name": "스윙 리듬", "parents": ["actuator_stability"], "cost": 15,
				"desc": "타격 후 복귀 동작을 최적화해 다음 스윙까지의 간격을 줄인다.",
				"mods": {"add": {"attack_speed": 0.15}}},
			{"id": "scavenger", "name": "수거 센서", "parents": ["actuator_stability"], "cost": 10,
				"desc": "자원 신호를 감지해 더 먼 거리에서 잔해 속 자원을 회수한다.",
				"mods": {"add": {"pickup_radius": 1.5}}},
			{"id": "fabrication", "name": "제조술", "parents": ["actuator_stability"], "cost": 10,
				"desc": "철거 장비를 직접 제조하는 공정을 익힌다. 캠프의 제조기로 새 장비를 만들 수 있다.",
				"mods": {}, "unlocks": FEATURE_WEAPON_CRAFTING},
		],
	},
	{   # Level 3
		"nodes": [
			{"id": "dense_cell_pack", "name": "고밀도 셀 팩", "parents": ["battery_cell"], "cost": 50,
				"desc": "보조 셀을 고밀도 팩으로 묶어 같은 부피에 더 많은 전력을 담는다.",
				"mods": {"add": {"energy_max": 20}}},
			{"id": "low_power", "name": "저전력 회로", "parents": ["battery_cell"], "cost": 50,
				"desc": "쓰지 않는 회로의 대기 전력을 끊어 상시 소모를 줄인다.",
				"mods": {"mul": {"energy_drain": -0.15}}},
			{"id": "wide_impact", "name": "충격파 확산", "parents": ["swing_rhythm"], "cost": 40,
				"desc": "충격파를 넓게 퍼뜨려 한 번에 더 넓은 면적을 부순다.",
				"mods": {"add": {"attack_radius": 0.3}}},
			{"id": "precision", "name": "구조 해석", "parents": ["scavenger"], "cost": 40,
				"desc": "구조 응력을 해석해 치명적인 지점을 더 자주 노린다.",
				"mods": {"add": {"crit_chance": 0.03}}},
			{"id": "signal_amplifier", "name": "수거 신호 증폭기", "parents": ["scavenger"], "cost": 40,
				"desc": "수거 센서의 수신 안테나를 키워, 잔해 더미 너머의 자원 신호까지 잡아 끌어온다. 자원 습득 반경이 더 넓어진다.",
				"mods": {"add": {"pickup_radius": 1.5}}},
		],
	},
	{   # Level 4
		"nodes": [
			{"id": "solid_state_cell", "name": "전고체 전지", "parents": ["dense_cell_pack"], "cost": 120,
				"desc": "전해질을 고체로 바꿔 발열 걱정 없이 용량을 끌어올린다.",
				"mods": {"add": {"energy_max": 30}}},
			{"id": "heat_recovery", "name": "폐열 회수 회로", "parents": ["low_power"], "cost": 150,
				"desc": "구동부에서 새어 나가는 열을 전력으로 되돌려 상시 소모를 더 줄인다.",
				"mods": {"mul": {"energy_drain": -0.10}}},
			{"id": "heavy_blow", "name": "중타격", "parents": ["wide_impact"], "cost": 100,
				"desc": "치명타 순간 출력을 끌어올려 피해를 키운다.",
				"mods": {"add": {"crit_mult": 0.5}}},
			{"id": "recycler", "name": "분광 선별 회수", "parents": ["precision"], "cost": 100,
				"desc": "잔해를 분광 스캔해 재활용할 수 있는 성분만 골라내 회수량을 늘린다.",
				"mods": {"mul": {"resource_yield": 0.25}}},
			{"id": "tempo_governor", "name": "템포 조속기", "parents": ["low_power", "swing_rhythm"], "cost": 150,
				"desc": "저전력 회로가 남긴 여유 전력을 스윙 리듬에 맞춰 흘려 넣어, 스윙 사이 간격을 더 줄인다.",
				"mods": {"add": {"attack_speed": 0.10}}},
			{"id": "load_path_strike", "name": "하중 경로 타격", "parents": ["precision", "wide_impact"], "cost": 150,
				"desc": "구조 해석으로 찾은 하중 경로를 따라 충격을 퍼뜨린다. 한 번에 휘말리는 범위가 넓어진다.",
				"mods": {"add": {"attack_radius": 0.10}}},
			{"id": "telescopic_arm", "name": "텔레스코픽 팔 관절", "parents": ["signal_amplifier"], "cost": 150,
				"desc": "증폭된 수거 신호로 거리를 재며 팔 관절을 한 마디 더 뽑아낸다. 공격 사거리가 늘어난다.",
				"mods": {"add": {"attack_range": 0.5}}},
		],
	},
	{   # Level 5
		"nodes": [
			{"id": "supercap_bank", "name": "슈퍼커패시터 뱅크", "parents": ["solid_state_cell"], "cost": 300,
				"desc": "순간 방전용 커패시터 뱅크를 덧붙여 비축 전력을 크게 늘린다.",
				"mods": {"add": {"energy_max": 40}}},
			{"id": "adaptive_power", "name": "적응형 전력 관리", "parents": ["heat_recovery"], "cost": 400,
				"desc": "작업 부하를 예측해 필요한 부위에만 전력을 나눠 준다. 놀고 있는 관절은 잠재운다.",
				"mods": {"mul": {"energy_drain": -0.10}}},
			{"id": "overclock", "name": "오버클럭", "parents": ["heavy_blow", "solid_state_cell"], "cost": 250,
				"desc": "구동 한계를 잠시 푼다. 대기 중 5번째 타격부터 매 타격 5% 확률로 발동해 5초 동안 공격 속도가 25% 오르고, 그동안 타격마다 전력을 0.5 더 쓴다. 지속시간이 끝나면 다음 타격부터 다시 센다.",
				"mods": {"add": {"overclock_chance": 0.05}}},
			{"id": "recoil_recovery", "name": "반동 회수", "parents": ["heat_recovery", "wide_impact"], "cost": 400,
				"desc": "타격 순간 되튀는 반동을 붙잡아 다음 스윙의 구동력으로 돌려쓴다.",
				"mods": {"mul": {"energy_per_attack": -0.10}}},
			{"id": "shockwave", "name": "역장 충격파", "parents": ["heavy_blow", "precision"], "cost": 400,
				"desc": "치명타 순간 해머 머리의 역장 발생기를 터뜨려, 공격 반경의 10배 안에 있는 천장과 벽 전부에 기본 피해량 5%의 충격파를 보낸다.",
				"mods": {"add": {"shockwave_chance": 0.15}}},
			{"id": "nano_crusher", "name": "나노 분쇄 회수기", "parents": ["recycler"], "cost": 300,
				"desc": "잔해를 나노 단위로 분쇄해 덩어리 속에 갇혀 있던 자원까지 회수한다.",
				"mods": {"mul": {"resource_yield": 0.15}}},
		],
	},
	{   # Level 6
		"nodes": [
			{"id": "fusion_microcell", "name": "마이크로 융합 셀", "parents": ["supercap_bank"], "cost": 700,
				"desc": "상용화 직전의 초소형 핵융합 셀. 출처는 묻지 않는 편이 좋다.",
				"mods": {"add": {"energy_max": 50}}},
			{"id": "kinetic_buffer", "name": "운동에너지 버퍼", "parents": ["recoil_recovery"], "cost": 700,
				"desc": "스윙의 운동에너지를 플라이휠에 잠깐 맡겨 두었다가 다음 타격에 되쓴다.",
				"mods": {"mul": {"energy_per_attack": -0.10}}},
			{"id": "resonance_tuning", "name": "역장 위상 동기화", "parents": ["shockwave"], "cost": 700,
				"desc": "역장 발생기의 위상을 타격 순간에 맞춰 충격파가 더 자주 터진다.",
				"mods": {"add": {"shockwave_chance": 0.05}}},
			{"id": "atomic_sieve", "name": "원자 분리막", "parents": ["nano_crusher"], "cost": 700,
				"desc": "원자 크기 구멍의 분리막으로 분쇄 잔해를 걸러 버리는 양을 줄인다.",
				"mods": {"mul": {"resource_yield": 0.15}}},
			{"id": "rebar_resonance", "name": "자기 공명 탐지", "parents": ["nano_crusher"], "cost": 700,
				"desc": "콘크리트 속 강재의 자기 공명을 읽어 철근을 통째로 뽑아낸다. 철근을 못 캐는 장비로도 일부를 건진다.",
				"mods": {"add": {"drop_chance_rebar": 0.15}}},
			{"id": "load_predictor", "name": "부하 예측 회로", "parents": ["overclock"], "cost": 700,
				"desc": "오버클럭을 참는 동안 쌓인 부하를 계산해 둔다. 대기 중 5타마다 오버클럭 발동 확률이 오른다.",
				"mods": {"add": {"overclock_chance_ramp": 0.01}}},
			{"id": "coolant_pump", "name": "냉각 펌프 증설", "parents": ["overclock"], "cost": 700,
				"desc": "냉각수 유량을 늘려 오버클럭 중 구동 한계를 더 끌어올린다.",
				"mods": {"add": {"overclock_attack_speed": 0.10}}},
			{"id": "amp_head", "name": "출력 증폭 헤드", "parents": ["overclock"], "cost": 700,
				"desc": "오버클럭 중 남는 출력을 해머 머리로 돌려 타격 범위를 넓힌다.",
				"mods": {"add": {"overclock_attack_radius": 0.10}}},
			{"id": "heat_sink_fins", "name": "방열 핀 확장", "parents": ["overclock"], "cost": 700,
				"desc": "등판 방열 핀을 넓혀 오버클럭을 더 오래 버틴다.",
				"mods": {"add": {"overclock_duration": 1.0}}},
			{"id": "drone_power_link", "name": "드론 출력 동기화", "parents": ["adaptive_power", "shockwave"], "cost": 700,
				"desc": "궤도 파쇄 드론을 로봇 주 전원과 역장 발생기에 직결한다. 드론 1타 피해가 로봇 피해량의 50%에서 75%로 오른다.",
				"mods": {"add": {"drone_damage_ratio": 0.25}}},
			{"id": "glancing_transfer", "name": "빗맞음 충격 전달", "parents": ["recoil_recovery", "tempo_governor"],
				"cost": 700,
				"desc": "빗나간 스윙의 반동을 버리지 않고 해머 머리로 되돌려 보낸다. 빗나가도 기본 피해량의 10%를 준다.",
				"mods": {"add": {"miss_damage_ratio": 0.10}}},
		],
	},
	{   # Level 7
		"nodes": [
			{"id": "resonant_pierce", "name": "관통 공명 타격", "parents": ["amp_head", "rebar_resonance"], "cost": 900,
				"desc": "증폭 헤드의 남는 출력을 자기 공명 주파수에 맞춰, 타격이 맞은 겹 바로 뒤 겹까지 울리게 한다. 바로 뒤 겹에 타격 피해의 10%가 들어간다.",
				"mods": {"add": {"pierce_ratio": 0.10}}},
			{"id": "servo_tuning", "name": "서보 정밀 튜닝", "parents": ["kinetic_buffer"], "cost": 900,
				"desc": "관절 서보의 헛도는 구간을 깎아 내 타격 한 번에 드는 전력을 줄인다.",
				"mods": {"mul": {"energy_per_attack": -0.10}}},
			{"id": "resonance_amplifier", "name": "역장 축전 코일", "parents": ["resonance_tuning"], "cost": 900,
				"desc": "팔뚝 코일에 역장 에너지를 미리 채워 두어, 치명타를 놓치지 않고 충격파로 터뜨린다.",
				"mods": {"add": {"shockwave_chance": 0.05}}},
			{"id": "wave_spread", "name": "파동 확산", "parents": ["resonance_tuning"], "cost": 900,
				"desc": "충격파가 슬래브를 타고 더 멀리 번지게 한다.",
				"mods": {"add": {"shockwave_radius_mult": 2.0}}},
			{"id": "wave_focus", "name": "파동 집속", "parents": ["resonance_tuning"], "cost": 900,
				"desc": "흩어지던 파동을 모아 충격파 한 번의 파괴력을 키운다.",
				"mods": {"add": {"shockwave_damage_ratio": 0.03}}},
			{"id": "plasma_refinery", "name": "플라스마 정련로", "parents": ["atomic_sieve"], "cost": 900,
				"desc": "휴대용 플라스마 토치로 섞인 잔해를 녹여 성분별로 다시 뽑아낸다.",
				"mods": {"mul": {"resource_yield": 0.20}}},
			{"id": "fiber_scan", "name": "섬유 조직 판독", "parents": ["rebar_resonance"], "cost": 900,
				"desc": "목재 섬유의 결을 판독해 쪼개지지 않게 떼어 낸다. 문틀은 생각보다 비싸게 팔린다.",
				"mods": {"add": {"drop_chance_wood": 0.20}}},
			{"id": "clock_priming", "name": "클럭 게이트 프라이밍", "parents": ["load_predictor"], "cost": 900,
				"desc": "클럭 게이트를 미리 열어 두어 오버클럭이 더 쉽게 걸린다. 5타마다 오르는 발동 확률이 커진다.",
				"mods": {"add": {"overclock_chance_ramp": 0.01}}},
			{"id": "superconduct_wiring", "name": "초전도 배선", "parents": ["coolant_pump"], "cost": 900,
				"desc": "팔 배선을 초전도체로 바꿔 오버클럭 중 신호 지연을 없앤다.",
				"mods": {"add": {"overclock_attack_speed": 0.10}}},
			{"id": "spread_impactor", "name": "확산 임팩터", "parents": ["amp_head"], "cost": 900,
				"desc": "오버클럭 중 타격 면에 확산판을 펼쳐 더 넓게 때린다.",
				"mods": {"add": {"overclock_attack_radius": 0.10}}},
			{"id": "ln2_loop", "name": "액체 질소 순환", "parents": ["heat_sink_fins"], "cost": 900,
				"desc": "관절마다 액체 질소를 돌려 과열 차단 시점을 늦춘다.",
				"mods": {"add": {"overclock_duration": 1.0}}},
			{"id": "stress_mapping", "name": "응력 지도 작성", "parents": ["kinetic_buffer", "swing_rhythm", "adaptive_power"],
				"cost": 900,
				"desc": "타격 리듬과 전력 흐름으로 구조물의 응력 분포를 실시간으로 그린다. 약점(주황색 구)이 더 자주 드러난다.",
				"mods": {"add": {"weak_spot_chance": 0.03}}},
			{"id": "impact_prediction", "name": "타격점 예측 연산", "parents": ["kinetic_buffer", "heavy_blow"], "cost": 900,
				"desc": "플라이휠에 남은 운동량과 해머 궤적으로 가장 아프게 들어갈 지점을 미리 계산한다. 치명타가 더 자주 터진다.",
				"mods": {"add": {"crit_chance": 0.04}}},
			{"id": "joint_accelerator", "name": "관절 가속 모듈", "parents": ["kinetic_buffer", "heavy_blow"], "cost": 900,
				"desc": "버퍼에 맡겨 둔 운동에너지로 복귀 스윙을 밀어 준다. 무거운 타격을 더 빠르게 이어 친다.",
				"mods": {"add": {"attack_speed": 0.15}}},
			{"id": "drone_impact_core", "name": "드론 충격 코어", "parents": ["drone_power_link"], "cost": 900,
				"desc": "드론 기체 앞머리에 고밀도 충격 코어를 달아, 궤도를 돌며 내리꽂는 한 방이 묵직해진다.",
				"mods": {"add": {"drone_damage_ratio": 0.10}}},
			{"id": "fusion_leg_drive", "name": "융합 각부 구동기", "parents": ["fusion_microcell"], "cost": 900,
				"desc": "마이크로 융합 셀의 남는 출력을 다리 구동기로 돌린다. 현장을 더 빨리 가로지른다.",
				"mods": {"mul": {"move_speed": 0.10}}},
			{"id": "residual_impact", "name": "잔류 충격 유도", "parents": ["glancing_transfer"], "cost": 900,
				"desc": "스치기만 한 타격에도 남은 충격을 구조물 안쪽으로 밀어 넣는다. 빗나갈 때 주는 피해가 기본 피해량의 10%만큼 더 늘어난다.",
				"mods": {"add": {"miss_damage_ratio": 0.10}}},
		],
	},
	{   # Level 8
		"nodes": [
			{"id": "lossless_drive", "name": "무손실 구동계", "parents": ["servo_tuning"], "cost": 1200,
				"desc": "구동계 전 구간의 손실을 0에 가깝게 줄였다. 같은 전력으로 더 많이 때린다.",
				"mods": {"mul": {"energy_per_attack": -0.10}}},
			{"id": "long_wave", "name": "장거리 파동", "parents": ["wave_spread"], "cost": 1200,
				"desc": "저주파 성분을 실어 충격파가 벽 몇 겹 너머까지 닿게 한다.",
				"mods": {"add": {"shockwave_radius_mult": 2.0}}},
			{"id": "pressure_wave", "name": "고압 파동", "parents": ["wave_focus"], "cost": 1200,
				"desc": "충격파 앞머리의 압력을 높여 균열을 더 깊게 낸다.",
				"mods": {"add": {"shockwave_damage_ratio": 0.03}}},
			{"id": "matter_resynth", "name": "물질 재합성기", "parents": ["plasma_refinery"], "cost": 1200,
				"desc": "회수한 원소를 그 자리에서 쓸 만한 자재로 재합성한다. 버려지는 것은 없다. 비용 효율 최상.",
				"mods": {"mul": {"resource_yield": 0.25}}},
			{"id": "conductor_tracer", "name": "전도체 추적기", "parents": ["fiber_scan"], "cost": 1200,
				"desc": "벽 속 전류의 잔향을 따라가 매립된 구리 배선을 찾아낸다.",
				"mods": {"add": {"drop_chance_copper": 0.05}}},
			{"id": "phase_lock_loop", "name": "위상 고정 루프", "parents": ["clock_priming"], "cost": 1200,
				"desc": "타격 리듬에 클럭 위상을 고정해 오버클럭 진입 시점을 앞당긴다.",
				"mods": {"add": {"overclock_chance_ramp": 0.015}}},
			{"id": "servo_supercharger", "name": "서보 과급기", "parents": ["superconduct_wiring"], "cost": 1200,
				"desc": "오버클럭 중 서보에 과급 전류를 밀어 넣는다. 수명은 상부 보증 범위 밖이다.",
				"mods": {"add": {"overclock_attack_speed": 0.15}}},
			{"id": "impact_matrix", "name": "광역 타격 매트릭스", "parents": ["spread_impactor"], "cost": 1200,
				"desc": "오버클럭 중 타격 지점 주변의 약한 접합부를 한꺼번에 계산해 함께 친다.",
				"mods": {"add": {"overclock_attack_radius": 0.15}}},
			{"id": "thermal_mass", "name": "상변화 축열체", "parents": ["ln2_loop"], "cost": 1200,
				"desc": "녹으면서 열을 삼키는 상변화 물질을 몸통에 채워 오버클럭을 더 길게 유지한다.",
				"mods": {"add": {"overclock_duration": 1.5}}},
			{"id": "fatigue_scanner", "name": "피로 균열 스캐너", "parents": ["stress_mapping"], "cost": 1200,
				"desc": "콘크리트 속 미세 피로 균열을 스캔해 약점이 될 지점을 먼저 찾아낸다.",
				"mods": {"add": {"weak_spot_chance": 0.03}}},
			{"id": "drone_resonant_blade", "name": "드론 공진 블레이드", "parents": ["drone_impact_core"], "cost": 1200,
				"desc": "드론 날개를 고주파 공진 블레이드로 바꿨다. 스치기만 해도 콘크리트가 갈려 나간다.",
				"mods": {"add": {"drone_damage_ratio": 0.15}}},
			{"id": "orbit_thrusters", "name": "궤도 확장 추진기", "parents": ["drone_impact_core", "resonance_tuning"],
				"cost": 1200,
				"desc": "역장 위상에 맞춰 드론 추진기를 키워, 로봇에게서 더 멀리 떨어진 구조물까지 날아가 때린다.",
				"mods": {"add": {"drone_range": 1.5}}},
			{"id": "singularity_strike", "name": "특이점 일격", "parents": ["resonance_amplifier", "fusion_leg_drive"],
				"cost": 1200,
				"desc": "축전 코일에 모은 역장과 융합 구동기의 출력을 한 점에 몰아 넣는다. 피해량과 상관없이 3% 확률로 조각을 일격에 부순다.",
				"mods": {"add": {"execute_chance": 0.03}}},
			{"id": "harmonic_pierce", "name": "고조파 관통", "parents": ["resonant_pierce"], "cost": 1200,
				"desc": "공명 주파수에 고조파를 겹쳐 뒤 겹까지 전해지는 진동을 키운다. 바로 뒤 겹에 들어가는 관통 피해가 타격 피해의 5%만큼 늘어난다.",
				"mods": {"add": {"pierce_ratio": 0.05}}},
		],
	},
	{   # Level 9
		"nodes": [
			{"id": "seismic_wave", "name": "인공 지진파", "parents": ["long_wave"], "cost": 1600,
				"desc": "건물 골조 전체를 진동판처럼 써서 충격파를 층 끝까지 보낸다. 민원은 상부가 처리한다.",
				"mods": {"add": {"shockwave_radius_mult": 3.0}}},
			{"id": "shatter_wave", "name": "파쇄 파동", "parents": ["pressure_wave"], "cost": 1600,
				"desc": "철근과 콘크리트의 접합부를 노리는 파형으로 충격파 피해를 끌어올린다.",
				"mods": {"add": {"shockwave_damage_ratio": 0.04}}},
			{"id": "silicate_separator", "name": "규산염 결정 분리", "parents": ["conductor_tracer"], "cost": 1600,
				"desc": "깨지는 순간의 유리를 결정 구조째 붙잡아 재가공할 수 있는 상태로 남긴다.",
				"mods": {"add": {"drop_chance_glass": 0.05}}},
			{"id": "quantum_timing", "name": "양자 타이밍 코어", "parents": ["phase_lock_loop"], "cost": 1600,
				"desc": "양자 시계로 다음 오버클럭 기회를 예측한다. 5타마다 오르는 발동 확률이 크게 커진다.",
				"mods": {"add": {"overclock_chance_ramp": 0.02}}},
			{"id": "limiter_release", "name": "리미터 해제 프로토콜", "parents": ["servo_supercharger"], "cost": 1600,
				"desc": "제조사 안전 리미터를 오버클럭 중에만 해제한다. 상부는 승인했고, 책임은 지지 않는다.",
				"mods": {"add": {"overclock_attack_speed": 0.15}}},
			{"id": "gravity_strike", "name": "중력 왜곡 타격", "parents": ["impact_matrix"], "cost": 1600,
				"desc": "오버클럭 중 해머 주변 중력장을 비틀어 타격이 닿는 범위를 크게 넓힌다.",
				"mods": {"add": {"overclock_attack_radius": 0.15}}},
			{"id": "sustained_clock", "name": "지속 클럭 인증", "parents": ["thermal_mass"], "cost": 1600,
				"desc": "장시간 오버클럭 인증을 받았다. 보증 기간은 포기했다. 비용 효율 측면에서 합리적이다.",
				"mods": {"add": {"overclock_duration": 2.0}}},
			{"id": "ultrasonic_probe", "name": "초음파 탐상", "parents": ["fatigue_scanner"], "cost": 1600,
				"desc": "타격마다 초음파를 흘려 내부 공극과 부식 철근을 짚어 낸다. 약점이 훨씬 자주 드러난다.",
				"mods": {"add": {"weak_spot_chance": 0.04}}},
			{"id": "drone_molecular_cutter", "name": "드론 분자 절단기", "parents": ["drone_resonant_blade"], "cost": 1600,
				"desc": "분자 결합을 끊는 절단 필드를 드론마다 실었다. 드론 1타가 로봇의 한 방에 버금간다.",
				"mods": {"add": {"drone_damage_ratio": 0.20}}},
			{"id": "orbit_radar", "name": "광역 궤도 레이더", "parents": ["orbit_thrusters"], "cost": 1600,
				"desc": "궤도 위의 드론들이 레이더 망을 엮어 더 넓은 범위의 구조물을 표적으로 잡는다.",
				"mods": {"add": {"drone_range": 2.0}}},
			{"id": "strike_scheduler", "name": "타격 스케줄러", "parents": ["conductor_tracer", "impact_prediction"],
				"cost": 1600,
				"desc": "예측한 타격점과 구조물 속 전도체 경로를 엮어 다음 타격 순서를 미리 짜 둔다. 망설임 없이 다음 스윙에 들어간다.",
				"mods": {"add": {"attack_speed": 0.20}}},
			{"id": "servo_trajectory_fix", "name": "서보 궤적 보정", "parents": ["servo_supercharger", "servo_tuning"],
				"cost": 1600,
				"desc": "과급된 서보의 떨림을 스윙 도중 실시간으로 되잡는다. 빗나감 확률이 2%p 줄어든다.",
				"mods": {"add": {"miss_chance": -0.02}}},
			{"id": "graze_resonance", "name": "스침 공명", "parents": ["long_wave", "residual_impact"], "cost": 1600,
				"desc": "빗나간 타격의 진동을 장거리 파동에 실어 구조물 전체를 울린다. 빗나갈 때 주는 피해가 기본 피해량의 10%만큼 더 늘어난다.",
				"mods": {"add": {"miss_damage_ratio": 0.10}}},
			{"id": "critical_fracture_calc", "name": "임계 파단 연산", "parents": ["singularity_strike"], "cost": 1600,
				"desc": "구조물이 단번에 끊어지는 임계 파단점을 타격 순간마다 다시 계산한다. 일격 확률이 2%p 오른다.",
				"mods": {"add": {"execute_chance": 0.02}}},
			{"id": "piercing_shockwave", "name": "역장 관통파", "parents": ["singularity_strike"], "cost": 1600,
				"desc": "특이점에 모은 역장을 충격파에 실어 표면 한 겹 너머까지 밀어 넣는다. 충격파가 맞힌 겹 바로 뒤 겹에도 충격파 피해의 15%가 들어간다.",
				"mods": {"add": {"shockwave_pierce_ratio": 0.15}}},
			{"id": "deep_resonance_drive", "name": "심층 공명 구동", "parents": ["harmonic_pierce"], "cost": 1600,
				"desc": "겹 사이 공극을 공명 공동으로 써서 타격 에너지를 뒤 겹으로 몰아 보낸다. 바로 뒤 겹에 들어가는 관통 피해가 타격 피해의 10%만큼 늘어난다.",
				"mods": {"add": {"pierce_ratio": 0.10}}},
		],
	},
	{   # Level 10
		"nodes": [
			{"id": "collapse_resonance", "name": "임계 붕괴 펄스", "parents": ["shatter_wave"], "cost": 2200,
				"desc": "구조물이 스스로 무너지는 임계 하중점을 계산해 펄스를 맞춘다. 충격파 한 번이 망치질 여러 번 몫을 한다.",
				"mods": {"add": {"shockwave_damage_ratio": 0.05}}},
			{"id": "polymer_catalyst", "name": "고분자 회수 촉매", "parents": ["silicate_separator"], "cost": 2200,
				"desc": "창호 실링과 바닥재의 고분자 사슬을 촉매로 풀어 고무를 되살린다. 22세기에도 고무는 귀하다.",
				"mods": {"add": {"drop_chance_rubber": 0.02}}},
			{"id": "collapse_forecast", "name": "붕괴 예측 모델", "parents": ["ultrasonic_probe"], "cost": 2200,
				"desc": "하위 AI 에 붕괴 예측 모델을 올렸다. 이 건물이 어디서부터 무너질지 미리 안다.",
				"mods": {"add": {"weak_spot_chance": 0.05}}},
			{"id": "weak_chain", "name": "약점 연쇄 타격", "parents": ["ultrasonic_probe"], "cost": 2200,
				"desc": "약점을 맞히면 충격이 균열을 타고 번진다. 맞힌 약점에서 반경 3m 안의 다른 약점 중 가까운 2곳을 기본 피해량의 50%로 함께 때린다.",
				"mods": {"add": {"weak_chain_radius": 3.0}}},
			{"id": "weak_burst", "name": "약점 파열", "parents": ["ultrasonic_probe"], "cost": 2200,
				"desc": "약점을 맞히는 순간 구조물이 안쪽부터 터져 나간다. 약점 적중 시 그 타격의 공격 반경이 넓어진다.",
				"mods": {"add": {"weak_hit_radius_bonus": 0.3}}},
			{"id": "swarm_orbit_control", "name": "군집 궤도 관제", "parents": ["orbit_radar"], "cost": 2200,
				"desc": "하위 AI 가 드론 궤도를 군집 단위로 관제한다. 드론 작업 반경이 크게 넓어진다.",
				"mods": {"add": {"drone_range": 2.5}}},
			{"id": "quark_luck", "name": "쿼크의 행운", "parents": ["seismic_wave", "conductor_tracer"], "cost": 2200,
				"desc": "기술이 아무리 발전해도 아직은 설명 불가능한 무언가가 있습니다! 구조물을 부술 때 0.5% 확률로 '행운'이 발생해, 그 한 번의 파괴로 얻는 자원이 2배가 된다.",
				"mods": {"add": {"luck_chance": 0.005}}},
			{"id": "stride_overdrive", "name": "과급 보행 프로토콜", "parents": ["limiter_release", "plasma_refinery"],
				"cost": 2200,
				"desc": "정련로의 폐열로 다리 서보를 데우고 보행 리미터까지 풀었다. 상부 기준으로는 아직 안전하다.",
				"mods": {"mul": {"move_speed": 0.15}}},
			{"id": "gravity_lock", "name": "중력 고정 조준", "parents": ["gravity_strike", "lossless_drive"], "cost": 2200,
				"desc": "타격 직전 표적 주변 중력장을 붙잡아 해머 궤적이 흔들리지 않게 한다. 빗나감 확률이 2%p 줄어든다.",
				"mods": {"add": {"miss_chance": -0.02}}},
			{"id": "fusion_impact_field", "name": "융합 충격장", "parents": ["ultrasonic_probe", "fusion_microcell"],
				"cost": 2200,
				"desc": "융합 셀 출력을 초음파 탐상 헤드로 돌려, 타격 순간 해머 둘레에 충격장을 펼친다. 타격 범위가 넓어진다.",
				"mods": {"add": {"attack_radius": 0.15}}},
			{"id": "structural_erasure", "name": "구조 소멸 타격", "parents": ["critical_fracture_calc"], "cost": 2200,
				"desc": "맞은 자리부터 구조물이 존재하지 않았던 것처럼 무너진다. 상부는 이 기능의 특허를 출원했다. 일격 확률이 3%p 오른다.",
				"mods": {"add": {"execute_chance": 0.03}}},
			{"id": "sweep_barrage", "name": "광역 연타 알고리즘", "parents": ["strike_scheduler", "load_path_strike"],
				"cost": 2200,
				"desc": "하중 경로를 따라 퍼지는 충격과 미리 짜 둔 타격 순서를 하나로 묶었다. 더 빠르게, 더 넓게 몰아친다.",
				"mods": {"add": {"attack_speed": 0.15, "attack_radius": 0.10}}},
			{"id": "lunge_predictor", "name": "도약 타격 예측", "parents": ["quantum_timing", "fusion_leg_drive"], "cost": 2200,
				"desc": "양자 타이밍 코어로 다음 타격 순간을 읽고, 융합 구동기로 그 순간에 맞춰 몸을 내민다. 공격 사거리가 늘어난다.",
				"mods": {"add": {"attack_range": 1.0}}},
			{"id": "focused_pierce_wave", "name": "집속 관통파", "parents": ["piercing_shockwave"], "cost": 2200,
				"desc": "관통파의 위상을 한 점으로 모아 표면 겹 너머로 더 깊이 박아 넣는다. 충격파 관통 피해가 충격파 피해의 10%만큼 늘어난다.",
				"mods": {"add": {"shockwave_pierce_ratio": 0.10}}},
		],
	},
	{   # Level 11
		"nodes": [
			{"id": "uncertainty_amplifier", "name": "불확정성 증폭기", "parents": ["quark_luck"], "cost": 3000,
				"desc": "관측하지 않은 순간의 가능성을 조금 더 크게 남겨 둔다. 원리는 아무도 모른다. '행운' 때 얻는 자원이 3배가 된다.",
				"mods": {"add": {"luck_yield_mult": 1.0}}},
			{"id": "chain_leap_coil", "name": "연쇄 도약 코일", "parents": ["weak_chain"], "cost": 3000,
				"desc": "균열 사이를 건너뛰는 방전 코일로 연쇄가 더 먼 약점까지 닿는다.",
				"mods": {"add": {"weak_chain_radius": 1.0}}},
			{"id": "resonant_conductor", "name": "공명 전도체", "parents": ["weak_chain"], "cost": 3000,
				"desc": "연쇄 충격을 약점의 고유 진동수에 맞춰 보내 연쇄 피해를 키운다.",
				"mods": {"add": {"weak_chain_damage_ratio": 0.15}}},
			{"id": "multi_target_calc", "name": "다중 표적 연산", "parents": ["weak_chain"], "cost": 3000,
				"desc": "연쇄 경로를 병렬로 계산해 한 번에 더 많은 약점으로 충격을 나눈다. 최대 연쇄 4곳.",
				"mods": {"add": {"weak_chain_count": 2}}},
			{"id": "burst_amplifier", "name": "파열 증폭", "parents": ["weak_burst"], "cost": 3000,
				"desc": "약점 파열의 압력을 키워 약점 적중 시 공격 반경이 더 넓어진다.",
				"mods": {"add": {"weak_hit_radius_bonus": 0.3}}},
			{"id": "collapse_cadence", "name": "붕괴 박자 동조", "parents": ["collapse_forecast", "joint_accelerator"],
				"cost": 3000,
				"desc": "붕괴 예측 모델이 짚은 무너지는 박자에 관절 가속을 맞춘다. 구조물이 버티는 틈을 주지 않고 몰아친다.",
				"mods": {"add": {"attack_speed": 0.25}}},
			{"id": "swarm_escort_vector", "name": "군집 기동 벡터", "parents": ["swarm_orbit_control", "collapse_forecast"],
				"cost": 3000,
				"desc": "드론 군집이 다음 붕괴 지점까지 가장 빠른 경로를 계산해 로봇을 이끈다.",
				"mods": {"mul": {"move_speed": 0.15}}},
			{"id": "probability_aim", "name": "확률 붕괴 조준", "parents": ["quark_luck", "strike_scheduler"], "cost": 3000,
				"desc": "빗나가는 미래를 관측하는 순간 지워 버린다. 원리는 쿼크의 행운만큼이나 설명되지 않는다. 빗나감 확률이 3%p 줄어든다.",
				"mods": {"add": {"miss_chance": -0.03}}},
			{"id": "plasma_shock_shell", "name": "플라스마 충격 외피", "parents": ["fusion_impact_field"], "cost": 3000,
				"desc": "충격장을 플라스마 외피로 감싸 더 멀리까지 밀어낸다. 해머가 닿지 않은 곳까지 함께 무너진다.",
				"mods": {"add": {"attack_radius": 0.20}}},
			{"id": "field_extended_head", "name": "역장 연장 해머", "parents": ["sweep_barrage"], "cost": 3000,
				"desc": "해머 머리 앞에 역장 날을 길게 세운다. 손이 닿지 않는 곳까지 해머가 닿는다. 공격 사거리가 늘어난다.",
				"mods": {"add": {"attack_range": 1.0}}},
			{"id": "singularity_pierce_wave", "name": "특이점 관통파", "parents": ["focused_pierce_wave"], "cost": 3000,
				"desc": "충격파 안에 작은 특이점을 실어 보내, 표면 겹이 버티는 동안에도 뒤 겹을 먼저 무너뜨린다. 충격파 관통 피해가 충격파 피해의 15%만큼 늘어난다.",
				"mods": {"add": {"shockwave_pierce_ratio": 0.15}}},
		],
	},
	{   # Level 12
		"nodes": [
			{"id": "many_worlds_harvest", "name": "다세계 수확", "parents": ["uncertainty_amplifier"], "cost": 4000,
				"desc": "어딘가의 다른 세계에서 같은 벽을 부순 자신의 몫까지 끌어온다. 상부는 회계 처리 방법을 아직 찾지 못했다. '행운' 때 얻는 자원이 5배가 된다.",
				"mods": {"add": {"luck_yield_mult": 2.0}}},
			{"id": "quantum_fluctuation", "name": "양자 요동 포착", "parents": ["uncertainty_amplifier"], "cost": 4000,
				"desc": "진공의 양자 요동이 유리한 쪽으로 기우는 순간을 놓치지 않는다. '행운' 발생 확률이 0.25%p 오른다.",
				"mods": {"add": {"luck_chance": 0.0025}}},
			{"id": "omni_reclaim", "name": "만물 회수 프로토콜", "parents": ["stride_overdrive", "polymer_catalyst"], "cost": 4000,
				"desc": "과급된 다리로 잔해 사이를 누비며, 고분자 촉매로 풀어낸 모든 재질을 하나도 남기지 않고 거둔다. 모든 자원의 드랍 확률이 5%p 오른다.",
				"mods": {"add": {"drop_chance_rebar": 0.05, "drop_chance_wood": 0.05, "drop_chance_copper": 0.05,
					"drop_chance_glass": 0.05, "drop_chance_rubber": 0.05}}},
			{"id": "probability_bias", "name": "확률장 편향", "parents": ["uncertainty_amplifier"], "cost": 4000,
				"desc": "주변 확률장을 아주 조금 비튼다. 하위 AI 는 이것을 오차라고 기록한다. '행운' 발생 확률이 0.25%p 오른다.",
				"mods": {"add": {"luck_chance": 0.0025}}},
			{"id": "chain_long_link", "name": "장거리 연쇄 링크", "parents": ["chain_leap_coil"], "cost": 4000,
				"desc": "골조 철근을 도체 삼아 연쇄 충격을 층 반대편 약점까지 이어 보낸다.",
				"mods": {"add": {"weak_chain_radius": 1.5}}},
			{"id": "resonance_overload", "name": "공명 폭주", "parents": ["resonant_conductor"], "cost": 4000,
				"desc": "연쇄로 맞은 약점이 스스로 공명하며 무너진다. 연쇄 피해가 크게 오른다.",
				"mods": {"add": {"weak_chain_damage_ratio": 0.25}}},
			{"id": "swarm_collapse", "name": "군집 붕괴 프로토콜", "parents": ["multi_target_calc"], "cost": 4000,
				"desc": "주변 약점을 하나의 군집으로 묶어 동시에 무너뜨린다. 최대 연쇄 6곳.",
				"mods": {"add": {"weak_chain_count": 2}}},
			{"id": "structural_rupture", "name": "구조 파쇄 공명", "parents": ["burst_amplifier"], "cost": 4000,
				"desc": "약점 하나를 터뜨려 주변 구조 전체를 함께 찢는다. 약점 적중 시 공격 반경이 크게 넓어진다.",
				"mods": {"add": {"weak_hit_radius_bonus": 0.4}}},
		],
	},
]


static func get_node_def(id: String) -> Dictionary:
	for lv in LEVELS:
		for node in lv["nodes"]:
			if node["id"] == id:
				return node
	return {}


## 모든 노드 (레벨 오름차순, 레벨 안에서는 정의 순서)
static func all_nodes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for lv in LEVELS:
		for node: Dictionary in lv["nodes"]:
			out.append(node)
	return out


## 노드의 레벨 (1부터). 없으면 0
static func level_of(id: String) -> int:
	for i in LEVELS.size():
		for node in LEVELS[i]["nodes"]:
			if node["id"] == id:
				return i + 1
	return 0


## 선행 노드 id 목록 (루트는 빈 배열)
static func parents_of(id: String) -> Array[String]:
	var out: Array[String] = []
	out.assign(get_node_def(id).get("parents", []))
	return out


## 배치 기준 부모(parents[0])가 parent_id 인 노드 id 들 (정의 순서). parent_id = "" 이면 루트들.
## 그래프 배치용. 선행이 여러 개인 노드는 첫 선행 아래에 놓인다.
static func children_of(parent_id: String) -> Array[String]:
	var out: Array[String] = []
	for node in all_nodes():
		var ps: Array = node["parents"]
		var primary: String = ps[0] if not ps.is_empty() else ""
		if primary == parent_id:
			out.append(node["id"])
	return out


## 개방 규칙 (게임·시뮬레이터 공용): 선행 노드를 모두 습득했으면 개방 (루트는 항상)
static func is_unlocked(id: String, owned: Array) -> bool:
	var node := get_node_def(id)
	if node.is_empty():
		return false
	for p in node["parents"]:
		if not owned.has(p):
			return false
	return true


## 습득한 스킬(owned) 중 feature 를 해금하는 것이 있는지 (게임·시뮬레이터 공용)
static func has_feature(owned: Array, feature: String) -> bool:
	for id in owned:
		if get_node_def(str(id)).get("unlocks", "") == feature:
			return true
	return false


## feature 를 해금하는 스킬 이름 (안내 문구용)
static func feature_skill_name(feature: String) -> String:
	for node in all_nodes():
		if node.get("unlocks", "") == feature:
			return node["name"]
	return ""


## 옛 세이브의 스킬 id 를 현재 id 로 바꾼다 (없는 id 는 버림, 중복 제거)
static func migrate_ids(ids: Array) -> Array[String]:
	var out: Array[String] = []
	for raw in ids:
		var id: String = RENAMED.get(str(raw), str(raw))
		if not get_node_def(id).is_empty() and not out.has(id):
			out.append(id)
	return out
