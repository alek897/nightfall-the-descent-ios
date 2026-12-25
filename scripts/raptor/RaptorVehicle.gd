class_name RaptorVehicle
extends VehicleBody3D

## Полная физика и анимации Ford F-150 Raptor (Godot 4.3, iOS 60 FPS).
## Автоматически привязывает реальные ноды из ford_f150_raptor.glb:
## - door_dside_f_28_57 (водительская дверь), door_pside_f_23_81, door_dside_r_31_67, door_pside_r_26_91
## - bonnet_22_24 (капот), boot_21_26 (борт кузова), steeringwheel_35_168 (руль)
## - headlight_*, brakelight_*, taillight_*, reversinglight_*, indicator_*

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
@export var max_engine_force: float = 4200.0
@export var max_brake_force: float = 95.0
@export var max_handbrake_force: float = 160.0
@export var final_drive_ratio: float = 4.10
@export var gear_ratios: Array[float] = [4.17, 2.34, 1.52, 1.14, 0.86, 0.69]
@export var reverse_ratio: float = 3.40
@export var idle_rpm: float = 780.0
@export var max_rpm: float = 5800.0
@export var max_speed_kmh: float = 182.0

@export_group("Рулевое управление")
@export var max_steer_low_speed_deg: float = 34.0
@export var max_steer_high_speed_deg: float = 14.0
@export var steer_response: float = 6.2

@export_group("Аэродинамика и инерция кузова")
@export var drag_coeff: float = 0.0022
@export var downforce_coeff: float = 0.0018
@export var body_roll_deg: float = 4.5
@export var body_pitch_deg: float = 3.2

@export_group("Посадка / высадка")
@export var interact_distance: float = 3.2
@export var max_exit_speed_kmh: float = 3.5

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
var _steering_wheel: Node3D = null
var _door_fl: Node3D = null
var _door_fr: Node3D = null
var _door_rl: Node3D = null
var _door_rr: Node3D = null
var _bonnet: Node3D = null
var _boot: Node3D = null
var _brake_lights: Array[MeshInstance3D] = []
var _head_lights: Array[MeshInstance3D] = []
var _reverse_lights: Array[MeshInstance3D] = []

var _wheels_fl: VehicleWheel3D
var _wheels_fr: VehicleWheel3D
var _wheels_rl: VehicleWheel3D
var _wheels_rr: VehicleWheel3D

var _door_fl_open: bool = false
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
var _seat_point: Node3D = null
var _exit_point: Node3D = null

func _ready() -> void:
	# Реальная масса Ford F-150 Raptor ~ 2500 кг
	mass = 2500.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.35, 0.15)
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
	box.size = Vector3(2.15, 1.55, 5.45)
	col.shape = box
	col.position = Vector3(0.0, 1.05, 0.0)
	add_child(col)

func _build_wheels() -> void:
	# Параметры подвески Ford Raptor: большой ход ~30 см (rest_length 0.32 м)
	_wheels_fl = _make_wheel("WheelFL", Vector3(-0.98, 0.58, 1.78), true, false)
	_wheels_fr = _make_wheel("WheelFR", Vector3(0.98, 0.58, 1.78), true, false)
	_wheels_rl = _make_wheel("WheelRL", Vector3(-0.98, 0.58, -1.78), false, true)
	_wheels_rr = _make_wheel("WheelRR", Vector3(0.98, 0.58, -1.78), false, true)

func _make_wheel(wname: String, pos: Vector3, is_steer: bool, is_drive: bool) -> VehicleWheel3D:
	var w := VehicleWheel3D.new()
	w.name = wname
	w.position = pos
	w.use_as_steering = is_steer
	w.use_as_traction = is_drive
	w.wheel_radius = 0.44
	w.wheel_rest_length = 0.30
	w.wheel_friction_slip = 3.2
	w.suspension_travel = 0.32
	w.suspension_stiffness = 62.0
	w.suspension_max_force = 14000.0
	w.damping_compression = 3.8
	w.damping_relaxation = 5.2
	w.wheel_roll_influence = 0.12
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
		push_warning("RaptorVehicle: модель не найдена по пути " + model_path + " — скрываем заглушку.")
		visible = false
		set_physics_process(false)
		return

	_model_root = packed.instantiate() as Node3D
	_model_root.name = "FordRaptorGLB"
	_body_pivot.add_child(_model_root)

	# Привязка реальных нод из ford_f150_raptor.glb
	_door_fl = _find_node_exact_or_partial(_model_root, "door_dside_f")
	_door_fr = _find_node_exact_or_partial(_model_root, "door_pside_f")
	_door_rl = _find_node_exact_or_partial(_model_root, "door_dside_r")
	_door_rr = _find_node_exact_or_partial(_model_root, "door_pside_r")
	_bonnet = _find_node_exact_or_partial(_model_root, "bonnet")
	_boot = _find_node_exact_or_partial(_model_root, "boot")
	_steering_wheel = _find_node_exact_or_partial(_model_root, "steeringwheel")

	if _door_fl != null:
		_door_fl_rest_rot = _door_fl.rotation
	if _steering_wheel != null:
		_steer_wheel_rest_rot = _steering_wheel.rotation

	_collect_lights(_model_root)

func _collect_lights(root: Node) -> void:
	for c in root.get_children():
		if c is MeshInstance3D:
			var nl: String = c.name.to_lower()
			if "brakelight" in nl or "taillight" in nl:
				_brake_lights.append(c as MeshInstance3D)
			elif "headlight" in nl:
				_head_lights.append(c as MeshInstance3D)
			elif "reversinglight" in nl:
				_reverse_lights.append(c as MeshInstance3D)
		_collect_lights(c)

func _find_node_exact_or_partial(root: Node, key: String) -> Node3D:
	var kl: String = key.to_lower()
	for c in root.get_children():
		if c is Node3D and kl in c.name.to_lower():
			return c as Node3D
		var found: Node3D = _find_node_exact_or_partial(c, key)
		if found != null:
			return found
	return null

func _build_seat_and_camera() -> void:
	_seat_point = Node3D.new()
	_seat_point.name = "DriverSeatPoint"
	_seat_point.position = Vector3(-0.55, 1.15, 0.35)
	add_child(_seat_point)

	_exit_point = Node3D.new()
	_exit_point.name = "DriverExitPoint"
	_exit_point.position = Vector3(-1.85, 0.15, 0.35)
	add_child(_exit_point)

	_cam_pivot = Node3D.new()
	_cam_pivot.position = Vector3(0.0, 2.2, 0.0)
	add_child(_cam_pivot)

	_cam = Camera3D.new()
	_cam.position = Vector3(0.0, 1.35, -7.8)
	_cam.look_at_from_position(Vector3(0.0, 1.35, -7.8), Vector3(0.0, 0.3, 1.2), Vector3.UP)
	_cam.fov = 58.0
	_cam.current = false
	_cam_pivot.add_child(_cam)

func _physics_process(delta: float) -> void:
	var speed_ms: float = linear_velocity.length()
	speed_kmh = speed_ms * 3.6
	var accel_ms: float = (speed_ms - _prev_speed_ms) / maxf(delta, 0.001)
	_prev_speed_ms = speed_ms

	# Аэродинамика: сопротивление воздуха и лёгкая прижимная сила пикапа
	if speed_ms > 1.0:
		var drag_force: Vector3 = -linear_velocity.normalized() * (speed_ms * speed_ms * drag_coeff * mass)
		apply_central_force(drag_force)
		apply_central_force(Vector3.DOWN * (speed_ms * speed_ms * downforce_coeff * mass))

	if drive_state != DriveState.DRIVING:
		engine_force = 0.0
		brake = max_handbrake_force * 0.65
		steering = move_toward(steering, 0.0, delta * 3.5)
		rpm = move_toward(rpm, idle_rpm, delta * 900.0)
		_audio.update_engine(rpm, max_rpm, 0.0)
		return

	# Переменное передаточное отношение руля (меньше угол на высокой скорости)
	var speed_t: float = clampf(speed_kmh / 120.0, 0.0, 1.0)
	var max_steer_rad: float = deg_to_rad(lerpf(max_steer_low_speed_deg, max_steer_high_speed_deg, speed_t))
	_current_steer = move_toward(_current_steer, steer_input * max_steer_rad, delta * steer_response)
	steering = _current_steer

	# Автоматическая 6-ступенчатая КПП (D)
	if current_gear == Gear.D:
		var target_gear: int = clampi(int(speed_kmh / 28.0), 0, gear_ratios.size() - 1)
		auto_gear_index = target_gear
		var g_ratio: float = gear_ratios[auto_gear_index]
		var torque_norm: float = _torque_curve(rpm / max_rpm)
		var eff_force: float = throttle_input * max_engine_force * torque_norm * (g_ratio / gear_ratios[0]) * (final_drive_ratio / 4.10)
		if speed_kmh >= max_speed_kmh:
			eff_force = 0.0
		engine_force = eff_force
		rpm = lerpf(rpm, clampf(idle_rpm + (speed_kmh * g_ratio * 22.0) + throttle_input * 950.0, idle_rpm, max_rpm), delta * 6.5)
	elif current_gear == Gear.R:
		engine_force = -throttle_input * max_engine_force * 0.58 * (reverse_ratio / gear_ratios[0])
		rpm = lerpf(rpm, clampf(idle_rpm + speed_kmh * 85.0 + throttle_input * 700.0, idle_rpm, max_rpm), delta * 6.5)
	else:
		engine_force = 0.0
		rpm = lerpf(rpm, idle_rpm + throttle_input * 1800.0, delta * 6.0)

	# Тормоза + ABS-импульс + ручник
	if handbrake_input:
		brake = max_handbrake_force
	elif brake_input > 0.05:
		var abs_pulse: float = 0.90 + 0.10 * sin(Time.get_ticks_msec() * 0.04) if speed_kmh > 25.0 else 1.0
		brake = brake_input * max_brake_force * abs_pulse
	else:
		brake = 0.0

	# Визуальный крен и клевки кузова относительно шасси
	if _body_pivot != null:
		var target_roll: float = -steer_input * speed_t * deg_to_rad(body_roll_deg)
		var target_pitch: float = clampf(-accel_ms * 0.008, -deg_to_rad(body_pitch_deg), deg_to_rad(body_pitch_deg))
		_smooth_roll = lerpf(_smooth_roll, target_roll, delta * 5.2)
		_smooth_pitch = lerpf(_smooth_pitch, target_pitch, delta * 5.2)
		_body_pivot.rotation = Vector3(_smooth_pitch, 0.0, _smooth_roll)

	# Поворот рулевого колеса в салоне синхронно с рулём
	if _steering_wheel != null:
		_steering_wheel.rotation = _steer_wheel_rest_rot + Vector3(0.0, 0.0, -_current_steer * 8.5)

	_update_lights()
	_audio.update_engine(rpm, max_rpm, throttle_input)
	speed_changed.emit(speed_kmh, rpm, _get_gear_label())

func _torque_curve(rpm_norm: float) -> float:
	# Эластичная кривая EcoBoost V6 Twin-Turbo: мощная полка с 0.3 до 0.85
	if rpm_norm < 0.30:
		return lerpf(0.68, 1.0, rpm_norm / 0.30)
	if rpm_norm < 0.82:
		return 1.0
	return lerpf(1.0, 0.72, (rpm_norm - 0.82) / 0.18)

func _update_lights() -> void:
	var braking: bool = brake_input > 0.08 or handbrake_input
	for m in _brake_lights:
		m.visible = braking
	var reversing: bool = current_gear == Gear.R
	for m in _reverse_lights:
		m.visible = reversing

func _get_gear_label() -> String:
	match current_gear:
		Gear.P: return "P"
		Gear.R: return "R"
		Gear.N: return "N"
		Gear.D: return "D%d" % (auto_gear_index + 1)
	return "P"

func toggle_driver_door(open: bool) -> void:
	_door_fl_open = open
	_audio.play_door(open)
	if _door_fl != null:
		var tw := create_tween()
		var target_y: float = _door_fl_rest_rot.y + (deg_to_rad(58.0) if open else 0.0)
		tw.tween_property(_door_fl, "rotation:y", target_y, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	door_state_changed.emit("FL", open)

func try_enter(driver: Node3D) -> bool:
	if drive_state != DriveState.PARKED or driver == null:
		return false
	if global_position.distance_to(driver.global_position) > interact_distance + 1.8:
		return false
	_driver_node = driver
	drive_state = DriveState.ENTERING
	toggle_driver_door(true)
	await get_tree().create_timer(0.42).timeout
	driver.visible = false
	if driver.has_method("set_physics_process"):
		driver.set_physics_process(false)
	toggle_driver_door(false)
	await get_tree().create_timer(0.32).timeout
	drive_state = DriveState.DRIVING
	current_gear = Gear.D
	if _cam != null:
		_cam.current = true
	driver_entered.emit(driver)
	return true

func try_exit() -> bool:
	if drive_state != DriveState.DRIVING or speed_kmh > max_exit_speed_kmh:
		return false
	drive_state = DriveState.EXITING
	current_gear = Gear.P
	toggle_driver_door(true)
	await get_tree().create_timer(0.42).timeout
	if is_instance_valid(_driver_node):
		_driver_node.global_position = _exit_point.global_position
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

func set_gear(g: Gear) -> void:
	current_gear = g
