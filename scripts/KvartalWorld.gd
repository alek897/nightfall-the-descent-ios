extends Node3D
# Новый город «Квартал»: модель с готовыми коллизиями (-colonly), деревья, ночные окна
var player: Node3D
var data: Dictionary
var _cooldown := 2.0
var _windows: MultiMeshInstance3D
const HOME := Vector3(-17.0, 0.0, 60.0)

func build() -> void:
	data = JSON.parse_string(FileAccess.get_file_as_string("res://assets/kvartal.json"))
	add_child(load("res://assets/models/city_kvartal.glb").instantiate())
	CityNav.build(data)
	for t in data.trees:
		var c := CylinderShape3D.new()
		c.radius = 0.3
		c.height = 3.0
		_body(c, Vector3(t[0], 1.5, t[1]), "wood")
	for w in [[0, -191, 218, 1], [0, 187, 218, 1], [-108, 0, 1, 380], [108, 0, 1, 380]]:
		var b := BoxShape3D.new()
		b.size = Vector3(w[2], 20, w[3])
		_body(b, Vector3(w[0], 10, w[1]), "concrete")
	var floor_shape := WorldBoundaryShape3D.new() # под землю провалиться нельзя
	_body(floor_shape, Vector3(0, -0.05, 0), "concrete")
	var quad := QuadMesh.new()
	quad.size = Vector2(1.1, 1.3)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.78, 0.42)
	quad.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = data.windows.size()
	for k in data.windows.size():
		var w: Array = data.windows[k]
		mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, w[3]), Vector3(w[0], w[1], w[2])))
	_windows = MultiMeshInstance3D.new()
	_windows.multimesh = mm
	_windows.add_to_group("night_windows")
	add_child(_windows)
	var l := Label3D.new()
	l.text = "◎ ДОМОЙ"
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 64
	l.pixel_size = 0.006
	l.position = HOME + Vector3(0, 1.2, 0)
	add_child(l)

func _body(shape: Shape3D, at: Vector3, surf: String) -> void:
	var body := StaticBody3D.new()
	body.set_meta("surf", surf)
	body.position = at
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)

func ground(x: float, z: float, _from_y := 2.5) -> Vector3:
	return Vector3(x, 0.1, z)

func _physics_process(delta: float) -> void:
	_cooldown -= delta
	if player.global_position.y < -3.0:
		player.global_position = player.spawn_position
		player.velocity = Vector3.ZERO
	if _cooldown > 0.0 or player.vehicle != null:
		return
	var d: Vector3 = player.global_position - HOME
	if Vector2(d.x, d.z).length() < 1.0:
		_cooldown = 99.0
		get_tree().change_scene_to_file.call_deferred("res://scenes/Game.tscn")
