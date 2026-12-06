class_name Crosshair
extends Control
## 화면 중앙 조준점 + 공격 반경 원.
## - 플레이어 조작 가능 시(건물 안팎 모두): 흰 중심점 표시
## - 사거리 내 현재 층 구조물 조준: 공격 반경을 화면에 투영한 빨간 원
## - 조준 대상 없음: 희미한 회색 원 (기획서 미정 → 임시)

var player: Player


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if player == null or not player.controls_enabled:
		return
	var c := size * 0.5
	if not player.working:
		draw_circle(c, 3.0, Color(0.6, 0.9, 1.0) if player.aim_clickable != null else Color.WHITE)
		return
	var atk := player.attack
	var cam := player.camera
	if atk.aim_valid:
		var r_world := GameState.stat("attack_radius")
		var half_fov := deg_to_rad(cam.fov) * 0.5
		var px := r_world / (maxf(atk.aim_distance, 0.1) * tan(half_fov)) * (size.y * 0.5)
		px = clampf(px, 6.0, size.y * 0.5)
		draw_arc(c, px, 0, TAU, 64, Color(1, 0.2, 0.15, 0.9), 2.0, true)
	else:
		draw_arc(c, 24.0, 0, TAU, 48, Color(1, 1, 1, 0.2), 1.5, true)
	draw_circle(c, 3.0, Color.WHITE)
