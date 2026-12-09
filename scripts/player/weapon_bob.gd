class_name WeaponBob
extends Node3D
## 이동 중 들고 있는 무기의 들썩임. WeaponView 와 무기 모양 사이에 끼어 자기 위치·기울기만 바꾸므로
## 휘두르기 트윈(WeaponView 자체를 움직임)과 섞인다. 이동 속도는 Player 가 set_motion 으로 넣어 준다.
## 위상은 걸은 거리에 비례해서 빨리 걸을수록 빨리 흔들린다. 좌우 1번 오갈 때 위아래는 2번 (발걸음마다).

## 좌우 한 번 왕복(두 걸음)에 걷는 거리 (m)
const STRIDE := 3.6
## 최대 흔들림 (카메라 기준 m, 라디안). 기본 이동 속도에서 이 크기.
const AMPLITUDE := Vector3(0.014, 0.012, 0.0)
const ROLL := 0.025
## 흔들림 세기가 목표로 따라가는 빠르기 (1/초). 멈추면 부드럽게 제자리로.
const BLEND_SPEED := 8.0

var _phase := 0.0
var _intensity := 0.0
var _speed := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


## 이번 프레임의 수평 이동 속도 (m/s). 공중이면 0을 넣는다.
func set_motion(speed: float) -> void:
	_speed = maxf(speed, 0.0)


func _process(delta: float) -> void:
	var target := clampf(_speed / float(Balance.BASE_STATS["move_speed"]), 0.0, 1.0)
	_intensity = lerpf(_intensity, target, clampf(delta * BLEND_SPEED, 0.0, 1.0))
	_phase = fmod(_phase + _speed * delta * TAU / STRIDE, TAU)
	position = offset(_phase, _intensity)
	rotation.z = roll(_phase, _intensity)


## 위상·세기에 따른 위치 (8자 궤적: 좌우는 위상 1배, 위아래는 2배로 발 디딜 때마다 내려간다).
static func offset(phase: float, intensity: float) -> Vector3:
	return Vector3(sin(phase) * AMPLITUDE.x, -absf(sin(phase)) * AMPLITUDE.y * 2.0 + AMPLITUDE.y,
			0.0) * intensity


## 위상·세기에 따른 좌우 기울기 (라디안)
static func roll(phase: float, intensity: float) -> float:
	return -sin(phase) * ROLL * intensity
