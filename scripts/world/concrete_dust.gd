class_name ConcreteDust
extends GPUParticles3D
## Soft, short-lived airborne dust at concrete impact points.

const MOTION := preload("res://assets/shader/concrete_dust_motion.gdshader")
const APPEARANCE := preload("res://assets/shader/concrete_dust.gdshader")
const EMIT_FLAGS := EMIT_FLAG_POSITION | EMIT_FLAG_VELOCITY | EMIT_FLAG_COLOR | EMIT_FLAG_CUSTOM
const MAX_PUFFS_PER_HIT := 11
const SAND_COLOR := Color(0.81, 0.72, 0.57)
const CONCRETE_COLOR := Color(0.53, 0.52, 0.50)

var _rng := RandomNumberGenerator.new()


## Configure the shared particle emitter and its soft billboard mesh.
func setup(bounds: AABB) -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	emitting = false
	amount = 512
	lifetime = 1.05
	local_coords = false
	draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visibility_aabb = bounds.grow(2.0)
	var motion := ShaderMaterial.new()
	motion.shader = MOTION
	process_material = motion
	var surface := ShaderMaterial.new()
	surface.shader = APPEARANCE
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = surface
	draw_pass_1 = quad


## Clear dust and update culling when the working floor changes.
func begin_floor(bounds: AABB) -> void:
	visibility_aabb = bounds.grow(2.0)
	restart()
	emitting = false


## Scale dust by actual cell damage and the share granted to this impact.
static func puffs_for_damage(hp_lost: int, granted_grains: int) -> int:
	if hp_lost <= 0:
		return 0
	return mini(mini(2 + ceili(float(hp_lost) / 3.0), MAX_PUFFS_PER_HIT),
		ceili(float(granted_grains) / 3.0))


## Push dust away from the struck face and scatter it across the tangent plane.
func scatter(point: Vector3, normal: Vector3, tangent: Vector3, count: int,
		is_exposed: bool) -> void:
	var bitangent := normal.cross(tangent)
	var drift := tangent * _rng.randf_range(-0.48, 0.48)
	var color := (CONCRETE_COLOR if is_exposed else SAND_COLOR).srgb_to_linear()
	for i in count:
		var spread := tangent * _rng.randf_range(-1.0, 1.0) \
			+ bitangent * _rng.randf_range(-1.0, 1.0)
		var origin := point + normal * _rng.randf_range(0.075, 0.14) + spread * 0.047
		var velocity := normal * _rng.randf_range(0.58, 1.28) \
			+ spread * _rng.randf_range(0.25, 0.7) + drift + Vector3.UP * 0.17
		var shade := _rng.randf_range(0.82, 1.04)
		var tint := color * shade
		tint.a = 0.0
		var custom := Color(-_rng.randf_range(0.0, 0.10), _rng.randf_range(0.53, 0.91),
			_rng.randf_range(0.18, 0.36), _rng.randf() * TAU)
		emit_particle(Transform3D(Basis.IDENTITY, origin), velocity, tint, custom, EMIT_FLAGS)
