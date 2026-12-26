class_name CameraRig
extends Node3D

## Камера 3-го лица 1в1 как на втором видео: всегда чётко за игроком, не дёргается и не убегает
@export_group("Presets")
@export var preset_distances: PackedFloat32Array = PackedFloat32Array([1.65, 1.94, 2.4])
@export var preset_shoulders: PackedFloat32Array = PackedFloat32Array([0.38, 0.35, 0.25])
@export var preset_heights: PackedFloat32Array = PackedFloat32Array([1.6, 1.65, 1.75])
@export var preset_default_pitches_deg: PackedFloat32Array = PackedFloat32Array([-4.0, -6.0, -11.0])
@export_range(0, 2, 1) var default_preset_index: int = 1

@export_group("Rotation & Limits")
@export var min_pitch_deg: float = -45.0
@export var max_pitch_deg: float = 32.0
@export var sensitivity_x: float = 1.0
@export var sensitivity_y: float = 0.85
@export var invert_y: bool = false

@export_group("FOV & Aim")
@export var fov_idle_walk: float = 50.0
@export var fov_jog: float = 51.0
@export var fov_sprint: float = 54.0
@export var fov_aim: float = 40.0
@export var fov_transition_time: float = 0.25
@export var sprint_extra_distance: float = 0.28
@export var aim_distance: float = 1.7
@export var aim_shoulder: float = 0.56
@export var crouch_height_offset: float = -0.44

@export_group("Smooth Follow")
@export var follow_k_horizontal: float = 34.0
@export var follow_k_vertical: float = 22.0
@export var auto_return_delay: float = 1.0
# Доворачиваем только при движении вперёд/по диагонали (< 85°),
# чтобы камера НИКОГДА не крутилась на 180° при шаге на камеру!
@export var auto_return_max_stick_angle_deg: float = 85.0
@export var follow_yaw_walk: float = 1.4
@export var follow_yaw_jog: float = 2.4
@export var follow_yaw_sprint: float = 3.2
@export var auto_return_pitch_k: float = 1.8

@export_group("Collision & Bobbing")
@export var spring_arm_radius: float = 0.16
@export var camera_near: float = 0.05
@export var collision_pull_out_k: float = 6.5
@export var world_collision_mask: int = 1
@export var enable_bobbing: bool = true
@export var bob_amplitude_walk: float = 0.010
@export var bob_amplitude_sprint: float = 0.022
@export var bob_freq_walk: float = 7.6
@export var bob_freq_sprint: float = 11.4

@onready var yaw_node: Node3D = $Yaw
@onready var pitch_node: Node3D = $Yaw/Pitch
@onready var shoulder_node: Node3D = $Yaw/Pitch/Shoulder
@onready var spring_arm: SpringArm3D = $Yaw/Pitch/Shoulder/SpringArm3D
@onready var camera: Camera3D = $Yaw/Pitch/Shoulder/Camera3D

## Позиция персонажа на экране (доля ширины слева), одинакова на любом айфоне
@export var screen_x_normal: float = 0.37
@export var screen_x_aim: float = 0.24
var melee_time: float = 0.0
var current_preset: int = 1
var yaw_rad: float = 0.0
var pitch_rad: float = deg_to_rad(-7.5)
var override_distance: float = -1.0
var override_shoulder: float = -999.0
var override_height: float = -1.0
var override_fov: float = -1.0

var is_aiming: bool = false
var is_crouching: bool = false
var is_free_look: bool = false

var _target_player: CharacterBody3D = null
var _pending_look_delta_deg: Vector2 = Vector2.ZERO
var _smooth_look_deg: Vector2 = Vector2.ZERO
var _time_since_swipe: float = 10.0
var _current_arm_length: float = 2.40
var _current_shoulder_x: float = 0.35
var _current_crouch_y: float = 0.0
var _current_pivot_pos: Vector3 = Vector3.ZERO
var _current_fov: float = 52.0
var _bob_phase: float = 0.0
var _recoil_pitch: float = 0.0
var _initialized: bool = false

func _ready() -> void:
	top_level = true
	current_preset = clampi(default_preset_index, 0, 2)
	pitch_rad = deg_to_rad(preset_default_pitches_deg[current_preset])

	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.near = camera_near
	camera.fov = fov_idle_walk
	camera.current = true
	_current_fov = fov_idle_walk

	var sphere := SphereShape3D.new()
	sphere.radius = spring_arm_radius
	spring_arm.shape = sphere
	spring_arm.collision_mask = world_collision_mask
	spring_arm.spring_length = _get_target_distance(false)
	_current_arm_length = spring_arm.spring_length
	_current_shoulder_x = _get_target_shoulder()

func setup(player_body: CharacterBody3D) -> void:
	_target_player = player_body
	if _target_player != null:
		spring_arm.add_excluded_object(_target_player.get_rid())
		_current_pivot_pos = _target_player.global_position + Vector3(0.0, _get_target_height(), 0.0)
		global_position = _current_pivot_pos
		yaw_rad = 0.0
		pitch_rad = deg_to_rad(preset_default_pitches_deg[current_preset])
		_apply_rig_transforms(0.0, false)
		_initialized = true

func add_recoil(amount_deg: float = 0.85) -> void:
	_recoil_pitch = clampf(_recoil_pitch + deg_to_rad(amount_deg), 0.0, deg_to_rad(4.5))
	yaw_rad += deg_to_rad(randf_range(-0.22, 0.22))

func punch(heavy: bool) -> void:
	add_recoil(3.0 if heavy else 1.5)
	_current_fov -= 5.0 if heavy else 2.5

func queue_look_delta_deg(delta_deg: Vector2) -> void:
	var sm_sens: float = clampf(SettingsManager.look_sensitivity / 60.0, 0.35, 2.2)
	var dy: float = -delta_deg.y if invert_y else delta_deg.y
	_pending_look_delta_deg += Vector2(delta_deg.x * sensitivity_x * sm_sens, dy * sensitivity_y * sm_sens)

func cycle_preset() -> int:
	current_preset = (current_preset + 1) % 3
	override_distance = -1.0
	override_shoulder = -999.0
	override_height = -1.0
	return current_preset

func set_preset(index: int) -> void:
	current_preset = clampi(index, 0, 2)
	override_distance = -1.0
	override_shoulder = -999.0
	override_height = -1.0

func get_preset_number() -> int:
	return current_preset + 1

func get_yaw_rad() -> float:
	return yaw_rad

func get_active_distance() -> float:
	return override_distance if override_distance > 0.0 else preset_distances[current_preset]

func get_active_shoulder() -> float:
	return override_shoulder if override_shoulder > -100.0 else preset_shoulders[current_preset]

func get_active_height() -> float:
	return override_height if override_height > 0.0 else preset_heights[current_preset]

func get_active_default_pitch_deg() -> float:
	return preset_default_pitches_deg[current_preset]

func step_camera(
	delta: float,
	stick_input: Vector2,
	gait_mode: int,
	horizontal_speed: float,
	move_dir_world: Vector3
) -> void:
	if _target_player == null:
		return
	if not _initialized:
		setup(_target_player)

	# 1. Плавный ручной свайп камеры
	if _pending_look_delta_deg.length_squared() > 0.00001:
		_smooth_look_deg = _smooth_look_deg.lerp(_pending_look_delta_deg, 1.0 - exp(-26.0 * delta))
		_pending_look_delta_deg = Vector2.ZERO
		_time_since_swipe = 0.0
	else:
		_smooth_look_deg = _smooth_look_deg.lerp(Vector2.ZERO, 1.0 - exp(-18.0 * delta))
		_time_since_swipe += delta

	if _smooth_look_deg.length_squared() > 0.00001:
		yaw_rad -= deg_to_rad(_smooth_look_deg.x)
		pitch_rad = clampf(
			pitch_rad - deg_to_rad(_smooth_look_deg.y),
			deg_to_rad(min_pitch_deg),
			deg_to_rad(max_pitch_deg)
		)

	_recoil_pitch = lerpf(_recoil_pitch, 0.0, 1.0 - exp(-16.0 * delta))

	var target_crouch_y: float = crouch_height_offset if is_crouching else 0.0
	_current_crouch_y = lerpf(_current_crouch_y, target_crouch_y, 1.0 - exp(-12.0 * delta))

	# 2. Жёстко-плавная привязка точки опоры к игроку (персонаж НИКОГДА не убегает от камеры)
	var desired_pivot: Vector3 = _target_player.global_position + Vector3(0.0, (1.55 if is_aiming else _get_target_height()) + _current_crouch_y, 0.0)
	_current_pivot_pos.x = lerpf(_current_pivot_pos.x, desired_pivot.x, 1.0 - exp(-follow_k_horizontal * delta))
	_current_pivot_pos.z = lerpf(_current_pivot_pos.z, desired_pivot.z, 1.0 - exp(-follow_k_horizontal * delta))
	_current_pivot_pos.y = lerpf(_current_pivot_pos.y, desired_pivot.y, 1.0 - exp(-follow_k_vertical * delta))
	global_position = _current_pivot_pos

	# 3. Мягкое выравнивание за спиной ТОЛЬКО при движении вперёд/диагонально
	var is_moving: bool = horizontal_speed > 0.25 and stick_input.length() > 0.16
	if not is_free_look and not is_aiming and is_moving and _time_since_swipe >= auto_return_delay:
		var stick_norm: Vector2 = stick_input.normalized()
		var dot_fwd: float = clampf(stick_norm.dot(Vector2(0.0, -1.0)), -1.0, 1.0)
		var stick_angle_deg: float = rad_to_deg(acos(dot_fwd))
		if stick_angle_deg <= auto_return_max_stick_angle_deg and move_dir_world.length_squared() > 0.01:
			var k_yaw: float = follow_yaw_walk
			if gait_mode == 1:
				k_yaw = follow_yaw_jog
			elif gait_mode == 2:
				k_yaw = follow_yaw_sprint

			var target_yaw: float = atan2(-move_dir_world.x, -move_dir_world.z)
			yaw_rad = lerp_angle(yaw_rad, target_yaw, 1.0 - exp(-k_yaw * delta))

			var def_pitch_rad: float = deg_to_rad(preset_default_pitches_deg[current_preset])
			pitch_rad = lerpf(pitch_rad, def_pitch_rad, 1.0 - exp(-auto_return_pitch_k * delta))

	# 4. Плавный FOV переход
	var target_fov: float = fov_idle_walk
	if is_aiming:
		target_fov = fov_aim
	elif override_fov > 0.0:
		target_fov = override_fov
	elif gait_mode == 1 and horizontal_speed > 0.2:
		target_fov = fov_jog
	elif gait_mode == 2 and horizontal_speed > 0.2:
		target_fov = fov_sprint
	var fov_k: float = 1.0 / maxf(fov_transition_time * 0.28, 0.05)
	_current_fov = lerpf(_current_fov, target_fov, 1.0 - exp(-fov_k * delta))
	camera.fov = _current_fov
	camera.near = camera_near

	# 5. Применение углов и защита от стен
	yaw_node.rotation = Vector3(0.0, yaw_rad, 0.0)
	pitch_node.rotation = Vector3(pitch_rad + _recoil_pitch, 0.0, 0.0)

	var desired_dist: float = aim_distance if is_aiming else _get_target_distance(gait_mode == 2 and horizontal_speed > 0.2)
	if melee_time > 0.0:
		melee_time -= delta
		desired_dist = 2.6
		pitch_rad = lerpf(pitch_rad, deg_to_rad(-18.0), 1.0 - exp(-4.0 * delta))
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var frac: float = screen_x_aim if is_aiming else screen_x_normal
	var desired_shoulder: float = (0.5 - frac) * 2.0 * desired_dist * tan(deg_to_rad(camera.fov * 0.5)) * vp.x / vp.y
	var safe_shoulder: float = _check_shoulder_raycast(desired_shoulder)
	_current_shoulder_x = lerpf(_current_shoulder_x, safe_shoulder, 1.0 - exp(-16.0 * delta))
	shoulder_node.position = Vector3(_current_shoulder_x, 0.0, 0.0)

	spring_arm.spring_length = desired_dist
	spring_arm.force_update_transform()
	var hit_len: float = maxf(spring_arm.get_hit_length(), 0.60)

	if hit_len < _current_arm_length:
		_current_arm_length = hit_len
	else:
		_current_arm_length = lerpf(_current_arm_length, hit_len, 1.0 - exp(-collision_pull_out_k * delta))

	# 6. Мягкое покачивание при движении
	var bob_y: float = 0.0
	if enable_bobbing and not is_aiming and horizontal_speed > 0.25 and _target_player.is_on_floor():
		var is_sprint: bool = (gait_mode == 2)
		_bob_phase += delta * (bob_freq_sprint if is_sprint else bob_freq_walk)
		var amp: float = bob_amplitude_sprint if is_sprint else bob_amplitude_walk
		bob_y = sin(_bob_phase) * amp
	else:
		_bob_phase = 0.0

	_apply_rig_transforms(bob_y, true)

func _check_shoulder_raycast(desired_x: float) -> float:
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space_state == null:
		return desired_x
	var origin: Vector3 = pitch_node.global_position
	var right_dir: Vector3 = pitch_node.global_basis.x
	var target: Vector3 = origin + right_dir * (desired_x + signf(desired_x) * spring_arm_radius)
	var query := PhysicsRayQueryParameters3D.create(origin, target, world_collision_mask)
	if _target_player != null:
		query.exclude = [_target_player.get_rid()]
	var hit: Dictionary = space_state.intersect_ray(query)
	if hit.is_empty():
		return desired_x
	var hit_pos: Vector3 = hit["position"]
	var dist: float = origin.distance_to(hit_pos)
	var safe_abs: float = maxf(0.0, dist - spring_arm_radius)
	return signf(desired_x) * minf(absf(desired_x), safe_abs)

func _apply_rig_transforms(bob_y: float, skip_rot: bool) -> void:
	if not skip_rot:
		yaw_node.rotation = Vector3(0.0, yaw_rad, 0.0)
		pitch_node.rotation = Vector3(pitch_rad + _recoil_pitch, 0.0, 0.0)
		shoulder_node.position = Vector3(_current_shoulder_x, 0.0, 0.0)
	camera.position = Vector3(0.0, bob_y, _current_arm_length)
	camera.rotation = Vector3.ZERO

func _get_target_distance(sprinting: bool) -> float:
	var base: float = override_distance if override_distance > 0.0 else preset_distances[current_preset]
	return base + (sprint_extra_distance if sprinting else 0.0)

func _get_target_shoulder() -> float:
	return override_shoulder if override_shoulder > -100.0 else preset_shoulders[current_preset]

func _get_target_height() -> float:
	return override_height if override_height > 0.0 else preset_heights[current_preset]
