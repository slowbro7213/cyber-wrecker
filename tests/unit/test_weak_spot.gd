extends GutTest
## Destructible 약점: 확률 판정(reveal_weak)이 통과해야 생기고, 생긴 뒤에는 맞을 때마다 이동한다.

var _piece: Destructible


func before_each() -> void:
	_piece = Destructible.new()
	var box := Vector3(2, 2, 0.2)
	var mesh := BoxMesh.new()
	mesh.size = box
	var shape := BoxShape3D.new()
	shape.size = box
	var mat := StandardMaterial3D.new()
	_piece.setup("test_piece", 0, "wall", box, mesh, shape, mat, mat, mat, mat, SphereMesh.new())
	add_child_autofree(_piece)


func test_no_weak_spot_without_reveal() -> void:
	_piece.take_hit(1, false, Vector3(0, 0, 0.1), true, false, false)
	assert_false(_piece.has_weak_spot(), "확률 판정 실패 → 약점 없음")


func test_reveal_creates_and_signals() -> void:
	watch_signals(EventBus)
	_piece.take_hit(1, false, Vector3(0, 0, 0.1), true, false, true)
	assert_true(_piece.has_weak_spot(), "확률 판정 통과 → 약점 생김")
	assert_signal_emitted(EventBus, "weak_spot_revealed", "첫 등장 시그널")


func test_existing_weak_spot_moves_without_reroll() -> void:
	_piece.take_hit(1, false, Vector3(0, 0, 0.1), true, false, true)
	_piece.take_hit(1, false, Vector3(0, 0, 0.1), true, false, false)
	assert_true(_piece.has_weak_spot(), "이미 있는 약점은 판정 없이 유지·이동")


func test_splash_hit_never_reveals() -> void:
	_piece.take_hit(1, false, Vector3(0, 0, 0.1), false, false, true)
	assert_false(_piece.has_weak_spot(), "범위(비주 타격)로는 약점이 생기지 않음")
