extends CharacterBody3D
class_name GTAVehicle

signal driver_changed(driver: Node)

@export var vehicle_name: String = "Ford F-150 Raptor"
@export var max_speed: float = 28.0
@export var reverse_speed: float = 10.5
@export var accel_force: float = 14.5
@export var brake_force: float = 22.0
@export var steer_rate: float = 2.6
@export var max_steer_angle: float = 0.48
@export var model_path: String = "res://assets/models/ford_f150_raptor.glb"

# Exact animation names embedded in ford_f150_raptor.glb
const ANIM_DOOR_DRIVER := "Object_126Action.001"
const ANIM_HOOD := "Object_93Action.001"
const ANIM_TAILGATE := "Object_91Action.001"

# ford_f150_raptor.glb has its front headlights/hood facing -Z and bottom tires at Y = -0.756
const MODEL_GROUND_OFFSET := 0.756
const GRAVITY := 20.0

var model_root: Node3D = null
var anim_player: AnimationPlayer = null
var chase_pivot: Node3D = null
var spring_arm: SpringArm3D = null
var chase_camera: Camera3D = null
var headlight_l: SpotLight3D = null
var headlight_r: SpotLight3D = null
var engine_player: AudioStreamPlayer3D = null

var _driver: Node = null
var _door_open: bool = false
var _hood_open: bool = false
var _tailgate_open: bool = false
var _headlights_on: bool = true

var _speed: float = 0.0
var _steer_angle: float = 0.0
var _cam_yaw: float = 0.0
var _cam_pitch: float = -0.18
var _cam_idle_timer: float = 0.0
var _rpm_norm: float = 0.0

# Body suspension visual tilt
var _body_pitch: float = 0.0
var _body_roll: float = 0.0

# Touch input state (set by TestPolygon HUD)
var _touch_throttle: float = 0.0
var _touch_brake: float = 0.0
var _touch_steer: float = 0.0
var _touch_handbrake: bool = false

# Programmatic wheel pivots: { "spin": Node3D, "steer": Node3D, "radius": float }
var _front_wheels: Array[Dictionary] = []
var _rear_wheels: Array[Dictionary] = []

func _ready() -> void:
	add_to_group("vehicles")
	collision_layer = 1
	collision_mask = 1

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.38, 2.05, 5.75)
	col.shape = box
	col.position = Vector3(0.0, 1.05, 0.22)
	add_child(col)

	_setup_model()
	_setup_chase_camera()
	_setup_headlights()
	_setup_engine_audio()

func _setup_model() -> void:
	model_root = Node3D.new()
	model_root.name = "VehicleModelRoot"
	model_root.position = Vector3(0.0, MODEL_GROUND_OFFSET, 0.0)
	add_child(model_root)

	var packed: PackedScene = load(model_path) as PackedScene
	if packed == null:
		push_error("GTAVehicle: failed to load model " + model_path)
		return
	var inst: Node = packed.instantiate()
	var inst_3d: Node3D = inst as Node3D
	if inst_3d == null:
		return
	model_root.add_child(inst_3d)

	# Find embedded AnimationPlayer
	anim_player = _find_animation_player(inst_3d)
	if anim_player != null:
		anim_player.stop()
		for anim_name in [ANIM_DOOR_DRIVER, ANIM_HOOD, ANIM_TAILGATE]:
			if anim_player.has_animation(anim_name):
				var a: Animation = anim_player.get_animation(anim_name)
				if a != null:
					a.loop_mode = Animation.LOOP_NONE

	# Build clean pivot wrappers around the 4 driving wheels (skip 2 spare wheels in bed).
	# Front axle is at -Z (headlights at Z=-2.41); Rear axle is at +Z (taillights at Z=+2.95).
	_wrap_wheel_node(inst_3d, "[wheel_l_58_8", true)           # front right (-Z, +X)
	_wrap_wheel_node(inst_3d, "[wheel_lf_57.001_199", true)    # front left  (-Z, -X)
	_wrap_wheel_node(inst_3d, "[wheel_59_5", false)            # rear right  (+Z, +X)
	_wrap_wheel_node(inst_3d, "[wheel_lf]_49_11", false)       # rear left   (+Z, -X)

func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found: AnimationPlayer = _find_animation_player(child)
		if found != null:
			return found
	return null

func _find_node_by_name(node: Node, target_name: String) -> Node3D:
	if node.name == target_name and node is Node3D:
		return node as Node3D
	for child in node.get_children():
		var found: Node3D = _find_node_by_name(child, target_name)
		if found != null:
			return found
	return null

func _compute_world_aabb(node: Node, state: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			var aabb: AABB = mi.mesh.get_aabb()
			var xf: Transform3D = mi.global_transform
			for i in range(8):
				var pt: Vector3 = xf * aabb.get_endpoint(i)
				if not bool(state["init"]):
					state["min"] = pt
					state["max"] = pt
					state["init"] = true
				else:
					var mn: Vector3 = state["min"]
					var mx: Vector3 = state["max"]
					state["min"] = Vector3(minf(mn.x, pt.x), minf(mn.y, pt.y), minf(mn.z, pt.z))
					state["max"] = Vector3(maxf(mx.x, pt.x), maxf(mx.y, pt.y), maxf(mx.z, pt.z))
	for child in node.get_children():
		_compute_world_aabb(child, state)

func _wrap_wheel_node(inst_3d: Node3D, node_name: String, is_front: bool) -> void:
	var wheel: Node3D = _find_node_by_name(inst_3d, node_name)
	if wheel == null:
		return
	var parent_node: Node = wheel.get_parent()
	if parent_node == null:
		return

	var st: Dictionary = {"init": false, "min": Vector3.ZERO, "max": Vector3.ZERO}
	_compute_world_aabb(wheel, st)
	if not bool(st["init"]):
		return

	var mn: Vector3 = st["min"]
	var mx: Vector3 = st["max"]
	var center_world: Vector3 = (mn + mx) * 0.5
	var radius: float = maxf(0.32, (mx.y - mn.y) * 0.5)

	var wheel_global_xf: Transform3D = wheel.global_transform

	var steer_pivot: Node3D = Node3D.new()
	steer_pivot.name = "SteerPivot_" + node_name
	parent_node.add_child(steer_pivot)
	steer_pivot.global_position = center_world
	steer_pivot.global_basis = global_basis

	var spin_pivot: Node3D = Node3D.new()
	spin_pivot.name = "SpinPivot_" + node_name
	steer_pivot.add_child(spin_pivot)

	parent_node.remove_child(wheel)
	spin_pivot.add_child(wheel)
	wheel.global_transform = wheel_global_xf

	var entry: Dictionary = {
		"steer": steer_pivot,
		"spin": spin_pivot,
		"radius": radius,
	}
	if is_front:
		_front_wheels.append(entry)
	else:
		_rear_wheels.append(entry)

func _setup_chase_camera() -> void:
	chase_pivot = Node3D.new()
	chase_pivot.name = "ChasePivot"
	chase_pivot.position = Vector3(0.0, 2.05, 0.25)
	add_child(chase_pivot)

	# SpringArm3D extends along its local +Z (behind the tailgate, looking forward toward -Z!)
	spring_arm = SpringArm3D.new()
	spring_arm.spring_length = 8.2
	spring_arm.collision_mask = 1
	spring_arm.rotation = Vector3(_cam_pitch, 0.0, 0.0)
	chase_pivot.add_child(spring_arm)

	chase_camera = Camera3D.new()
	chase_camera.fov = 66.0
	chase_camera.near = 0.2
	chase_camera.far = 350.0
	chase_camera.current = false
	spring_arm.add_child(chase_camera)

func _setup_headlights() -> void:
	# Headlights are at the front (-Z)
	headlight_l = SpotLight3D.new()
	headlight_l.position = Vector3(-0.77, 1.22, -2.65)
	headlight_l.rotation_degrees = Vector3(-8.0, 0.0, 0.0)
	headlight_l.light_color = Color(1.0, 0.96, 0.86)
	headlight_l.light_energy = 4.5
	headlight_l.spot_range = 34.0
	headlight_l.spot_angle = 36.0
	headlight_l.visible = _headlights_on
	add_child(headlight_l)

	headlight_r = SpotLight3D.new()
	headlight_r.position = Vector3(0.77, 1.22, -2.65)
	headlight_r.rotation_degrees = Vector3(-8.0, 0.0, 0.0)
	headlight_r.light_color = Color(1.0, 0.96, 0.86)
	headlight_r.light_energy = 4.5
	headlight_r.spot_range = 34.0
	headlight_r.spot_angle = 36.0
	headlight_r.visible = _headlights_on
	add_child(headlight_r)

func _find_ford_engine_audio() -> AudioStream:
	# Auto-detect any custom Ford/Raptor engine sound placed in assets/audio/
	var dir: DirAccess = DirAccess.open("res://assets/audio")
	if dir != null:
		dir.list_dir_begin()
		var fname: String = dir.get_next()
		var candidates: Array[String] = []
		while fname != "":
			if not dir.current_is_dir():
				var low: String = fname.to_lower()
				if low.ends_with(".wav") or low.ends_with(".ogg") or low.ends_with(".mp3"):
					if "ford" in low or "raptor" in low or "engine" in low or "motor" in low:
						candidates.append("res://assets/audio/" + fname)
			fname = dir.get_next()
		dir.list_dir_end()
		# Prefer user's custom file name over bundled fallback if multiple exist
		candidates.sort()
		for path in candidates:
			if path != "res://assets/audio/ford_engine.wav":
				var s_custom: AudioStream = load(path) as AudioStream
				if s_custom != null:
					return s_custom
	var fallback: AudioStream = load("res://assets/audio/ford_engine.wav") as AudioStream
	return fallback

func _setup_engine_audio() -> void:
	engine_player = AudioStreamPlayer3D.new()
	engine_player.name = "EngineAudio"
	engine_player.position = Vector3(0.0, 0.95, -1.7)
	engine_player.unit_size = 8.0
	engine_player.max_distance = 55.0
	engine_player.volume_db = -18.0
	engine_player.pitch_scale = 0.78
	var stream: AudioStream = _find_ford_engine_audio()
	if stream != null:
		if stream is AudioStreamWAV:
			var w: AudioStreamWAV = stream as AudioStreamWAV
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_begin = 0
			if w.data.size() > 0:
				var bytes_per_sample: int = 2 if w.format == AudioStreamWAV.FORMAT_16_BITS else 1
				var ch: int = 2 if w.stereo else 1
				w.loop_end = int(w.data.size() / max(1, bytes_per_sample * ch))
		elif stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		elif stream is AudioStreamMP3:
			(stream as AudioStreamMP3).loop = true
		engine_player.stream = stream
	add_child(engine_player)

# --- Public API used by JasonController & TestPolygon ---

func get_door_approach_position() -> Vector3:
	# Right beside the driver door (door_dside_f is at X=-0.964, Z=-0.533)
	return to_global(Vector3(-1.82, 0.0, -0.45))

func get_driver_seat_transform() -> Transform3D:
	# Cleanly seated inside the cab behind steeringwheel_35_168 (-0.452, 1.541, -0.677)
	# (Jason's model_pivot adds y=-0.44 and scale=0.84, keeping his head safely below the roof)
	var xf: Transform3D = global_transform
	xf.origin = to_global(Vector3(-0.46, 0.78, -0.18))
	return xf

func set_driver(driver: Node) -> void:
	_driver = driver
	if chase_camera != null:
		chase_camera.current = (_driver != null)
	if engine_player != null and engine_player.stream != null:
		if _driver != null:
			if not engine_player.playing:
				engine_player.play()
			engine_player.volume_db = -8.0
		else:
			engine_player.stop()
	if _driver == null:
		_touch_throttle = 0.0
		_touch_brake = 0.0
		_touch_steer = 0.0
		_touch_handbrake = false
	emit_signal("driver_changed", _driver)

func get_driver() -> Node:
	return _driver

func set_door_open(open: bool) -> void:
	if _door_open == open:
		return
	_door_open = open
	_play_part_anim(ANIM_DOOR_DRIVER, open, 2.3)

func toggle_door() -> void:
	set_door_open(not _door_open)

func toggle_hood() -> void:
	_hood_open = not _hood_open
	_play_part_anim(ANIM_HOOD, _hood_open, 1.8)

func toggle_tailgate() -> void:
	_tailgate_open = not _tailgate_open
	_play_part_anim(ANIM_TAILGATE, _tailgate_open, 1.8)

func toggle_headlights() -> void:
	_headlights_on = not _headlights_on
	if headlight_l != null:
		headlight_l.visible = _headlights_on
	if headlight_r != null:
		headlight_r.visible = _headlights_on

func _play_part_anim(anim_name: String, forward: bool, speed: float) -> void:
	if anim_player == null:
		return
	if not anim_player.has_animation(anim_name):
		return
	if forward:
		anim_player.play(anim_name, -1, speed, false)
	else:
		anim_player.play_backwards(anim_name, -1)
		anim_player.speed_scale = speed

func add_look_delta(dx: float, dy: float) -> void:
	_cam_yaw -= dx * 0.005
	_cam_pitch = clampf(_cam_pitch - dy * 0.004, -0.62, 0.25)
	_cam_idle_timer = 0.0

func set_touch_input(throttle: float, brake: float, steer: float, handbrake: bool) -> void:
	_touch_throttle = clampf(throttle, 0.0, 1.0)
	_touch_brake = clampf(brake, 0.0, 1.0)
	_touch_steer = clampf(steer, -1.0, 1.0)
	_touch_handbrake = handbrake

func get_speed_kmh() -> float:
	return absf(_speed) * 3.6

func get_signed_speed() -> float:
	return _speed

func is_door_open() -> bool:
	return _door_open

func is_hood_open() -> bool:
	return _hood_open

func is_tailgate_open() -> bool:
	return _tailgate_open

func _physics_process(delta: float) -> void:
	var throttle: float = _touch_throttle
	var brake: float = _touch_brake
	var steer_in: float = _touch_steer
	var handbrake: bool = _touch_handbrake

	if _driver != null:
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			throttle = maxf(throttle, 1.0)
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			brake = maxf(brake, 1.0)
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			steer_in = clampf(steer_in - 1.0, -1.0, 1.0)
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			steer_in = clampf(steer_in + 1.0, -1.0, 1.0)
		if Input.is_key_pressed(KEY_SPACE):
			handbrake = true

	# Acceleration / braking / coasting
	var target_pitch: float = 0.0
	if _driver != null:
		if handbrake:
			_speed = move_toward(_speed, 0.0, brake_force * 1.15 * delta)
			target_pitch = -0.028 if _speed > 1.0 else 0.0
		elif throttle > 0.01:
			if _speed < -0.5:
				_speed = move_toward(_speed, 0.0, brake_force * delta)
			else:
				_speed = minf(_speed + accel_force * throttle * delta, max_speed)
				target_pitch = 0.024 * throttle
		elif brake > 0.01:
			if _speed > 0.5:
				_speed = move_toward(_speed, 0.0, brake_force * brake * delta)
				target_pitch = -0.032 * brake
			else:
				_speed = maxf(_speed - accel_force * 0.65 * brake * delta, -reverse_speed)
				target_pitch = -0.012 * brake
		else:
			_speed = move_toward(_speed, 0.0, 5.2 * delta)
	else:
		_speed = move_toward(_speed, 0.0, 9.0 * delta)

	# Steering angle smoothing (pressing left -> steer_in = -1 -> positive yaw = turn left)
	var target_steer: float = -steer_in * max_steer_angle
	_steer_angle = move_toward(_steer_angle, target_steer, steer_rate * delta)

	# Turn vehicle based on forward/reverse speed
	if absf(_speed) > 0.12:
		var speed_factor: float = clampf(absf(_speed) / 6.0, 0.0, 1.0)
		var drift_boost: float = 1.45 if handbrake else 1.0
		var dir_sign: float = 1.0 if _speed >= 0.0 else -1.0
		rotation.y += _steer_angle * 2.15 * drift_boost * speed_factor * dir_sign * delta

	# Forward vector (-Z is the front of ford_f150_raptor.glb!)
	var fwd: Vector3 = -global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() > 0.0001:
		fwd = fwd.normalized()

	var vel_y: float = velocity.y
	if not is_on_floor():
		vel_y -= GRAVITY * delta
	else:
		vel_y = -0.5

	var horiz_vel: Vector3 = fwd * _speed
	velocity = Vector3(horiz_vel.x, vel_y, horiz_vel.z)
	move_and_slide()

	# Damp speed on hard wall collision
	if get_slide_collision_count() > 0:
		for i in range(get_slide_collision_count()):
			var col: KinematicCollision3D = get_slide_collision(i)
			if col != null and absf(col.get_normal().y) < 0.45:
				_speed *= 0.68
				break

	# Visual suspension pitch & roll
	var target_roll: float = clampf(_steer_angle * (_speed / 20.0) * 0.15, -0.07, 0.07)
	_body_pitch = lerpf(_body_pitch, target_pitch, clampf(delta * 8.0, 0.0, 1.0))
	_body_roll = lerpf(_body_roll, target_roll, clampf(delta * 8.0, 0.0, 1.0))
	if model_root != null:
		model_root.rotation.x = _body_pitch
		model_root.rotation.z = _body_roll

	# Update wheel steering (true front axle) & forward rolling spin
	var dist: float = _speed * delta
	for w in _front_wheels:
		var sp_node: Node3D = w["spin"]
		var st_node: Node3D = w["steer"]
		var rad: float = float(w["radius"])
		st_node.rotation.y = _steer_angle
		sp_node.rotate_x(-dist / rad)
	for w in _rear_wheels:
		var sp_node: Node3D = w["spin"]
		var rad: float = float(w["radius"])
		sp_node.rotate_x(-dist / rad)

	# Dynamic engine RPM pitch & volume
	if _driver != null and engine_player != null and engine_player.stream != null:
		var speed_ratio: float = clampf(absf(_speed) / max_speed, 0.0, 1.0)
		var target_rpm: float = clampf(speed_ratio * 0.85 + throttle * 0.25 + brake * 0.08, 0.0, 1.0)
		_rpm_norm = lerpf(_rpm_norm, target_rpm, clampf(delta * 6.5, 0.0, 1.0))
		engine_player.pitch_scale = lerpf(0.76, 2.25, _rpm_norm)
		engine_player.volume_db = lerpf(-9.0, 0.5, _rpm_norm)
		if not engine_player.playing:
			engine_player.play()

	# Smoothly recenter chase camera behind the tailgate
	if _driver != null and spring_arm != null:
		_cam_idle_timer += delta
		if _cam_idle_timer > 1.2 and absf(_speed) > 1.5:
			_cam_yaw = lerp_angle(_cam_yaw, 0.0, clampf(delta * 2.8, 0.0, 1.0))
			_cam_pitch = lerpf(_cam_pitch, -0.18, clampf(delta * 2.2, 0.0, 1.0))
		spring_arm.rotation = Vector3(_cam_pitch, _cam_yaw, 0.0)
