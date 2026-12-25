class_name OMONArrest
extends Node3D

signal arrest_completed(suspect: Node3D)
signal arrest_resisted(suspect: Node3D)

@export var arrest_distance: float = 3.2
@export var order_cooldown: float = 4.5
@export var cuff_duration: float = 2.4

var _order_timer: float = 0.0
var _cuff_progress: float = 0.0
var _active_suspect: Node3D = null

func is_suspect_surrendered(suspect: Node3D) -> bool:
	if not is_instance_valid(suspect):
		return false
	if suspect.get("is_surrendered") != null and bool(suspect.get("is_surrendered")):
		return true
	if suspect.has_meta("surrendered") and bool(suspect.get_meta("surrendered")):
		return true
	return false

func tick_arrest(delta: float, unit: Node3D, suspect: Node3D, comms: OMONComms) -> bool:
	if not is_instance_valid(unit) or not is_instance_valid(suspect):
		_cuff_progress = 0.0
		_active_suspect = null
		return false
	_active_suspect = suspect
	_order_timer -= delta
	var dist: float = unit.global_position.distance_to(suspect.global_position)

	if not is_suspect_surrendered(suspect):
		if _order_timer <= 0.0 and dist <= 16.0:
			_order_timer = order_cooldown
			comms.broadcast(unit, OMONComms.MsgType.ARREST_ORDER, OMONComms.Priority.HIGH, suspect.global_position)
		if suspect.get("is_fire_held") != null and bool(suspect.get("is_fire_held")):
			comms.broadcast(unit, OMONComms.MsgType.ARREST_FORCE, OMONComms.Priority.HIGH, suspect.global_position)
			arrest_resisted.emit(suspect)
			_cuff_progress = 0.0
			return false

	if dist <= arrest_distance and is_suspect_surrendered(suspect):
		_cuff_progress += delta
		if _cuff_progress >= cuff_duration:
			_cuff_progress = 0.0
			comms.broadcast(unit, OMONComms.MsgType.ARRESTED, OMONComms.Priority.HIGH, suspect.global_position)
			arrest_completed.emit(suspect)
			return true
	else:
		_cuff_progress = maxf(0.0, _cuff_progress - delta * 0.5)
	return false
