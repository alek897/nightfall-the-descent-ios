extends RefCounted
## Remington 870: дуло по +Z, рукоять в начале координат.
static func mesh() -> Node3D:
	var m: Node3D = load("res://assets/models/remington.glb").instantiate()
	var turn := Basis(Vector3.UP, -1.5708)
	m.transform = Transform3D(turn, -(turn * Vector3(-0.220, 0.0, 0.0))) * m.transform
	m.name = "Shotgun"
	return m

static func sound(at: Node3D, what: String) -> void:
	var s := AudioStreamPlayer3D.new()
	s.stream = load("res://assets/audio/shotgun_%s.mp3" % what)
	s.name = "Single_" + what
	s.max_polyphony = 1
	s.unit_size = 14.0
	at.add_child(s)
	s.finished.connect(s.queue_free)
	s.play()
