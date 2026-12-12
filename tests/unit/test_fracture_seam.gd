extends GutTest


func test_exposed_edge_tracks_only_the_coplanar_overlap() -> void:
	var wall := AABB(Vector3.ZERO, Vector3(2.0, 2.0, 0.1))
	var upper_neighbor := AABB(Vector3(2.0, 1.0, 0.0), Vector3(1.0, 1.0, 0.1))
	assert_eq(FractureSeam.exposed_edge(wall, upper_neighbor, Vector3.AXIS_Z),
		Vector4(0, 1, 0, 1))
	upper_neighbor.position.z += 0.1
	assert_eq(FractureSeam.exposed_edge(wall, upper_neighbor, Vector3.AXIS_Z), Vector4.ZERO)
	var ceiling := AABB(Vector3.ZERO, Vector3(2.0, 0.1, 2.0))
	var tile := AABB(Vector3(0.0, 0.0, -2.0), ceiling.size)
	assert_eq(FractureSeam.exposed_edge(ceiling, tile, Vector3.AXIS_Y), Vector4(0, -1, -1, 1))


func test_outline_preserves_corners_and_cuts_only_exposed_edges() -> void:
	var edges: Array[Vector4] = [Vector4(0, 1, 0, 1), Vector4(1, 1, -1, 1)]
	var outline := FractureSeam.outline(Vector2.ONE, edges, 123)
	assert_eq(outline, FractureSeam.outline(Vector2.ONE, edges, 123))
	assert_true(outline.has(Vector2.ONE))
	assert_true(outline.has(-Vector2.ONE))
	assert_true(Geometry2D.is_point_in_polygon(Vector2(0.999, -0.5), outline))
	assert_false(Geometry2D.triangulate_polygon(outline).is_empty())
	assert_true(VoronoiCells.area(outline) < 4.0)
	assert_true(VoronoiCells.area(outline) > 3.8)


func test_exposing_an_edge_updates_mesh_without_changing_cells() -> void:
	var body := StaticBody3D.new()
	add_child_autofree(body)
	var surface := FractureSurface.new()
	body.add_child(surface)
	var size := Vector3(2.0, 2.0, 0.1)
	surface.setup(size, Vector3.BACK, 16)
	surface.build(body, StandardMaterial3D.new(), 20, 42, Vector3.ZERO, {})
	var original := surface.polygons_for_hit(Vector3.ZERO, 42).duplicate()
	var bounds := AABB(-size * 0.5, size)
	assert_true(surface.expose_neighbor(bounds, AABB(bounds.position + Vector3(2, 0, 0),
		size), 42))
	assert_eq(surface.polygons_for_hit(Vector3.ZERO, 42), original)
	assert_eq(surface.health.size(), 16)
	assert_gt(surface.exposed_mesh().surface_get_array_len(0), 36)
