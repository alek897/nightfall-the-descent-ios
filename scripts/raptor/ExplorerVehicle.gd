class_name ExplorerVehicle
extends OMONRaptorVehicle
## Ford Explorer Police Interceptor в раскраске полиции РФ. Физика от Raptor.

func _ready() -> void:
	super._ready()
	max_engine_force = 3640
	max_speed_kmh = 176
	_wheelbase = 2.9
	max_steer_low_speed_deg = 35
	max_brake_force = 105
	mass = 2200.0

func _load_raptor_model() -> void:
	model_path = "res://assets/models/explorer_police.glb"
	target_length_m = 5.05
	super._load_raptor_model()
	_add_livery()
	_add_trunk_ak()

func _add_livery() -> void:
	var blue := StandardMaterial3D.new()
	blue.albedo_color = Color(0.02, 0.16, 0.6)
	# полоса режется по стыкам дверей, чтобы открываться вместе с ними
	for side in [-1.0, 1.0]:
		var s := "d" if side > 0.0 else "p"
		for seg in [[0.93, 1.75, ""], [-0.24, 0.93, "f"], [-1.3, -0.24, "r"], [-1.75, -1.3, ""]]:
			var stripe := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.01, 0.2, seg[1] - seg[0])
			box.material = blue
			stripe.mesh = box
			stripe.position = Vector3(side * 0.962, 1.0, (seg[0] + seg[1]) * 0.5)
			_body_pivot.add_child(stripe)
			_to_door(stripe, s, seg[2])
		_to_door(_add_text("ПОЛИЦИЯ", side, Vector3(side * 0.975, 1.0, 0.33), Color.WHITE), s, "f")
		_to_door(_add_text("МВД РОССИИ", side, Vector3(side * 0.97, 0.76, -0.73), blue.albedo_color), s, "r")

func _to_door(n: Node3D, side: String, row: String) -> void:
	var key := ("f" if row == "f" else "r") + ("l" if side == "d" else "r")
	if row != "" and _doors.has(key):
		n.reparent(_doors[key]["pivot"], true)

func _add_text(t: String, side: float, at: Vector3, color: Color) -> Label3D:
	var l := Label3D.new()
	l.text = t
	l.font_size = 64
	l.pixel_size = 0.0025
	l.modulate = color
	l.outline_size = 0
	l.position = at
	l.rotation.y = side * PI / 2.0
	_body_pivot.add_child(l)
	return l

func _build_chassis_collider() -> void:
	for d in [[Vector3(1.95, 0.65, 4.9), Vector3(0.0, 0.7, 0.0)], [Vector3(1.8, 0.65, 2.8), Vector3(0.0, 1.35, -0.5)]]:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = d[0]
		col.shape = box
		col.position = d[1]
		add_child(col)

var _ak: Node3D

func _add_trunk_ak() -> void:
	_ak = load("res://assets/models/ak74.glb").instantiate()
	_ak.position = Vector3(0.0, 0.92, -1.95)
	_body_pivot.add_child(_ak)

# подошёл сзади пешком: багажник открывается, АК забирается
func _process(delta: float) -> void:
	super._process(delta)
	if _ak == null or is_wrecked() or linear_velocity.length() > 1.0:
		return
	var p := get_tree().current_scene.get_node_or_null("Player")
	if p == null or p.is_dead or p.vehicle != null or p.global_position.distance_to(to_global(Vector3(0.0, 0.0, -3.0))) > 1.3:
		return
	var ak := _ak
	_ak = null
	toggle_lid("trunk")
	await get_tree().create_timer(0.7).timeout
	if is_instance_valid(p) and not p.is_dead:
		ak.queue_free()
		p.collect("ak74")

# У Explorer нет отдельного файла попаданий. Используем размеры коллизий кузова.
func _build_hit_geometry() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 32
	body.collision_mask = 0
	body.set_meta("car",self)
	body.set_meta("kind",0)
	_body_pivot.add_child(body)
	for part in get_children():
		if part is CollisionShape3D:
			var box := CollisionShape3D.new()
			box.shape = part.shape
			box.transform = part.transform
			body.add_child(box)
