class_name LeftoverGuide
extends Node
## 남은 잔해 안내. 작업 중 현재 층의 Balance.LEFTOVER_REVEAL_RATIO 이상을 부순 뒤 LeftoverReveal.delay 초가 지나면
## 남은 조각을 하이라이트하고 EventBus.leftover_reveal_changed(true) 를 낸다 (HUD 가 문구를 띄운다).
## 층이 바뀌거나 작업이 끝나면 끈다. 규칙은 LeftoverReveal.

const HIGHLIGHT_SHADER := preload("res://assets/shader/leftover_highlight.gdshader")

var _building: Building
var _enabled := false
var _floor := -1
var _waited := 0.0
var _revealed := false
var _material: ShaderMaterial


func _ready() -> void:
	_material = ShaderMaterial.new()
	_material.shader = HIGHLIGHT_SHADER
	set_process(false)


func setup(building: Building) -> void:
	_building = building


## 작업 중에만 켠다. 끄면 안내도 지운다 (다음 작업에서 기다리는 시간을 다시 센다)
func set_enabled(on: bool) -> void:
	_enabled = on
	set_process(on)
	if not on:
		_reset()


func is_revealed() -> bool:
	return _revealed


## 기준 비율을 넘은 뒤 흐른 작업 시간(초)
func waited_seconds() -> float:
	return _waited


func _process(delta: float) -> void:
	var f := GameState.current_floor
	if f != _floor:
		_reset()
		_floor = f
	if f < 0 or _building == null:
		return
	var progress := _building.floor_progress(f)
	if progress >= 1.0:   # 층 철거 완료 → 안내 끝 (아래층으로 내려가기를 기다리는 동안 문구를 지운다)
		_reset()
		return
	if progress < Balance.LEFTOVER_REVEAL_RATIO:
		return
	if _revealed:
		return
	if LeftoverReveal.should_reveal(progress, _waited, GameState.stats):
		_reveal(f)
	else:
		_waited += delta


func _reveal(f: int) -> void:
	_revealed = true
	for piece in _building.alive_pieces(f):
		piece.set_highlighted(true, _material)
	EventBus.leftover_reveal_changed.emit(true)


func _reset() -> void:
	_waited = 0.0
	if not _revealed:
		return
	_revealed = false
	if _building != null and _floor >= 0:
		for piece in _building.alive_pieces(_floor):
			piece.set_highlighted(false)
	EventBus.leftover_reveal_changed.emit(false)
