class_name Fx
extends RefCounted
## 일회성 연출 헬퍼 (피해 숫자, 파편).

## 파편 한 개 기준 크기(m, 돌 메쉬의 가장 긴 변). 입자마다 DEBRIS_SCALE_MIN~MAX 배
const DEBRIS_SIZE := 0.12
const DEBRIS_SCALE_MIN := 0.5
const DEBRIS_SCALE_MAX := 1.6

## 돌 종류·색별 파편 재질 (돌 재질 복제 + 색 틴트). 키 "종류|색"
static var _debris_materials := {}


const MISS_TEXT := "UI_FX_MISS"  # 번역 키
const MISS_COLOR := Color(0.7, 0.72, 0.75)
const LUCK_COLOR := Color(1.0, 0.85, 0.2)
const EXECUTE_TEXT := "UI_FX_EXECUTE"  # 번역 키
const EXECUTE_COLOR := Color(1.0, 0.3, 0.25)


static func damage_number(parent: Node, pos: Vector3, amount: int, crit: bool, from_drone := false) -> void:
	var color := Color(1, 1, 1)
	if from_drone:
		color = Color(0.4, 0.9, 1.0)
	elif crit:
		color = Color(1.0, 0.35, 0.2)
	_float_text(parent, pos, ("%d!" % amount) if crit else str(amount), 40 if crit else 28, color)


## 빗맞음 표시 (피해 숫자 자리에 "빗나감!")
static func miss_text(parent: Node, pos: Vector3) -> void:
	_float_text(parent, pos, Loc.t(MISS_TEXT), 24, MISS_COLOR)


## 일격 발동 표시 (붉은 "일격!")
static func execute_text(parent: Node, pos: Vector3) -> void:
	_float_text(parent, pos, Loc.t(EXECUTE_TEXT), 36, EXECUTE_COLOR)


## 행운 발동 표시 (부서진 조각 자리에 금색 "행운! ×N")
static func luck_text(parent: Node, pos: Vector3, mult: float) -> void:
	_float_text(parent, pos, Loc.t("UI_FX_LUCK") % UiKit.signed_num(mult).trim_prefix("+"), 34, LUCK_COLOR)


static func _float_text(parent: Node, pos: Vector3, text: String, font_size: int, color: Color) -> void:
	var label := Label3D.new()
	label.text = text
	label.font = UiKit.font()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.0025
	label.font_size = font_size
	label.outline_size = 4
	label.outline_modulate = Color(0, 0, 0, 0.8)
	label.shaded = false
	label.modulate = color
	parent.add_child(label)
	label.global_position = pos + Vector3(randf_range(-0.2, 0.2), 0.2, randf_range(-0.2, 0.2))
	var tw := label.create_tween()
	tw.set_parallel(true)
	tw.tween_property(label, "global_position", label.global_position + Vector3(0, 0.8, 0), 0.6)
	tw.tween_property(label, "modulate:a", 0.0, 0.6).set_delay(0.2)
	tw.chain().tween_callback(label.queue_free)


## 충격파 연출: 반투명 구가 반지름까지 커지며 사라진다
static func shockwave(parent: Node, pos: Vector3, radius: float) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1.0, 0.8, 0.35, 0.35)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos
	mi.scale = Vector3.ONE * 0.1
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * radius, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.45)
	tw.chain().tween_callback(mi.queue_free)


## 약점 연쇄: from → to 로 잠깐 번쩍이는 노란 선
static func chain_bolt(parent: Node, from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	if length < 0.01:
		return
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.04, 0.04, length)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.92, 0.3, 0.9)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var mid := (from + to) * 0.5
	var up := Vector3.UP if absf((to - from).normalized().dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	mi.global_transform = Transform3D(Basis.IDENTITY, mid).looking_at(to, up)
	var tw := mi.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.25)
	tw.tween_callback(mi.queue_free)


## 조각이 깨질 때 튀는 파편. 골재 돌 메쉬 3종(PickupMeshes)을 입자마다 무작위로 고르고, 돌 텍스처에 color 를 곱한다.
## 입자 장치 하나는 메쉬 하나만 쓰므로 amount 를 돌 종류별로 나눠 종류마다 CPUParticles3D 하나를 만든다.
static func debris(parent: Node, pos: Vector3, color: Color, amount := 14) -> void:
	var counts := PackedInt32Array()
	counts.resize(PickupMeshes.STONE_COUNT)
	for i in amount:
		counts[randi() % PickupMeshes.STONE_COUNT] += 1
	for kind in PickupMeshes.STONE_COUNT:
		if counts[kind] > 0:
			_debris_emitter(parent, pos, kind, color, counts[kind])


static func _debris_emitter(parent: Node, pos: Vector3, kind: int, color: Color,
		amount: int) -> void:
	var mesh := PickupMeshes.mesh(kind)
	var size := DEBRIS_SIZE / mesh.get_aabb().get_longest_axis_size()
	var p := CPUParticles3D.new()
	p.mesh = mesh
	p.one_shot = true
	p.emitting = false
	p.amount = amount
	p.lifetime = 0.9
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0, -14, 0)
	p.scale_amount_min = DEBRIS_SCALE_MIN * size
	p.scale_amount_max = DEBRIS_SCALE_MAX * size
	p.particle_flag_rotate_y = true   # 세로축 무작위 방향
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.5, 0.3, 0.5)
	p.material_override = _debris_material(kind, mesh, color)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # 작은 대량 개체 (AGENTS.md §5)
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)


## Toss a thin glass cell into a short, freely falling spin.
static func falling_glass(parent: Node, shard: MeshInstance3D) -> void:
	shard.reparent(parent)
	shard.show()
	shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pivot := shard.get_aabb().get_center()
	var origin := shard.to_global(pivot)
	var drift := Vector3(randf_range(-0.35, 0.35), 0.0, randf_range(-0.35, 0.35))
	var start_rotation := shard.rotation
	var spin := Vector3(randf_range(-3.5, 3.5), randf_range(-2.5, 2.5), randf_range(-3.0, 3.0))
	var fall := shard.create_tween()
	fall.tween_method(func(t: float) -> void:
		shard.rotation = start_rotation + spin * t
		shard.global_position = origin + drift * t + Vector3.DOWN * (2.9 * t * t) \
			- shard.global_basis * pivot
	, 0.0, 1.0, 0.68)
	fall.tween_callback(shard.queue_free)


static func _debris_material(kind: int, mesh: Mesh, color: Color) -> Material:
	var key := "%d|%s" % [kind, color.to_html()]
	if not _debris_materials.has(key):
		var source := mesh.surface_get_material(0) as BaseMaterial3D
		var mat: BaseMaterial3D = source.duplicate() if source != null else StandardMaterial3D.new()
		mat.albedo_color = color
		_debris_materials[key] = mat
	return _debris_materials[key]
