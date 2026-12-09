class_name EdgeFlash
extends ColorRect
## 화면 가장자리 빛 점멸 (재사용 표시 노드). 부모를 꽉 채우고 입력을 막지 않는다.
## play(…) 한 번 = 같은 색으로 count 번 점멸. 재생 중에 다시 부르면 처음부터 새로 재생한다.

const SHADER := preload("res://assets/shader/screen_edge_glow.gdshader")

var _material: ShaderMaterial
var _tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color.WHITE
	_material = ShaderMaterial.new()   # 인스턴스마다 세기를 따로 바꾼다
	_material.shader = SHADER
	material = _material
	_set_intensity(0.0)
	visible = false


## 점멸 재생. fade_in → hold → fade_out 을 count 번, 사이에 gap. peak = 가장 밝을 때 세기(0~1).
func play(glow_color: Color, count: int, fade_in: float, hold: float, fade_out: float, gap: float,
		peak: float, width: float) -> void:
	if _tween != null:
		_tween.kill()
	_material.set_shader_parameter("glow_color", glow_color)
	_material.set_shader_parameter("width", width)
	_set_intensity(0.0)
	visible = true
	_tween = create_tween()
	for i in maxi(count, 1):
		if i > 0 and gap > 0.0:
			_tween.tween_interval(gap)
		_tween.tween_method(_set_intensity, 0.0, peak, maxf(fade_in, 0.001))
		if hold > 0.0:
			_tween.tween_interval(hold)
		_tween.tween_method(_set_intensity, peak, 0.0, maxf(fade_out, 0.001))
	_tween.tween_callback(hide)


## 점멸 중인지 (테스트용)
func is_playing() -> bool:
	return _tween != null and _tween.is_running()


## 지금 세기 (테스트용)
func intensity() -> float:
	return float(_material.get_shader_parameter("intensity"))


func _set_intensity(value: float) -> void:
	_material.set_shader_parameter("intensity", value)
