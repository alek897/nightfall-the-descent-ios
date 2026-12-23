class_name CameraRig
extends Node3D

## Настройки пресетов дистанции (1 = Low, 2 = Medium по умолчанию, 3 = High)
@export_group("Presets")
@export var preset_distances: PackedFloat32Array = PackedFloat32Array([2.0, 3.0, 4.5])
@export var preset_shoulders: PackedFloat32Array = PackedFloat32Array([0.45, 0.35, 0.20])
@export var preset_heights: PackedFloat32Array = PackedFloat32Array([1.35, 1.55, 1.80])
@export var preset_default_pitches_deg: PackedFloat32Array = PackedFloat32Array([-6.0, -10.0, -16.0])
@export_range(0, 2, 1) var default_preset_index: int = 1

@export_group("Rotation & Limits")
@export var min_pitch_deg: float = -60.0
@export var max_pitch_deg: float = 40.0
@export var sensitivity_x: float = 1.0
@export var sensitivity_y: float = 1.0
@export var invert_y: bool = false

@export_group("FOV & Sprint")
@export var fov_idle_walk: float = 46.0
@export var fov_jog: float = 48.0
@export var fov_sprint: float = 52.0
@export var fov_transition_time: float = 0.4
@export var sprint_extra_distance: float = 0.3

@export_group("Follow & Auto-Return")
@export var follow_k_horizontal: float = 15.0
@export var follow_k_vertical: float = 8.0
@export var auto_return_delay: float = 1.2
@export var auto_return_max_stick_angle_deg: float = 135.0
@export_range(1.0, 10.0, 0.1) var follow_speed: float = 10.0
@export var auto_return_strength_walk: float = 0.5
@export var auto_return_strength_jog: float = 0.8
@export var auto_return_strength_sprint: float = 1.0
@export var auto_return_pitch_k: float = 1.0

@export_group("Collision & Bobbing")
@export var spring_arm_radius: float = 0.2
@export var camera_near: float = 0.05
@export var collision_pull_out_k: float = 4.0
@export var world_collision_mask: int = 1
@export var enable_bobbing: bool = true
@export var bob_amplitude_walk: float = 0.01
@export var bob_amplitude_sprint: float = 0.025
@export var bob_freq_walk: float = 7.5
@export var bob_freq_sprint: float = 11.5

# Узлы иерархии согласно дереву сцены
@onready var yaw_node: Node3D = $Yaw
@onready var pitch_node: Node3D = $Yaw/Pitch
@onready var shoulder_node: Node3D = $Yaw/Pitch/Shoulder
@onready var spring_arm: SpringArm3D = $Yaw/Pitch/Shoulder/SpringArm3D
@onready var camera: Camera3D = $Yaw/Pitch/Shoulder/Camera3D

# Текущее состояние
var current_preset: int = 1
var yaw_rad: float = 0.0
var pitch_rad: float = deg_to_rad(-10.0)
var override_distance: float = -1.0
var override_shoulder: float = -999.0
var override_height: float = -1.0
var override_fov: float = -1.0

var _target_player: CharacterBody3D = null
var _pending_look_delta_deg: Vector2 = Vector2.ZERO
var _time_since_swipe: float = 10.0
var _current_arm_length: float = 3.0
var _current_shoulder_x: float = 0.35
var _current_pivot_pos: Vector3 = Vector3.ZERO
var _current_fov: float = 46.0
var _bob_phase: float = 0.0
var _initialized: bool = false

func _ready() -> void:
	top_level = true
	current_preset = clampi(default_preset_index, 0, 2)
	pitch_rad = deg_to_rad(preset_default_pitches_deg[current_preset])

	# Настройка Camera3D (НЕ дочерний узел SpringArm3D)
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.near = camera_near
	camera.fov = fov_idle_walk
	camera.current = true
	_current_fov = fov_idle_walk

	# Настройка SpringArm3D (слой мира = 1, игрок исключён)
	var sphere: SphereShape3D = SphereShape3D.new()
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
		yaw_rad = _target_player.rotation.y + PI
		pitch_rad = deg_to_rad(preset_default_pitches_deg[current_preset])
		_apply_rig_transforms(0.0, false)
		_initialized = true

func queue_look_delta_deg(delta_deg: Vector2) -> void:
	var dy: float = -delta_deg.y if invert_y else delta_deg.y
	_pending_look_delta_deg += Vector2(delta_deg.x * sensitivity_x, dy * sensitivity_y)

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

## Вызывается из Player._physics_process ПОСЛЕ move_and_slide()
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

	# 1. Накопленный свайп камеры
	if _pending_look_delta_deg.length_squared() > 0.000001:
		yaw_rad -= deg_to_rad(_pending_look_delta_deg.x)
		pitch_rad = clampf(
			pitch_rad - deg_to_rad(_pending_look_delta_deg.y),
			deg_to_rad(min_pitch_deg),
			deg_to_rad(max_pitch_deg)
		)
		_pending_look_delta_deg = Vector2.ZERO
		_time_since_swipe = 0.0
	else:
		_time_since_swipe += delta

	# 2. Плавное экспоненциальное следование за игроком
	var desired_pivot: Vector3 = _target_player.global_position + Vector3(0.0, _get_target_height(), 0.0)
	var wx: float = 1.0 - exp(-follow_k_horizontal * delta)
	var wy: float = 1.0 - exp(-follow_k_vertical * delta)
	_current_pivot_pos.x = lerpf(_current_pivot_pos.x, desired_pivot.x, wx)
	_current_pivot_pos.z = lerpf(_current_pivot_pos.z, desired_pivot.z, wx)
	_current_pivot_pos.y = lerpf(_current_pivot_pos.y, desired_pivot.y, wy)
	global_position = _current_pivot_pos

	# 3. Автовозврат за спину (только в движении, после задержки, если стик не назад > 135°)
	var is_moving: bool = horizontal_speed > 0.15 and stick_input.length() > 0.12
	if is_moving and _time_since_swipe >= auto_return_delay:
		# Вектор стика вверх = Vector2(0, -1)
		var stick_norm: Vector2 = stick_input.normalized()
		var dot_fwd: float = clampf(stick_norm.dot(Vector2(0.0, -1.0)), -1.0, 1.0)
		var stick_angle_deg: float = rad_to_deg(acos(dot_fwd))
		if stick_angle_deg <= auto_return_max_stick_angle_deg and move_dir_world.length_squared() > 0.01:
			var strength: float = auto_return_strength_walk
			if gait_mode == 1:
				strength = auto_return_strength_jog
			elif gait_mode == 2:
				strength = auto_return_strength_sprint

			var target_yaw: float = atan2(-move_dir_world.x, -move_dir_world.z)
			var k_yaw: float = follow_speed * 0.2 * strength
			var w_yaw: float = 1.0 - exp(-k_yaw * delta)
			yaw_rad = lerp_angle(yaw_rad, target_yaw, w_yaw)

			var def_pitch_rad: float = deg_to_rad(preset_default_pitches_deg[current_preset])
			var w_pitch: float = 1.0 - exp(-auto_return_pitch_k * delta)
			pitch_rad = lerpf(pitch_rad, def_pitch_rad, w_pitch)

	# 4. FOV переход (~0.4 c)
	var target_fov: float = fov_idle_walk
	if override_fov > 0.0:
		target_fov = override_fov
	elif gait_mode == 1 and horizontal_speed > 0.2:
		target_fov = fov_jog
	elif gait_mode == 2 and horizontal_speed > 0.2:
		target_fov = fov_sprint
	var fov_k: float = 1.0 / maxf(fov_transition_time * 0.28, 0.05)
	_current_fov = lerpf(_current_fov, target_fov, 1.0 - exp(-fov_k * delta))
	camera.fov = _current_fov
	camera.near = camera_near

	# 5. Применяем углы, проверяем плечо лучом и длину SpringArm3D
	yaw_node.rotation = Vector3(0.0, yaw_rad, 0.0)
	pitch_node.rotation = Vector3(pitch_rad, 0.0, 0.0)

	var desired_shoulder: float = _get_target_shoulder()
	var safe_shoulder: float = _check_shoulder_raycast(desired_shoulder)
	_current_shoulder_x = lerpf(_current_shoulder_x, safe_shoulder, 1.0 - exp(-14.0 * delta))
	shoulder_node.position = Vector3(_current_shoulder_x, 0.0, 0.0)

	var desired_dist: float = _get_target_distance(gait_mode == 2 and horizontal_speed > 0.2)
	spring_arm.spring_length = desired_dist
	spring_arm.force_update_transform()
	var hit_len: float = spring_arm.get_hit_length()

	if hit_len < _current_arm_length:
		# К стене приближаемся мгновенно
		_current_arm_length = hit_len
	else:
		# Отъезжаем от стены плавно (k = 4)
		_current_arm_length = lerpf(_current_arm_length, hit_len, 1.0 - exp(-collision_pull_out_k * delta))

	# 6. Покачивание (ходьба 0.01 м, спринт 0.025 м, без тряски)
	var bob_y: float = 0.0
	if enable_bobbing and horizontal_speed > 0.25 and _target_player.is_on_floor():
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
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, target, world_collision_mask)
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
		pitch_node.rotation = Vector3(pitch_rad, 0.0, 0.0)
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
