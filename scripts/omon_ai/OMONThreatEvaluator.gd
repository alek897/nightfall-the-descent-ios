class_name OMONThreatEvaluator
extends Node

@export var friendly_fire_clearance_radius: float = 0.72

func evaluate_best_target(unit: Node3D, visible_targets: Array[Node3D], allies_and_civilians: Array[Node3D]) -> Node3D:
	var best: Node3D = null
	var best_score: float = -1.0
	for t in visible_targets:
		if not is_instance_valid(t):
			continue
		if t.is_in_group("civilians") or t.is_in_group("hostages"):
			continue
		var score: float = 0.0
		var dist: float = unit.global_position.distance_to(t.global_position)
		var is_armed: bool = bool(t.get("is_armed")) if t.get("is_armed") != null else (t.get("equipped_weapon") != null and str(t.get("equipped_weapon")) != "fist")
		var is_shooting: bool = bool(t.get("is_fire_held")) if t.get("is_fire_held") != null else false
		var is_surrendered: bool = bool(t.get("is_surrendered")) if t.get("is_surrendered") != null else false
		if is_shooting:
			score += 100.0
		elif is_armed:
			score += 65.0
		elif not is_surrendered:
			score += 20.0
		else:
			score += 5.0
		score += clampf(60.0 - dist * 0.75, 0.0, 60.0)
		if is_line_of_fire_blocked_by_friendly(unit, t, allies_and_civilians):
			score *= 0.25
		if score > best_score:
			best_score = score
			best = t
	return best

func is_line_of_fire_blocked_by_friendly(shooter: Node3D, target: Node3D, friendlies: Array[Node3D]) -> bool:
	var a: Vector3 = shooter.global_position + Vector3.UP * 1.35
	var b: Vector3 = target.global_position + Vector3.UP * 1.25
	var ab: Vector3 = b - a
	var ab_len_sq: float = ab.length_squared()
	if ab_len_sq < 0.01:
		return false
	for f in friendlies:
		if not is_instance_valid(f) or f == shooter or f == target:
			continue
		var p: Vector3 = f.global_position + Vector3.UP * 1.15
		var t: float = clampf((p - a).dot(ab) / ab_len_sq, 0.0, 1.0)
		if t <= 0.05 or t >= 0.98:
			continue
		var closest: Vector3 = a + ab * t
		var clearance: float = friendly_fire_clearance_radius * (1.45 if f.is_in_group("hostages") else 1.0)
		if closest.distance_to(p) <= clearance:
			return true
	return false

static func compute_shot_accuracy(
	base_acc: float, distance: float, is_moving: bool,
	stress: float, injury_penalty: float, is_aimed: bool, coolness: float
) -> float:
	var dist_factor: float = 1.0
	if distance <= 50.0:
		dist_factor = lerpf(1.0, 0.80 / maxf(base_acc, 0.1), distance / 50.0)
	elif distance <= 150.0:
		dist_factor = lerpf(0.80, 0.50, (distance - 50.0) / 100.0) / maxf(base_acc, 0.1)
	else:
		dist_factor = lerpf(0.50, 0.20, clampf((distance - 150.0) / 150.0, 0.0, 1.0)) / maxf(base_acc, 0.1)
	var acc: float = base_acc * dist_factor
	if is_moving:
		acc -= 0.30
	acc -= stress * 0.20 * (1.0 - coolness * 0.55)
	acc -= injury_penalty
	if is_aimed:
		acc += 0.20
	return clampf(acc, 0.08, 0.95)
