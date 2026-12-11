extends GutTest
## 단계 조각 (Balance.PIECE_STAGES): 창 = 유리 → 틀. 단계 HP, 피해 이월, 일격용 남은 HP, 유리를 뺀 메쉬.

const WINDOW_MESH := "SM_Int_Window_1p68m"


func _make_window() -> Destructible:
	var d := Destructible.new()
	var mat := StandardMaterial3D.new()
	d.setup("t_win", GameState.current_floor, "window", Vector3(1.68, 1.5, 0.2), BoxMesh.new(),
		BoxShape3D.new(), mat, mat, mat, mat, SphereMesh.new())
	add_child_autofree(d)
	return d


func test_stage_hp_data() -> void:
	assert_eq(Balance.stage_hps("window"), [1, 5] as Array[int])
	assert_eq(Balance.piece_hp("window"), 6, "단계 조각 HP = 단계 합")
	assert_eq(Balance.stage_hps("door"), [Balance.piece_hp("door")] as Array[int], "단계 없는 재질 = 1단계")
	for mat: String in Balance.PIECE_STAGES:
		for s: Dictionary in Balance.PIECE_STAGES[mat]:
			assert_gt(int(s["hp"]), 0, "%s %s HP" % [mat, s["name"]])


func test_glass_breaks_first_then_frame() -> void:
	var d := _make_window()
	watch_signals(d)
	assert_eq([d.stage(), d.hp, d.remaining_hp()], [0, 1, 6], "처음: 유리 1 + 틀 5")
	d.take_hit(1, false, d.global_position, true)
	assert_false(d.is_broken(), "유리만 깨졌다")
	assert_eq([d.stage(), d.hp, d.max_hp], [1, 5, 5], "틀 단계")
	assert_signal_emitted_with_parameters(d, "stage_broken", [d, 0])
	d.take_hit(4, false, d.global_position, true)
	assert_eq(d.hp, 1)
	d.take_hit(1, false, d.global_position, true)
	assert_true(d.is_broken(), "틀이 깨지면 조각 파괴")


func test_overflow_carries_into_frame() -> void:
	var d := _make_window()
	d.take_hit(4, false, d.global_position, true)
	assert_eq([d.stage(), d.hp], [1, 2], "유리 1 깨고 남은 3 → 틀 5 - 3")
	var e := _make_window()
	e.take_hit(e.remaining_hp(), false, e.global_position, true)
	assert_true(e.is_broken(), "남은 HP 전부(일격) → 한 번에 파괴")


func test_window_model_drops_glass_surfaces_after_glass_stage() -> void:
	var src := InteriorDressing.mesh(WINDOW_MESH)
	var stages := InteriorDressing.stage_meshes(WINDOW_MESH, "window")
	assert_eq(stages.size(), 1, "앞 단계(유리) 하나")
	var frame := stages[0]
	assert_lt(frame.get_surface_count(), src.get_surface_count(), "유리 표면을 뺐다")
	for i in frame.get_surface_count():
		var name := frame.surface_get_material(i).resource_path.get_file().get_basename()
		assert_false(InteriorModelDB.STAGE_MATERIALS["glass"].has(name), "남은 표면에 유리 없음: %s" % name)
	assert_same(InteriorDressing.stage_meshes(WINDOW_MESH, "window")[0], frame, "캐시 공유")
	assert_eq(InteriorDressing.stage_meshes(WINDOW_MESH, "door"), [] as Array[Mesh], "단계 없는 재질")


func test_window_piece_swaps_to_frame_mesh() -> void:
	var d := _make_window()
	var frame := InteriorDressing.stage_meshes(WINDOW_MESH, "window")[0]
	d.use_model(InteriorDressing.mesh(WINDOW_MESH), Transform3D.IDENTITY, InteriorDressing.damaged_swaps(),
		InteriorDressing.stage_meshes(WINDOW_MESH, "window"))
	d.take_hit(1, false, d.global_position, true)
	var shown: MeshInstance3D = null
	for c in d.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh == frame:
			shown = c
	assert_not_null(shown, "유리가 깨지면 틀만 남은 메쉬로 바뀐다")


func _res_of(table: Array) -> Array:
	return table.map(func(e: Dictionary) -> String: return e["res"])


func test_glass_stage_drops_glass_and_frame_drops_the_rest() -> void:
	assert_eq(_res_of(Balance.drop_table("window", 0)), ["glass"], "유리 단계 = 유리 자원")
	var rest := _res_of(Balance.drop_table("window", 1))
	assert_false(rest.has("glass"), "틀 단계에는 유리가 없다")
	assert_eq(rest.size() + 1, (Balance.DROP_TABLES["window"] as Array).size(), "두 단계 합 = 드랍 표 전체")
	assert_eq(Balance.drop_table("door", 0), Balance.DROP_TABLES["door"], "단계 없는 재질 = 표 전체")


func test_roll_drops_by_stage() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var harvest := ["aggregate", "glass", "rubber"]
	var glass_seen := false
	for i in 200:
		var glass := Combat.roll_drops("window", harvest, 1.0, rng, {}, 0)
		assert_true(glass.keys().all(func(r: String) -> bool: return r == "glass"), "유리 단계는 유리만")
		glass_seen = glass_seen or glass.has("glass")
		assert_false(Combat.roll_drops("window", harvest, 1.0, rng, {}, 1).has("glass"), "틀 단계에 유리 없음")
	assert_true(glass_seen, "유리 단계에서 유리가 나온다")
