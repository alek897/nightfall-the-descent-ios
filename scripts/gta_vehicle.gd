extends CharacterBody3D
class_name GTAVehicle

signal driver_changed(driver: Node)
signal camera_mode_changed(first_person: bool)

@export var vehicle_name: String = "Ford F-150 Raptor"
@export var max_speed: float = 28.0
@export var reverse_speed: float = 10.5
@export var accel_force: float = 15.0
@export var brake_force: float = 23.0
@export var steer_rate: float = 2.8
@export var max_steer_angle: float = 0.50
@export var model_path: String = "res://assets/models/ford_f150_raptor.glb"

const MODEL_GROUND_OFFSET := 0.756
const GRAVITY := 24.0

var model_root: Node3D = null
var anim_player: AnimationPlayer = null
var chase_pivot: Node3D = null
var spring_arm: SpringArm3D = null
var chase_camera: Camera3D = null
var fp_camera: Camera3D = null
var headlight_l: SpotLight3D = null
var headlight_r: SpotLight3D = null
var engine_player: AudioStreamPlayer3D = null
var door_sfx_player: AudioStreamPlayer3D = null
var _sfx_door_open: AudioStream = null
var _sfx_door_close: AudioStream = null

var _anim_door_driver: String = ""
var _anim_hood: String = ""
var _anim_tailgate: String = ""

var _driver: Node = null
var _door_open: bool = false
var _hood_open: bool = false
var _tailgate_open: bool = false
var _headlights_on: bool = true
var _night_mode: bool = false
var _first_person: bool = false

var _speed: float = 0.0
var _steer_angle: float = 0.0
var _cam_yaw: float = 0.0
var _cam_pitch: float = -0.15
var _boarding_cam: bool = false
var _chase_settle_timer: float = 0.0
var _cam_idle_timer: float = 0.0
var _rpm_norm: float = 0.0

var _body_pitch: float = 0.0
var _body_roll: float = 0.0
var _ground_normal: Vector3 = Vector3.UP
var _airborne_time: float = 0.0

var _touch_throttle: float = 0.0
var _touch_brake: float = 0.0
var _touch_steer: float = 0.0
var _touch_handbrake: bool = false

var _front_wheels: Array[Dictionary] = []
var _rear_wheels: Array[Dictionary] = []

const WHEEL_PROBES := [
	Vector3(-0.90, 0.85, -1.82), # 0 FL
	Vector3( 0.90, 0.85, -1.82), # 1 FR
	Vector3(-0.90, 0.85,  1.92), # 2 RL
	Vector3( 0.90, 0.85,  1.92), # 3 RR
]

func _ready() -> void:
	add_to_group("vehicles")
	collision_layer = 1
	collision_mask = 1
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(52.0)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.38, 2.00, 5.70)
	col.shape = box
	col.position = Vector3(0.0, 1.08, 0.15)
	add_child(col)

	_setup_model()
	_setup_cameras()
	_setup_headlights()
	_setup_audio()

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

	anim_player = _find_animation_player(inst_3d)
	if anim_player != null:
		anim_player.stop()
		for an in anim_player.get_animation_list():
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

	_wrap_wheel_match(inst_3d, ["wheell588", "wheel_l_58"], true)
	_wrap_wheel_match(inst_3d, ["wheellf57001199", "wheellf57"], true)
	_wrap_wheel_match(inst_3d, ["wheel595"], false)
	_wrap_wheel_match(inst_3d, ["wheellf4911", "wheellf49"], false)

	if _front_wheels.size() + _rear_wheels.size() < 4:
		_discover_wheels_by_position(inst_3d)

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
		if ctr.y > 1.25:
			continue
		_wrap_wheel_node(wn, ctr.z < 0.0)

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

	var entry: Dictionary = {"src": wheel, "steer": steer_pivot, "spin": spin_pivot, "radius": radius}
	if is_front:
		_front_wheels.append(entry)
	else:
		_rear_wheels.append(entry)

func _setup_cameras() -> void:
	chase_pivot = Node3D.new()
	chase_pivot.name = "ChasePivot"
	chase_pivot.position = Vector3(0.0, 2.12, 0.35)
	add_child(chase_pivot)

	spring_arm = SpringArm3D.new()
	spring_arm.spring_length = 6.8
	spring_arm.collision_mask = 1
	spring_arm.rotation = Vector3(_cam_pitch, 0.0, 0.0)
	chase_pivot.add_child(spring_arm)

	chase_camera = Camera3D.new()
	chase_camera.fov = 58.0
	chase_camera.near = 0.2
	chase_camera.far = 360.0
	chase_camera.current = false
	spring_arm.add_child(chase_camera)

	# First-person cockpit camera (inside cab right above steering wheel facing -Z)
	fp_camera = Camera3D.new()
	fp_camera.name = "FirstPersonCamera"
	fp_camera.position = Vector3(-0.46, 1.72, -0.26)
	fp_camera.rotation = Vector3(-0.04, 0.0, 0.0)
	fp_camera.fov = 76.0
	fp_camera.near = 0.08
	fp_camera.far = 360.0
	fp_camera.current = false
	add_child(fp_camera)

func _setup_headlights() -> void:
	headlight_l = SpotLight3D.new()
	headlight_l.position = Vector3(-0.77, 1.22, -2.65)
	headlight_l.rotation_degrees = Vector3(-8.0, 0.0, 0.0)
	headlight_l.light_color = Color(1.0, 0.96, 0.86)
	headlight_l.light_energy = 4.2
	headlight_l.spot_range = 38.0
	headlight_l.spot_angle = 38.0
	headlight_l.visible = _headlights_on
	add_child(headlight_l)

	headlight_r = SpotLight3D.new()
	headlight_r.position = Vector3(0.77, 1.22, -2.65)
	headlight_r.rotation_degrees = Vector3(-8.0, 0.0, 0.0)
	headlight_r.light_color = Color(1.0, 0.96, 0.86)
	headlight_r.light_energy = 4.2
	headlight_r.spot_range = 38.0
	headlight_r.spot_angle = 38.0
	headlight_r.visible = _headlights_on
	add_child(headlight_r)

func set_night_mode(is_night: bool) -> void:
	_night_mode = is_night
	var energy: float = 11.0 if is_night else 3.8
	var rng: float = 65.0 if is_night else 36.0
	if headlight_l != null:
		headlight_l.light_energy = energy
		headlight_l.spot_range = rng
		if is_night: headlight_l.visible = true
	if headlight_r != null:
		headlight_r.light_energy = energy
		headlight_r.spot_range = rng
		if is_night: headlight_r.visible = true
	if is_night:
		_headlights_on = true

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

func _setup_audio() -> void:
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

	door_sfx_player = AudioStreamPlayer3D.new()
	door_sfx_player.name = "DoorSFX"
	door_sfx_player.position = Vector3(-1.05, 1.15, -0.45)
	door_sfx_player.unit_size = 6.0
	door_sfx_player.max_distance = 28.0
	add_child(door_sfx_player)

	_sfx_door_open = load("res://assets/audio/car_door_open.wav") as AudioStream
	_sfx_door_close = load("res://assets/audio/car_door_close.wav") as AudioStream

# --- Public API used by JasonController & TestPolygon ---

func get_door_approach_position() -> Vector3:
	return to_global(Vector3(-1.86, 0.0, -0.45))

func get_tailgate_position() -> Vector3:
	return to_global(Vector3(0.0, 0.0, 3.65))

func get_driver_seat_transform() -> Transform3D:
	var xf: Transform3D = global_transform
	xf.origin = to_global(Vector3(-0.46, 0.78, -0.18))
	return xf

func _sync_active_camera() -> void:
	if _driver == null:
		if chase_camera != null: chase_camera.current = false
		if fp_camera != null: fp_camera.current = false
		return
	if _first_person:
		if chase_camera != null: chase_camera.current = false
		if fp_camera != null: fp_camera.current = true
	else:
		if fp_camera != null: fp_camera.current = false
		if chase_camera != null: chase_camera.current = true

func toggle_camera_mode() -> void:
	_first_person = not _first_person
	_cam_yaw = 0.0
	_cam_pitch = -0.04 if _first_person else -0.18
	_sync_active_camera()
	emit_signal("camera_mode_changed", _first_person)

func is_first_person() -> bool:
	return _first_person

func begin_boarding_camera() -> void:
	# Match reference video (00:19-00:21): sweep camera to 3/4 rear-left driver-door view
	_boarding_cam = true
	_first_person = false
	_cam_yaw = -0.82
	_cam_pitch = -0.24
	_cam_idle_timer = 0.0
	if spring_arm != null:
		spring_arm.spring_length = 5.4
		spring_arm.rotation = Vector3(_cam_pitch, _cam_yaw, 0.0)
	if chase_camera != null:
		chase_camera.current = true
	if fp_camera != null:
		fp_camera.current = false

func set_driver(driver: Node) -> void:
	var was_boarding: bool = _boarding_cam
	_boarding_cam = false
	_driver = driver
	if _driver != null and was_boarding:
		# Start smooth cinematic whip behind tailgate over ~0.9s (reference 00:21-00:23)
		_chase_settle_timer = 0.95
		_cam_idle_timer = 2.0
	_sync_active_camera()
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
	_play_part_anim(_anim_door_driver, open, 2.2)
	if door_sfx_player != null:
		var s: AudioStream = _sfx_door_open if open else _sfx_door_close
		if s != null:
			door_sfx_player.volume_db = linear_to_db(maxf(0.05, GameSettings.sfx_volume))
			door_sfx_player.stream = s
			door_sfx_player.play()

func toggle_door() -> void:
	set_door_open(not _door_open)

func toggle_hood() -> void:
	_hood_open = not _hood_open
	_play_part_anim(_anim_hood, _hood_open, 1.9)
	if door_sfx_player != null and _sfx_door_open != null:
		door_sfx_player.stream = _sfx_door_open if _hood_open else _sfx_door_close
		door_sfx_player.volume_db = linear_to_db(maxf(0.05, GameSettings.sfx_volume)) - 2.0
		door_sfx_player.play()

func toggle_tailgate() -> void:
	_tailgate_open = not _tailgate_open
	_play_part_anim(_anim_tailgate, _tailgate_open, 1.9)
	if door_sfx_player != null and _sfx_door_open != null:
		door_sfx_player.stream = _sfx_door_open if _tailgate_open else _sfx_door_close
		door_sfx_player.volume_db = linear_to_db(maxf(0.05, GameSettings.sfx_volume)) - 1.5
		door_sfx_player.play()

func toggle_headlights() -> void:
	_headlights_on = not _headlights_on
	if headlight_l != null: headlight_l.visible = _headlights_on
	if headlight_r != null: headlight_r.visible = _headlights_on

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
	var sens: float = GameSettings.cam_sensitivity
	var inv: float = -1.0 if GameSettings.invert_y else 1.0
	_cam_yaw -= dx * 0.005 * sens
	_cam_pitch = clampf(_cam_pitch - dy * 0.004 * sens * inv, -0.58 if not _first_person else -0.35, 0.28 if not _first_person else 0.35)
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

func _probe_wheels_and_align(delta: float) -> int:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return 0
	var excl: Array[RID] = [get_rid()]
	var norm_sum: Vector3 = Vector3.ZERO
	var hit_flags: Array[bool] = [false, false, false, false]
	var hits: int = 0
	for i in range(4):
		var local_p: Vector3 = WHEEL_PROBES[i]
		var world_from: Vector3 = to_global(local_p + Vector3(0.0, 1.3, 0.0))
		var world_to: Vector3 = to_global(local_p + Vector3(0.0, -1.35, 0.0))
		var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(world_from, world_to, 1, excl)
		var res: Dictionary = space.intersect_ray(q)
		if res.size() > 0:
			var n: Vector3 = res["normal"]
			if n.y > 0.32:
				norm_sum += n
				hit_flags[i] = true
				hits += 1

	# Realistic ramp/edge physics:
	# 3-4 wheels supported -> stay smoothly aligned to slope/ground
	# 0-2 wheels supported -> disable snap, tip realistically toward the unsupported side & fall!
	if hits >= 3:
		_airborne_time = 0.0
		floor_snap_length = 0.42
		var target_up: Vector3 = (norm_sum / float(hits)).normalized()
		_ground_normal = _ground_normal.slerp(target_up, clampf(delta * 10.0, 0.0, 1.0)).normalized()
		var fwd: Vector3 = -global_transform.basis.z
		var right: Vector3 = fwd.cross(_ground_normal)
		if right.length_squared() > 0.0001:
			right = right.normalized()
			var aligned_fwd: Vector3 = _ground_normal.cross(right).normalized()
			var target_basis: Basis = Basis(right, _ground_normal, -aligned_fwd).orthonormalized()
			global_transform.basis = global_transform.basis.orthonormalized().slerp(target_basis, clampf(delta * 11.0, 0.0, 1.0))
	else:
		_airborne_time += delta
		floor_snap_length = 0.0
		# Tip nose down if front wheels are off edge, or tilt left/right if one side is hanging off!
		var front_hits: int = (1 if hit_flags[0] else 0) + (1 if hit_flags[1] else 0)
		var rear_hits: int = (1 if hit_flags[2] else 0) + (1 if hit_flags[3] else 0)
		var left_hits: int = (1 if hit_flags[0] else 0) + (1 if hit_flags[2] else 0)
		var right_hits: int = (1 if hit_flags[1] else 0) + (1 if hit_flags[3] else 0)
		var tip_pitch: float = float(rear_hits - front_hits) * -0.95
		var tip_roll: float = float(right_hits - left_hits) * -0.85
		rotate_object_local(Vector3.RIGHT, tip_pitch * delta)
		rotate_object_local(Vector3.BACK, tip_roll * delta)
		# Gently return toward level when fully mid-air after tipping
		if hits == 0 and _airborne_time > 0.35:
			var fwd_a: Vector3 = -global_transform.basis.z
			var r_a: Vector3 = fwd_a.cross(Vector3.UP)
			if r_a.length_squared() > 0.0001:
				r_a = r_a.normalized()
				var af: Vector3 = Vector3.UP.cross(r_a).normalized()
				var lvl: Basis = Basis(r_a, Vector3.UP, -af).orthonormalized()
				global_transform.basis = global_transform.basis.orthonormalized().slerp(lvl, clampf(delta * 1.4, 0.0, 1.0))
	return hits

func _physics_process(delta: float) -> void:
	var throttle: float = _touch_throttle
	var brake: float = _touch_brake
	var steer_in: float = _touch_steer
	var handbrake: bool = _touch_handbrake

	if _driver != null:
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): throttle = maxf(throttle, 1.0)
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): brake = maxf(brake, 1.0)
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): steer_in = clampf(steer_in - 1.0, -1.0, 1.0)
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): steer_in = clampf(steer_in + 1.0, -1.0, 1.0)
		if Input.is_key_pressed(KEY_SPACE): handbrake = true

	var supported_wheels: int = _probe_wheels_and_align(delta)
	var grounded: bool = (supported_wheels >= 3)

	var target_pitch: float = 0.0
	if _driver != null and grounded:
		if handbrake:
			_speed = move_toward(_speed, 0.0, brake_force * 1.15 * delta)
			target_pitch = -0.028 if _speed > 1.0 else 0.0
		elif throttle > 0.01:
			if _speed < -0.5: _speed = move_toward(_speed, 0.0, brake_force * delta)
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
	elif grounded:
		_speed = move_toward(_speed, 0.0, 9.0 * delta)

	var target_steer: float = -steer_in * max_steer_angle * clampf(GameSettings.steer_sensitivity, 0.5, 1.6)
	_steer_angle = move_toward(_steer_angle, target_steer, steer_rate * delta)

	if grounded and absf(_speed) > 0.12:
		var speed_factor: float = clampf(absf(_speed) / 6.0, 0.0, 1.0)
		var drift_boost: float = 1.45 if handbrake else 1.0
		var dir_sign: float = 1.0 if _speed >= 0.0 else -1.0
		rotate_y(_steer_angle * 2.15 * drift_boost * speed_factor * dir_sign * delta)

	var fwd: Vector3 = -global_transform.basis.z
	if fwd.length_squared() > 0.0001:
		fwd = fwd.normalized()

	var vel_y: float = velocity.y
	if not grounded:
		vel_y -= GRAVITY * delta
		velocity = Vector3(velocity.x * 0.992, vel_y, velocity.z * 0.992)
	else:
		var move_vec: Vector3 = fwd * _speed
		velocity = Vector3(move_vec.x, move_vec.y - 0.55, move_vec.z)
	move_and_slide()

	if get_slide_collision_count() > 0:
		for i in range(get_slide_collision_count()):
			var col: KinematicCollision3D = get_slide_collision(i)
			if col != null and absf(col.get_normal().y) < 0.40:
				_speed *= 0.68
				break

	var target_roll: float = clampf(_steer_angle * (_speed / 20.0) * 0.14, -0.065, 0.065)
	_body_pitch = lerpf(_body_pitch, target_pitch, clampf(delta * 8.0, 0.0, 1.0))
	_body_roll = lerpf(_body_roll, target_roll, clampf(delta * 8.0, 0.0, 1.0))
	if model_root != null:
		model_root.rotation.x = _body_pitch
		model_root.rotation.z = _body_roll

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

	if _driver != null and engine_player != null and engine_player.stream != null:
		var speed_ratio: float = clampf(absf(_speed) / max_speed, 0.0, 1.0)
		var target_rpm: float = clampf(speed_ratio * 0.85 + throttle * 0.25 + brake * 0.08, 0.0, 1.0)
		_rpm_norm = lerpf(_rpm_norm, target_rpm, clampf(delta * 6.5, 0.0, 1.0))
		engine_player.pitch_scale = lerpf(0.76, 2.25, _rpm_norm)
		var eng_db_boost: float = linear_to_db(maxf(0.05, GameSettings.engine_volume))
		engine_player.volume_db = lerpf(-9.0, 0.5, _rpm_norm) + eng_db_boost
		if not engine_player.playing:
			engine_player.play()

	if _boarding_cam and spring_arm != null:
		# Hold crisp 3/4 side view showing open door & Jason climbing into driver seat
		_cam_yaw = lerp_angle(_cam_yaw, -0.78, clampf(delta * 5.0, 0.0, 1.0))
		_cam_pitch = lerpf(_cam_pitch, -0.25, clampf(delta * 5.0, 0.0, 1.0))
		spring_arm.spring_length = lerpf(spring_arm.spring_length, 5.2, clampf(delta * 4.5, 0.0, 1.0))
		spring_arm.rotation = Vector3(_cam_pitch, _cam_yaw, 0.0)
	elif _driver != null:
		_cam_idle_timer += delta
		if _chase_settle_timer > 0.0:
			_chase_settle_timer = maxf(0.0, _chase_settle_timer - delta)
		if _first_person and fp_camera != null:
			fp_camera.rotation = Vector3(_cam_pitch, clampf(_cam_yaw, -1.1, 1.1), 0.0)
		elif spring_arm != null:
			if _chase_settle_timer > 0.0:
				# Smooth whip from 3/4 side view to behind tailgate (00:21-00:23)
				_cam_yaw = lerp_angle(_cam_yaw, 0.0, clampf(delta * 4.2, 0.0, 1.0))
				_cam_pitch = lerpf(_cam_pitch, -0.15, clampf(delta * 4.0, 0.0, 1.0))
				spring_arm.spring_length = lerpf(spring_arm.spring_length, 6.8, clampf(delta * 3.8, 0.0, 1.0))
			elif _cam_idle_timer > 1.2 and absf(_speed) > 1.5:
				_cam_yaw = lerp_angle(_cam_yaw, 0.0, clampf(delta * 2.8, 0.0, 1.0))
				_cam_pitch = lerpf(_cam_pitch, -0.15, clampf(delta * 2.2, 0.0, 1.0))
			spring_arm.rotation = Vector3(_cam_pitch, _cam_yaw, 0.0)
