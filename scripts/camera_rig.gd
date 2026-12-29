class_name CameraRig
extends Node3D

## Камера 3-го лица с кадрированием по референс-видео.
## Для каждого режима задано, ГДЕ на экране должна стоять голова персонажа
## (доля ширины/высоты), глубина и FOV. Смещение плеча, высота и длина штанги
## считаются из этого под любой экран iPhone.
##                     head_x  head_y  глубина  fov   наклон
const FRAMES: Dictionary = {
	"relaxed": [0.41, 0.46, 2.10, 47.0, -8.0],
	"armed":   [0.37, 0.48, 1.90, 47.0, -5.0],
	"fire":    [0.34, 0.44, 1.58, 43.0, -5.0],
	"aim":     [0.305, 0.445, 1.14, 37.5, -4.0],
	"sprint":  [0.44, 0.46, 2.55, 54.0, -7.0],
	"melee":   [0.39, 0.45, 2.15, 47.0, -9.0],
}
const HEAD_STAND: float = 1.84
const DEPTH_PRESETS: Array = [0.85, 1.0, 1.2]

@export_group("Rotation & Limits")
@export var min_pitch_deg: float = -45.0
@export var max_pitch_deg: float = 72.0
@export var sensitivity_x: float = 1.0
@export var sensitivity_y: float = 0.85
@export var invert_y: bool = false

@export_group("Smooth Follow")
@export var follow_k_horizontal: float = 34.0
@export var follow_k_vertical: float = 22.0
@export var auto_return_delay: float = 1.0
@export var auto_return_max_stick_angle_deg: float = 85.0
@export var follow_yaw_walk: float = 1.4
@export var follow_yaw_jog: float = 2.4
@export var follow_yaw_sprint: float = 3.2
@export var auto_return_pitch_k: float = 1.8
@export var crouch_height_offset: float = -0.44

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

var current_preset: int = 1
var yaw_rad: float = 0.0
var pitch_rad: float = deg_to_rad(-6.0)

var is_aiming: bool = false
var is_crouching: bool = false
var is_free_look: bool = false
# выставляет игрок каждый кадр
var is_armed: bool = false
var is_firing: bool = false
var hold_yaw: bool = false
var in_melee: bool = false
var lock_yaw: float = 0.0
var lock_strength: float = 0.0

var _target_player: CharacterBody3D = null
var _pending_look_delta_deg: Vector2 = Vector2.ZERO
var _smooth_look_deg: Vector2 = Vector2.ZERO
var _time_since_swipe: float = 10.0
var _current_arm_length: float = 2.3
var _current_shoulder_x: float = 0.3
var _current_crouch_y: float = 0.0
var _current_pivot_xz: Vector3 = Vector3.ZERO
var _sx: float = 0.43
var _sy: float = 0.45
var _depth: float = 2.3
var _fov: float = 47.0
var _frame_pitch: float = -8.0
var _bob_phase: float = 0.0
var _recoil_pitch: float = 0.0
var _trauma: float = 0.0
var _fov_punch: float = 0.0
var _shake_t: float = 0.0
var _initialized: bool = false

func _ready() -> void:
	top_level = true
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.near = camera_near
	camera.fov = _fov
	camera.current = true

	var sphere := SphereShape3D.new()
	sphere.radius = spring_arm_radius
	spring_arm.shape = sphere
	spring_arm.collision_mask = world_collision_mask
	spring_arm.spring_length = _depth

func setup(player_body: CharacterBody3D) -> void:
	_target_player = player_body
	if _target_player != null:
		spring_arm.add_excluded_object(_target_player.get_rid())
		_current_pivot_xz = _target_player.global_position
		global_position = _current_pivot_xz + Vector3.UP * HEAD_STAND
		yaw_rad = 0.0
		pitch_rad = deg_to_rad(-6.0)
		_initialized = true

func add_recoil(amount_deg: float = 0.85) -> void:
	_recoil_pitch = clampf(_recoil_pitch + deg_to_rad(amount_deg), 0.0, deg_to_rad(4.5))

## тряска камеры 0..1
func add_shake(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)

## резкий "наезд" на удар
func punch_in(deg: float) -> void:
	_fov_punch = maxf(_fov_punch, deg)

func queue_look_delta_deg(delta_deg: Vector2) -> void:
	var sm_sens: float = clampf(SettingsManager.look_sensitivity / 60.0, 0.35, 2.2)
	var dy: float = -delta_deg.y if invert_y else delta_deg.y
	_pending_look_delta_deg += Vector2(delta_deg.x * sensitivity_x * sm_sens, dy * sensitivity_y * sm_sens)

func cycle_preset() -> int:
	current_preset = (current_preset + 1) % 3
	return current_preset

func set_preset(index: int) -> void:
	current_preset = clampi(index, 0, 2)

func get_preset_number() -> int:
	return current_preset + 1

func get_yaw_rad() -> float:
	return yaw_rad

func _frame_name(gait_mode: int, horizontal_speed: float) -> String:
	if is_aiming:
		return "aim"
	if is_firing:
		return "fire"
	if in_melee:
		return "melee"
	if gait_mode == 2 and horizontal_speed > 0.2:
		return "sprint"
	return "armed" if is_armed else "relaxed"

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
		_smooth_look_deg = _pending_look_delta_deg * (0.55 if is_aiming else 1.0)
		_pending_look_delta_deg = Vector2.ZERO
		_time_since_swipe = 0.0
	else:
		_smooth_look_deg = Vector2.ZERO
		_time_since_swipe += delta

	if _smooth_look_deg.length_squared() > 0.00001:
		yaw_rad -= deg_to_rad(_smooth_look_deg.x)
		pitch_rad = clampf(
			pitch_rad - deg_to_rad(_smooth_look_deg.y),
			deg_to_rad(min_pitch_deg),
			deg_to_rad(max_pitch_deg)
		)

	_aim_assist(delta)
	_recoil_pitch = lerpf(_recoil_pitch, 0.0, 1.0 - exp(-16.0 * delta))
	_current_crouch_y = lerpf(_current_crouch_y, crouch_height_offset if is_crouching else 0.0, 1.0 - exp(-12.0 * delta))

	# 2. Кадрирование по режиму
	var mode: String = _frame_name(gait_mode, horizontal_speed)
	var f: Array = FRAMES[mode]
	var k: float = 1.0 - exp(-(14.0 if mode == "aim" else 7.0) * delta)
	_sx = lerpf(_sx, f[0], k)
	_sy = lerpf(_sy, f[1], k)
	_depth = lerpf(_depth, float(f[2]) * float(DEPTH_PRESETS[current_preset]), k)
	_fov = lerpf(_fov, f[3], k)
	_frame_pitch = lerpf(_frame_pitch, f[4], k)

	var vp: Vector2 = get_viewport().get_visible_rect().size
	var aspect: float = vp.x / maxf(vp.y, 1.0)
	var tan_half: float = tan(deg_to_rad(_fov) * 0.5)
	var pr: float = deg_to_rad(_frame_pitch)
	var dy: float = (1.0 - 2.0 * _sy) * tan_half * _depth / cos(pr)
	var pivot_h: float = HEAD_STAND - dy + _current_crouch_y
	if _target_player.has_method("motion_y"):
		pivot_h += float(_target_player.motion_y())
	var arm: float = _depth - dy * sin(pr)
	var shoulder: float = (0.5 - _sx) * 2.0 * _depth * tan_half * aspect

	# 3. Точка опоры жёстко держится за игроком
	var pos: Vector3 = _target_player.global_position
	_current_pivot_xz.x = lerpf(_current_pivot_xz.x, pos.x, 1.0 - exp(-follow_k_horizontal * delta))
	_current_pivot_xz.z = lerpf(_current_pivot_xz.z, pos.z, 1.0 - exp(-follow_k_horizontal * delta))
	_current_pivot_xz.y = lerpf(_current_pivot_xz.y, pos.y, 1.0 - exp(-follow_k_vertical * delta))
	global_position = _current_pivot_xz + Vector3.UP * pivot_h

	# 4. Доворот за спину / на противника в рукопашной
	var is_moving: bool = horizontal_speed > 0.25 and stick_input.length() > 0.16
	if lock_strength > 0.0 and _time_since_swipe > 0.35:
		yaw_rad = lerp_angle(yaw_rad, lock_yaw, 1.0 - exp(-lock_strength * delta))
		pitch_rad = lerpf(pitch_rad, pr, 1.0 - exp(-2.5 * delta))
	elif not is_free_look and not is_aiming and not is_firing and not hold_yaw and is_moving and _time_since_swipe >= auto_return_delay:
		var dot_fwd: float = clampf(stick_input.normalized().dot(Vector2(0.0, -1.0)), -1.0, 1.0)
		if rad_to_deg(acos(dot_fwd)) <= auto_return_max_stick_angle_deg and move_dir_world.length_squared() > 0.01:
			var k_yaw: float = follow_yaw_walk
			if gait_mode == 1:
				k_yaw = follow_yaw_jog
			elif gait_mode == 2:
				k_yaw = follow_yaw_sprint
			yaw_rad = lerp_angle(yaw_rad, atan2(-move_dir_world.x, -move_dir_world.z), 1.0 - exp(-k_yaw * delta))
			pitch_rad = lerpf(pitch_rad, pr, 1.0 - exp(-auto_return_pitch_k * delta))

	# 5. Тряска и наезд
	_trauma = maxf(0.0, _trauma - delta * 1.8)
	_fov_punch = lerpf(_fov_punch, 0.0, 1.0 - exp(-10.0 * delta))
	_shake_t += delta
	camera.fov = _fov - _fov_punch
	camera.near = camera_near

	# 6. Углы и защита от стен
	yaw_node.rotation = Vector3(0.0, yaw_rad, 0.0)
	pitch_node.rotation = Vector3(pitch_rad + _recoil_pitch, 0.0, 0.0)

	if _target_player.get_meta("under_roof",false):
		arm = minf(arm,2.18)
		shoulder = clampf(shoulder,-.54,.54)
	var safe_shoulder: float = _check_shoulder_raycast(shoulder)
	_current_shoulder_x = lerpf(_current_shoulder_x, safe_shoulder, 1.0 - exp(-16.0 * delta))
	shoulder_node.position = Vector3(_current_shoulder_x, 0.0, 0.0)

	spring_arm.spring_length = arm
	spring_arm.force_update_transform()
	var hit_len: float = maxf(spring_arm.get_hit_length(), 0.18 if _target_player.get_meta("under_roof",false) else 0.60)
	if hit_len < _current_arm_length:
		_current_arm_length = hit_len
	else:
		_current_arm_length = lerpf(_current_arm_length, hit_len, 1.0 - exp(-collision_pull_out_k * delta))

	var bob_y: float = 0.0
	if enable_bobbing and not is_aiming and not is_firing and horizontal_speed > 0.25 and _target_player.is_on_floor():
		var is_sprint: bool = (gait_mode == 2)
		_bob_phase += delta * (bob_freq_sprint if is_sprint else bob_freq_walk)
		bob_y = sin(_bob_phase) * (bob_amplitude_sprint if is_sprint else bob_amplitude_walk)
	else:
		_bob_phase = 0.0

	var sh: float = _trauma * _trauma
	camera.position = Vector3(
		sin(_shake_t * 47.0) * 0.035 * sh,
		bob_y + sin(_shake_t * 59.0 + 1.7) * 0.030 * sh,
		_current_arm_length)
	camera.rotation = Vector3(
		sin(_shake_t * 41.0 + 0.6) * 0.022 * sh,
		sin(_shake_t * 37.0 + 2.1) * 0.022 * sh,
		sin(_shake_t * 31.0) * 0.030 * sh)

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
	var safe_abs: float = maxf(0.0, origin.distance_to(hit["position"]) - spring_arm_radius)
	return signf(desired_x) * minf(absf(desired_x), safe_abs)

var _was_aiming: bool = false

# захват при входе в прицел и мягкая доводка во время огня
func _aim_assist(delta: float) -> void:
	var snap: bool = is_aiming and not _was_aiming
	_was_aiming = is_aiming
	if not SettingsManager.auto_aim or not (is_aiming or is_firing) or camera == null:
		return
	var best := Vector2.ZERO
	var best_a: float = deg_to_rad(14.0 if snap else 5.0)
	for c in get_tree().get_nodes_in_group("police")+get_tree().get_nodes_in_group("infected"):
		if not c.has_method("chest_point") or not c.visible or float(c.get("hp")) <= 0.0:
			continue
		var l: Vector3 = camera.to_local(c.chest_point())
		if l.z > -1.0 or l.length() > 45.0:
			continue
		var err := Vector2(atan2(l.x, -l.z), atan2(l.y, -l.z))
		if err.length() < best_a:
			var test:=PhysicsRayQueryParameters3D.create(camera.global_position,c.chest_point(),1)
			if not camera.get_world_3d().direct_space_state.intersect_ray(test).is_empty():continue
			best_a = err.length()
			best = err
	var k: float = 0.9 if snap else 1.0 - exp(-4.0 * delta)
	yaw_rad -= best.x * k
	pitch_rad = clampf(pitch_rad + best.y * k, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
