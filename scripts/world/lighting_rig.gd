class_name LightingRig
extends Node
## 하늘·환경광·태양을 갖고, 실외(캠프)와 실내(작업 중) 조명 상태를 바꾼다.
##
## GL Compatibility 에는 GI 가 없어서 환경광이 실내 어디에나 똑같이 든다. 실내에서는 환경광을 낮추고
## 태양을 세게 해서, 창으로 볕이 드는 곳과 들지 않는 곳의 명암 차를 키운다 (그림자 = 태양만 가림).
## 주의: Compatibility 에서 하늘 환경광(AMBIENT_SOURCE_SKY)은 하늘을 처음 그릴 때 세기가 굳어서
## 실행 중에 ambient_light_energy 를 바꿔도 반영되지 않는다. 그래서 실내는 단색 환경광(AMBIENT_SOURCE_COLOR)으로 바꾼다.
## 전환은 항상 순간이동(로비 → 작업층, 작업층 → 캠프)과 같이 일어나므로 섞지 않고 바로 바꾼다.

const SUN_ROTATION := Vector3(-50, -35, 0)
## 실외: 하늘 환경광
const OUTDOOR_AMBIENT := 0.8
const OUTDOOR_SUN := 1.1
## 실내: 볕이 들지 않는 곳의 밝기 = 환경광 색 × 세기 (+ 헤드램프)
const INDOOR_AMBIENT_COLOR := Color(0.6, 0.63, 0.7)
const INDOOR_AMBIENT := 0.12
const INDOOR_SUN := 2.2
## 실내에서 볕이 든 자리를 살짝 번지게 하는 글로우
const INDOOR_GLOW := 0.5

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
	var we := WorldEnvironment.new()
	we.environment = environment
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = SUN_ROTATION
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)
	_apply()


## 실내(작업 중) 조명이면 true.
func set_indoor(indoor: bool) -> void:
	if indoor == _indoor:
		return
	_indoor = indoor
	_apply()


func is_indoor() -> bool:
	return _indoor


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
