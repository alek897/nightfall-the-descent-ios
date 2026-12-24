extends Node

## Лёгкие мобильные VFX стрельбы в стиле GTA 6:
## трассеры из дула, отверстия от пуль на стенах, искры/пыль и брызги крови.
const MAX_BULLET_HOLES: int = 36

static var _hole_pool: Array[MeshInstance3D] = []
static var _hole_mesh: QuadMesh = null
static var _hole_mat: StandardMaterial3D = null
static var _tracer_mat: StandardMaterial3D = null
static var _spark_mat: StandardMaterial3D = null
static var _blood_mat: StandardMaterial3D = null
static var _smoke_mat: StandardMaterial3D = null

static func _ensure_resources() -> void:
	if _hole_mesh == null:
		_hole_mesh = QuadMesh.new()
		_hole_mesh.size = Vector2(0.055, 0.055)
	if _hole_mat == null:
		_hole_mat = StandardMaterial3D.new()
		_hole_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_hole_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_hole_mat.albedo_color = Color(0.06, 0.05, 0.05, 0.90)
		_hole_mat.no_depth_test = false
		_hole_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		# Создаём круглую текстуру отверстия от пули
		var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
		for y in 32:
			for x in 32:
				var dx: float = (float(x) - 15.5) / 15.5
				var dy: float = (float(y) - 15.5) / 15.5
				var d: float = sqrt(dx * dx + dy * dy)
				if d < 0.36:
					img.set_pixel(x, y, Color(0.02, 0.02, 0.02, 0.98))
				elif d < 0.72:
					var t: float = (d - 0.36) / 0.36
					img.set_pixel(x, y, Color(0.14, 0.12, 0.10, (1.0 - t) * 0.75))
				else:
					img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
		_hole_mat.albedo_texture = ImageTexture.create_from_image(img)
	if _tracer_mat == null:
		_tracer_mat = StandardMaterial3D.new()
		_tracer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_tracer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_tracer_mat.albedo_color = Color(1.0, 0.86, 0.42, 0.92)
		_tracer_mat.emission_enabled = true
		_tracer_mat.emission = Color(1.0, 0.72, 0.25, 1.0)
		_tracer_mat.emission_energy_multiplier = 3.2
	if _spark_mat == null:
		_spark_mat = StandardMaterial3D.new()
		_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_spark_mat.albedo_color = Color(1.0, 0.76, 0.28, 0.95)
	if _blood_mat == null:
		_blood_mat = StandardMaterial3D.new()
		_blood_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_blood_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_blood_mat.albedo_color = Color(0.76, 0.04, 0.06, 0.94)
	if _smoke_mat == null:
		_smoke_mat = StandardMaterial3D.new()
		_smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_smoke_mat.albedo_color = Color(0.72, 0.72, 0.75, 0.42)

static func spawn_tracer(root: Node, start_pos: Vector3, end_pos: Vector3) -> void:
	if root == null:
		return
	_ensure_resources()
	var diff: Vector3 = end_pos - start_pos
	var dist: float = diff.length()
	if dist < 0.10:
		return

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.014, 0.014, minf(dist, 14.0))
	mi.mesh = bm
	mi.material_override = _tracer_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

	var mid: Vector3 = (start_pos + end_pos) * 0.5
	mi.global_position = mid
	var up_ref: Vector3 = Vector3.UP if absf(diff.normalized().dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	mi.look_at(end_pos, up_ref)

	var tw: Tween = root.create_tween()
	tw.tween_property(mi, "scale", Vector3(0.25, 0.25, 0.15), 0.075)
	tw.tween_callback(mi.queue_free)

static func spawn_bullet_hole(root: Node, pos: Vector3, normal: Vector3) -> void:
	if root == null:
		return
	_ensure_resources()
	var n: Vector3 = normal.normalized()
	if n.length_squared() < 0.1:
		n = Vector3.UP

	var mi := MeshInstance3D.new()
	mi.mesh = _hole_mesh
	mi.material_override = _hole_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.global_position = pos + n * 0.008
	var up_ref: Vector3 = Vector3.UP if absf(n.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	mi.look_at(pos + n * 1.0, up_ref)
	mi.rotate_object_local(Vector3.FORWARD, randf() * TAU)

	# Ограничиваем количество отверстий на стенах (36 шт) для 60 FPS на iPhone
	_hole_pool.append(mi)
	while _hole_pool.size() > MAX_BULLET_HOLES:
		var old_h: MeshInstance3D = _hole_pool.pop_front()
		if is_instance_valid(old_h):
			old_h.queue_free()

static func spawn_impact_sparks(root: Node, pos: Vector3, normal: Vector3) -> void:
	if root == null:
		return
	_ensure_resources()
	var n: Vector3 = normal.normalized()
	# Искры и пыль от попадания в стену / мебель
	for i in 7:
		var p := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var is_smoke: bool = (i >= 4)
		bm.size = Vector3.ONE * (0.045 if is_smoke else 0.022)
		p.mesh = bm
		p.material_override = _smoke_mat if is_smoke else _spark_mat
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(p)
		p.global_position = pos + n * 0.02

		var spread := Vector3(randf_range(-1.0, 1.0), randf_range(-0.3, 1.0), randf_range(-1.0, 1.0)).normalized()
		var dir: Vector3 = (n * 1.2 + spread).normalized()
		var dist: float = randf_range(0.18, 0.45) if is_smoke else randf_range(0.28, 0.72)
		var dur: float = randf_range(0.22, 0.36) if is_smoke else randf_range(0.10, 0.18)

		var tw: Tween = root.create_tween()
		tw.set_parallel(true)
		tw.tween_property(p, "global_position", pos + dir * dist, dur)
		tw.tween_property(p, "scale", Vector3.ONE * (1.8 if is_smoke else 0.1), dur)
		tw.chain().tween_callback(p.queue_free)

static func spawn_blood_burst(root: Node, pos: Vector3, normal: Vector3) -> void:
	if root == null:
		return
	_ensure_resources()
	var n: Vector3 = normal.normalized()
	for i in 10:
		var drop := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = randf_range(0.018, 0.036)
		sm.height = sm.radius * 2.0
		sm.radial_segments = 6
		sm.rings = 4
		drop.mesh = sm
		drop.material_override = _blood_mat
		drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(drop)
		drop.global_position = pos

		var spread := Vector3(randf_range(-0.9, 0.9), randf_range(-0.2, 0.9), randf_range(-0.9, 0.9))
		var target_pos: Vector3 = pos + (n * 0.55 + spread).normalized() * randf_range(0.22, 0.65) + Vector3.DOWN * 0.18
		var dur: float = randf_range(0.16, 0.32)

		var tw: Tween = root.create_tween()
		tw.set_parallel(true)
		tw.tween_property(drop, "global_position", target_pos, dur)
		tw.tween_property(drop, "scale", Vector3.ONE * 0.15, dur)
		tw.chain().tween_callback(drop.queue_free)
