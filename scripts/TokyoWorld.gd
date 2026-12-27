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

var _loading := ""

func _stream_far() -> void:
	var focus: Node3D = player.vehicle if player.vehicle != null else player
	for n in FAR:
		var at: Vector3 = FAR[n]
		var d: float = Vector2(focus.global_position.x - at.x, focus.global_position.z - at.z).length()
		var node: Node = get_node_or_null(NodePath(n))
		var path: String = "res://assets/models/%s.glb" % n
		if node == null and d < 90.0 and _loading == "":
			_loading = n
			mark("модель " + n)
			ResourceLoader.load_threaded_request(path)
		elif node != null and d > 115.0 and _loading != n:
			node.queue_free()
	if _loading != "" and ResourceLoader.load_threaded_get_status("res://assets/models/%s.glb" % _loading) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_add_far(_loading)

var _building := false

func _add_far(n: String) -> void:
	if _building:
		return
	_building = true
	var res := ResourceLoader.load_threaded_get("res://assets/models/%s.glb" % n) as PackedScene
	if res != null:
		var m: Node3D = res.instantiate()
		m.name = n
		m.position = FAR[n]
		add_child(m)
		# коллизии строим по частям, чтобы не было пика памяти и зависания
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			_collide(mi, 1.5) # в дальних районах мелочь без коллизии
			await get_tree().process_frame
		for i in 60:
			await get_tree().process_frame
	mark("OK")
	_building = false
	_loading = ""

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
	if n == "mansion":
		_cut_door(m, AABB(Vector3(-6.25, 0.12, 86.85), Vector3(1.3, 2.5, 0.95)))
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		_collide(mi)

# вырезаем входную дверь особняка, чтобы можно было зайти внутрь
func _cut_door(m: Node3D, door: AABB) -> void:
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var old: Mesh = mi.mesh
		var xf: Transform3D = mi.global_transform
		if not (xf * old.get_aabb()).intersects(door):
			continue
		var mesh := ArrayMesh.new()
		for s in old.get_surface_count():
			var arr: Array = old.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var src: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var keep := PackedInt32Array()
			for i in range(0, src.size(), 3):
				var c: Vector3 = xf * ((v[src[i]] + v[src[i + 1]] + v[src[i + 2]]) / 3.0)
				if not door.has_point(c):
					keep.append_array(src.slice(i, i + 3))
			if keep.is_empty():
				continue
			arr[Mesh.ARRAY_INDEX] = keep
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			mesh.surface_set_material(mesh.get_surface_count() - 1, old.surface_get_material(s))
		mi.mesh = mesh

func _collide(mi: MeshInstance3D, min_size := 0.6) -> void:
	if mi.mesh == null or (mi.mesh.get_aabb().size * mi.global_basis.get_scale()).length() < min_size:
		return # мелкому декору коллизия не нужна
	var shape: ConcavePolygonShape3D = mi.mesh.create_trimesh_shape()
	if shape == null:
		return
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
