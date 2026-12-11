extends GutTest
## InteriorDressing: 벽 조각에 문·창 메쉬와 천장 몰딩을 입힌다. 메쉬는 조각의 자식이라 조각과 같이 사라진다.


func _make_piece(entry: Dictionary) -> Destructible:
	var piece := Destructible.new()
	var h: float = entry["y1"] - entry["y0"]
	var box := Vector3(entry["len"], h, 0.2) if entry["on_x"] else Vector3(0.2, h, entry["len"])
	var mesh := BoxMesh.new()
	mesh.size = box
	var shape := BoxShape3D.new()
	shape.size = box
	var mat := StandardMaterial3D.new()
	piece.setup(entry["key"], 0, entry["mat"], box, mesh, shape, mat, mat, mat, mat, SphereMesh.new())
	add_child_autofree(piece)
	InteriorDressing.dress_wall_piece(piece, entry)
	return piece


## 조건에 맞는 첫 벽 조각 항목
func _find(pred: Callable) -> Dictionary:
	for entry: Dictionary in Building.wall_layout():
		if pred.call(entry):
			return entry
	return {}


func _meshes_of(piece: Destructible) -> Array[Mesh]:
	var out: Array[Mesh] = []
	for c in piece.find_children("*", "MeshInstance3D", true, false):
		if (c as MeshInstance3D).visible:
			out.append((c as MeshInstance3D).mesh)
	return out


func _model_instance(piece: Destructible, mesh: Mesh) -> MeshInstance3D:
	for c in piece.find_children("*", "MeshInstance3D", true, false):
		if (c as MeshInstance3D).mesh == mesh:
			return c as MeshInstance3D
	return null


func test_window_piece_shows_window_facing_room() -> void:
	var entry := _find(func(e: Dictionary) -> bool:
		return (e["mat"] == "window" and e["span"] == "window"
			and InteriorDressing.room_sides(e["center"], e["on_x"]).size() == 1))
	assert_false(entry.is_empty(), "외벽 허리창 조각이 있다")
	var piece := _make_piece(entry)
	var names := InteriorModelDB.opening_models("window", entry["len"])
	var mi := _model_instance(piece, InteriorDressing.mesh(names[0]))
	assert_not_null(mi, "창 메쉬로 그린다")
	# 메쉬 +Z(실내 쪽)가 세대 안을 향해야 한다
	var side: float = InteriorDressing.room_sides(entry["center"], entry["on_x"])[0]
	var normal := Vector3(0, 0, 1) if entry["on_x"] else Vector3(1, 0, 0)
	assert_almost_eq(mi.transform.basis.z.dot(normal * side), 1.0, 0.001, "실내 쪽을 향한다")
	assert_almost_eq(mi.transform.origin.y, -(entry["y1"] - entry["y0"]) * 0.5, 0.001, "원점 = 창대 높이")


func test_door_piece_has_leaf_and_frame() -> void:
	var entry := _find(func(e: Dictionary) -> bool: return e["mat"] == "door")
	var piece := _make_piece(entry)
	var meshes := _meshes_of(piece)
	for m: String in InteriorModelDB.opening_models("door", entry["len"]):
		assert_has(meshes, InteriorDressing.mesh(m), "문 메쉬 %s" % m)


## 창 유리는 HP 1 단계라 바로 사라진다 (test_piece_stages). 유리가 금 가는 모습은 욕실 문 간유리로 확인한다.
func test_damage_swaps_glass_to_cracked() -> void:
	var entry := _find(func(e: Dictionary) -> bool:
		return e["mat"] == "door" and InteriorModelDB.width_tag(e["len"]) == "1p12m")
	var piece := _make_piece(entry)
	var mesh := InteriorDressing.mesh(InteriorModelDB.opening_models(entry["span"], entry["len"])[0])
	var mi := _model_instance(piece, mesh)
	var glass := load(InteriorModelDB.MATERIAL_DIR + "MAT_Int_Glass_Pattern.tres")
	var cracked := load(InteriorModelDB.MATERIAL_DIR + "MAT_Int_Window_Glass_Damaged.tres")
	var idx := -1
	for i in mesh.get_surface_count():
		if mesh.surface_get_material(i) == glass:
			idx = i
	assert_gt(idx, -1, "욕실 문 메쉬에 간유리 표면이 있다")
	assert_null(mi.get_surface_override_material(idx), "처음엔 멀쩡한 유리")
	piece.take_hit(piece.max_hp - 1, false, piece.global_position, false)
	assert_eq(mi.get_surface_override_material(idx), cracked, "HP 절반 이하 → 깨진 유리")


func test_crown_molding_on_room_faces_of_top_row() -> void:
	# 겹 구조: 실내면마다 내장 마감 겹 하나에만 붙는다 → 같은 자리(stack)의 겹을 모두 합쳐 센다
	var crown := InteriorDressing.mesh(InteriorModelDB.CROWN_MOLDING)
	var top := func(e: Dictionary) -> bool: return bool(e["top_row"])
	var outer := _find(func(e: Dictionary) -> bool: return top.call(e) and e["kind"] == "exterior")
	var inner := _find(func(e: Dictionary) -> bool: return top.call(e) and e["kind"] == "interior")
	assert_eq(_stack_count(outer["stack"], crown), 1, "외벽은 실내 쪽 한 면만")
	assert_eq(_stack_count(inner["stack"], crown), 2, "내벽은 양면")
	var low := _find(func(e: Dictionary) -> bool: return not top.call(e) and e["mat"] == "wall")
	assert_eq(_stack_count(low["stack"], crown), 0, "아랫줄 조각에는 몰딩이 없다")


## 같은 자리 겹 조각들에 붙은 mesh 개수 합
func _stack_count(stack: String, mesh: Mesh) -> int:
	var n := 0
	for e: Dictionary in Building.wall_layout():
		if e["stack"] == stack:
			n += _meshes_of(_make_piece(e)).count(mesh)
	return n

