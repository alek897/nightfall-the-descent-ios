class_name ExplorerVehicle
extends OMONRaptorVehicle
## Ford Explorer Police Interceptor в раскраске полиции РФ. Физика от Raptor.

func _ready() -> void:
	super._ready()
	mass = 2200.0

func _load_raptor_model() -> void:
	model_path = "res://assets/models/explorer_police.glb"
	target_length_m = 5.05
	super._load_raptor_model()
	_add_livery()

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
