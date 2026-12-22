extends Node3D
class_name GTA6Camera

## GTA 6-inspired SpringArm3D third-person camera for iPhone landscape touch controls.
## Features:
## - 3 distances (Close 2.35m, Medium 3.35m, Far 4.65m) tuned so Alex reads BIG & clear on iPhone
## - Wall collision via SpringArm3D (never clips through buildings/walls)
## - Cinematic orbit camera mode
## - Right-side free-look swipe + smooth follow + auto-return behind back while moving
## - Over-the-shoulder aiming with shoulder swap (left/right)
## - First-person view ONLY through optical scope
## - Hold-to-look-back (180 deg)
## - Configurable sensitivity, height, follow speed, shake, bobbing, invert X/Y

signal mode_changed(label: String)

const DISTANCES := [2.35, 3.35, 4.65]
const DIST_NAMES := ["БЛИЗ", "СРЕД", "ДАЛЬ"]
const FOV_NORMAL := 60.0
const FOV_AIM := 45.0
const FOV_SCOPE := 26.0

var target: Node3D = null
var settings: CameraSettings = null

var yaw: float = 0.0
var pitch: float = -10.0
var _smooth_yaw: float = 0.0
var _smooth_pitch: float = -10.0

var is_aiming: bool = false
var is_scoped: bool = false
var is_cinematic: bool = false
var is_looking_back: bool = false
var shoulder_side: float = 1.0 # 1.0 = right, -1.0 = left

var _time_since_swipe: float = 10.0
var _shake_amount: float = 0.0
var _bob_phase: float = 0.0
var _cine_angle: float = 0.0

var pivot: Node3D = null
var spring_arm: SpringArm3D = null
var camera: Camera3D = null

func setup(p_target: Node3D, p_settings: CameraSettings) -> void:
	target = p_target
	settings = p_settings if p_settings != null else CameraSettings.new()
	if target != null:
		global_position = target.global_position + Vector3(0.0, settings.camera_height, 0.0)
	if spring_arm != null and target is CollisionObject3D:
		spring_arm.add_excluded_object((target as CollisionObject3D).get_rid())

func _ready() -> void:
	if settings == null:
		settings = CameraSettings.new()
	pivot = Node3D.new()
	pivot.name = "CamPivot"
	add_child(pivot)

	spring_arm = SpringArm3D.new()
	spring_arm.name = "SpringArm3D"
	spring_arm.collision_mask = 1 # World/walls only
	spring_arm.margin = 0.22
	var sh := SphereShape3D.new()
	sh.radius = 0.18
	spring_arm.shape = sh
	spring_arm.spring_length = DISTANCES[clampi(settings.distance_index, 0, 2)]
	pivot.add_child(spring_arm)

	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.current = true
	camera.fov = FOV_NORMAL
	camera.near = 0.08
	camera.far = 280.0
	spring_arm.add_child(camera)

func cycle_distance() -> String:
	is_cinematic = false
	settings.distance_index = (settings.distance_index + 1) % DISTANCES.size()
	var nm: String = DIST_NAMES[settings.distance_index]
	mode_changed.emit(nm)
	return nm

func toggle_cinematic() -> bool:
	is_cinematic = not is_cinematic
	mode_changed.emit("КИНО" if is_cinematic else DIST_NAMES[settings.distance_index])
	return is_cinematic

func swap_shoulder() -> void:
	shoulder_side = -shoulder_side

func set_look_back(active: bool) -> void:
	is_looking_back = active

func apply_swipe_delta(delta_px: Vector2) -> void:
	if is_cinematic:
		return
	var sens := settings.sensitivity * (0.45 if is_scoped else (0.72 if is_aiming else 1.0))
	var dx := delta_px.x * sens * (-1.0 if settings.invert_x else 1.0)
	var dy := delta_px.y * sens * (-1.0 if settings.invert_y else 1.0)
	yaw -= dx
	pitch = clampf(pitch - dy, -55.0, 42.0)
	_time_since_swipe = 0.0

func add_shake(amount: float) -> void:
	if settings.shake_enabled:
		_shake_amount = minf(0.45, _shake_amount + amount)

func get_forward_flat() -> Vector3:
	var f := -global_transform.basis.z
	if camera != null:
		f = -camera.global_transform.basis.z
	f.y = 0.0
	if f.length_squared() < 0.0001:
		return Vector3(0.0, 0.0, -1.0)
	return f.normalized()

func get_right_flat() -> Vector3:
	var r := Vector3(1.0, 0.0, 0.0)
	if camera != null:
		r = camera.global_transform.basis.x
	r.y = 0.0
	if r.length_squared() < 0.0001:
		return Vector3(1.0, 0.0, 0.0)
	return r.normalized()

func _process(delta: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	var dt := clampf(delta, 0.0, 0.05)
	_time_since_swipe += dt

	# Determine horizontal speed of player for bob & auto-return
	var h_speed := 0.0
	if target is CharacterBody3D:
		var vel := (target as CharacterBody3D).velocity
		h_speed = Vector2(vel.x, vel.z).length()

	# Smooth auto-return behind Alex when moving and not actively swiping
	if not is_cinematic and not is_aiming and not is_looking_back and h_speed > 0.6 and _time_since_swipe > 1.35:
		var char_yaw := rad_to_deg(target.rotation.y) + 180.0
		yaw = rad_to_deg(lerp_angle(deg_to_rad(yaw), deg_to_rad(char_yaw), dt * 2.2))

	# Cinematic orbiting camera
	if is_cinematic and not is_aiming:
		_cine_angle += dt * 0.24
		var cine_pos := target.global_position + Vector3(0.0, settings.camera_height + 0.15, 0.0)
		global_position = global_position.lerp(cine_pos, clampf(dt * 4.0, 0.0, 1.0))
		pivot.position = Vector3.ZERO
		pivot.rotation_degrees = Vector3(-9.0 + sin(_cine_angle * 1.4) * 5.0, rad_to_deg(_cine_angle), 0.0)
		spring_arm.spring_length = lerpf(spring_arm.spring_length, 3.85, dt * 3.0)
		camera.fov = lerpf(camera.fov, 50.0, dt * 4.0)
		return

	# Base follow position
	var base_h := settings.camera_height
	if target.get("is_crouching") == true:
		base_h -= 0.42
	var desired_world := target.global_position + Vector3(0.0, base_h, 0.0)
	global_position = global_position.lerp(desired_world, clampf(dt * settings.follow_speed, 0.0, 1.0))

	# Bobbing while walking/running
	var bob_off := Vector2.ZERO
	if settings.bob_enabled and h_speed > 0.25 and not is_scoped:
		_bob_phase += dt * clampf(h_speed * 2.4, 5.0, 11.5)
		var amp := clampf(h_speed * 0.008, 0.015, 0.055) * (0.35 if is_aiming else 1.0)
		bob_off.y = absf(sin(_bob_phase)) * amp
		bob_off.x = cos(_bob_phase * 0.5) * amp * 0.6

	# Shake decay
	var shake_off := Vector3.ZERO
	if _shake_amount > 0.001:
		shake_off = Vector3(
			randf_range(-_shake_amount, _shake_amount),
			randf_range(-_shake_amount, _shake_amount),
			0.0
		)
		_shake_amount = maxf(0.0, _shake_amount - dt * 1.8)

	# First-person ONLY when optical scope is active
	if is_scoped:
		_smooth_yaw = rad_to_deg(lerp_angle(deg_to_rad(_smooth_yaw), deg_to_rad(yaw), clampf(dt * 18.0, 0.0, 1.0)))
		_smooth_pitch = lerpf(_smooth_pitch, pitch, clampf(dt * 18.0, 0.0, 1.0))
		pivot.position = Vector3(0.0, 0.14, 0.0) + shake_off * 0.35
		pivot.rotation_degrees = Vector3(_smooth_pitch, _smooth_yaw, 0.0)
		spring_arm.spring_length = 0.0
		camera.fov = lerpf(camera.fov, FOV_SCOPE, clampf(dt * 16.0, 0.0, 1.0))
		return

	# Third-person normal / over-the-shoulder aim / look-back
	var target_yaw := yaw + (180.0 if is_looking_back else 0.0)
	_smooth_yaw = rad_to_deg(lerp_angle(deg_to_rad(_smooth_yaw), deg_to_rad(target_yaw), clampf(dt * 14.0, 0.0, 1.0)))
	_smooth_pitch = lerpf(_smooth_pitch, pitch, clampf(dt * 14.0, 0.0, 1.0))

	var target_dist: float = DISTANCES[clampi(settings.distance_index, 0, 2)]
	var target_fov := FOV_NORMAL
	var side_offset := 0.28 * shoulder_side
	if is_aiming:
		target_dist = 1.65
		target_fov = FOV_AIM
		side_offset = 0.62 * shoulder_side

	pivot.position = pivot.position.lerp(Vector3(side_offset + bob_off.x, bob_off.y, 0.0), clampf(dt * 12.0, 0.0, 1.0)) + shake_off
	pivot.rotation_degrees = Vector3(_smooth_pitch, _smooth_yaw, 0.0)
	spring_arm.spring_length = lerpf(spring_arm.spring_length, target_dist, clampf(dt * 10.0, 0.0, 1.0))
	camera.fov = lerpf(camera.fov, target_fov, clampf(dt * 10.0, 0.0, 1.0))
