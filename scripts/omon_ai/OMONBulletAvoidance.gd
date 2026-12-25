class_name OMONBulletAvoidance
extends Node3D

signal dodge_requested(evade_dir: Vector3, urgency: float)

@export var dodge_radius: float = 2.6
@export var aim_warning_cone_cos: float = 0.94
@export var peek_duration_min: float = 0.35
@export var peek_duration_max: float = 0.72

var _is_peeking: bool = false
var _peek_timer: float = 0.0
var _peek_cooldown: float = 0.0

func tick(delta: float) -> void:
	if _is_peeking:
		_peek_timer -= delta
		if _peek_timer <= 0.0:
			_is_peeking = false
			_peek_cooldown = randf_range(0.65, 1.35)
	elif _peek_cooldown > 0.0:
		_peek_cooldown -= delta

func start_peek() -> bool:
	if _is_peeking or _peek_cooldown > 0.0:
		return false
	_is_peeking = true
	_peek_timer = randf_range(peek_duration_min, peek_duration_max)
	return true

func is_peeking() -> bool:
	return _is_peeking

## Предсказание траектории пули: если луч проходит рядом с юнитом — уходим в сторону
func evaluate_incoming_fire(unit: Node3D, shooter_pos: Vector3, shooter_fwd: Vector3, bullet_speed: float = 420.0) -> void:
	if not is_instance_valid(unit):
		return
	var to_unit: Vector3 = (unit.global_position + Vector3.UP * 1.1) - shooter_pos
	var dist: float = to_unit.length()
	if dist < 1.0 or dist > 90.0:
		return
	var dir: Vector3 = shooter_fwd.normalized()
	if dir.dot(to_unit / dist) < aim_warning_cone_cos:
		return
	var closest_point: Vector3 = shooter_pos + dir * to_unit.dot(dir)
	var miss_dist: float = closest_point.distance_to(unit.global_position + Vector3.UP * 1.1)
	if miss_dist <= dodge_radius:
		var side: Vector3 = dir.cross(Vector3.UP).normalized()
		if randf() < 0.5:
			side = -side
		var urgency: float = clampf(1.0 - (dist / maxf(bullet_speed, 1.0)), 0.35, 1.0)
		dodge_requested.emit(side, urgency)

func evaluate_grenade(unit: Node3D, grenade_pos: Vector3, blast_radius: float = 7.5) -> Vector3:
	if not is_instance_valid(unit):
		return Vector3.ZERO
	var away: Vector3 = unit.global_position - grenade_pos
	away.y = 0.0
	if away.length() > blast_radius:
		return Vector3.ZERO
	return away.normalized() if away.length_squared() > 0.01 else Vector3.RIGHT
