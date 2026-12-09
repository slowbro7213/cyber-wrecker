class_name ScreenFeedbackPlayer
extends Control
## 화면 반응 재생기 (HUD 맨 아래에 깔리는 전체 화면 Control). ScreenFeedback 리소스를 받아 가장자리 빛을 재생한다.
## 어느 사건에 어떤 반응을 쓸지는 호출하는 쪽(HUD)이 문구를 띄우는 순간에 정한다.

var edge_flash: EdgeFlash
## 마지막으로 재생한 반응 (테스트용)
var last_played: ScreenFeedback = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	edge_flash = EdgeFlash.new()
	add_child(edge_flash)
	edge_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## 반응 하나를 재생한다.
func play(feedback: ScreenFeedback) -> void:
	if feedback == null:
		return
	last_played = feedback
	if feedback.has_flash():
		edge_flash.play(feedback.flash_color, feedback.flash_count, feedback.flash_fade_in,
				feedback.flash_hold, feedback.flash_fade_out, feedback.flash_gap, feedback.flash_peak,
				feedback.flash_width)
