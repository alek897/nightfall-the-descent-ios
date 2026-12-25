class_name OMONPerception
extends Node3D

signal target_spotted(target: Node3D, pos: Vector3)
signal sound_heard(source_pos: Vector3, intensity: float, sound_type: String)

@export var vision_ray_mask: int = 1
@export var cache_interval: float = 0.16
@export var eye_height: float = 1.62

var vision_range: float = 65.0
var vision_fov_deg: float = 105.0
var hearing_range: float = 48.0
var has_nvg: bool = true
var weather_visibility_mult: float = 1.0
var is_night: bool = false

var _owner_unit: Node3D = null
var _cached_los: Dictionary = {}
var _visible_targets: Array[Node3D] = []

func setup(unit: Node3D, loadout: OMONLoadout) -> void:
	_owner_unit = unit
	vision_range = loadout.vision_range
	vision_fov_deg = loadout.vision_fov_deg
	hearing_range = loadout.hearing_range
	has_nvg = loadout.has_nvg_thermal

func get_effective_vision_range() -> float:
	var night_mult: float = 0.92 if (is_night and has_nvg) else (0.42 if is_night else 1.0)
	return vision_range * weather_visibility_mult * night_mult

func scan_targets(candidates: Array[Node3D]) -> Array[Node3D]:
	_visible_targets.clear()
	if not is_instance_valid(_owner_unit):
		return _visible_targets
	var eff_range: float = get_effective_vision_range()
	var eff_range_sq: float = eff_range * eff_range
	var eye_pos: Vector3 = _owner_unit.global_position + Vector3.UP * eye_height
	var fwd: Vector3 = _owner_unit.global_transform.basis.z.normalized()
	var cos_half_fov: float = cos(deg_to_rad(vision_fov_deg * 0.5))

	for t in candidates:
		if not is_instance_valid(t) or t == _owner_unit:
			continue
		var diff: Vector3 = t.global_position - _owner_unit.global_position
		if diff.length_squared() > eff_range_sq:
			continue
		if diff.length_squared() > 14.0 and fwd.dot(diff.normalized()) < cos_half_fov:
			continue
		if has_line_of_sight(eye_pos, t):
			_visible_targets.append(t)
			target_spotted.emit(t, t.global_position)
	return _visible_targets

func has_line_of_sight(from_pos: Vector3, target: Node3D) -> bool:
	var tid: int = target.get_instance_id()
	var now: float = Time.get_ticks_msec() * 0.001
	var cached: Dictionary = _cached_los.get(tid, {})
	if not cached.is_empty() and (now - float(cached["time"])) < cache_interval:
		return bool(cached["visible"])

	var world := _owner_unit.get_world_3d() if is_instance_valid(_owner_unit) else null
	if world == null:
		return false
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	var visible: bool = false
	for h in [1.52, 1.0, 0.35]:
		var q := PhysicsRayQueryParameters3D.create(from_pos, target.global_position + Vector3.UP * h)
		q.collision_mask = vision_ray_mask
		q.exclude = [_owner_unit]
		var res: Dictionary = space.intersect_ray(q)
		if res.is_empty() or res["collider"] == target:
			visible = true
			break
	_cached_los[tid] = {"visible": visible, "time": now}
	return visible

func hear_sound(source_pos: Vector3, loudness: float, sound_type: String) -> void:
	if not is_instance_valid(_owner_unit):
		return
	var dist: float = _owner_unit.global_position.distance_to(source_pos)
	var eff_h: float = hearing_range * clampf(loudness, 0.25, 2.5)
	if dist <= eff_h:
		sound_heard.emit(source_pos, clampf(1.0 - dist / eff_h, 0.05, 1.0), sound_type)
