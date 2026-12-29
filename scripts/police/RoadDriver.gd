extends Node
# Водитель полиции: едет по своей (правой) полосе, патрулирует или выезжает на вызов
var vehicle: OMONRaptorVehicle
var crew: Array = []
var target: Node3D
var loop: Array = []
var jumps: Array = []
var i := 0
var _stuck := 0.0

func point(k: int) -> Vector3:
	var p: Array = loop[posmod(k, loop.size())]
	return Vector3(p[0], vehicle.global_position.y, p[1])

func place(k: int) -> void:
	i = posmod(k, loop.size())
	var a := Vector3(loop[i][0], 0.8, loop[i][1])
	var b := point(i + 1)
	var yaw := atan2(b.x - a.x, b.z - a.z)
	vehicle.transform = Transform3D(Basis(Vector3.UP, yaw), a)
	vehicle.linear_velocity = Vector3.ZERO
	vehicle.angular_velocity = Vector3.ZERO
	vehicle._prev_vel = Vector3.ZERO
	i = posmod(i + 1, loop.size())

func _alive(u) -> bool:
	return is_instance_valid(u) and float(u.get("hp")) > 0.0

func _stop() -> void:
	vehicle.throttle_input = 0.0
	vehicle.steer_input = 0.0
	vehicle.brake_input = 1.0

func _physics_process(delta: float) -> void:
	if vehicle.is_wrecked() or vehicle.ai_state == OMONRaptorVehicle.AIState.PLAYER_DRIVEN:
		queue_free()
		return
	if vehicle.ai_state != OMONRaptorVehicle.AIState.PURSUIT:
		return
	if not crew.any(_alive):
		_stop()
		if vehicle.speed_kmh<3.0:
			vehicle.ai_state = OMONRaptorVehicle.AIState.ON_FOOT
			vehicle.drive_state = RaptorVehicle.DriveState.PARKED
			vehicle.current_gear = RaptorVehicle.Gear.P
			vehicle.set_siren(false)
			queue_free()
		return
	var pos := vehicle.global_position
	if target != null and pos.distance_to(target.global_position) < 28.0 or target != null and _near_target(pos):
		_stop()
		if vehicle.speed_kmh < 4.5:
			vehicle.ai_state = OMONRaptorVehicle.AIState.ARRIVED
			var squad: Array[Node3D] = []
			for u in crew:
				if _alive(u):
					squad.append(u)
			vehicle.deploy_squad(squad, target)
		return
	var goal := point(i)
	if Vector2(goal.x - pos.x, goal.z - pos.z).length() < 6.0:
		if posmod(i + 1, loop.size()) in jumps: # конец дороги: разворот на встречную
			place(i + 1)
			return
		i = posmod(i + 1, loop.size())
		goal = point(i)
	var fwd := vehicle.global_basis.z
	fwd.y = 0.0
	var angle := fwd.normalized().signed_angle_to((goal - pos).normalized(), Vector3.UP)
	var want := 62.0 if target != null else 32.0
	if absf(angle) > 0.3:
		want = 16.0
	# впереди машина или человек — тормозим
	var from := pos + Vector3.UP * 0.9 + fwd.normalized() * 3.0
	var q := PhysicsRayQueryParameters3D.create(from, from + fwd.normalized() * (5.0 + vehicle.speed_kmh * 0.2), 1 | 2 | 4 | 8, [vehicle.get_rid()])
	var district := get_tree().get_first_node_in_group("district")
	if target == null and district != null and district.stop_for_signal(pos,fwd,vehicle.speed_kmh/3.6):
		_stop()
		_stuck = 0.0
		return
	var blocked := not vehicle.get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	vehicle.current_gear = RaptorVehicle.Gear.D
	vehicle.handbrake_input = false
	vehicle.steer_input = clampf(angle * 1.5, -1.0, 1.0)
	vehicle.throttle_input = 0.0 if blocked or vehicle.speed_kmh > want else 0.55
	vehicle.brake_input = 1.0 if blocked else (0.4 if vehicle.speed_kmh > want + 8.0 else 0.0)
	_stuck = _stuck + delta if vehicle.speed_kmh < 3.0 else 0.0
	if _stuck > 4.0:
		_stuck = 0.0
		if is_instance_valid(target):
			vehicle.ai_state = OMONRaptorVehicle.AIState.ARRIVED
			var remaining: Array[Node3D] = []
			for u in crew:
				if _alive(u): remaining.append(u)
			vehicle.deploy_squad(remaining,target)
		elif not blocked:
			i = posmod(i+1,loop.size())

func _near_target(pos: Vector3) -> bool:
	# ближайшая к игроку точка дороги: дальше машине ехать незачем
	var best := INF
	for p in loop:
		best = minf(best, Vector2(p[0] - target.global_position.x, p[1] - target.global_position.z).length())
	return Vector2(pos.x - target.global_position.x, pos.z - target.global_position.z).length() < best + 7.0
