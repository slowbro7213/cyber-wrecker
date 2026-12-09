class_name SkillTreeDB
extends RefCounted
## 스킬트리: 레벨(Level 1 ~ MAX_LEVEL) 단위의 트리 노드 그래프.
## - LEVELS[0] = Level 1. Level 1 은 루트 스킬 1개뿐이다.
## - 각 노드는 parents(선행 노드 id 목록)를 가진다. 선행을 **모두** 습득해야 개방된다 (루트는 parents = []).
##   parents[0] 은 선행 중 가장 높은 레벨이어야 한다 (그래프 배치 기준, 보통 바로 아래 레벨). 나머지 선행은 더 아래 아무 레벨이어도 된다.
## - 각 노드는 1회 습득, 비용은 철거 경험치(demolition_xp). 효과(mods)는 노드마다 독립이다 (부모 효과를 물려받지 않음).
## - 이름과 설명(툴팁의 짧은 설명)은 DB에 두지 않고 번역 파일 localization/skills.csv 에 둔다.
##   키는 SKILL_<ID>_NAME / SKILL_<ID>_DESC (name_key, desc_key). 조회는 skill_name / skill_desc.
##   상세 능력치는 mods 에서 만든다.
## - unlocks(선택): 습득하면 열리는 기능 id (FEATURE_*). 표시 문구는 feature_label (키 SKILL_FEATURE_<ID>).
## - 아래 계열 주석의 스킬 이름은 개발용 참고(한국어)다. 표시 이름의 원본은 skills.csv 다.
## TODO(기획): Level 11~12 는 약점·행운 계열, 충격파 관통(L11), 일부 공격/이동 속도 노드만 있다. 다른 계열의 Level 11~12 는 미정 (UI 에는 잠긴 빈 칸으로 표시).
## 에너지 계열(최대 에너지): 보조 배터리 셀(L2) → 고밀도 셀 팩(L3) → 전고체 전지(L4) → 슈퍼커패시터 뱅크(L5) → 마이크로 융합 셀(L6).
## 절전 계열(초당 에너지 소모 감소): 보조 배터리 셀(L2) → 저전력 회로(L3) → 폐열 회수 회로(L4) → 적응형 전력 관리(L5).
## 타격 절전 계열(공격당 에너지 감소): 반동 회수(L5, 선행 폐열 회수 회로 + 충격파 확산) → L6 → L7 → L8.
## 충격파 계열: 고압 충격파(L5, 선행 중타격 + 구조 해석) → 충격파 위상 동기화(L6, 확률) → 확률(L7) / 범위(L7~9) / 피해(L7~10).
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
##   → 이상치 재현 루틴(L11, ×3) → 행운 전량 회수(L12, ×5) / 파괴 전조 감지(L12, +0.25%p) / 통계 편향 학습(L12, +0.25%p).
## 공격 속도: 템포 조속기(L4, 선행 저전력 회로 + 스윙 리듬) / 타격 스케줄러(L9, 선행 전도체 추적기 + 타격점 예측 연산)
##   / 붕괴 박자 동조(L11, 선행 붕괴 예측 모델 + 관절 가속 모듈).
## 이동 속도(move_speed, 곱연산): 융합 각부 구동기(L7, 선행 마이크로 융합 셀) / 과급 보행 프로토콜(L10, 선행
##   리미터 해제 프로토콜 + 플라스마 정련로) / 군집 기동 벡터(L11, 선행 군집 궤도 관제 + 붕괴 예측 모델).
## 빗나감 확률 감소: 서보 궤적 보정(L9, 선행 서보 과급기 + 서보 정밀 튜닝) / 자이로 안정 조준(L10, 선행 충격 분산판 전개
##   + 무손실 구동계) / 궤적 사전 시뮬레이션(L11, 선행 쿼크의 행운 + 타격 스케줄러).
## 빗나감 시 피해(miss_damage_ratio): 빗맞음 충격 전달(L6, 선행 반동 회수 + 템포 조속기) → 잔류 충격 유도(L7)
##   → 스침 공명(L9, 선행 장거리 파동 + 잔류 충격 유도). 각 기본 피해량의 10%.
## 공격 반경: 하중 경로 타격(L4, 선행 구조 해석 + 충격파 확산) / 융합 충격장(L10, 선행 초음파 탐상 + 마이크로 융합 셀)
##   → 플라스마 충격 외피(L11).
## 일격(execute_chance, 피해량 무관 즉시 파괴): 응력 집중 일격(L8, 선행 팔뚝 축압기 + 융합 각부 구동기, 3%)
##   → 임계 파단 연산(L9, +2%p) → 구조 소멸 타격(L10, +3%p).
## 관통(맞은 겹 뒤 겹에 피해, 규칙은 Combat.pierce_ratio): 관통 공명 타격(L7, 선행 출력 증폭 헤드 + 자기 공명 탐지, 바로 뒤 겹 10%)
##   → 고조파 관통(L8, +5%p) → 심층 공명 구동(L9, +10%p).
##   응력 관통파(L9, 선행 응력 집중 일격, 충격파가 맞힌 겹 바로 뒤 겹에 충격파 피해 15%) → 집속 관통파(L10, +10%p) → 다단 펄스 관통파(L11, +15%p).
## 만물 회수 프로토콜(L12, 선행 과급 보행 프로토콜 + 고분자 회수 촉매, 둘 다 L10): 모든 자원 드랍 확률 +5%p.
## 광역 연타 알고리즘(L10, 선행 타격 스케줄러 + 하중 경로 타격): 공격 속도 + 공격 반경.
## 수거 신호 증폭기(L3, 선행 수거 센서): 자원 습득 반경 +1.5m.
## 공격 사거리: 텔레스코픽 팔 관절(L4, 선행 수거 신호 증폭기) / 도약 타격 예측(L10, 선행 원자시계 동기 코어 + 융합 각부 구동기)
##   / 레일 사출 해머(L11, 선행 광역 연타 알고리즘).
## 궤도 파쇄 드론 계열: 드론 출력 동기화(L6, 선행 적응형 전력 관리 + 고압 충격파, 드론 피해 50% → 75%)
##   → 드론 피해 L7 → L8 → L9. L7 드론 충격 코어 + 충격파 위상 동기화 → 드론 작업 반경 L8 → L9 → L10.
## TODO(기획): Level 3 이상 노드의 부모 배정은 임시안.

const MAX_LEVEL := 12

## 스킬로 해금되는 기능
const FEATURE_WEAPON_CRAFTING := "weapon_crafting"

## 이름이 바뀐 스킬 id (옛 세이브 호환). 옛 id → 새 id
const RENAMED := {"grip": "actuator_stability"}

const LEVELS := [
	{   # Level 1 (루트)
		"nodes": [
			{"id": "actuator_stability", "parents": [], "cost": 5,
				"mods": {"add": {"damage": 1}}},
		],
	},
	{   # Level 2
		"nodes": [
			{"id": "battery_cell", "parents": ["actuator_stability"], "cost": 5,
				"mods": {"add": {"energy_max": 20}}},
			{"id": "swing_rhythm", "parents": ["actuator_stability"], "cost": 15,
				"mods": {"add": {"attack_speed": 0.15}}},
			{"id": "scavenger", "parents": ["actuator_stability"], "cost": 10,
				"mods": {"add": {"pickup_radius": 1.5}}},
			{"id": "fabrication", "parents": ["actuator_stability"], "cost": 10,
				"mods": {}, "unlocks": FEATURE_WEAPON_CRAFTING},
		],
	},
	{   # Level 3
		"nodes": [
			{"id": "dense_cell_pack", "parents": ["battery_cell"], "cost": 50,
				"mods": {"add": {"energy_max": 20}}},
			{"id": "low_power", "parents": ["battery_cell"], "cost": 50,
				"mods": {"mul": {"energy_drain": -0.15}}},
			{"id": "wide_impact", "parents": ["swing_rhythm"], "cost": 40,
				"mods": {"add": {"attack_radius": 0.3}}},
			{"id": "precision", "parents": ["scavenger"], "cost": 40,
				"mods": {"add": {"crit_chance": 0.03}}},
			{"id": "signal_amplifier", "parents": ["scavenger"], "cost": 40,
				"mods": {"add": {"pickup_radius": 1.5}}},
		],
	},
	{   # Level 4
		"nodes": [
			{"id": "solid_state_cell", "parents": ["dense_cell_pack"], "cost": 120,
				"mods": {"add": {"energy_max": 30}}},
			{"id": "heat_recovery", "parents": ["low_power"], "cost": 150,
				"mods": {"mul": {"energy_drain": -0.10}}},
			{"id": "heavy_blow", "parents": ["wide_impact"], "cost": 100,
				"mods": {"add": {"crit_mult": 0.5}}},
			{"id": "recycler", "parents": ["precision"], "cost": 100,
				"mods": {"mul": {"resource_yield": 0.25}}},
			{"id": "tempo_governor", "parents": ["low_power", "swing_rhythm"], "cost": 150,
				"mods": {"add": {"attack_speed": 0.10}}},
			{"id": "load_path_strike", "parents": ["precision", "wide_impact"], "cost": 150,
				"mods": {"add": {"attack_radius": 0.10}}},
			{"id": "telescopic_arm", "parents": ["signal_amplifier"], "cost": 150,
				"mods": {"add": {"attack_range": 0.5}}},
		],
	},
	{   # Level 5
		"nodes": [
			{"id": "supercap_bank", "parents": ["solid_state_cell"], "cost": 300,
				"mods": {"add": {"energy_max": 40}}},
			{"id": "adaptive_power", "parents": ["heat_recovery"], "cost": 400,
				"mods": {"mul": {"energy_drain": -0.10}}},
			{"id": "overclock", "parents": ["heavy_blow", "solid_state_cell"], "cost": 250,
				"mods": {"add": {"overclock_chance": 0.05}}},
			{"id": "recoil_recovery", "parents": ["heat_recovery", "wide_impact"], "cost": 400,
				"mods": {"mul": {"energy_per_attack": -0.10}}},
			{"id": "shockwave", "parents": ["heavy_blow", "precision"], "cost": 400,
				"mods": {"add": {"shockwave_chance": 0.15}}},
			{"id": "nano_crusher", "parents": ["recycler"], "cost": 300,
				"mods": {"mul": {"resource_yield": 0.15}}},
		],
	},
	{   # Level 6
		"nodes": [
			{"id": "fusion_microcell", "parents": ["supercap_bank"], "cost": 700,
				"mods": {"add": {"energy_max": 50}}},
			{"id": "kinetic_buffer", "parents": ["recoil_recovery"], "cost": 700,
				"mods": {"mul": {"energy_per_attack": -0.10}}},
			{"id": "resonance_tuning", "parents": ["shockwave"], "cost": 700,
				"mods": {"add": {"shockwave_chance": 0.05}}},
			{"id": "atomic_sieve", "parents": ["nano_crusher"], "cost": 700,
				"mods": {"mul": {"resource_yield": 0.15}}},
			{"id": "rebar_resonance", "parents": ["nano_crusher"], "cost": 700,
				"mods": {"add": {"drop_chance_rebar": 0.15}}},
			{"id": "load_predictor", "parents": ["overclock"], "cost": 700,
				"mods": {"add": {"overclock_chance_ramp": 0.01}}},
			{"id": "coolant_pump", "parents": ["overclock"], "cost": 700,
				"mods": {"add": {"overclock_attack_speed": 0.10}}},
			{"id": "amp_head", "parents": ["overclock"], "cost": 700,
				"mods": {"add": {"overclock_attack_radius": 0.10}}},
			{"id": "heat_sink_fins", "parents": ["overclock"], "cost": 700,
				"mods": {"add": {"overclock_duration": 1.0}}},
			{"id": "drone_power_link", "parents": ["adaptive_power", "shockwave"], "cost": 700,
				"mods": {"add": {"drone_damage_ratio": 0.25}}},
			{"id": "glancing_transfer", "parents": ["recoil_recovery", "tempo_governor"],
				"cost": 700,
				"mods": {"add": {"miss_damage_ratio": 0.10}}},
		],
	},
	{   # Level 7
		"nodes": [
			{"id": "resonant_pierce", "parents": ["amp_head", "rebar_resonance"], "cost": 900,
				"mods": {"add": {"pierce_ratio": 0.10}}},
			{"id": "servo_tuning", "parents": ["kinetic_buffer"], "cost": 900,
				"mods": {"mul": {"energy_per_attack": -0.10}}},
			{"id": "resonance_amplifier", "parents": ["resonance_tuning"], "cost": 900,
				"mods": {"add": {"shockwave_chance": 0.05}}},
			{"id": "wave_spread", "parents": ["resonance_tuning"], "cost": 900,
				"mods": {"add": {"shockwave_radius_mult": 2.0}}},
			{"id": "wave_focus", "parents": ["resonance_tuning"], "cost": 900,
				"mods": {"add": {"shockwave_damage_ratio": 0.03}}},
			{"id": "plasma_refinery", "parents": ["atomic_sieve"], "cost": 900,
				"mods": {"mul": {"resource_yield": 0.20}}},
			{"id": "fiber_scan", "parents": ["rebar_resonance"], "cost": 900,
				"mods": {"add": {"drop_chance_wood": 0.20}}},
			{"id": "clock_priming", "parents": ["load_predictor"], "cost": 900,
				"mods": {"add": {"overclock_chance_ramp": 0.01}}},
			{"id": "superconduct_wiring", "parents": ["coolant_pump"], "cost": 900,
				"mods": {"add": {"overclock_attack_speed": 0.10}}},
			{"id": "spread_impactor", "parents": ["amp_head"], "cost": 900,
				"mods": {"add": {"overclock_attack_radius": 0.10}}},
			{"id": "ln2_loop", "parents": ["heat_sink_fins"], "cost": 900,
				"mods": {"add": {"overclock_duration": 1.0}}},
			{"id": "stress_mapping", "parents": ["kinetic_buffer", "swing_rhythm", "adaptive_power"],
				"cost": 900,
				"mods": {"add": {"weak_spot_chance": 0.03}}},
			{"id": "impact_prediction", "parents": ["kinetic_buffer", "heavy_blow"], "cost": 900,
				"mods": {"add": {"crit_chance": 0.04}}},
			{"id": "joint_accelerator", "parents": ["kinetic_buffer", "heavy_blow"], "cost": 900,
				"mods": {"add": {"attack_speed": 0.15}}},
			{"id": "drone_impact_core", "parents": ["drone_power_link"], "cost": 900,
				"mods": {"add": {"drone_damage_ratio": 0.10}}},
			{"id": "fusion_leg_drive", "parents": ["fusion_microcell"], "cost": 900,
				"mods": {"mul": {"move_speed": 0.10}}},
			{"id": "residual_impact", "parents": ["glancing_transfer"], "cost": 900,
				"mods": {"add": {"miss_damage_ratio": 0.10}}},
		],
	},
	{   # Level 8
		"nodes": [
			{"id": "lossless_drive", "parents": ["servo_tuning"], "cost": 1200,
				"mods": {"mul": {"energy_per_attack": -0.10}}},
			{"id": "long_wave", "parents": ["wave_spread"], "cost": 1200,
				"mods": {"add": {"shockwave_radius_mult": 2.0}}},
			{"id": "pressure_wave", "parents": ["wave_focus"], "cost": 1200,
				"mods": {"add": {"shockwave_damage_ratio": 0.03}}},
			{"id": "matter_resynth", "parents": ["plasma_refinery"], "cost": 1200,
				"mods": {"mul": {"resource_yield": 0.25}}},
			{"id": "conductor_tracer", "parents": ["fiber_scan"], "cost": 1200,
				"mods": {"add": {"drop_chance_copper": 0.05}}},
			{"id": "phase_lock_loop", "parents": ["clock_priming"], "cost": 1200,
				"mods": {"add": {"overclock_chance_ramp": 0.015}}},
			{"id": "servo_supercharger", "parents": ["superconduct_wiring"], "cost": 1200,
				"mods": {"add": {"overclock_attack_speed": 0.15}}},
			{"id": "impact_matrix", "parents": ["spread_impactor"], "cost": 1200,
				"mods": {"add": {"overclock_attack_radius": 0.15}}},
			{"id": "thermal_mass", "parents": ["ln2_loop"], "cost": 1200,
				"mods": {"add": {"overclock_duration": 1.5}}},
			{"id": "fatigue_scanner", "parents": ["stress_mapping"], "cost": 1200,
				"mods": {"add": {"weak_spot_chance": 0.03}}},
			{"id": "drone_resonant_blade", "parents": ["drone_impact_core"], "cost": 1200,
				"mods": {"add": {"drone_damage_ratio": 0.15}}},
			{"id": "orbit_thrusters", "parents": ["drone_impact_core", "resonance_tuning"],
				"cost": 1200,
				"mods": {"add": {"drone_range": 1.5}}},
			{"id": "singularity_strike", "parents": ["resonance_amplifier", "fusion_leg_drive"],
				"cost": 1200,
				"mods": {"add": {"execute_chance": 0.03}}},
			{"id": "harmonic_pierce", "parents": ["resonant_pierce"], "cost": 1200,
				"mods": {"add": {"pierce_ratio": 0.05}}},
		],
	},
	{   # Level 9
		"nodes": [
			{"id": "seismic_wave", "parents": ["long_wave"], "cost": 1600,
				"mods": {"add": {"shockwave_radius_mult": 3.0}}},
			{"id": "shatter_wave", "parents": ["pressure_wave"], "cost": 1600,
				"mods": {"add": {"shockwave_damage_ratio": 0.04}}},
			{"id": "silicate_separator", "parents": ["conductor_tracer"], "cost": 1600,
				"mods": {"add": {"drop_chance_glass": 0.05}}},
			{"id": "quantum_timing", "parents": ["phase_lock_loop"], "cost": 1600,
				"mods": {"add": {"overclock_chance_ramp": 0.02}}},
			{"id": "limiter_release", "parents": ["servo_supercharger"], "cost": 1600,
				"mods": {"add": {"overclock_attack_speed": 0.15}}},
			{"id": "gravity_strike", "parents": ["impact_matrix"], "cost": 1600,
				"mods": {"add": {"overclock_attack_radius": 0.15}}},
			{"id": "sustained_clock", "parents": ["thermal_mass"], "cost": 1600,
				"mods": {"add": {"overclock_duration": 2.0}}},
			{"id": "ultrasonic_probe", "parents": ["fatigue_scanner"], "cost": 1600,
				"mods": {"add": {"weak_spot_chance": 0.04}}},
			{"id": "drone_molecular_cutter", "parents": ["drone_resonant_blade"], "cost": 1600,
				"mods": {"add": {"drone_damage_ratio": 0.20}}},
			{"id": "orbit_radar", "parents": ["orbit_thrusters"], "cost": 1600,
				"mods": {"add": {"drone_range": 2.0}}},
			{"id": "strike_scheduler", "parents": ["conductor_tracer", "impact_prediction"],
				"cost": 1600,
				"mods": {"add": {"attack_speed": 0.20}}},
			{"id": "servo_trajectory_fix", "parents": ["servo_supercharger", "servo_tuning"],
				"cost": 1600,
				"mods": {"add": {"miss_chance": -0.02}}},
			{"id": "graze_resonance", "parents": ["long_wave", "residual_impact"], "cost": 1600,
				"mods": {"add": {"miss_damage_ratio": 0.10}}},
			{"id": "critical_fracture_calc", "parents": ["singularity_strike"], "cost": 1600,
				"mods": {"add": {"execute_chance": 0.02}}},
			{"id": "piercing_shockwave", "parents": ["singularity_strike"], "cost": 1600,
				"mods": {"add": {"shockwave_pierce_ratio": 0.15}}},
			{"id": "deep_resonance_drive", "parents": ["harmonic_pierce"], "cost": 1600,
				"mods": {"add": {"pierce_ratio": 0.10}}},
		],
	},
	{   # Level 10
		"nodes": [
			{"id": "collapse_resonance", "parents": ["shatter_wave"], "cost": 2200,
				"mods": {"add": {"shockwave_damage_ratio": 0.05}}},
			{"id": "polymer_catalyst", "parents": ["silicate_separator"], "cost": 2200,
				"mods": {"add": {"drop_chance_rubber": 0.02}}},
			{"id": "collapse_forecast", "parents": ["ultrasonic_probe"], "cost": 2200,
				"mods": {"add": {"weak_spot_chance": 0.05}}},
			{"id": "weak_chain", "parents": ["ultrasonic_probe"], "cost": 2200,
				"mods": {"add": {"weak_chain_radius": 3.0}}},
			{"id": "weak_burst", "parents": ["ultrasonic_probe"], "cost": 2200,
				"mods": {"add": {"weak_hit_radius_bonus": 0.3}}},
			{"id": "swarm_orbit_control", "parents": ["orbit_radar"], "cost": 2200,
				"mods": {"add": {"drone_range": 2.5}}},
			{"id": "quark_luck", "parents": ["seismic_wave", "conductor_tracer"], "cost": 2200,
				"mods": {"add": {"luck_chance": 0.005}}},
			{"id": "stride_overdrive", "parents": ["limiter_release", "plasma_refinery"],
				"cost": 2200,
				"mods": {"mul": {"move_speed": 0.15}}},
			{"id": "gravity_lock", "parents": ["gravity_strike", "lossless_drive"], "cost": 2200,
				"mods": {"add": {"miss_chance": -0.02}}},
			{"id": "fusion_impact_field", "parents": ["ultrasonic_probe", "fusion_microcell"],
				"cost": 2200,
				"mods": {"add": {"attack_radius": 0.15}}},
			{"id": "structural_erasure", "parents": ["critical_fracture_calc"], "cost": 2200,
				"mods": {"add": {"execute_chance": 0.03}}},
			{"id": "sweep_barrage", "parents": ["strike_scheduler", "load_path_strike"],
				"cost": 2200,
				"mods": {"add": {"attack_speed": 0.15, "attack_radius": 0.10}}},
			{"id": "lunge_predictor", "parents": ["quantum_timing", "fusion_leg_drive"], "cost": 2200,
				"mods": {"add": {"attack_range": 1.0}}},
			{"id": "focused_pierce_wave", "parents": ["piercing_shockwave"], "cost": 2200,
				"mods": {"add": {"shockwave_pierce_ratio": 0.10}}},
		],
	},
	{   # Level 11
		"nodes": [
			{"id": "uncertainty_amplifier", "parents": ["quark_luck"], "cost": 3000,
				"mods": {"add": {"luck_yield_mult": 1.0}}},
			{"id": "chain_leap_coil", "parents": ["weak_chain"], "cost": 3000,
				"mods": {"add": {"weak_chain_radius": 1.0}}},
			{"id": "resonant_conductor", "parents": ["weak_chain"], "cost": 3000,
				"mods": {"add": {"weak_chain_damage_ratio": 0.15}}},
			{"id": "multi_target_calc", "parents": ["weak_chain"], "cost": 3000,
				"mods": {"add": {"weak_chain_count": 2}}},
			{"id": "burst_amplifier", "parents": ["weak_burst"], "cost": 3000,
				"mods": {"add": {"weak_hit_radius_bonus": 0.3}}},
			{"id": "collapse_cadence", "parents": ["collapse_forecast", "joint_accelerator"],
				"cost": 3000,
				"mods": {"add": {"attack_speed": 0.25}}},
			{"id": "swarm_escort_vector", "parents": ["swarm_orbit_control", "collapse_forecast"],
				"cost": 3000,
				"mods": {"mul": {"move_speed": 0.15}}},
			{"id": "probability_aim", "parents": ["quark_luck", "strike_scheduler"], "cost": 3000,
				"mods": {"add": {"miss_chance": -0.03}}},
			{"id": "plasma_shock_shell", "parents": ["fusion_impact_field"], "cost": 3000,
				"mods": {"add": {"attack_radius": 0.20}}},
			{"id": "field_extended_head", "parents": ["sweep_barrage"], "cost": 3000,
				"mods": {"add": {"attack_range": 1.0}}},
			{"id": "singularity_pierce_wave", "parents": ["focused_pierce_wave"], "cost": 3000,
				"mods": {"add": {"shockwave_pierce_ratio": 0.15}}},
		],
	},
	{   # Level 12
		"nodes": [
			{"id": "many_worlds_harvest", "parents": ["uncertainty_amplifier"], "cost": 4000,
				"mods": {"add": {"luck_yield_mult": 2.0}}},
			{"id": "quantum_fluctuation", "parents": ["uncertainty_amplifier"], "cost": 4000,
				"mods": {"add": {"luck_chance": 0.0025}}},
			{"id": "omni_reclaim", "parents": ["stride_overdrive", "polymer_catalyst"], "cost": 4000,
				"mods": {"add": {"drop_chance_rebar": 0.05, "drop_chance_wood": 0.05, "drop_chance_copper": 0.05,
					"drop_chance_glass": 0.05, "drop_chance_rubber": 0.05}}},
			{"id": "probability_bias", "parents": ["uncertainty_amplifier"], "cost": 4000,
				"mods": {"add": {"luck_chance": 0.0025}}},
			{"id": "chain_long_link", "parents": ["chain_leap_coil"], "cost": 4000,
				"mods": {"add": {"weak_chain_radius": 1.5}}},
			{"id": "resonance_overload", "parents": ["resonant_conductor"], "cost": 4000,
				"mods": {"add": {"weak_chain_damage_ratio": 0.25}}},
			{"id": "swarm_collapse", "parents": ["multi_target_calc"], "cost": 4000,
				"mods": {"add": {"weak_chain_count": 2}}},
			{"id": "structural_rupture", "parents": ["burst_amplifier"], "cost": 4000,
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
			return skill_name(node["id"])
	return ""


## 번역 키: 스킬 이름
static func name_key(id: String) -> String:
	return "SKILL_%s_NAME" % id.to_upper()


## 번역 키: 스킬 설명
static func desc_key(id: String) -> String:
	return "SKILL_%s_DESC" % id.to_upper()


## 번역 키: 해금 기능 표시 문구
static func feature_key(feature: String) -> String:
	return "SKILL_FEATURE_%s" % feature.to_upper()


## 현재 언어의 스킬 이름 (localization/skills.csv)
static func skill_name(id: String) -> String:
	return String(TranslationServer.translate(name_key(id)))


## 현재 언어의 스킬 설명 (툴팁의 짧은 설명)
static func skill_desc(id: String) -> String:
	return String(TranslationServer.translate(desc_key(id)))


## 현재 언어의 해금 기능 표시 문구
static func feature_label(feature: String) -> String:
	return String(TranslationServer.translate(feature_key(feature)))


## 옛 세이브의 스킬 id 를 현재 id 로 바꾼다 (없는 id 는 버림, 중복 제거)
static func migrate_ids(ids: Array) -> Array[String]:
	var out: Array[String] = []
	for raw in ids:
		var id: String = RENAMED.get(str(raw), str(raw))
		if not get_node_def(id).is_empty() and not out.has(id):
			out.append(id)
	return out
