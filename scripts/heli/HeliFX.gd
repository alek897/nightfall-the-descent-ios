class_name HeliFX
extends Object
## Огонь, дым, осколки металла и трассеры.

static func _puff(add: bool) -> QuadMesh:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if add else BaseMaterial3D.BLEND_MODE_MIX
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = tex
	var q := QuadMesh.new()
	q.material = m
	return q

static func _emit(parent: Node, at: Vector3, colors: Array, amount: int, life: float, size: float, speed: float, spread: float, rise: float, add: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = _puff(add)
	p.position = at
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = size * 0.5
	p.direction = Vector3.UP
	p.spread = spread
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0.3, rise, 0)
	p.damping_min = 1.0
	p.damping_max = 3.0
	p.scale_amount_min = size * 0.6
	p.scale_amount_max = size * 1.4
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	ramp.colors = PackedColorArray(colors)
	p.color_ramp = ramp
	parent.add_child(p)
	return p

static func smoke(parent: Node, at: Vector3) -> CPUParticles3D:
	return _emit(parent, at, [Color(0.1, 0.1, 0.1, 0.7), Color(0.18, 0.18, 0.18, 0.45), Color(0.3, 0.3, 0.3, 0)], 40, 3.0, 1.4, 2.5, 20.0, 1.5, false)

static func _fire(parent: Node, at: Vector3, amount: int, life: float, size: float, speed: float, spread: float) -> CPUParticles3D:
	return _emit(parent, at, [Color(1, 0.85, 0.45, 0.9), Color(1, 0.32, 0.03, 0.65), Color(0.25, 0.03, 0, 0)], amount, life, size, speed, spread, 2.5, true)

static func explode(world: Node, at: Vector3, loose: Array[Node3D], burnt: Material) -> void:
	var root := Node3D.new()
	world.add_child(root)
	root.global_position = at
	for d in [[90, 1.1, 2.8, 16.0], [50, 1.7, 4.0, 7.0]]:
		var b := _fire(root, Vector3.ZERO, d[0], d[1], d[2], d[3], 180.0)
		b.one_shot = true
		b.explosiveness = 0.95
	var sparks := _fire(root, Vector3.ZERO, 120, 1.6, 0.18, 30.0, 180.0)
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.gravity = Vector3(0, -16, 0)
	var burn := _fire(root, Vector3(0, -0.8, 0), 70, 0.9, 1.3, 3.0, 25.0)
	var sm := smoke(root, Vector3(0, 0.5, 0))
	sm.scale_amount_max = 4.0
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.5, 0.15)
	light.omni_range = 30.0
	light.light_energy = 18.0
	root.add_child(light)
	root.create_tween().tween_property(light, "light_energy", 3.0, 1.2)
	AudioManager.play_at("heli_explosion", at, 10.0)
	AudioManager.play_at("heli_metal", at, 8.0)
	AudioManager.play_at("glass_shatter", at, 6.0)
	var loop := AudioStreamPlayer3D.new()
	loop.stream = AudioManager.make_loop("heli_fire")
	loop.max_distance = 60.0
	loop.unit_size = 8.0
	root.add_child(loop)
	loop.play()
	var pieces: Array = []
	for n in loose:
		var body := _body(root, n.global_position)
		n.reparent(body, true)
		pieces.append(body)
	for i in 22:
		var body := _body(root, at + Vector3(randf_range(-1, 1), randf_range(-0.5, 1), randf_range(-2, 2)))
		var box := BoxMesh.new()
		box.size = Vector3(randf_range(0.1, 0.8), randf_range(0.03, 0.1), randf_range(0.1, 0.6))
		box.material = burnt
		var mi := MeshInstance3D.new()
		mi.mesh = box
		body.add_child(mi)
		pieces.append(body)
		if i % 6 == 0:
			_fire(body, Vector3.ZERO, 16, 0.5, 0.45, 1.0, 30.0)
	for b: RigidBody3D in pieces:
		b.linear_velocity = Vector3(randf_range(-9, 9), randf_range(5, 14), randf_range(-9, 9))
		b.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
	var tree := world.get_tree()
	tree.create_timer(1.3).timeout.connect(func(): AudioManager.play_at("heli_metal", at, 4.0, 0.8))
	tree.create_timer(30.0).timeout.connect(func():
		burn.emitting = false
		sm.emitting = false
		loop.stop())
	tree.create_timer(36.0).timeout.connect(root.queue_free)

static func _body(root: Node3D, at: Vector3) -> RigidBody3D:
	var b := RigidBody3D.new()
	b.collision_layer = 0
	b.collision_mask = 1
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = Vector3(0.5, 0.2, 0.5)
	c.shape = s
	b.add_child(c)
	root.add_child(b)
	b.global_position = at
	return b

static func tracer(world: Node, from: Vector3, to: Vector3) -> void:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.85, 0.4)
	var box := BoxMesh.new()
	box.size = Vector3(0.03, 0.03, 2.0)
	box.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = box
	world.add_child(mi)
	mi.global_position = from
	mi.look_at(to)
	var tw := mi.create_tween()
	tw.tween_property(mi, "global_position", to, 0.08)
	tw.tween_callback(mi.queue_free)
