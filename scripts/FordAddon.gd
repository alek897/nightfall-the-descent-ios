extends Node
var car: Node3D
var lamps = []
var t = 0.0

func _process(d):
	var s = get_tree().current_scene
	if s == null or not ("wanted_stars" in s) or not ("player" in s) or not is_instance_valid(s.player):
		return
	if s.wanted_stars < 3:
		if is_instance_valid(car):
			car.queue_free()
		return
	if not is_instance_valid(car):
		_spawn(s, s.player)
		return
	t += d
	var on = fmod(t, 0.5) < 0.25
	lamps[0].visible = on
	lamps[1].visible = not on
	var to = s.player.global_position - car.global_position
	to.y = 0
	if to.length() > 9.0:
		car.global_position += to.normalized() * 14.0 * d
		car.rotation.y = lerp_angle(car.rotation.y, atan2(to.x, to.z), 3.0 * d)

func _spawn(s, p):
	var doc = GLTFDocument.new()
	var st = GLTFState.new()
	if doc.append_from_file("res://addon/ford.glb", st) != OK:
		return
	var model = doc.generate_scene(st)
	car = Node3D.new()
	s.add_child(car)
	car.add_child(model)
	var box = AABB()
	var first = true
	var meshes = model.find_children("*", "MeshInstance3D", true, false)
	for m in meshes:
		var b = car.global_transform.affine_inverse() * m.global_transform * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var k = 5.0 / max(box.size.x, box.size.z)
	var turn = PI / 2 if box.size.x > box.size.z else 0.0
	var c = box.get_center()
	var basis = Basis(Vector3.UP, turn).scaled(Vector3.ONE * k)
	model.transform = Transform3D(basis, -(basis * Vector3(c.x, box.position.y, c.z))) * model.transform
	var back = p.global_transform.basis.z
	var cam = get_viewport().get_camera_3d()
	if cam:
		back = cam.global_transform.basis.z
	back.y = 0
	car.global_position = p.global_position + back.normalized() * 45.0
	var sh = Shader.new()
	sh.code = "shader_type spatial; uniform float base; varying float h; void vertex(){h=(MODEL_MATRIX*vec4(VERTEX,1.0)).y-base;} void fragment(){ALBEDO=(h>0.85&&h<1.08)?vec3(0.01,0.07,0.45):vec3(0.85); ROUGHNESS=0.3; METALLIC=0.2;}"
	var paint = ShaderMaterial.new()
	paint.shader = sh
	paint.set_shader_parameter("base", car.global_position.y)
	for m in meshes:
		for i in m.mesh.get_surface_count():
			var mat = m.mesh.surface_get_material(i)
			if mat and mat.resource_name == "Car_Paint":
				m.set_surface_override_material(i, paint)
	for side in [-1, 1]:
		var l = Label3D.new()
		l.text = "ПОЛИЦИЯ"
		l.font_size = 64
		l.pixel_size = 0.004
		l.modulate = Color(0.02, 0.08, 0.5)
		l.outline_size = 0
		car.add_child(l)
		l.position = Vector3(side * box.size[2 if turn > 0 else 0] * k * 0.505, 1.25, 0)
		l.rotation.y = side * PI / 2
	lamps.clear()
	for side in [-1, 1]:
		var o = OmniLight3D.new()
		o.light_color = Color.RED if side < 0 else Color.BLUE
		o.light_energy = 6.0
		o.omni_range = 9.0
		car.add_child(o)
		o.position = Vector3(side * 0.5, box.size.y * k + 0.15, 0)
		lamps.append(o)
