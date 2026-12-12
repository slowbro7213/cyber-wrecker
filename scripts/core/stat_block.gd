class_name StatBlock
extends RefCounted
## 스탯 계산기. (base + Σadd) * (1 + Σmul)에 하한을 적용한 뒤 최종 배율을 곱한다.
## 모디파이어 형식: {"add": {"damage": 4}, "mul": {"attack_speed": 0.1}}

var _base: Dictionary
var _add: Dictionary = {}
var _mul: Dictionary = {}
var values: Dictionary = {}


func _init(base: Dictionary = Balance.BASE_STATS) -> void:
	_base = base.duplicate()
	recompute()


func clear_modifiers() -> void:
	_add.clear()
	_mul.clear()


func add_modifiers(mods: Dictionary, times: int = 1) -> void:
	if times <= 0:
		return
	var adds: Dictionary = mods.get("add", {})
	for k in adds:
		_check_key(k)
		_add[k] = float(_add.get(k, 0.0)) + float(adds[k]) * times
	var muls: Dictionary = mods.get("mul", {})
	for k in muls:
		_check_key(k)
		_mul[k] = float(_mul.get(k, 0.0)) + float(muls[k]) * times


func recompute() -> void:
	values.clear()
	for k in _base:
		var v: float = (float(_base[k]) + float(_add.get(k, 0.0))) * (1.0 + float(_mul.get(k, 0.0)))
		if Balance.STAT_MIN.has(k):
			v = maxf(v, Balance.STAT_MIN[k])
		values[k] = v * float(Balance.STAT_SCALE.get(k, 1.0))


func get_value(key: String) -> float:
	return float(values.get(key, 0.0))


func _check_key(k: String) -> void:
	if not _base.has(k):
		push_warning("StatBlock: unknown stat '%s'" % k)
