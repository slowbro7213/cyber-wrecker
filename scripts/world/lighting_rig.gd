class_name LightingRig
extends Node
## 하늘·환경광·태양을 갖고, 실외(캠프)와 실내(작업 중) 조명 상태를 바꾼다.
##
## 렌더러는 Forward+ 다. 구석 그림자(SSAO), 빛 번짐(SSIL), 반사(SSR), 전역 조명(SDFGI)을 항상 켠다.
## 실내에서는 환경광을 낮추고 태양을 세게 해서, 창으로 볕이 드는 곳과 들지 않는 곳의 명암 차를 키운다.
## 실내 환경광은 단색(AMBIENT_SOURCE_COLOR)이다 (GL Compatibility 시절에 하늘 환경광 세기가 실행 중에
## 바뀌지 않아서 정한 방식. Forward+ 에서도 그대로 쓴다).
## 전환은 항상 순간이동(로비 → 작업층, 작업층 → 캠프)과 같이 일어나므로 섞지 않고 바로 바꾼다.

const SUN_ROTATION := Vector3(-50, -35, 0)
## 실외: 하늘 환경광 (SDFGI 가 간접광을 더하므로 낮게 둔다)
const OUTDOOR_AMBIENT := 0.5
const OUTDOOR_SUN := 1.1
## 실내: 볕이 들지 않는 곳의 밝기 = 환경광 색 × 세기 (+ 헤드램프)
const INDOOR_AMBIENT_COLOR := Color(0.6, 0.63, 0.7)
const INDOOR_AMBIENT := 0.12
const INDOOR_SUN := 2.2
## 실내에서 볕이 든 자리를 살짝 번지게 하는 글로우
const INDOOR_GLOW := 0.5
## SDFGI: 슬래브·벽(0.2m, 여러 겹)이 얇아서 기본값으로는 지붕 슬래브로 햇빛·하늘빛이 새어 들어
## 코어 복도 천장과 벽 윗단이 밝아진다. 칸을 잘게(0.05m, 세로 50%) 하고 바이어스를 낮춰 새는 빛을 줄인다.
## 칸이 작은 만큼 캐스케이드를 늘려 범위를 유지한다 (0.05 × 2^5 = 1.6m 칸까지).
const SDFGI_MIN_CELL := 0.05
const SDFGI_CASCADES := 6
const SDFGI_NORMAL_BIAS := 0.3
const SDFGI_PROBE_BIAS := 0.5

var environment: Environment
var sun: DirectionalLight3D

var _indoor := false


func _ready() -> void:
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.35, 0.45, 0.6)
	sky_mat.sky_horizon_color = Color(0.75, 0.7, 0.62)
	sky_mat.ground_horizon_color = Color(0.5, 0.48, 0.45)
	sky.sky_material = sky_mat
	environment.sky = sky
	environment.ambient_light_color = INDOOR_AMBIENT_COLOR
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.glow_hdr_threshold = 0.9
	environment.glow_bloom = 0.05
	_enable_forward_plus_effects()
	environment.adjustment_enabled = true
	apply_brightness()
	EventBus.settings_applied.connect(apply_brightness)
	var we := WorldEnvironment.new()
	we.environment = environment
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = SUN_ROTATION
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)
	_apply()


## 설정의 화면 밝기(GameSettings.brightness)를 3D 화면에 적용한다. UI 에는 영향이 없다.
func apply_brightness() -> void:
	environment.adjustment_brightness = GameSettings.brightness


## 실내(작업 중) 조명이면 true.
func set_indoor(indoor: bool) -> void:
	if indoor == _indoor:
		return
	_indoor = indoor
	_apply()


func is_indoor() -> bool:
	return _indoor


func _enable_forward_plus_effects() -> void:
	environment.ssao_enabled = true
	environment.ssao_radius = 0.8
	environment.ssao_intensity = 1.6
	environment.ssao_detail = 0.6
	environment.ssil_enabled = true
	environment.ssil_radius = 3.0
	environment.ssil_intensity = 0.8
	environment.ssr_enabled = true
	environment.ssr_max_steps = 96
	environment.sdfgi_enabled = true
	environment.sdfgi_use_occlusion = true
	environment.sdfgi_cascades = SDFGI_CASCADES
	environment.sdfgi_min_cell_size = SDFGI_MIN_CELL
	environment.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_50_PERCENT
	environment.sdfgi_normal_bias = SDFGI_NORMAL_BIAS
	environment.sdfgi_probe_bias = SDFGI_PROBE_BIAS


func _apply() -> void:
	if _indoor:
		environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		environment.ambient_light_energy = INDOOR_AMBIENT
		sun.light_energy = INDOOR_SUN
	else:
		environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		environment.ambient_light_energy = OUTDOOR_AMBIENT
		sun.light_energy = OUTDOOR_SUN
	environment.glow_enabled = _indoor
	environment.glow_intensity = INDOOR_GLOW
