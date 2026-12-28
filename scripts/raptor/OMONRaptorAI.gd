class_name OMONRaptorAI
extends Node

## ИИ-водитель полицейского Ford F-150 Raptor (PATROL -> PURSUIT -> ARRIVED -> DEPLOYING -> ON_FOOT).
## При переходе в PLAYER_DRIVEN полностью отдаёт управление игроку без конфликтов.

@export var vehicle: OMONRaptorVehicle
@export var target: Node3D
@export var stop_distance: float = 15.0
@export var max_ai_throttle: float = 0.82

var squad_units: Array[Node3D] = []
var _deployed: bool = false
var _stuck: float = 0.0

func _physics_process(_delta: float) -> void:
	if vehicle == null or not is_instance_valid(target):
		return
	if vehicle.ai_state == OMONRaptorVehicle.AIState.PLAYER_DRIVEN or vehicle.ai_state == OMONRaptorVehicle.AIState.ON_FOOT:
		return
	if vehicle.ai_state != OMONRaptorVehicle.AIState.PURSUIT:
		return

	var to_target: Vector3 = target.global_position - vehicle.global_position
	to_target.y = 0.0
	var dist: float = to_target.length()
	_stuck = _stuck + _delta if vehicle.speed_kmh < 3.0 and dist > stop_distance else 0.0
	if dist <= stop_distance or _stuck > 4.0 or _deployed:
		vehicle.throttle_input = 0.0
		vehicle.brake_input = 1.0
		vehicle.handbrake_input = true
		if vehicle.speed_kmh < 4.5 and not _deployed:
			_deployed = true
			vehicle.ai_state = OMONRaptorVehicle.AIState.ARRIVED
			vehicle.deploy_squad(squad_units, target)
		return

	vehicle.handbrake_input = false
	vehicle.brake_input = 0.0
	vehicle.current_gear = RaptorVehicle.Gear.D
	vehicle.throttle_input = clampf((dist - stop_distance) / 22.0, 0.25, max_ai_throttle)
	if dist < stop_distance + 9.0 and vehicle.speed_kmh > 25.0:
		vehicle.throttle_input = 0.0
		vehicle.brake_input = 0.7

	var fwd: Vector3 = vehicle.global_transform.basis.z
	fwd.y = 0.0
	var angle: float = fwd.normalized().signed_angle_to(to_target.normalized(), Vector3.UP)
	vehicle.steer_input = clampf(angle * 1.45, -1.0, 1.0)
