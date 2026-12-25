class_name OMONCoverSystem
extends Node3D

@export var cover_search_radius: float = 30.0
@export var wall_mask: int = 1

func find_and_reserve_cover(unit: Node3D, threat_pos: Vector3, cover_points: Array[Vector3], comms: OMONComms) -> Vector3:
	var unit_id: int = unit.get_instance_id()
	var best_pos: Vector3 = Vector3.INF
	var best_score: float = -9999.0
	var best_idx: int = -1
	var world := unit.get_world_3d()
	if world == null:
		return Vector3.INF
	var space: PhysicsDirectSpaceState3D = world.direct_space_state

	for i in cover_points.size():
		var cp: Vector3 = cover_points[i]
		var owner_id: int = int(comms.reserved_covers.get(i, -1))
		if owner_id != -1 and owner_id != unit_id:
			continue
		var dist_unit: float = unit.global_position.distance_to(cp)
		if dist_unit > cover_search_radius:
			continue
		if comms.is_in_danger_zone(cp):
			continue
		var dist_threat: float = cp.distance_to(threat_pos)
		if dist_threat < 4.5:
			continue

		var q := PhysicsRayQueryParameters3D.create(threat_pos + Vector3.UP * 1.35, cp + Vector3.UP * 1.05, wall_mask)
		var res: Dictionary = space.intersect_ray(q)
		var has_hard_cover: bool = not res.is_empty()
		var score: float = (42.0 if has_hard_cover else 16.0) - dist_unit * 1.35 + (14.0 - absf(dist_threat - 15.0) * 0.65)
		if score > best_score:
			best_score = score
			best_pos = cp
			best_idx = i

	if best_idx != -1:
		comms.reserve_cover(best_idx, unit_id)
	return best_pos
