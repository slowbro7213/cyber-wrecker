class_name WindowGlass
extends Node3D
## Glass panes retain the window kit's individual positions and textures.

const GLASS_TILE := Vector2(1.5, 1.5) # GlassGrime in the interior kit.

class Pane:
	var surface: FractureSurface
	var material: Material
	var shape: CollisionShape3D
	var whole: MeshInstance3D
	var seed: int
	var polygons: Array[PackedVector2Array] = []

var _panes: Array[Pane] = []
var _body: StaticBody3D
var _axis: Vector3
var _max_hp: int
var _live_cells: int
var _is_split := false


## Extract rectangular panes from each glass surface, separating the sliding tracks by depth.
static func pane_definitions(mesh: Mesh, glass_names: Array) -> Array[Dictionary]:
	var panes: Array[Dictionary] = []
	for s in mesh.get_surface_count():
		var material := mesh.surface_get_material(s)
		if material == null or not glass_names.has(material.resource_path.get_file().get_basename()):
			continue
		var vertices: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		var tracks: Dictionary[int, AABB] = {}
		for vertex in vertices:
			var track := roundi(vertex.z / 0.025)
			var bounds: AABB = tracks.get(track, AABB(vertex, Vector3.ZERO))
			tracks[track] = bounds.expand(vertex)
		var keys := tracks.keys()
		keys.sort()
		for track in keys:
			panes.append({"bounds": tracks[track], "material": material})
	return panes


## Configure a collider per full pane, which is replaced by cell hulls on first damage.
func setup(body: StaticBody3D, definitions: Array[Dictionary], xform: Transform3D,
		cell_hp: int, seed: int, state: Dictionary) -> void:
	_body = body
	_axis = xform.basis.z
	_max_hp = cell_hp
	if state.has("frame_hp"):
		return
	var saved_panes: Array = state.get("glass_panes", [])
	_is_split = not saved_panes.is_empty()
	for i in definitions.size():
		var definition := definitions[i]
		var bounds: AABB = xform * (definition["bounds"] as AABB)
		var dimensions := bounds.size.max(_axis.abs() * 0.005)
		var pane := Pane.new()
		pane.seed = hash(Vector2i(seed, i))
		pane.material = definition["material"]
		pane.surface = FractureSurface.new()
		pane.surface.position = bounds.get_center()
		pane.surface.setup(dimensions, _axis, Balance.WINDOW_PANE_CELLS)
		pane.surface.use_mesh_uv(xform.affine_inverse() * pane.surface.transform, GLASS_TILE)
		add_child(pane.surface)
		_panes.append(pane)
		if i < saved_panes.size() and not saved_panes[i].is_empty():
			_build(pane, saved_panes[i])
			for hp in pane.surface.health:
				_live_cells += int(hp > 0)
		else:
			_live_cells += Balance.WINDOW_PANE_CELLS
			var shape := BoxShape3D.new()
			shape.size = dimensions
			pane.shape = CollisionShape3D.new()
			pane.shape.position = pane.surface.position
			pane.shape.shape = shape
			body.add_child(pane.shape)
			if _is_split:
				_show_whole(pane)


## Whether all glass has been removed from the window.
func is_empty() -> bool:
	return _live_cells == 0


## True when individual cells are rendered instead of the original glass mesh.
func is_split() -> bool:
	return _is_split


## Return the cell intersected by a ray or -1 for the frame or an open hole.
func target_at(point: Vector3) -> int:
	for i in _panes.size():
		var pane := _panes[i]
		var local := pane.surface.to_local(point)
		var index := pane.surface.intact_cell_at(local, _polygons(pane))
		if index >= 0:
			return i * Balance.WINDOW_PANE_CELLS + index
	return -1


## Collect live cells in the attack radius, respecting glass in front on the other track.
func range_cells(center: Vector3, radius: float, viewpoint: Vector3) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var side := signf((viewpoint - _body.global_position).dot(_axis))
	for i in _panes.size():
		var pane := _panes[i]
		var surface := pane.surface
		var local := surface.to_local(center)
		var eye := surface.to_local(viewpoint)
		var shadows: Array[PackedVector2Array] = []
		for other in _panes:
			var offset := surface.to_local(other.surface.global_position)
			if offset.dot(_axis) * side > 0.0:
				shadows.append_array(other.surface.shadows_on(eye, offset, surface.slice_depth(local)))
		var polygons := _polygons(pane)
		for j in polygons.size():
			var cell := i * Balance.WINDOW_PANE_CELLS + j
			if cell_hp(cell) == 0:
				continue
			var point := surface.exposed_hit_point(polygons[j], local, radius, shadows)
			if point != Vector3.INF:
				result.append({"piece": _body, "cell": cell, "point": surface.to_global(point),
					"split_at": center})
	return result


## The remaining HP for a targeted glass cell.
func cell_hp(cell: int) -> int:
	if cell < 0 or cell >= _panes.size() * Balance.WINDOW_PANE_CELLS:
		return 0
	var pane := _panes[floori(float(cell) / Balance.WINDOW_PANE_CELLS)]
	return _max_hp if pane.surface.health.is_empty() \
		else pane.surface.health[cell % Balance.WINDOW_PANE_CELLS]


## Automation aims at the window as a whole, so select a surviving pane cell.
func first_intact_cell() -> int:
	for cell in _panes.size() * Balance.WINDOW_PANE_CELLS:
		if cell_hp(cell) > 0:
			return cell
	return -1


## Remove HP from one cell and return its mesh only if the hit made a hole.
func damage_cell(cell: int, amount: int) -> MeshInstance3D:
	var pane := _panes[floori(float(cell) / Balance.WINDOW_PANE_CELLS)]
	if not _is_split:
		_is_split = true
		for other in _panes:
			if other != pane:
				_show_whole(other)
	var surface := pane.surface
	if surface.health.is_empty():
		_build(pane, {})
	var index := cell % Balance.WINDOW_PANE_CELLS
	var previous := surface.health[index]
	surface.health[index] = maxi(0, previous - amount)
	surface.refresh_cell(index, _max_hp)
	if surface.health[index] > 0:
		return null
	_live_cells -= 1
	return surface.detached_mesh(index)


## Save the cell HP per pane. The original pane geometry fixes their positions on reload.
func saved_panes() -> Array:
	var result := []
	if is_split():
		for pane in _panes:
			result.append({} if pane.surface.health.is_empty()
				else {"origin": [0.0, 0.0], "hp": pane.surface.health.duplicate()})
	return result


func _build(pane: Pane, state: Dictionary) -> void:
	pane.surface.build(_body, pane.material, _max_hp, pane.seed, Vector3.ZERO, state)
	if pane.shape != null:
		pane.shape.set_deferred("disabled", true)
	if pane.whole != null:
		pane.whole.hide()
		pane.whole.queue_free()
		pane.whole = null


func _show_whole(pane: Pane) -> void:
	pane.whole = MeshInstance3D.new()
	pane.whole.mesh = pane.surface.whole_mesh()
	pane.whole.material_override = pane.material
	pane.surface.add_child(pane.whole)


func _polygons(pane: Pane) -> Array[PackedVector2Array]:
	if pane.polygons.is_empty():
		pane.polygons = pane.surface.polygons_for_hit(Vector3.ZERO, pane.seed)
	return pane.polygons
