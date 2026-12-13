class_name DebrisSurfaceColor
extends RefCounted
## Samples a small cached copy of the source albedo for falling concrete grit.

const SAMPLE_SIZE := 64
const EXPOSED_ALBEDOS: Array[Texture2D] = [
	preload("res://assets/textures/interior/T_BareWall_BC.png"),
	preload("res://assets/textures/interior/T_BareSoffit_BC.png"),
	preload("res://assets/textures/interior/T_ExposedConcrete_BC.png"),
	preload("res://assets/textures/interior/T_BareScreed_BC.png"),
]
var _images: Dictionary[Texture2D, Image] = {}


## Check the struck face, including materials with different finishes on either side.
static func is_exposed_concrete(source: Material, normal: Vector3) -> bool:
	var material := source as ShaderMaterial
	if material == null:
		return false
	var texture := material.get_shader_parameter(_surface_kind(material, normal) + "_albedo") as Texture2D
	return EXPOSED_ALBEDOS.has(texture)


## Match the hit face's world projection and finish in interior_surface.gdshader.
func sample(source: Material, point: Vector3, normal: Vector3, fallback: Color) -> Color:
	if source is BaseMaterial3D:
		return (source as BaseMaterial3D).albedo_color
	var material := source as ShaderMaterial
	if material == null:
		return fallback
	var axis := normal.abs().max_axis_index()
	var offset := _number(material, "floor_offset", 0.0)
	var kind := _surface_kind(material, normal)
	var projected := Vector2(point.x * signf(normal.z), point.y - offset)
	match axis:
		Vector3.AXIS_X:
			projected.x = -point.z * signf(normal.x)
		Vector3.AXIS_Y:
			projected = Vector2(point.x, -point.z * signf(normal.y))
	var has_face: bool = material.get_shader_parameter("face_enabled") == true
	var texture := material.get_shader_parameter(kind + "_albedo") as Texture2D
	var image := _image(texture)
	if image == null:
		return fallback
	var tile_value: Variant = material.get_shader_parameter(kind + "_tile")
	var tile: Vector2 = tile_value if tile_value is Vector2 else Vector2.ONE
	var uv := Vector2(projected.x, -projected.y) / tile
	var pixel := Vector2i(Vector2(fposmod(uv.x, 1.0), fposmod(uv.y, 1.0)) * Vector2(image.get_size()))
	var albedo := image.get_pixelv(pixel)
	var tint := _color(material, kind + "_tint", Color.WHITE)
	var trim_kind := "face" if has_face and material.get_shader_parameter("trim_on_face") != false else "side"
	if axis != Vector3.AXIS_Y and kind == trim_kind:
		var height := fposmod(point.y - offset, _number(material, "floor_height", 3.075))
		if height < _number(material, "baseboard_height", 0.0):
			var baseboard := _color(material, "baseboard_color", Color(0.14, 0.13, 0.12))
			return Color(baseboard.r, baseboard.g, baseboard.b) * (0.85 + 0.3 * albedo.r)
		if material.get_shader_parameter("dado_enabled") == true:
			var dado := _number(material, "dado_height", 1.1)
			var line := _number(material, "dado_line_width", 0.035)
			if absf(height - dado) < line * 0.5:
				tint = _color(material, "dado_line_color", Color(0.3, 0.33, 0.36))
			elif height < dado:
				tint = _color(material, "dado_tint", Color(0.62, 0.64, 0.65))
	var color := albedo.lerp(albedo * tint, albedo.a)
	return Color(color.r, color.g, color.b)


static func _surface_kind(material: ShaderMaterial, normal: Vector3) -> String:
	var face_dir: Variant = material.get_shader_parameter("face_dir")
	if material.get_shader_parameter("face_enabled") == true and face_dir is Vector3 \
			and normal.dot(face_dir) > 0.5:
		return "face"
	if normal.abs().max_axis_index() == Vector3.AXIS_Y \
			and material.get_shader_parameter("top_bottom_enabled") == true:
		return "top" if normal.y > 0.0 else "bottom"
	return "side"


func _image(texture: Texture2D) -> Image:
	if texture == null:
		return null
	if not _images.has(texture):
		var image := texture.get_image()
		if image != null and not image.is_empty():
			if image.is_compressed() and image.decompress() != OK:
				image = null
			if image != null:
				image.resize(SAMPLE_SIZE, SAMPLE_SIZE, Image.INTERPOLATE_LANCZOS)
		else:
			image = null
		_images[texture] = image
	return _images[texture]


static func _number(material: ShaderMaterial, key: String, fallback: float) -> float:
	var value: Variant = material.get_shader_parameter(key)
	return float(value) if value != null else fallback


static func _color(material: ShaderMaterial, key: String, fallback: Color) -> Color:
	var value: Variant = material.get_shader_parameter(key)
	return value if value is Color else fallback
