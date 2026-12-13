class_name ConcreteGrit
extends GPUParticles3D
## Short-lived concrete grains that share one emitter for the working floor.

const MOTION := preload("res://assets/shader/concrete_grit.gdshader")
const MAX_GRAINS_PER_CELL := 96
const CRITICAL_GRAIN_BONUS := 24
const GRAINS_PER_TICK := 192
const MIN_GRAINS_PER_SPILL := 4
const MAX_SPILLS_PER_TICK := floori(float(GRAINS_PER_TICK) / MIN_GRAINS_PER_SPILL)
const CAPACITY := 768
const MIN_GRAIN_SIZE := 0.006
const MAX_GRAIN_SIZE := 0.019
const EMIT_FLAGS := (EMIT_FLAG_POSITION | EMIT_FLAG_ROTATION_SCALE | EMIT_FLAG_VELOCITY
	| EMIT_FLAG_COLOR | EMIT_FLAG_CUSTOM)
## Start radius in meters, lateral speed in meters/s, and delay span in seconds.
const PATTERNS: Array[Vector3] = [
	Vector3(0.030, 0.08, 0.23),  # Narrow stream.
	Vector3(0.070, 0.65, 0.10),  # Wide fan.
	Vector3(0.055, 0.24, 0.07),  # Two successive pours.
]
const TWO_POUR_PATTERN := 2
const SECOND_POUR_DELAY := 0.20

var _colors := DebrisSurfaceColor.new()
var _rng := RandomNumberGenerator.new()
var _dust: ConcreteDust
class Spill:
	var point: Vector3
	var normal: Vector3
	var ground_y: float
	var material: Material
	var fallback: Color
	var count: int
	var hp_lost: int

var _pending: Array[Spill] = []


## Configure the small opaque mesh shared by all grains.
func setup(bounds: AABB) -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	set_physics_process(false)
	emitting = false
	amount = CAPACITY
	lifetime = 1.4
	local_coords = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visibility_aabb = bounds.grow(1.0)
	var motion := ShaderMaterial.new()
	motion.shader = MOTION
	process_material = motion

	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 1.0
	var grain := PrismMesh.new()
	grain.material = material
	grain.size = Vector3(0.88, 0.70, 1.0)
	draw_pass_1 = grain
	_dust = ConcreteDust.new()
	_dust.setup(bounds)
	add_child(_dust)


## Move the culling box with the working floor and clear grains from the previous floor.
func begin_floor(bounds: AABB) -> void:
	_pending.clear()
	set_physics_process(false)
	visibility_aabb = bounds.grow(1.0)
	restart()
	emitting = false
	_dust.begin_floor(bounds)


## Scale the requested grain count by the actual HP removed from a cell.
static func grains_for_damage(hp_lost: int, crit := false) -> int:
	if hp_lost <= 0:
		return 0
	var count := mini(15 + 3 * hp_lost, MAX_GRAINS_PER_CELL)
	return count + (CRITICAL_GRAIN_BONUS if crit else 0)


## Queue a spill so simultaneous damage can share the available grains.
func spill(point: Vector3, normal: Vector3, ground_y: float, material: Material,
		fallback: Color, hp_lost: int, crit: bool) -> void:
	if hp_lost <= 0 or DisplayServer.get_name() == "headless":
		return
	var request := Spill.new()
	request.point = point
	request.normal = normal
	request.ground_y = ground_y
	request.material = material
	request.fallback = fallback
	request.count = grains_for_damage(hp_lost, crit)
	request.hp_lost = hp_lost
	_pending.append(request)
	set_physics_process(true)


## Share the grain budget among requests from grains_for_damage() for positive damage.
## A shorter result leaves the remaining requests for the next physics tick.
static func batch_counts(requested: Array[int]) -> Array[int]:
	var size := _batch_size(requested.size())
	var counts: Array[int] = []
	var extra_requested := 0
	for i in size:
		extra_requested += requested[i] - MIN_GRAINS_PER_SPILL
	var extra_budget := GRAINS_PER_TICK - size * MIN_GRAINS_PER_SPILL
	for i in size:
		var extra := requested[i] - MIN_GRAINS_PER_SPILL
		var granted := extra
		if extra_requested > extra_budget:
			granted = floori(float(extra) * extra_budget / extra_requested)
		counts.append(MIN_GRAINS_PER_SPILL + granted)
		extra_budget -= granted
		extra_requested -= extra
	return counts


static func _batch_size(pending_count: int) -> int:
	var ticks := maxi(1, ceili(float(pending_count) / MAX_SPILLS_PER_TICK))
	return ceili(float(pending_count) / ticks)


func _physics_process(_delta: float) -> void:
	var requested: Array[int] = []
	for i in _batch_size(_pending.size()):
		requested.append(_pending[i].count)
	var counts := batch_counts(requested)
	for i in counts.size():
		_emit_spill(_pending[i], counts[i])
	_pending = _pending.slice(counts.size())
	set_physics_process(not _pending.is_empty())


func _emit_spill(request: Spill, count: int) -> void:
	var point := request.point
	var normal := request.normal
	var ground_y := request.ground_y
	var color := _colors.sample(request.material, point, normal, request.fallback)
	var is_exposed := DebrisSurfaceColor.is_exposed_concrete(request.material, normal)
	var darkest_shade := 0.55
	if is_exposed:
		# Dark texels retain their hue without turning the tiny falling grains black.
		color = Color(maxf(0.43, color.r), maxf(0.43, color.g), maxf(0.43, color.b))
		darkest_shade = 0.86
	var pattern_index := _rng.randi_range(0, PATTERNS.size() - 1)
	var pattern := PATTERNS[pattern_index]
	var tangent := Vector3.UP.cross(normal).normalized() if absf(normal.y) < 0.5 else Vector3.RIGHT
	var bitangent := normal.cross(tangent)
	_dust.scatter(point, normal, tangent, ConcreteDust.puffs_for_damage(request.hp_lost, count),
		is_exposed)
	for i in count:
		var side := _rng.randf_range(-1.0, 1.0)
		var spread := tangent * side + bitangent * _rng.randf_range(-0.45, 0.45)
		var origin := point + spread * pattern.x + normal * _rng.randf_range(0.075, 0.13)
		origin.y = maxf(ground_y + 0.024, origin.y)
		var velocity := Vector3(spread.x * pattern.y, _rng.randf_range(-0.68, -0.08),
			spread.z * pattern.y)
		velocity += normal * _rng.randf_range(0.08, 0.28)
		var tint := color * _rng.randf_range(darkest_shade, 1.08)
		tint.a = 1.0
		var delay := _rng.randf_range(0.0, 0.035 if i % 4 == 0 else pattern.z)
		if pattern_index == TWO_POUR_PATTERN and i % 2 == 1:
			delay += SECOND_POUR_DELAY
		var grain_size := lerpf(MIN_GRAIN_SIZE, MAX_GRAIN_SIZE, pow(_rng.randf(), 1.6))
		var custom := Color(-delay, ground_y, grain_size, 0.0)
		var rotation := Basis.from_euler(Vector3(_rng.randf() * TAU, _rng.randf() * TAU, 0.0))
		emit_particle(Transform3D(rotation, origin), velocity, tint, custom, EMIT_FLAGS)
