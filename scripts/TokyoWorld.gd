extends Node3D
var player: Node3D
var _center := Vector3(3.0, 1.0, 3.0)
var _cooldown := 2.0

func build() -> void:
	_model("tokyo_1", Vector3(0, -1.39, 0), 0.0)
	_model("tokyo_2", Vector3(0, -1.39, 0), 0.0)
	_model("military_base", Vector3(-110, 0.02, -4), 0.0)
	_slab(Vector3(20, -0.56, 5), Vector3(400, 1, 260), Color(0.22, 0.23, 0.22))
	_slab(Vector3(-77, -0.035, -4), Vector3(20, 0.07, 8), Color(0.12, 0.12, 0.13))
	_russian_town()
	_ring(_center + Vector3(3, 0, 0), "ДОМОЙ")

# расстановка из assets/city_layout.json: [тип, x, z, поворот, высота, ширина, глубина]
func _russian_town() -> void:
	var list: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/city_layout.json"))
	for e in list:
		var m: Node3D = load("res://assets/models/ru_%s.glb" % e[0]).instantiate()
		var meshes := m.find_children("*", "MeshInstance3D", true, false)
		var box := AABB()
		var first := true
		for mi in meshes:
			var xf: Transform3D = mi.transform
			var p: Node = mi.get_parent()
			while p != m:
				xf = p.transform * xf
				p = p.get_parent()
			var b: AABB = xf * mi.get_aabb()
			box = b if first else box.merge(b)
			first = false
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 170.0
		var k: float = float(e[4]) / box.size.y
		var basis := Basis(Vector3.UP, deg_to_rad(e[3])).scaled(Vector3.ONE * k)
		var base := Vector3(box.get_center().x, box.position.y, box.get_center().z)
		m.transform = Transform3D(basis, Vector3(e[1], 0.0, e[2]) - basis * base)
		add_child(m)
		if e[0] == "gas": # под навес можно заехать
			for mi in meshes:
				_add_surface_colliders(mi)
		else:
			var sz := box.size * k
			if int(e[3]) == 90:
				sz = Vector3(sz.z, sz.y, sz.x)
			var body := StaticBody3D.new()
			body.set_meta("surf", "concrete")
			body.position = Vector3(e[1], sz.y * 0.5, e[2])
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = sz
			cs.shape = sh
			body.add_child(cs)
			add_child(body)

func _model(n: String, at: Vector3, rot: float) -> void:
	var m: Node3D = load("res://assets/models/%s.glb" % n).instantiate()
	m.name = n
	m.position = at
	m.rotation.y = rot
	add_child(m)
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		_add_surface_colliders(mi)

# материал под пулей: стекло / металл / дерево / земля / бетон
func _surface_kind(mat_name: String) -> String:
	var s: String = mat_name.to_lower()
	for k in ["glass", "glazing", "verre", "vitre", "window"]:
		if k in s:
			return "glass"
	for k in ["concrete", "paver", "pavement", "asphalt", "granite", "tile", "porcelain"]:
		if k in s:
			return "concrete"
	for k in ["alumin", "metal", "steel", "chrome", "inox", "fence", "grill", "graphite", "dumpster"]:
		if k in s:
			return "metal"
	for k in ["wood", "bois", "parquet", "door"]:
		if k in s:
			return "wood"
	for k in ["grass", "herbe", "shrub", "leaves", "feuille", "buisson", "bamboo", "soil"]:
		if k in s:
			return "dirt"
	return "concrete"

# отдельные коллайдеры по материалам, чтобы пули выбивали разные осколки
func _add_surface_colliders(mi: MeshInstance3D) -> void:
	var mesh: Mesh = mi.mesh
	if mesh == null:
		return
	var groups: Dictionary = {}
	for s in mesh.get_surface_count():
		if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arr: Array = mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var faces := PackedVector3Array()
		var indices = arr[Mesh.ARRAY_INDEX]
		if indices is PackedInt32Array and indices.size() > 0:
			faces.resize(indices.size())
			for i in indices.size():
				faces[i] = verts[indices[i]]
		else:
			faces = verts
		if faces.size() < 3:
			continue
		var mat: Material = mi.get_active_material(s)
		var kind: String = _surface_kind(mat.resource_name if mat != null else "")
		if kind == "glass":
			var body: StaticBody3D = _surface_body(mi, faces, kind)
			# небольшие стёкла можно разбить целиком
			var box := AABB(faces[0], Vector3.ZERO)
			for v in faces:
				box = box.expand(v)
			box = mi.global_transform * box
			if maxf(box.size.x, maxf(box.size.y, box.size.z)) < 4.0:
				body.set_meta("pane_box", box)
				body.set_meta("pane_mesh", mi)
				body.set_meta("pane_surface", s)
		else:
			var list: PackedVector3Array = groups.get(kind, PackedVector3Array())
			list.append_array(faces)
			groups[kind] = list
	for kind in groups:
		_surface_body(mi, groups[kind], kind)

func _surface_body(mi: MeshInstance3D, faces: PackedVector3Array, kind: String) -> StaticBody3D:
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var body := StaticBody3D.new()
	body.set_meta("surf", kind)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	mi.add_child(body)
	return body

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
	if player.global_position.y < -8.0: # провалился — возвращаем
		player.global_position = player.spawn_position
		player.velocity = Vector3.ZERO
	if _cooldown > 0.0 or player.vehicle != null:
		return
	var d: Vector3 = player.global_position - (_center + Vector3(3, 0, 0))
	if Vector2(d.x, d.z).length() < 1.0 and absf(d.y) < 2.0:
		_cooldown = 99.0
		get_tree().change_scene_to_file.call_deferred("res://scenes/Game.tscn")
