extends RefCounted
## Бойцы не стоят друг в друге: мягко расталкиваем соседей перед move_and_slide.

static func push(me: CharacterBody3D) -> Vector3:
	var out := Vector3.ZERO
	for c in me.get_tree().get_nodes_in_group("police"):
		if c == me or not (c is Node3D) or not c.visible or float(c.get("hp")) <= 0.0:
			continue
		var d: Vector3 = me.global_position - c.global_position
		d.y = 0.0
		var l: float = d.length()
		if l < 0.85:
			# совпали точно — разводим по разным сторонам
			var n: Vector3 = d / l if l > 0.02 else Vector3.RIGHT.rotated(Vector3.UP, float(me.get_instance_id() % 628) * 0.01)
			out += n * (0.85 - l) * 3.5
	return out.limit_length(2.0)
