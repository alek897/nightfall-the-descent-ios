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
	_burst(root, start_pos, diff.normalized(), _puff_mesh(0.16), Color(0.75, 0.75, 0.75, 0.3), 5, 0.9, 0.5, Vector3(0, 0.5, 0), 14.0)

	_muzzle_flash(root, start_pos, diff.normalized())
	_eject_casing(root, start_pos, diff.normalized())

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
	var car: Node3D = _car_at(root, pos, n)
	if car != null:
		car.add_child(mi)
	else:
		root.add_child(mi)
	mi.global_position = pos + n * 0.008
	var up_ref: Vector3 = Vector3.UP if absf(n.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	mi.look_at(pos + n * 1.0, up_ref)
	mi.rotate_object_local(Vector3.FORWARD, randf() * TAU)

	# Выше 1.05 м от низа машины считаем стеклом: трещины и осколки
	if car != null and pos.y - car.global_position.y > 1.05:
		var crack := ImmediateMesh.new()
		crack.surface_begin(Mesh.PRIMITIVE_LINES)
		for i in 11:
			var a: float = TAU * i / 11.0 + randf() * 0.4
			var p := Vector3(cos(a), sin(a), 0.0) * randf_range(0.09, 0.24)
			var m: Vector3 = p * 0.55 + Vector3(randf() - 0.5, randf() - 0.5, 0.0) * 0.04
			for v in [Vector3.ZERO, m, m, p]:
				crack.surface_add_vertex(v)
		crack.surface_end()
		var cm := MeshInstance3D.new()
		cm.mesh = crack
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.85, 0.93, 1.0)
		cm.material_override = mat
		mi.add_child(cm)
		var shard := PrismMesh.new()
		shard.size = Vector3(0.04, 0.06, 0.004)
		_burst(root, pos, n, shard, Color(0.75, 0.9, 1.0, 0.7), 16, 0.9, 3.0, Vector3(0, -11, 0), 55.0)
		play_sfx(root, "hit_glass", pos)

	# Ограничиваем количество отверстий на стенах (36 шт) для 60 FPS на iPhone
	_hole_pool.append(mi)
	while _hole_pool.size() > MAX_BULLET_HOLES:
		var old_h: MeshInstance3D = _hole_pool.pop_front()
		if is_instance_valid(old_h):
			old_h.queue_free()

static func spawn_impact_sparks(root: Node, pos: Vector3, normal: Vector3) -> void:
	if root == null:
		return
	var n: Vector3 = normal.normalized()
	var glass: bool = false
	var q := PhysicsRayQueryParameters3D.create(pos + n * 0.05, pos - n * 0.05)
	var hit: Dictionary = root.get_viewport().find_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		var c: Node = hit["collider"] as Node
		if c != null:
			var id: String = (str(c.name) + str(c.get_parent().name)).to_lower()
			glass = c.is_in_group("glass") or id.contains("glass") or id.contains("window")
	if glass:
		var shard := PrismMesh.new()
		shard.size = Vector3(0.05, 0.07, 0.004)
		_burst(root, pos, n, shard, Color(0.75, 0.9, 1.0, 0.7), 24, 1.1, 3.5, Vector3(0, -11, 0), 60.0)
		play_sfx(root, "hit_glass", pos)
	else:
		var chip := BoxMesh.new()
		chip.size = Vector3(0.035, 0.025, 0.02)
		_burst(root, pos, n, chip, Color(0.55, 0.52, 0.48), 14, 0.8, 3.0, Vector3(0, -12, 0), 45.0)
		_burst(root, pos, n, _puff_mesh(0.3), Color(0.7, 0.66, 0.6, 0.5), 6, 0.7, 0.9, Vector3(0, 0.2, 0), 40.0)
		play_sfx(root, "hit_wall", pos)

static func _puff_mesh(size: float) -> QuadMesh:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var m := QuadMesh.new()
	m.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.particles_anim_h_frames = 1
	mat.particles_anim_v_frames = 1
	m.material = mat
	return m

static func _burst(root: Node, pos: Vector3, dir: Vector3, mesh: PrimitiveMesh, color: Color, amount: int, life: float, speed: float, grav: Vector3, spread: float) -> void:
	var mat: StandardMaterial3D = mesh.material as StandardMaterial3D
	if mat == null:
		mat = StandardMaterial3D.new()
		mesh.material = mat
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = life
	p.mesh = mesh
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = speed * 0.3
	p.initial_velocity_max = speed
	p.gravity = grav
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([color, Color(color.r, color.g, color.b, 0.0)])
	p.color_ramp = ramp
	root.add_child(p)
	p.global_position = pos
	p.emitting = true
	root.get_tree().create_timer(life + 0.2).timeout.connect(p.queue_free)

static func play_sfx(root: Node, sound: String, pos: Vector3, volume: float = 0.0) -> void:
	var a := AudioStreamPlayer3D.new()
	a.stream = load("res://assets/audio/%s.wav" % sound)
	a.volume_db = volume
	a.unit_size = 8.0
	a.pitch_scale = randf_range(0.92, 1.08)
	root.add_child(a)
	a.global_position = pos
	a.finished.connect(a.queue_free)
	a.play()

static func spawn_blood_pool(root: Node, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.45
	disc.bottom_radius = 0.45
	disc.height = 0.004
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.22, 0.0, 0.01)
	mat.roughness = 0.15
	disc.material = mat
	mi.mesh = disc
	root.add_child(mi)
	mi.global_position = pos + Vector3(0, 0.01, 0)
	mi.scale = Vector3(0.1, 1, 0.1)
	mi.create_tween().tween_property(mi, "scale", Vector3(1, 1, 0.8), 3.5).set_delay(0.6)
	root.get_tree().create_timer(40.0).timeout.connect(mi.queue_free)

static func spawn_blood_burst(root: Node, pos: Vector3, normal: Vector3) -> void:
	if root == null:
		return
	_ensure_resources()
	var n: Vector3 = normal.normalized()
	play_sfx(root, "hit_body", pos)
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

static var _slow_id: int = 0

static func slowmo(tree: SceneTree, scale: float, sec: float) -> void:
	_slow_id += 1
	var id: int = _slow_id
	Engine.time_scale = scale
	await tree.create_timer(sec, true, false, true).timeout
	if id == _slow_id:
		Engine.time_scale = 1.0

## Крики: положи файлы police_shout_1.wav, police_pain_1..3, police_death_1..3 в assets/audio
static func shout(root: Node, kind: String, pos: Vector3) -> void:
	var sound: String = "police_%s_%d" % [kind, randi_range(1, 3)]
	if not ResourceLoader.exists("res://assets/audio/%s.wav" % sound):
		sound = "police_%s_1" % kind
	if ResourceLoader.exists("res://assets/audio/%s.wav" % sound):
		play_sfx(root, sound, pos)

static func _car_at(root: Node, pos: Vector3, n: Vector3) -> Node3D:
	var q := PhysicsRayQueryParameters3D.create(pos + n * 0.05, pos - n * 0.05)
	var hit: Dictionary = root.get_viewport().find_world_3d().direct_space_state.intersect_ray(q)
	var c: Node = null
	if not hit.is_empty():
		c = hit["collider"] as Node
	while c != null:
		if c.is_in_group("vehicles"):
			return c as Node3D
		c = c.get_parent()
	return null

static func _muzzle_flash(root: Node, pos: Vector3, dir: Vector3) -> void:
	var q := _puff_mesh(randf_range(0.22, 0.34))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	g.gradient = Gradient.new()
	g.gradient.colors = PackedColorArray([Color(1.0, 0.95, 0.7, 1.0), Color(1.0, 0.45, 0.05, 0.0)])
	mat.albedo_texture = g
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = mat
	root.add_child(mi)
	mi.global_position = pos + dir * 0.08
	var tw: Tween = mi.create_tween()
	tw.tween_interval(0.045)
	tw.tween_callback(mi.queue_free)

static func _eject_casing(root: Node, muzzle: Vector3, dir: Vector3) -> void:
	var side: Vector3 = dir.cross(Vector3.UP).normalized()
	var m := CylinderMesh.new()
	m.top_radius = 0.008
	m.bottom_radius = 0.008
	m.height = 0.04
	m.radial_segments = 6
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.65, 0.25)
	mat.metallic = 0.8
	mat.roughness = 0.3
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var start: Vector3 = muzzle - dir * 0.45
	mi.global_position = start
	var end: Vector3 = start + side * randf_range(0.6, 1.0)
	end.y = start.y - 1.3
	var tw: Tween = mi.create_tween()
	tw.tween_method(func(t: float) -> void:
		mi.global_position = start.lerp(end, t) + Vector3.UP * sin(t * PI) * 0.45
		mi.rotation = Vector3(t * 14.0, t * 9.0, PI * 0.5), 0.0, 1.0, 0.5)
	tw.tween_interval(3.0)
	tw.tween_callback(mi.queue_free)
