extends GutTest

const SURFACE := preload("res://assets/shader/interior_surface.gdshader")


func test_samples_wall_finish_and_ceiling_underside() -> void:
	var material := ShaderMaterial.new()
	material.shader = SURFACE
	material.set_shader_parameter("side_albedo", _texture(Color.DIM_GRAY))
	material.set_shader_parameter("face_albedo", _texture(Color.WHEAT))
	material.set_shader_parameter("bottom_albedo", _texture(Color.LIGHT_SLATE_GRAY))
	material.set_shader_parameter("face_enabled", true)
	material.set_shader_parameter("face_dir", Vector3.BACK)
	material.set_shader_parameter("top_bottom_enabled", true)
	var sampler := DebrisSurfaceColor.new()
	assert_true(sampler.sample(material, Vector3.ZERO, Vector3.BACK, Color.BLACK)
		.is_equal_approx(Color.WHEAT))
	assert_true(sampler.sample(material, Vector3.ZERO, Vector3.FORWARD, Color.BLACK)
		.is_equal_approx(Color.DIM_GRAY))
	assert_true(sampler.sample(material, Vector3.ZERO, Vector3.DOWN, Color.BLACK)
		.is_equal_approx(Color.LIGHT_SLATE_GRAY))


func _texture(color: Color) -> ImageTexture:
	var image := Image.create_empty(4, 4, false, Image.FORMAT_RGBAF)
	image.fill(color)
	return ImageTexture.create_from_image(image)
