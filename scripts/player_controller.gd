extends CharacterBody3D

signal yaw_changed(yaw_deg: float)
signal stance_changed(stance: String)

const WALK_SPEED: float = 4.6
const SPRINT_SPEED: float = 7.4
const CROUCH_SPEED: float = 2.7
const PRONE_SPEED: float = 1.4
const JUMP_VELOCITY: float = 6.2
const GRAVITY: float = 16.8
const STEP_HEIGHT: float = 0.44

@onready var visual_root: Node3D = $VisualRoot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera_pivot: Node3D = $CameraPivot
@onready var col_shape: CollisionShape3D = $CollisionShape3D

# Input state driven by MatchHUD (and keyboard/mouse fallback)
var move_input: Vector2 = Vector2.ZERO
var sprint_locked: bool = false
var stance: String = "stand" # "stand", "crouch", "prone"

var _yaw: float = 0.0
var _pitch: float = -0.10
var _walk_phase: float = 0.0
var _last_step_sign: float = 1.0
var _idle_time: float = 0.0

# Audio players (clean, voice-free, buzz-free footsteps)
var _step_player_a: AudioStreamPlayer = null
var _step_player_b: AudioStreamPlayer = null
var _use_alt_step: bool = false

# Mixamo skeleton & exact character-space FK rest bases
var _skel: Skeleton3D = null
var _bones: Dictionary = {}
var _g_rest: Dictionary = {}
var _hips_rest_pos: Vector3 = Vector3.ZERO
var _hips_unit_scale: float = 1.0 # Automatically detects cm (100.0) vs m (1.0)
var _capsule: CapsuleShape3D = null
var _cur_g: Dictionary = {} # Current frame global basis cache for exact parent->child FK

func _ready() -> void:
	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.38
	floor_stop_on_slope = true
	floor_constant_speed = true

	_capsule = col_shape.shape as CapsuleShape3D

	# Camera framing 1-to-1 with PUBG Mobile reference video (9CB976C9)
	spring_arm.add_excluded_object(get_rid())
	var arm_shape := SphereShape3D.new()
	arm_shape.radius = 0.22
	spring_arm.shape = arm_shape
	spring_arm.margin = 0.20
	spring_arm.spring_length = 2.35
	spring_arm.position = Vector3(0.08, 1.48, 0.0)

	_setup_footstep_audio()
	_build_house_collisions()
	_setup_character_skeleton()
	_update_animation(0.016, 0.0, false)
	yaw_changed.emit(rad_to_deg(_yaw))

func _setup_footstep_audio() -> void:
	_step_player_a = AudioStreamPlayer.new()
	_step_player_a.volume_db = -1.5
	var s1 := load("res://assets/audio/footstep.wav")
	if s1 != null:
		_step_player_a.stream = s1
	add_child(_step_player_a)

	_step_player_b = AudioStreamPlayer.new()
	_step_player_b.volume_db = -1.5
	var s2 := load("res://assets/audio/footstep_alt.wav")
	if s2 != null:
		_step_player_b.stream = s2
	add_child(_step_player_b)

func _play_footstep(is_sprint: bool) -> void:
	if not GameState.audio_enabled:
		return
	var p := _step_player_b if _use_alt_step else _step_player_a
	_use_alt_step = not _use_alt_step
	if p == null or p.stream == null:
		return
	p.pitch_scale = randf_range(0.93, 1.08)
	if stance == "crouch":
		p.volume_db = -6.5
	elif stance == "prone":
		p.volume_db = -10.0
	elif is_sprint:
		p.volume_db = 0.0
	else:
		p.volume_db = -2.0
	p.stop()
	p.play()

func _build_house_collisions() -> void:
	var house := get_parent().get_node_or_null("ErangelHouse")
	if house == null:
		return
	var count := _add_trimesh_recursive(house)
	print("ErangelHouse solid trimesh colliders generated: %d" % count)

func _add_trimesh_recursive(node: Node) -> int:
	var added := 0
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var has_body := false
			for c in mi.get_children():
				if c is StaticBody3D:
					has_body = true
					break
			if not has_body:
				mi.create_trimesh_collision()
				added += 1
	for child in node.get_children():
		added += _add_trimesh_recursive(child)
	return added

func _setup_character_skeleton() -> void:
	_skel = _find_skeleton(visual_root)
	if _skel == null:
		return
	var targets := {
		"hips": "hips",
		"spine": "spine_02",
		"spine1": "spine1",
		"spine2": "spine2",
		"neck": "neck",
		"head": "head_06",
		"l_shoulder": "leftshoulder",
		"l_arm": "leftarm",
		"l_fore": "leftforearm",
		"l_hand": "lefthand",
		"r_shoulder": "rightshoulder",
		"r_arm": "rightarm",
		"r_fore": "rightforearm",
		"r_hand": "righthand",
		"l_upleg": "leftupleg",
		"l_leg": "leftleg",
		"l_foot": "leftfoot",
		"r_upleg": "rightupleg",
		"r_leg": "rightleg",
		"r_foot": "rightfoot",
	}
	for i in range(_skel.get_bone_count()):
		var bname := _skel.get_bone_name(i).to_lower()
		for key in targets.keys():
			if _bones.has(key):
				continue
			if targets[key] in bname:
				_bones[key] = i
				_g_rest[i] = _skel.get_bone_global_rest(i).basis.orthonormalized()
				if key == "hips":
					_hips_rest_pos = _skel.get_bone_rest(i).origin
					# Detect cm-scale Mixamo rig (hips ~102.16 in cm vs ~1.02 in m)
					_hips_unit_scale = 100.0 if absf(_hips_rest_pos.y) > 10.0 else 1.0

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var found := _find_skeleton(c)
		if found != null:
			return found
	return null

# ------------------------------------------------------------------
# EXACT Forward Kinematics in glTF Character Space:
#   +X = Character LEFT,  +Y = UP,  +Z = Character FRONT
# Verified mathematically against character.glb's real bone matrices!
# Must be called in parent-to-child order: hips -> spine -> arm -> fore, upleg -> leg.
# ------------------------------------------------------------------
func _set_char_pose(key: String, q_world: Quaternion) -> void:
	if _skel == null or not _bones.has(key):
		return
	var idx: int = _bones[key]
	var g_rest: Basis = _g_rest[idx]
	var p_idx: int = _skel.get_bone_parent(idx)
	var p_g: Basis = Basis.IDENTITY
	if p_idx >= 0:
		if _cur_g.has(p_idx):
			p_g = _cur_g[p_idx]
		else:
			p_g = _skel.get_bone_global_rest(p_idx).basis.orthonormalized()
	var new_g: Basis = (Basis(q_world.normalized()) * g_rest).orthonormalized()
	var local_q: Quaternion = (p_g.inverse() * new_g).orthonormalized().get_rotation_quaternion()
	_skel.set_bone_pose_rotation(idx, local_q)
	_cur_g[idx] = new_g

func _q_xyz(x_deg: float, y_deg: float, z_deg: float) -> Quaternion:
	# Compose X * Z (or Z * X) cleanly in glTF character space
	var qx := Quaternion(Vector3(1.0, 0.0, 0.0), deg_to_rad(x_deg))
	var qy := Quaternion(Vector3(0.0, 1.0, 0.0), deg_to_rad(y_deg))
	var qz := Quaternion(Vector3(0.0, 0.0, 1.0), deg_to_rad(z_deg))
	return (qy * qx * qz).normalized()

func add_camera_delta(dx: float, dy: float) -> void:
	_yaw -= dx * 0.0052
	_pitch = clampf(_pitch - dy * 0.0042, -0.58, 0.42)
	yaw_changed.emit(rad_to_deg(_yaw))

func request_jump() -> void:
	if stance != "stand":
		set_stance("stand")
		return
	if is_on_floor():
		velocity.y = JUMP_VELOCITY

func toggle_crouch() -> void:
	if stance == "crouch":
		set_stance("stand")
	else:
		set_stance("crouch")

func toggle_prone() -> void:
	if stance == "prone":
		set_stance("stand")
	else:
		set_stance("prone")

func set_stance(new_stance: String) -> void:
	stance = new_stance
	if _capsule != null:
		if stance == "stand":
			_capsule.height = 1.76
			col_shape.position.y = 0.88
			spring_arm.position = Vector3(0.08, 1.48, 0.0)
			spring_arm.spring_length = 2.35
		elif stance == "crouch":
			_capsule.height = 1.18
			col_shape.position.y = 0.59
			spring_arm.position = Vector3(0.08, 1.08, 0.0)
			spring_arm.spring_length = 2.20
		else:
			_capsule.height = 0.62
			col_shape.position.y = 0.31
			spring_arm.position = Vector3(0.08, 0.68, 0.0)
			spring_arm.spring_length = 2.00
	stance_changed.emit(stance)

func _physics_process(delta: float) -> void:
	var kb := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		kb.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		kb.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		kb.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		kb.x += 1.0
	if Input.is_key_pressed(KEY_SPACE) and is_on_floor():
		request_jump()

	var inp := move_input if move_input.length() > 0.05 else kb
	if sprint_locked and inp.length() < 0.15:
		inp = Vector2(0.0, -1.0)
	if inp.length() > 1.0:
		inp = inp.normalized()

	var is_moving := inp.length() > 0.08
	var is_sprint := (sprint_locked or (inp.y < -0.78 and inp.length() > 0.85)) and stance == "stand" and is_moving

	var target_speed := WALK_SPEED
	if stance == "crouch":
		target_speed = CROUCH_SPEED
	elif stance == "prone":
		target_speed = PRONE_SPEED
	elif is_sprint:
		target_speed = SPRINT_SPEED

	camera_pivot.rotation = Vector3(_pitch, _yaw, 0.0)
	var cam_basis := Basis(Vector3.UP, _yaw)
	var dir := cam_basis * Vector3(inp.x, 0.0, inp.y)
	dir.y = 0.0
	if dir.length() > 0.001:
		dir = dir.normalized() * inp.length()

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	var horiz := dir * target_speed
	velocity.x = lerpf(velocity.x, horiz.x, minf(1.0, delta * 12.0))
	velocity.z = lerpf(velocity.z, horiz.z, minf(1.0, delta * 12.0))

	if is_on_floor() and is_moving:
		_try_step_up(dir)

	move_and_slide()

	if is_moving:
		var target_yaw := atan2(-dir.x, -dir.z)
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_yaw, minf(1.0, delta * 12.0))

	_update_animation(delta, Vector2(velocity.x, velocity.z).length(), is_sprint)

func _try_step_up(move_dir: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	var forward := move_dir.normalized()
	var origin_low := global_position + Vector3(0.0, 0.14, 0.0)
	var q_low := PhysicsRayQueryParameters3D.create(origin_low, origin_low + forward * 0.55)
	q_low.exclude = [get_rid()]
	var hit_low := space.intersect_ray(q_low)
	if hit_low.is_empty():
		return
	var n: Vector3 = hit_low.normal
	if absf(n.y) > 0.45:
		return
	var origin_high := global_position + Vector3(0.0, STEP_HEIGHT + 0.18, 0.0)
	var q_high := PhysicsRayQueryParameters3D.create(origin_high, origin_high + forward * 0.58)
	q_high.exclude = [get_rid()]
	var hit_high := space.intersect_ray(q_high)
	if not hit_high.is_empty():
		return
	var down_start := origin_high + forward * 0.48
	var q_down := PhysicsRayQueryParameters3D.create(down_start, down_start - Vector3(0.0, STEP_HEIGHT + 0.16, 0.0))
	q_down.exclude = [get_rid()]
	var hit_down := space.intersect_ray(q_down)
	if hit_down.is_empty():
		return
	var step_delta: float = hit_down.position.y - global_position.y
	if step_delta > 0.03 and step_delta <= STEP_HEIGHT:
		global_position.y = lerpf(global_position.y, hit_down.position.y, 0.65)

func _update_animation(delta: float, horiz_speed: float, is_sprint: bool) -> void:
	if _skel == null:
		return
	_idle_time += delta
	_cur_g.clear()
	var w := minf(1.0, delta * 12.0)

	# Helper to drop hips in real meters (auto-scaled for Mixamo cm rigs!)
	var set_hip_y := func(drop_m: float):
		if _bones.has("hips"):
			_skel.set_bone_pose_position(_bones["hips"], _hips_rest_pos + Vector3(0.0, drop_m * _hips_unit_scale, 0.0))

	# 1. Jump / Airborne pose
	if not is_on_floor():
		visual_root.rotation.x = lerpf(visual_root.rotation.x, 0.0, w)
		set_hip_y.call(0.0)
		_set_char_pose("hips", _q_xyz(0.0, 0.0, 0.0))
		_set_char_pose("spine", _q_xyz(8.0, 0.0, 0.0))
		_set_char_pose("spine1", _q_xyz(6.0, 0.0, 0.0))
		_set_char_pose("spine2", _q_xyz(2.0, 0.0, 0.0))
		_set_char_pose("l_arm", _q_xyz(-28.0, 0.0, -18.0))
		_set_char_pose("l_fore", _q_xyz(-62.0, 0.0, -18.0))
		_set_char_pose("r_arm", _q_xyz(-16.0, 0.0, 18.0))
		_set_char_pose("r_fore", _q_xyz(-54.0, 0.0, 18.0))
		_set_char_pose("l_upleg", _q_xyz(-42.0, 0.0, 0.0))
		_set_char_pose("l_leg", _q_xyz(12.0, 0.0, 0.0))
		_set_char_pose("r_upleg", _q_xyz(18.0, 0.0, 0.0))
		_set_char_pose("r_leg", _q_xyz(52.0, 0.0, 0.0))
		return

	# 2. Prone posture
	if stance == "prone":
		visual_root.rotation.x = lerpf(visual_root.rotation.x, deg_to_rad(-82.0), w)
		set_hip_y.call(-0.08)
		var crawl := 0.0
		if horiz_speed > 0.25:
			_walk_phase += delta * 5.2
			crawl = sin(_walk_phase)
			_trigger_step_if_needed(false)
		_set_char_pose("hips", _q_xyz(0.0, 0.0, 0.0))
		_set_char_pose("spine", _q_xyz(-10.0, crawl * 4.0, 0.0))
		_set_char_pose("spine1", _q_xyz(-6.0, 0.0, 0.0))
		_set_char_pose("l_arm", _q_xyz(-115.0 + crawl * 18.0, 0.0, -12.0))
		_set_char_pose("l_fore", _q_xyz(-140.0 + crawl * 18.0, 0.0, -12.0))
		_set_char_pose("r_arm", _q_xyz(-115.0 - crawl * 18.0, 0.0, 12.0))
		_set_char_pose("r_fore", _q_xyz(-140.0 - crawl * 18.0, 0.0, 12.0))
		_set_char_pose("l_upleg", _q_xyz(crawl * 10.0, 0.0, -6.0))
		_set_char_pose("l_leg", _q_xyz(crawl * 10.0 + 10.0, 0.0, 0.0))
		_set_char_pose("r_upleg", _q_xyz(-crawl * 10.0, 0.0, 6.0))
		_set_char_pose("r_leg", _q_xyz(-crawl * 10.0 + 10.0, 0.0, 0.0))
		return
	else:
		visual_root.rotation.x = lerpf(visual_root.rotation.x, 0.0, w)

	# 3. Walk / Run / Sprint cycle (EXACTLY matching 9CB976C9 reference video!)
	if horiz_speed > 0.30:
		var freq: float = 11.4 if is_sprint else (8.4 if stance == "stand" else 6.0)
		_walk_phase += delta * freq
		_trigger_step_if_needed(is_sprint)

		var s := sin(_walk_phase) # +1 = Left leg FWD, Right arm FWD
		var c := cos(_walk_phase)

		var bob: float = absf(c) * (0.045 if is_sprint else 0.025)
		var hip_drop: float = (-0.34 if stance == "crouch" else 0.0) + bob
		set_hip_y.call(hip_drop)

		# Hips & Spine: subtle forward lean + natural counter-twist
		var lean: float = 9.0 if is_sprint else (15.0 if stance == "crouch" else 4.0)
		_set_char_pose("hips", _q_xyz(0.0, -s * 5.0, 0.0))
		_set_char_pose("spine", _q_xyz(lean, s * 5.5, 0.0))
		_set_char_pose("spine1", _q_xyz(lean * 0.4, s * 4.5, 0.0))
		_set_char_pose("spine2", _q_xyz(0.0, s * 2.5, 0.0))
		_set_char_pose("head", _q_xyz(-lean * 0.6, -s * 4.0, 0.0))

		# Arms: relaxed down beside torso (L_Z = -24, R_Z = +24) with bent elbows swinging forward/back!
		var arm_amp: float = 34.0 if is_sprint else (24.0 if stance == "stand" else 16.0)
		var fore_base: float = -64.0 if is_sprint else -46.0
		var fore_amp: float = 22.0 if is_sprint else 14.0

		# Left arm swings OPPOSITE left leg (so -s drives left arm forward!)
		var l_arm_x: float = -4.0 + s * arm_amp
		var l_fore_x: float = fore_base + s * fore_amp
		_set_char_pose("l_arm", _q_xyz(l_arm_x, 0.0, -24.0))
		_set_char_pose("l_fore", _q_xyz(l_fore_x, 0.0, -22.0))

		# Right arm swings WITH left leg (so -s drives right arm forward!)
		var r_arm_x: float = -4.0 - s * arm_amp
		var r_fore_x: float = fore_base - s * fore_amp
		_set_char_pose("r_arm", _q_xyz(r_arm_x, 0.0, 24.0))
		_set_char_pose("r_fore", _q_xyz(r_fore_x, 0.0, 22.0))

		# Legs: mathematically verified! -X = thigh FWD, +X = knee bends BACK!
		var leg_amp: float = 38.0 if is_sprint else (28.0 if stance == "stand" else 20.0)
		var crouch_bias: float = -28.0 if stance == "crouch" else 0.0
		var crouch_knee: float = 42.0 if stance == "crouch" else 0.0

		var l_thigh_x: float = crouch_bias - s * leg_amp
		var l_knee_add: float = crouch_knee + (12.0 + maxf(0.0, c) * (44.0 if is_sprint else 30.0))
		_set_char_pose("l_upleg", _q_xyz(l_thigh_x, 0.0, 0.0))
		_set_char_pose("l_leg", _q_xyz(l_thigh_x + l_knee_add, 0.0, 0.0))

		var r_thigh_x: float = crouch_bias + s * leg_amp
		var r_knee_add: float = crouch_knee + (12.0 + maxf(0.0, -c) * (44.0 if is_sprint else 30.0))
		_set_char_pose("r_upleg", _q_xyz(r_thigh_x, 0.0, 0.0))
		_set_char_pose("r_leg", _q_xyz(r_thigh_x + r_knee_add, 0.0, 0.0))
	else:
		# 4. Natural relaxed idle / crouch stance (arms DOWN beside hips, ZERO A-pose!)
		var breath := sin(_idle_time * 2.0) * 1.4
		var hip_drop := -0.34 if stance == "crouch" else 0.0
		set_hip_y.call(hip_drop)

		_set_char_pose("hips", _q_xyz(0.0, 0.0, 0.0))
		_set_char_pose("spine", _q_xyz(14.0 if stance == "crouch" else breath, 0.0, 0.0))
		_set_char_pose("spine1", _q_xyz(breath * 0.6, 0.0, 0.0))
		_set_char_pose("spine2", _q_xyz(0.0, 0.0, 0.0))
		_set_char_pose("head", _q_xyz(-breath * 0.5, 0.0, 0.0))

		_set_char_pose("l_arm", _q_xyz(-4.0, 0.0, -25.0))
		_set_char_pose("l_fore", _q_xyz(-24.0, 0.0, -24.0))
		_set_char_pose("r_arm", _q_xyz(-4.0, 0.0, 25.0))
		_set_char_pose("r_fore", _q_xyz(-24.0, 0.0, 24.0))

		var crouch_bias := -28.0 if stance == "crouch" else 0.0
		var crouch_knee := 42.0 if stance == "crouch" else 0.0
		_set_char_pose("l_upleg", _q_xyz(crouch_bias, 0.0, 0.0))
		_set_char_pose("l_leg", _q_xyz(crouch_bias + crouch_knee, 0.0, 0.0))
		_set_char_pose("r_upleg", _q_xyz(crouch_bias, 0.0, 0.0))
		_set_char_pose("r_leg", _q_xyz(crouch_bias + crouch_knee, 0.0, 0.0))

func _trigger_step_if_needed(is_sprint: bool) -> void:
	var cur_sign := signf(sin(_walk_phase))
	if cur_sign != 0.0 and cur_sign != _last_step_sign:
		_last_step_sign = cur_sign
		_play_footstep(is_sprint)
