extends Node3D
## Полигон: статичная модель + коллизии + разрушаемые мишени.
const VFX = preload("res://scripts/CombatVFX.gd")
const Data = preload("res://scripts/RangeData.gd")
const Prop = preload("res://scripts/RangeProp.gd")
const MAX_DEBRIS := 90

var _props: Node3D
var _debris: Array = []
var _meshes: Dictionary = {}

func _ready() -> void:
	add_child(load("res://assets/models/range.glb").instantiate())
	for b in Data.BOXES:
		var body := StaticBody3D.new()
		body.position = Vector3(b[0], b[1], b[2])
		body.rotation.y = b[6]
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(b[3], b[4], b[5])
		cs.shape = sh
		body.add_child(cs)
		add_child(body)
	reset()

func reset() -> void:
	if _props != null:
		_props.queue_free()
	_props = Node3D.new()
	add_child(_props)
	for p in Data.PROPS:
		_spawn(p[0], Vector3(p[1], p[2], p[3]))

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.25
	m.metallic = 0.3
	return m

func _part(parent: Node, r_top: float, r: float, h: float, y: float, m: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = r_top
	mesh.bottom_radius = r
	mesh.height = h
	mesh.radial_segments = 10
	mesh.rings = 0
	mesh.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position.y = y
	parent.add_child(mi)

func _spawn(kind: String, at: Vector3) -> void:
	var body := Prop.new()
	body.level = self
	body.kind = kind
	body.freeze = true
	body.collision_layer = 32
	body.collision_mask = 1
	body.mass = 0.2
	body.continuous_cd = true
	var size := Vector3(0.11, 0.33, 0.11)
	if kind == "bottle":
		body.color = [Color(0.15, 0.5, 0.22), Color(0.5, 0.28, 0.08), Color(0.6, 0.85, 0.9)].pick_random()
		var m := _mat(body.color)
		_part(body, 0.055, 0.055, 0.19, 0.095, m)
		_part(body, 0.018, 0.055, 0.06, 0.22, m)
		_part(body, 0.018, 0.018, 0.08, 0.29, m)
	elif kind == "can":
		size = Vector3(0.085, 0.13, 0.085)
		body.color = [Color(0.8, 0.14, 0.1), Color(0.75, 0.77, 0.8), Color(0.14, 0.35, 0.68)].pick_random()
		_part(body, 0.042, 0.042, 0.13, 0.065, _mat(body.color))
	else:
		size = Vector3(0.22, 0.03, 0.3)
		body.color = Color(0.93, 0.91, 0.86)
		var sheet := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.21, 0.012, 0.29)
		box.material = _mat(body.color)
		sheet.mesh = box
		sheet.position.y = 0.007
		body.add_child(sheet)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position.y = size.y * 0.5
	body.add_child(cs)
	body.position = at
	_props.add_child(body)

func debris(at: Vector3, c: Color, paper: bool, dir: Vector3) -> void:
	var key := str(c) + str(paper)
	if not _meshes.has(key):
		var mesh: PrimitiveMesh = BoxMesh.new() if paper else PrismMesh.new()
		mesh.set("size", Vector3(0.1, 0.002, 0.14) if paper else Vector3(0.045, 0.06, 0.008))
		mesh.material = _mat(c)
		_meshes[key] = mesh
	var d := RigidBody3D.new()
	d.collision_layer = 0
	d.collision_mask = 1
	d.mass = 0.02
	var mi := MeshInstance3D.new()
	mi.mesh = _meshes[key]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	d.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.09, 0.012, 0.12) if paper else Vector3(0.04, 0.05, 0.015)
	cs.shape = sh
	d.add_child(cs)
	d.position = at
	var spread := Vector3(randf_range(-1, 1), randf_range(-0.2, 1), randf_range(-1, 1))
	d.linear_velocity = dir * randf_range(0.5, 3.0) + spread * 1.6
	d.angular_velocity = spread * 12.0
	if paper:
		d.gravity_scale = 0.3
		d.linear_damp = 1.8
		d.angular_damp = 0.6
		d.linear_velocity += Vector3.UP * randf_range(0.8, 2.2)
	_props.add_child(d)
	get_tree().create_timer(9.0).timeout.connect(func():
		if is_instance_valid(d):
			d.queue_free())
	_debris.append(d)
	while _debris.size() > MAX_DEBRIS:
		var old = _debris.pop_front()
		if is_instance_valid(old):
			old.queue_free()
