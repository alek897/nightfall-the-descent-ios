class_name RaptorVehicle
extends VehicleBody3D

## Исправленная физика и визуал Ford F-150 Raptor (Godot 4.3, iOS 60 FPS).
## - Кузов автоматически выравнивается по нижней точке AABB (колёса больше НЕ проваливаются в асфальт!)
## - Вращаются и поворачиваются РЕАЛЬНЫЕ меши колёс из GLB
## - Камера смотрит СЗАДИ за машиной, плавно следуя за движением
## - Поддержка встроенного AnimationPlayer из GLB + правильный поворот двери водителя

enum DriveState { PARKED, ENTERING, DRIVING, EXITING }
enum Gear { P, R, N, D }

signal door_state_changed(door_name: String, is_open: bool)
signal driver_entered(driver: Node3D)
signal driver_exited(driver: Node3D)
signal speed_changed(speed_kmh: float, rpm: float, gear_label: String)

@export_group("Модель")
@export var model_path: String = "res://assets/models/ford_f150_raptor.glb"
@export var target_length_m: float = 5.6

@export_group("Двигатель и КПП (6-ступ. автомат)")
@export var max_engine_force: float = 4600.0
@export var max_brake_force: float = 110.0
@export var max_handbrake_force: float = 180.0
@export var final_drive_ratio: float = 4.10
@export var gear_ratios: Array[float] = [4.17, 2.34, 1.52, 1.14, 0.86, 0.69]
@export var reverse_ratio: float = 3.40
@export var idle_rpm: float = 780.0
@export var max_rpm: float = 5800.0
@export var max_speed_kmh: float = 185.0

@export_group("Рулевое управление")
@export var max_steer_low_speed_deg: float = 32.0
@export var max_steer_high_speed_deg: float = 13.0
@export var steer_response: float = 6.5

@export_group("Аэродинамика и инерция кузова")
@export var drag_coeff: float = 0.0020
@export var downforce_coeff: float = 0.0022
@export var body_roll_deg: float = 3.6
@export var body_pitch_deg: float = 2.6

@export_group("Посадка / высадка")
@export var interact_distance: float = 3.5
@export var max_exit_speed_kmh: float = 4.0

var drive_state: DriveState = DriveState.PARKED
var current_gear: Gear = Gear.P
var auto_gear_index: int = 0
var rpm: float = 780.0
var speed_kmh: float = 0.0

var throttle_input: float = 0.0
var brake_input: float = 0.0
var steer_input: float = 0.0
var handbrake_input: bool = false

var _model_root: Node3D = null
var _body_pivot: Node3D = null
var _anim_player: AnimationPlayer = null
var _steering_wheel: Node3D = null
var _door_fl: Node3D = null
var _door_fr: Node3D = null
var _door_rl: Node3D = null
var _door_rr: Node3D = null
var _bonnet: Node3D = null
var _boot: Node3D = null

var _wheel_meshes_front: Array[Node3D] = []
var _wheel_meshes_rear: Array[Node3D] = []
var _wheel_spin: float = 0.0

var _brake_lights: Array[MeshInstance3D] = []
var _reverse_lights: Array[MeshInstance3D] = []

var _door_fl_rest_rot: Vector3 = Vector3.ZERO
var _steer_wheel_rest_rot: Vector3 = Vector3.ZERO
var _current_steer: float = 0.0
var _smooth_roll: float = 0.0
var _smooth_pitch: float = 0.0
var _prev_speed_ms: float = 0.0
var _audio: RaptorAudio = null
var _driver_node: Node3D = null

var _cam_pivot: Node3D = null
var _cam: Camera3D = null
var _exit_point: Node3D = null

func _ready() -> void:
	mass = 2500.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 0.25, 0.0)
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	add_to_group("enterable_vehicle")

	_audio = RaptorAudio.new()
	add_child(_audio)

	_build_chassis_collider()
	_build_wheels()
	_load_raptor_model()
	_build_seat_and_camera()

func _build_chassis_collider() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.05, 1.45, 5.25)
	col.shape = box
	col.position = Vector3(0.0, 1.38, 0.0)
	add_child(col)

func _build_wheels() -> void:
	# Высоко настроенные VehicleWheel3D чтобы кузов НИКОГДА не проваливался в асфальт
	_make_wheel("WheelFL", Vector3(-0.96, 0.62, 1.72), true, false)
	_make_wheel("WheelFR", Vector3(0.96, 0.62, 1.72), true, false)
	_make_wheel("WheelRL", Vector3(-0.96, 0.62, -1.72), false, true)
	_make_wheel("WheelRR", Vector3(0.96, 0.62, -1.72), false, true)

func _make_wheel(wname: String, pos: Vector3, is_steer: bool, is_drive: bool) -> VehicleWheel3D:
	var w := VehicleWheel3D.new()
	w.name = wname
	w.position = pos
	w.use_as_steering = is_steer
	w.use_as_traction = is_drive
	w.wheel_radius = 0.48
	w.wheel_rest_length = 0.22
	w.wheel_friction_slip = 3.4
	w.suspension_travel = 0.26
	w.suspension_stiffness = 78.0
	w.suspension_max_force = 22000.0
	w.damping_compression = 4.6
	w.damping_relaxation = 6.2
	w.wheel_roll_influence = 0.08
	add_child(w)
	return w

func _load_raptor_model() -> void:
	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	add_child(_body_pivot)

	var packed: PackedScene = load(model_path) as PackedScene
	if packed == null and ResourceLoader.exists("res://assets/models/ford_f150_raptor_police.glb"):
		packed = load("res://assets/models/ford_f150_raptor_police.glb") as PackedScene
	if packed == null:
		push_warning("RaptorVehicle: модель не найдена — " + model_path)
		visible = false
		set_physics_process(false)
		return

	_model_root = packed.instantiate() as Node3D
	_model_root.name = "FordRaptorGLB"
	_body_pivot.add_child(_model_root)

	# Автовыравнивание по нижней точке AABB, чтобы колёса стояли РОВНО на асфальте
	var aabb := _calc_aabb(_model_root)
	if aabb.size.length() > 0.1:
		var scale_f: float = target_length_m / maxf(maxf(aabb.size.x, aabb.size.z), 0.1)
		scale_f = clampf(scale_f, 0.5, 2.0)
		_model_root.scale = Vector3.ONE * scale_f
		_model_root.position.y = -aabb.position.y * scale_f + 0.06

	_model_root.rotation.y = PI # перед модели смотрел в -Z: отсюда «газ = назад»
	_anim_player = _find_anim_player(_model_root)
	_door_fl = _find_node(_model_root, "door_dside_f")
	_door_fr = _find_node(_model_root, "door_pside_f")
	_door_rl = _find_node(_model_root, "door_dside_r")
	_door_rr = _find_node(_model_root, "door_pside_r")
	_bonnet = _find_node(_model_root, "bonnet")
	_boot = _find_node(_model_root, "boot")
	_steering_wheel = _find_node(_model_root, "steeringwheel")

	if _door_fl != null:
		_door_fl_rest_rot = _door_fl.rotation
	if _steering_wheel != null:
		_steer_wheel_rest_rot = _steering_wheel.rotation

	_collect_parts(_model_root)

	# У всех деталей GLB ось в центре машины — ставим правильные оси (колёса, петли)
	var wf: Array[Node3D] = []
	var wr: Array[Node3D] = []
	for w in _wheel_meshes_front + _wheel_meshes_rear:
		if _part_box(w).size == Vector3.ZERO:
			continue
		var box: AABB = _part_box(w)
		var p: Node3D = _hinge(w, box.get_center())
		if box.get_center().z < 0.0:
			wf.append(p)
		else:
			wr.append(p)
	_wheel_meshes_front = wf
	_wheel_meshes_rear = wr
	# петля: доли габарита по x, y, z
	_door_fl = _hinge_at(_door_fl, Vector3(0.1, 0.5, 0.05))
	_bonnet = _hinge_at(_bonnet, Vector3(0.5, 0.95, 1.0))
	_boot = _hinge_at(_boot, Vector3(0.5, 0.0, 0.0))
	if _steering_wheel != null:
		_steering_wheel = _hinge(_steering_wheel, _part_box(_steering_wheel).get_center())
	_door_fl_rest_rot = Vector3.ZERO
	_steer_wheel_rest_rot = Vector3.ZERO

func _calc_aabb(node: Node3D) -> AABB:
	var result := AABB()
	var first: bool = true
	var stack: Array = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			var mi := cur as MeshInstance3D
			var m_aabb := mi.mesh.get_aabb()
			var rel: Transform3D = node.global_transform.affine_inverse() * mi.global_transform if node.is_inside_tree() else mi.transform
			var tr_aabb := rel * m_aabb
			if first:
				result = tr_aabb
				first = false
			else:
				result = result.merge(tr_aabb)
		for ch in cur.get_children():
			stack.append(ch)
	return result

func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var f := _find_anim_player(c)
		if f != null:
			return f
	return null

func _part_box(n: Node3D) -> AABB:
	var inv: Transform3D = _model_root.global_transform.affine_inverse()
	var list: Array = n.find_children("*", "MeshInstance3D", true, false)
	if n is MeshInstance3D:
		list.append(n)
	var box := AABB()
	var first := true
	for m in list:
		var b: AABB = (inv * m.global_transform) * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box

func _hinge(n: Node3D, at: Vector3) -> Node3D:
	var p := Node3D.new()
	_model_root.add_child(p)
	p.position = at
	n.reparent(p)
	return p

func _hinge_at(n: Node3D, k: Vector3) -> Node3D:
	if n == null:
		return null
	var box: AABB = _part_box(n)
	return _hinge(n, box.position + box.size * k)

var _hood_open := false
var _trunk_open := false
var _look_idle := 0.0

func toggle_hood() -> void:
	_hood_open = not _hood_open
	_swing(_bonnet, 50.0 if _hood_open else 0.0)

func toggle_trunk() -> void:
	_trunk_open = not _trunk_open
	_swing(_boot, 85.0 if _trunk_open else 0.0)

func _swing(n: Node3D, deg: float) -> void:
	if n != null:
		create_tween().tween_property(n, "rotation:x", deg_to_rad(deg), 0.45).set_trans(Tween.TRANS_CUBIC)
		_audio.play_door(deg > 0.0)

func orbit(rel: Vector2) -> void:
	_look_idle = 0.0
	_cam_pivot.rotation.y -= rel.x * 0.006
	_cam_pivot.rotation.x = clampf(_cam_pivot.rotation.x + rel.y * 0.004, -0.25, 0.55)

func _collect_parts(root: Node) -> void:
	for c in root.get_children():
		var nl: String = c.name.to_lower()
		if c is Node3D and "wheel" in nl and not ("steering" in nl):
			if "lf" in nl or "rf" in nl or "_f" in nl:
				_wheel_meshes_front.append(c as Node3D)
			else:
				_wheel_meshes_rear.append(c as Node3D)
		if c is MeshInstance3D:
			if "brakelight" in nl or "taillight" in nl:
				_brake_lights.append(c as MeshInstance3D)
			elif "reversinglight" in nl:
				_reverse_lights.append(c as MeshInstance3D)
		_collect_parts(c)

func _find_node(root: Node, key: String) -> Node3D:
	var kl: String = key.to_lower()
	for c in root.get_children():
		if c is Node3D and kl in c.name.to_lower():
			return c as Node3D
		var found := _find_node(c, key)
		if found != null:
			return found
	return null

func _build_seat_and_camera() -> void:
	_exit_point = Node3D.new()
	_exit_point.position = Vector3(1.95, 0.25, 0.35)
	add_child(_exit_point)

	_cam_pivot = Node3D.new()
	_cam_pivot.position = Vector3(0.0, 2.65, 0.0)
	add_child(_cam_pivot)

	# Камера смотрит СЗАДИ на машину и вперёд по ходу движения
	_cam = Camera3D.new()
	_cam.position = Vector3(0.0, 1.55, -8.2)
	_cam.look_at_from_position(Vector3(0.0, 1.55, -8.2), Vector3(0.0, 0.25, 3.0), Vector3.UP)
	_cam.fov = 60.0
	_cam.current = false
	_cam_pivot.add_child(_cam)

var _driver_layer: int = 2
var _driver_mask: int = 5
var _flip_time: float = 0.0

func _safe_exit_position() -> Vector3:
	var from: Vector3 = global_position + Vector3.UP
	for off in [_exit_point.position, Vector3(-1.95, 0.25, 0.35), Vector3(0.0, 0.25, -3.8)]:
		var to: Vector3 = to_global(off)
		var q := PhysicsRayQueryParameters3D.create(from, Vector3(to.x, from.y, to.z), 1)
		if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			return to
	return global_position + Vector3.UP * 3.0

func _physics_process(delta: float) -> void:
	if drive_state == DriveState.DRIVING and is_instance_valid(_driver_node):
		# водитель едет вместе с машиной: полиция и розыск видят настоящую позицию
		_driver_node.global_position = global_position
		if _driver_node is Player and _driver_node.is_dead:
			linear_velocity *= 0.2
			speed_kmh = 0.0
			try_exit()
	# перевернулись — ставим на колёса через 2 секунды
	_flip_time = _flip_time + delta if global_basis.y.y < 0.3 and linear_velocity.length() < 2.0 else 0.0
	if _flip_time > 2.0:
		_flip_time = 0.0
		global_transform = Transform3D(Basis(Vector3.UP, global_rotation.y), global_position + Vector3.UP * 1.2)
		angular_velocity = Vector3.ZERO
	var speed_ms: float = linear_velocity.length()
	var fwd_sign: float = 1.0 if linear_velocity.dot(global_transform.basis.z) >= 0.0 else -1.0
	speed_kmh = speed_ms * 3.6
	var accel_ms: float = (speed_ms - _prev_speed_ms) / maxf(delta, 0.001)
	_prev_speed_ms = speed_ms

	# Вращаем реальные меши колёс модели пропорционально скорости
	if speed_ms > 0.05:
		_wheel_spin += (speed_ms * fwd_sign / 0.48) * delta
	for wf in _wheel_meshes_front:
		wf.rotation.x = -_wheel_spin
		wf.rotation.y = _current_steer
	for wr in _wheel_meshes_rear:
		wr.rotation.x = -_wheel_spin

	# камера плавно возвращается назад, когда едем и не крутим её
	_look_idle += delta
	if _look_idle > 2.0 and speed_ms > 3.0:
		_cam_pivot.rotation.y = lerp_angle(_cam_pivot.rotation.y, 0.0, delta * 2.0)
		_cam_pivot.rotation.x = lerpf(_cam_pivot.rotation.x, 0.0, delta * 2.0)

	if speed_ms > 1.0:
		apply_central_force(-linear_velocity.normalized() * (speed_ms * speed_ms * drag_coeff * mass))
		apply_central_force(Vector3.DOWN * (speed_ms * speed_ms * downforce_coeff * mass))

	if drive_state != DriveState.DRIVING:
		engine_force = 0.0
		brake = max_handbrake_force * 0.65
		steering = move_toward(steering, 0.0, delta * 3.5)
		rpm = move_toward(rpm, idle_rpm, delta * 900.0)
		_audio.update_engine(rpm, max_rpm, 0.0)
		return

	var speed_t: float = clampf(speed_kmh / 120.0, 0.0, 1.0)
	var max_steer_rad: float = deg_to_rad(lerpf(max_steer_low_speed_deg, max_steer_high_speed_deg, speed_t))
	_current_steer = move_toward(_current_steer, steer_input * max_steer_rad, delta * steer_response)
	steering = _current_steer

	var forward_speed: float = linear_velocity.dot(global_transform.basis.z)
	if current_gear == Gear.D and brake_input > 0.5 and throttle_input < 0.1 and forward_speed < 0.8:
		current_gear = Gear.R
	elif current_gear == Gear.R and throttle_input > 0.1 and forward_speed > -0.8:
		current_gear = Gear.D
	if current_gear == Gear.D:
		auto_gear_index = clampi(int(speed_kmh / 28.0), 0, gear_ratios.size() - 1)
		var g_ratio: float = gear_ratios[auto_gear_index]
		var torque_norm: float = _torque_curve(rpm / max_rpm)
		var eff_force: float = throttle_input * max_engine_force * torque_norm * (g_ratio / gear_ratios[0])
		if speed_kmh >= max_speed_kmh:
			eff_force = 0.0
		engine_force = eff_force
		rpm = lerpf(rpm, clampf(idle_rpm + (speed_kmh * g_ratio * 22.0) + throttle_input * 950.0, idle_rpm, max_rpm), delta * 6.5)
	elif current_gear == Gear.R:
		engine_force = -brake_input * max_engine_force * 0.60 if speed_kmh < 30.0 else 0.0
		rpm = lerpf(rpm, clampf(idle_rpm + speed_kmh * 85.0 + throttle_input * 700.0, idle_rpm, max_rpm), delta * 6.5)
	else:
		engine_force = 0.0
		rpm = lerpf(rpm, idle_rpm + throttle_input * 1800.0, delta * 6.0)

	if handbrake_input:
		brake = max_handbrake_force
	elif current_gear == Gear.R:
		brake = throttle_input * max_brake_force
	elif brake_input > 0.05:
		brake = brake_input * max_brake_force
	else:
		brake = 0.0

	if _body_pivot != null:
		var target_roll: float = -steer_input * speed_t * deg_to_rad(body_roll_deg)
		var target_pitch: float = clampf(-accel_ms * 0.007, -deg_to_rad(body_pitch_deg), deg_to_rad(body_pitch_deg))
		_smooth_roll = lerpf(_smooth_roll, target_roll, delta * 5.2)
		_smooth_pitch = lerpf(_smooth_pitch, target_pitch, delta * 5.2)
		_body_pivot.rotation = Vector3(_smooth_pitch, 0.0, _smooth_roll)

	if _steering_wheel != null:
		_steering_wheel.rotation = _steer_wheel_rest_rot + Vector3(0.0, 0.0, _current_steer * 7.5)

	_update_lights()
	_audio.update_engine(rpm, max_rpm, throttle_input)
	speed_changed.emit(speed_kmh, rpm, _get_gear_label())

func _torque_curve(rpm_norm: float) -> float:
	if rpm_norm < 0.30:
		return lerpf(0.70, 1.0, rpm_norm / 0.30)
	if rpm_norm < 0.82:
		return 1.0
	return lerpf(1.0, 0.74, (rpm_norm - 0.82) / 0.18)

func _update_lights() -> void:
	var braking: bool = brake_input > 0.08 or handbrake_input
	for m in _brake_lights:
		m.visible = braking
	for m in _reverse_lights:
		m.visible = current_gear == Gear.R

func _get_gear_label() -> String:
	match current_gear:
		Gear.P: return "P"
		Gear.R: return "R"
		Gear.N: return "N"
		Gear.D: return "D%d" % (auto_gear_index + 1)
	return "P"

func toggle_driver_door(open: bool) -> void:
	_audio.play_door(open)
	if _door_fl != null:
		var tw := create_tween()
		# Левая водительская дверь открывается НАРУЖУ (отрицательный угол вокруг Y)
		var target_y: float = _door_fl_rest_rot.y + (deg_to_rad(-54.0) if open else 0.0)
		tw.tween_property(_door_fl, "rotation:y", target_y, 0.40).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	door_state_changed.emit("FL", open)

func try_enter(driver: Node3D) -> bool:
	if drive_state != DriveState.PARKED or driver == null:
		return false
	if global_position.distance_to(driver.global_position) > interact_distance + 2.2:
		return false
	_driver_node = driver
	drive_state = DriveState.ENTERING
	if driver is Player:
		driver.vehicle = self
		driver.is_fire_held = false
		driver.is_aiming = false
		driver.is_crouching = false
		driver.stick_input = Vector2.ZERO
		driver.velocity = Vector3.ZERO
		driver.camera_rig.is_aiming = false
		driver.camera_rig.is_crouching = false
	toggle_driver_door(true)
	await get_tree().create_timer(0.42).timeout
	driver.visible = false
	driver.set_physics_process(false)
	_driver_layer = driver.collision_layer
	_driver_mask = driver.collision_mask
	driver.collision_layer = 0
	driver.collision_mask = 0
	toggle_driver_door(false)
	await get_tree().create_timer(0.32).timeout
	drive_state = DriveState.DRIVING
	current_gear = Gear.D
	if _cam != null:
		_cam.current = true
	driver_entered.emit(driver)
	return true

func try_exit() -> bool:
	if drive_state != DriveState.DRIVING or _driver_node == null or speed_kmh > max_exit_speed_kmh:
		return false
	drive_state = DriveState.EXITING
	current_gear = Gear.P
	throttle_input = 0.0
	brake_input = 0.0
	steer_input = 0.0
	handbrake_input = false
	toggle_driver_door(true)
	await get_tree().create_timer(0.42).timeout
	if is_instance_valid(_driver_node):
		_driver_node.global_position = _safe_exit_position()
		_driver_node.collision_layer = _driver_layer
		_driver_node.collision_mask = _driver_mask
		if _driver_node is Player:
			_driver_node.vehicle = null
			_driver_node.camera_rig.camera.current = true
		_driver_node.visible = true
		_driver_node.set_physics_process(true)
	toggle_driver_door(false)
	if _cam != null:
		_cam.current = false
	var exited := _driver_node
	_driver_node = null
	drive_state = DriveState.PARKED
	driver_exited.emit(exited)
	return true
