extends GutTest
## 조각 파편(Fx.debris): 골재 돌 메쉬 3종을 무작위로 쓰고, 입자 수는 그대로 나눈다.


func _emitters(root: Node) -> Array[CPUParticles3D]:
	var out: Array[CPUParticles3D] = []
	for c in root.get_children():
		if c is CPUParticles3D:
			out.append(c)
	return out


func test_debris_uses_stone_meshes_and_keeps_amount() -> void:
	var root := Node3D.new()
	add_child_autofree(root)
	var color := Color(0.5, 0.3, 0.2)
	Fx.debris(root, Vector3.ZERO, color, 30)
	var stones: Array[Mesh] = []
	for kind in PickupMeshes.STONE_COUNT:
		stones.append(PickupMeshes.mesh(kind))
	var total := 0
	var used := {}
	for p in _emitters(root):
		assert_true(stones.has(p.mesh), "파편 메쉬는 골재 돌")
		assert_false(used.has(p.mesh), "돌 종류마다 장치 하나")
		used[p.mesh] = true
		total += p.amount
		assert_eq(p.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		var mat := p.material_override as BaseMaterial3D
		assert_not_null(mat.albedo_texture, "돌 텍스처")
		assert_eq(mat.albedo_color, color, "조각 색 틴트")
		assert_eq(mat.transparency, BaseMaterial3D.TRANSPARENCY_DISABLED, "불투명")
	assert_eq(total, 30, "입자 수는 그대로")
	assert_eq(used.size(), PickupMeshes.STONE_COUNT, "30개면 세 종류가 모두 나온다")


func test_debris_materials_are_shared_per_kind_and_color() -> void:
	var root := Node3D.new()
	add_child_autofree(root)
	Fx.debris(root, Vector3.ZERO, Color.RED, 30)
	Fx.debris(root, Vector3.ZERO, Color.RED, 30)
	var by_mesh := {}
	for p in _emitters(root):
		if by_mesh.has(p.mesh):
			assert_same(by_mesh[p.mesh], p.material_override, "같은 돌·색은 재질 공유")
		by_mesh[p.mesh] = p.material_override
	var src := PickupMeshes.mesh(0).surface_get_material(0) as BaseMaterial3D
	assert_eq(src.albedo_color, Color.WHITE, "공유 돌 재질은 고치지 않는다")
