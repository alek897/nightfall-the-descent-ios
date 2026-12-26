extends Node3D
var player: Node3D
var _door := Vector3(-3.5, 1.0, 86.3)
var _center := Vector3(3.0, 1.0, 3.0)
var _cooldown := 2.0

## Дальние районы грузятся только рядом с игроком, иначе iPhone не хватает памяти
const FAR: Dictionary = {"prison_1": Vector3(127, 0.02, 20), "prison_2": Vector3(127, 0.02, 20), "military_base": Vector3(-110, 0.02, -4)}

static func mark(s: String) -> void:
	var f := FileAccess.open("user://boot.txt", FileAccess.WRITE)
	if f != null:
		f.store_string(s)
		f.close()

func _stream_far() -> void:
	var focus: Node3D = player.vehicle if player.vehicle != null else player
	for n in FAR:
		var at: Vector3 = FAR[n]
		var d: float = Vector2(focus.global_position.x - at.x, focus.global_position.z - at.z).length()
		var node: Node = get_node_or_null(NodePath(n))
		if node == null and d < 75.0:
			_model(n, at, 0.0)
			get_tree().create_timer(5.0).timeout.connect(func(): mark("OK"))
		elif node != null and d > 100.0:
			node.queue_free()

func build() -> void:
	_model("tokyo_1", Vector3(0, -1.39, 0), 0.0)
	_model("tokyo_2", Vector3(0, -1.39, 0), 0.0)
	_model("mansion", Vector3(0, 0.02, 90), PI)
	_slab(Vector3(20, -0.56, 5), Vector3(400, 1, 260), Color(0.22, 0.23, 0.22))
	_slab(Vector3(-1, -0.035, 71), Vector3(8, 0.07, 18), Color(0.12, 0.12, 0.13))
	_slab(Vector3(-77, -0.035, -4), Vector3(20, 0.07, 8), Color(0.12, 0.12, 0.13))
	_slab(Vector3(116, -0.035, -4), Vector3(22, 0.07, 8), Color(0.12, 0.12, 0.13))
	_ring(_door, "В ГОРОД")
	_ring(_center + Vector3(3, 0, 0), "ДОМОЙ")

func _model(n: String, at: Vector3, rot: float) -> void:
	mark("модель " + n)
	var m: Node3D = load("res://assets/models/%s.glb" % n).instantiate()
	m.name = n
	m.position = at
	m.rotation.y = rot
	add_child(m)
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var shape: ConcavePolygonShape3D = mi.mesh.create_trimesh_shape()
		if shape == null:
			continue
		shape.backface_collision = true
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		mi.add_child(body)

func _slab(at: Vector3, size: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.position = at
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	box.material = mat
	mesh.mesh = box
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(mesh)
	body.add_child(cs)
	add_child(body)

func _ring(at: Vector3, text: String) -> void:
	var l := Label3D.new()
	l.text = "◎ " + text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 64
	l.pixel_size = 0.006
	l.modulate = Color(0.3, 1, 0.8)
	l.position = at + Vector3(0, 0.9, 0)
	add_child(l)

func ground(x: float, z: float, from_y := 2.5) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z), Vector3(x, -10, z), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return (hit.position if hit else Vector3(x, 0, z)) + Vector3.UP * 0.1

func _physics_process(delta: float) -> void:
	_cooldown -= delta
	_stream_far()
	if player.global_position.y < -8.0: # провалился — возвращаем
		player.global_position = player.spawn_position
		player.velocity = Vector3.ZERO
	if _cooldown > 0.0 or player.vehicle != null:
		return
	for pair in [[_door, _center], [_center + Vector3(3, 0, 0), player.spawn_position]]:
		var d: Vector3 = player.global_position - pair[0]
		if Vector2(d.x, d.z).length() < 1.0 and absf(d.y) < 2.0:
			player.global_position = pair[1]
			player.velocity = Vector3.ZERO
			_cooldown = 2.0
