extends CharacterBody3D
class_name GTAVehicle

signal driver_changed(driver: Node)

@export var vehicle_name: String = "Ford F-150 Raptor"
@export var max_speed: float = 28.0
@export var reverse_speed: float = 10.5
@export var accel_force: float = 15.0
@export var brake_force: float = 23.0
@export var steer_rate: float = 2.8
@export var max_steer_angle: float = 0.50
@export var model_path: String = "res://assets/models/ford_f150_raptor.glb"

# ford_f150_raptor.glb has its front headlights/hood facing -Z and bottom tires at Y = -0.756
const MODEL_GROUND_OFFSET := 0.756
const GRAVITY := 22.0

var model_root: Node3D = null
var anim_player: AnimationPlayer = null
var chase_pivot: Node3D = null
var spring_arm: SpringArm3D = null
var chase_camera: Camera3D = null
var headlight_l: SpotLight3D = null
var headlight_r: SpotLight3D = null
var engine_player: AudioStreamPlayer3D = null

# Resolved sanitized animation names inside Godot's imported AnimationPlayer
var _anim_door_driver: String = ""
var _anim_hood: String = ""
var _anim_tailgate: String = ""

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

# Body suspension visual tilt (relative to aligned ground basis)
var _body_pitch: float = 0.0
var _body_roll: float = 0.0
var _ground_normal: Vector3 = Vector3.UP

# Touch input state (set by TestPolygon HUD)
var _touch_throttle: float = 0.0
var _touch_brake: float = 0.0
var _touch_steer: float = 0.0
var _touch_handbrake: bool = false

# Programmatic wheel pivots: { "spin": Node3D, "steer": Node3D, "radius": float }
var _front_wheels: Array[Dictionary] = []
var _rear_wheels: Array[Dictionary] = []

# Wheel local probe points for 4-corner slope/ramp alignment
const WHEEL_PROBES := [
	Vector3(-0.90, 0.85, -1.82), # FL
	Vector3( 0.90, 0.85, -1.82), # FR
	Vector3(-0.90, 0.85,  1.92), # RL
	Vector3( 0.90, 0.85,  1.92), # RR
]

func _ready() -> void:
	add_to_group("vehicles")
	collision_layer = 1
	collision_mask = 1
	floor_snap_length = 0.65
	floor_max_angle = deg_to_rad(52.0)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.38, 2.00, 5.70)
	col.shape = box
	col.position = Vector3(0.0, 1.08, 0.15)
	add_child(col)

	_setup_model()
	_setup_chase_camera()
	_setup_headlights()
	_setup_engine_audio()

func _norm_name(s: String) -> String:
	var out: String = s.to_lower()
	for ch in ["[", "]", ".", "-", " ", "_"]:
		out = out.replace(ch, "")
	return out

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

	# Resolve sanitized animation names (Godot replaces '.' with '_' during GLB import!)
	anim_player = _find_animation_player(inst_3d)
	if anim_player != null:
		anim_player.stop()
		var alist: PackedStringArray = anim_player.get_animation_list()
		for an in alist:
			var low: String = String(an).to_lower()
			var a: Animation = anim_player.get_animation(an)
			if a != null:
				a.loop_mode = Animation.LOOP_NONE
			if "126" in low:
				_anim_door_driver = String(an)
			elif "93" in low:
				_anim_hood = String(an)
			elif "91" in low:
				_anim_tailgate = String(an)
		print("GTAVehicle anims -> door=", _anim_door_driver, " hood=", _anim_hood, " tailgate=", _anim_tailgate)

	# Find all 4 driving wheel nodes robustly (ignoring Godot's stripped brackets/dots!)
	# Front axle is at -Z (headlights at Z=-2.41); Rear axle is at +Z (taillights at Z=+2.95).
	_wrap_wheel_match(inst_3d, ["wheell588", "wheel_l_58"], true)            # front right (-Z, +X)
	_wrap_wheel_match(inst_3d, ["wheellf57001199", "wheellf57"], true)      # front left  (-Z, -X)
	_wrap_wheel_match(inst_3d, ["wheel595"], false)                         # rear right  (+Z, +X)
	_wrap_wheel_match(inst_3d, ["wheellf4911", "wheellf49"], false)         # rear left   (+Z, -X)

	# Position-based safety net if any wheel node still wasn't found by name
	if _front_wheels.size() + _rear_wheels.size() < 4:
		_discover_wheels_by_position(inst_3d)
	print("GTAVehicle wheels -> front=", _front_wheels.size(), " rear=", _rear_wheels.size())

func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found: AnimationPlayer = _find_animation_player(child)
		if found != null:
			return found
	return null

func _find_node_fuzzy(node: Node, keys: Array) -> Node3D:
	var nrm: String = _norm_name(String(node.name))
	for k in keys:
		if nrm == String(k) or (nrm.contains(String(k)) and not nrm.contains("steering") and not nrm.contains("001206") and not nrm.contains("002209")):
			if node is Node3D:
				return node as Node3D
	for child in node.get_children():
		var found: Node3D = _find_node_fuzzy(child, keys)
		if found != null:
			return found
	return null

func _discover_wheels_by_position(root: Node3D) -> void:
	var candidates: Array[Node3D] = []
	_collect_wheel_candidates(root, candidates)
	for wn in candidates:
		var already: bool = false
		for e in _front_wheels:
			if e["src"] == wn: already = true
		for e in _rear_wheels:
			if e["src"] == wn: already = true
		if already:
			continue
		var st: Dictionary = {"init": false, "min": Vector3.ZERO, "max": Vector3.ZERO}
		_compute_world_aabb(wn, st)
		if not bool(st["init"]):
			continue
		var ctr: Vector3 = to_local((st["min"] + st["max"]) * 0.5)
		# Skip spare tires mounted high in the truck bed (y > 1.25)
		if ctr.y > 1.25:
			continue
		var is_front: bool = (ctr.z < 0.0)
		_wrap_wheel_node(wn, is_front)

func _collect_wheel_candidates(node: Node, out: Array[Node3D]) -> void:
	var low: String = String(node.name).to_lower()
	if "wheel" in low and not "steering" in low and not "steerpivot" in low and not "spinpivot" in low and node is Node3D:
		out.append(node as Node3D)
		return
	for ch in node.get_children():
		_collect_wheel_candidates(ch, out)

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

func _wrap_wheel_match(inst_3d: Node3D, keys: Array, is_front: bool) -> void:
	var wn: Node3D = _find_node_fuzzy(inst_3d, keys)
	if wn != null:
		_wrap_wheel_node(wn, is_front)

func _wrap_wheel_node(wheel: Node3D, is_front: bool) -> void:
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
	steer_pivot.name = "SteerPivot_" + String(wheel.name)
	parent_node.add_child(steer_pivot)
	steer_pivot.global_position = center_world
	steer_pivot.global_basis = global_basis

	var spin_pivot: Node3D = Node3D.new()
	spin_pivot.name = "SpinPivot_" + String(wheel.name)
	steer_pivot.add_child(spin_pivot)

	parent_node.remove_child(wheel)
	spin_pivot.add_child(wheel)
	wheel.global_transform = wheel_global_xf

	var entry: Dictionary = {
		"src": wheel,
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

	spring_arm = SpringArm3D.new()
	spring_arm.spring_length = 8.4
	spring_arm.collision_mask = 1
	spring_arm.rotation = Vector3(_cam_pitch, 0.0, 0.0)
	chase_pivot.add_child(spring_arm)

	chase_camera = Camera3D.new()
	chase_camera.fov = 66.0
	chase_camera.near = 0.2
	chase_camera.far = 360.0
	chase_camera.current = false
	spring_arm.add_child(chase_camera)

func _setup_headlights() -> void:
	headlight_l = SpotLight3D.new()
	headlight_l.position = Vector3(-0.77, 1.22, -2.65)
	headlight_l.rotation_degrees = Vector3(-8.0, 0.0, 0.0)
	headlight_l.light_color = Color(1.0, 0.96, 0.86)
	headlight_l.light_energy = 4.2
	headlight_l.spot_range = 34.0
	headlight_l.spot_angle = 36.0
	headlight_l.visible = _headlights_on
	add_child(headlight_l)

	headlight_r = SpotLight3D.new()
	headlight_r.position = Vector3(0.77, 1.22, -2.65)
	headlight_r.rotation_degrees = Vector3(-8.0, 0.0, 0.0)
	headlight_r.light_color = Color(1.0, 0.96, 0.86)
	headlight_r.light_energy = 4.2
	headlight_r.spot_range = 34.0
	headlight_r.spot_angle = 36.0
	headlight_r.visible = _headlights_on
	add_child(headlight_r)

func _find_ford_engine_audio() -> AudioStream:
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
		candidates.sort()
		for path in candidates:
			if path != "res://assets/audio/ford_engine.wav":
				var s_custom: AudioStream = load(path) as AudioStream
				if s_custom != null:
					return s_custom
	return load("res://assets/audio/ford_engine.wav") as AudioStream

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
	return to_global(Vector3(-1.82, 0.0, -0.45))

func get_driver_seat_transform() -> Transform3D:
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
	_play_part_anim(_anim_door_driver, open, 2.4)

func toggle_door() -> void:
	set_door_open(not _door_open)

func toggle_hood() -> void:
	_hood_open = not _hood_open
	_play_part_anim(_anim_hood, _hood_open, 1.9)

func toggle_tailgate() -> void:
	_tailgate_open = not _tailgate_open
	_play_part_anim(_anim_tailgate, _tailgate_open, 1.9)

func toggle_headlights() -> void:
	_headlights_on = not _headlights_on
	if headlight_l != null:
		headlight_l.visible = _headlights_on
	if headlight_r != null:
		headlight_r.visible = _headlights_on

func _play_part_anim(anim_name: String, forward: bool, speed: float) -> void:
	if anim_player == null or anim_name == "":
		return
	if not anim_player.has_animation(anim_name):
		return
	if forward:
		anim_player.play(anim_name, -1, speed, false)
	else:
		anim_player.play(anim_name, -1, -speed, true)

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

func _update_ground_alignment(delta: float) -> void:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return
	var excl: Array[RID] = [get_rid()]
	var norm_sum: Vector3 = Vector3.ZERO
	var hits: int = 0
	for local_p in WHEEL_PROBES:
		var world_from: Vector3 = to_global(local_p + Vector3(0.0, 1.6, 0.0))
		var world_to: Vector3 = to_global(local_p + Vector3(0.0, -2.1, 0.0))
		var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(world_from, world_to, 1, excl)
		var res: Dictionary = space.intersect_ray(q)
		if res.size() > 0:
			var n: Vector3 = res["normal"]
			if n.y > 0.35:
				norm_sum += n
				hits += 1
	var target_up: Vector3 = (norm_sum / float(hits)).normalized() if hits >= 2 else Vector3.UP
	_ground_normal = _ground_normal.slerp(target_up, clampf(delta * 9.0, 0.0, 1.0)).normalized()

	# Align basis to ground normal while preserving current yaw heading (-Z forward)
	var fwd: Vector3 = -global_transform.basis.z
	var right: Vector3 = fwd.cross(_ground_normal)
	if right.length_squared() < 0.0001:
		return
	right = right.normalized()
	var aligned_fwd: Vector3 = _ground_normal.cross(right).normalized()
	# Godot basis Z points backward (-aligned_fwd)
	var target_basis: Basis = Basis(right, _ground_normal, -aligned_fwd).orthonormalized()
	global_transform.basis = global_transform.basis.orthonormalized().slerp(target_basis, clampf(delta * 10.0, 0.0, 1.0))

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

	# Smooth steering angle (left = positive yaw rotation)
	var target_steer: float = -steer_in * max_steer_angle
	_steer_angle = move_toward(_steer_angle, target_steer, steer_rate * delta)

	if absf(_speed) > 0.12:
		var speed_factor: float = clampf(absf(_speed) / 6.0, 0.0, 1.0)
		var drift_boost: float = 1.45 if handbrake else 1.0
		var dir_sign: float = 1.0 if _speed >= 0.0 else -1.0
		rotate_y(_steer_angle * 2.15 * drift_boost * speed_factor * dir_sign * delta)

	# Move along slope-aligned forward vector so ramps carry the truck smoothly!
	var fwd: Vector3 = -global_transform.basis.z
	if fwd.length_squared() > 0.0001:
		fwd = fwd.normalized()

	var vel_y: float = velocity.y
	if not is_on_floor():
		vel_y -= GRAVITY * delta
	else:
		vel_y = minf(vel_y, -0.5)

	var move_vec: Vector3 = fwd * _speed
	velocity = Vector3(move_vec.x, vel_y if not is_on_floor() else move_vec.y - 0.8, move_vec.z)
	move_and_slide()

	# Align truck pitch & roll to the terrain/ramp underneath!
	_update_ground_alignment(delta)

	if get_slide_collision_count() > 0:
		for i in range(get_slide_collision_count()):
			var col: KinematicCollision3D = get_slide_collision(i)
			if col != null and absf(col.get_normal().y) < 0.40:
				_speed *= 0.68
				break

	# Visual suspension pitch & roll
	var target_roll: float = clampf(_steer_angle * (_speed / 20.0) * 0.14, -0.065, 0.065)
	_body_pitch = lerpf(_body_pitch, target_pitch, clampf(delta * 8.0, 0.0, 1.0))
	_body_roll = lerpf(_body_roll, target_roll, clampf(delta * 8.0, 0.0, 1.0))
	if model_root != null:
		model_root.rotation.x = _body_pitch
		model_root.rotation.z = _body_roll

	# Spin all 4 wheels & steer front 2 wheels!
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

	if _driver != null and spring_arm != null:
		_cam_idle_timer += delta
		if _cam_idle_timer > 1.2 and absf(_speed) > 1.5:
			_cam_yaw = lerp_angle(_cam_yaw, 0.0, clampf(delta * 2.8, 0.0, 1.0))
			_cam_pitch = lerpf(_cam_pitch, -0.18, clampf(delta * 2.2, 0.0, 1.0))
		spring_arm.rotation = Vector3(_cam_pitch, _cam_yaw, 0.0)
