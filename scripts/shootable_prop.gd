extends StaticBody3D
class_name ShootableProp

var hp := 20.0
var _broken := false

func _ready() -> void:
	collision_layer = 4
	collision_mask = 0

func take_damage(amount: float, hit_pos: Vector3, _by_player: bool = true) -> void:
	if _broken:
		return
	hp -= amount
	if hp <= 0.0:
		_broken = true
		collision_layer = 0
		var dir := (global_position - hit_pos)
		dir.y = 0.6
		dir = dir.normalized()
		var tw := create_tween().set_parallel(true)
		tw.tween_property(self, "global_position", global_position + dir * 1.4 + Vector3(0, -0.35, 0), 0.25)
		tw.tween_property(self, "rotation", Vector3(randf_range(-2.5, 2.5), randf_range(-2.5, 2.5), randf_range(-2.5, 2.5)), 0.25)
		tw.tween_property(self, "scale", Vector3.ONE * 0.05, 0.25)
		tw.chain().tween_callback(queue_free)
