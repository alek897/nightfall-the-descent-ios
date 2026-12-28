extends RigidBody3D
## Выпавшее оружие или патроны: падает по физике, подбирается подойдя.
var kind := "ammo" # "pm", "ak74", "ammo"
var _age := 0.0

static func drop(world: Node, what: String, at: Vector3, vel: Vector3) -> RigidBody3D:
	var b: RigidBody3D = load("res://scripts/Pickup.gd").new()
	b.kind = what
	b.collision_layer = 0
	b.collision_mask = 1
	b.continuous_cd = true
	b.angular_damp = 1.5
	b.position = at
	var size := Vector3(0.12, 0.09, 0.16)
	if what == "pm":
		size = Vector3(0.05, 0.14, 0.2)
		var m: Node3D = load("res://assets/models/makarov_pm.glb").instantiate()
		var k := 0.18 / 2.485
		var turn := Basis(Vector3.UP, PI * 0.5)
		m.transform = Transform3D(turn * Basis.from_scale(Vector3.ONE * k), -(turn * Vector3(0.0, -0.4, 0.0)) * k) * m.transform
		b.add_child(m)
	elif what == "ak74":
		size = Vector3(0.08, 0.2, 0.85)
		var m: Node3D = load("res://assets/models/ak74.glb").instantiate()
		m.position = Vector3(0.0, -0.11, 0.0)
		m.rotation_degrees = Vector3(0.0, -90.0, 0.0)
		b.add_child(m)
	elif what == "shotgun":
		size = Vector3(0.08, 0.2, 1.0)
		b.add_child(preload("res://scripts/Shotgun.gd").mesh())
	else:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = size
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.3, 0.36, 0.18)
		box.material = mat
		mi.mesh = box
		b.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	b.add_child(cs)
	world.add_child(b)
	b.linear_velocity = vel
	b.angular_velocity = Vector3(randf_range(-5, 5), randf_range(-5, 5), randf_range(-5, 5))
	return b

func _physics_process(delta: float) -> void:
	_age += delta
	if global_position.y < -10.0:
		global_position.y = 1.0
		linear_velocity = Vector3.ZERO
	var p: Node3D = get_tree().current_scene.get_node_or_null("Player")
	if p == null or _age < 1.0 or p.is_dead or p.vehicle != null:
		return
	var d := global_position - p.global_position
	if Vector2(d.x, d.z).length() < 0.9 and absf(d.y) < 1.5:
		p.collect(kind)
		queue_free()
