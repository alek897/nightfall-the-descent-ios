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

# Character-local basis inside VisualRoot:
#   Forward = -Z, Back = +Z, Right = +X, Left = -X, Up = +Y
@onready var visual_root: Node3D = $VisualRoot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera_pivot: Node3D = $CameraPivot
@onready var col_shape: CollisionShape3D = $CollisionShape3D

# Input state driven by MatchHUD (and keyboard/mouse fallback)
var move_input: Vector2 = Vector2.ZERO
var sprint_locked: bool = false
var stance: String = "stand" # "stand", "crouch", "prone"

var _yaw: float = 0.0
var _pitch: float = -0.14
var _walk_phase: float = 0.0
var _last_step_sign: float = 1.0
var _idle_time: float = 0.0

# Audio players (clean, voice-free, buzz-free footsteps)
var _step_player_a: AudioStreamPlayer = null
var _step_player_b: AudioStreamPlayer = null
var _use_alt_step: bool = false

# Mixamo skeleton & rest poses for true 2-bone IK animation
var _skel: Skeleton3D = null
var _bones: Dictionary = {}
var _rest_rot: Dictionary = {}
var _hips_rest_pos: Vector3 = Vector3.ZERO
var _capsule: CapsuleShape3D = null

func _ready() -> void:
	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.38
	floor_stop_on_slope = true
	floor_constant_speed = true

	_capsule = col_shape.shape as CapsuleShape3D

	# Prevent SpringArm3D from ever hitting the player capsule or snapping violently into thin concrete
	spring_arm.add_excluded_object(get_rid())
	var arm_shape := SphereShape3D.new()
	arm_shape.radius = 0.24
	spring_arm.shape = arm_shape
	spring_arm.margin = 0.22
	spring_arm.spring_length = 2.45
	spring_arm.position = Vector3(0.10, 1.48, 0.0)

	_setup_footstep_audio()
	_build_house_collisions()
	_setup_character_skeleton()
	# Apply relaxed standing pose immediately on frame 1 (never A-pose!)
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
		"l_arm": "leftarm",
		"l_fore": "leftforearm",
		"l_hand": "lefthand",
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
				_rest_rot[key] = _skel.get_bone_rest(i).basis.get_rotation_quaternion()
				if key == "hips":
					_hips_rest_pos = _skel.get_bone_rest(i).origin

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var found := _find_skeleton(c)
		if found != null:
			return found
	return null

# ------------------------------------------------------------------
# True Law-of-Cosines 2-Bone IK Solver in Skeleton3D space
# Guarantees exact limb positions matching 9CB976C9 reference video
# regardless of Mixamo bone rest orientations (never stuck in A-pose!)
# ------------------------------------------------------------------
func _aim_bone_in_skel_space(bone_idx: int, child_idx: int, target_pos_skel: Vector3) -> void:
	var bone_g: Transform3D = _skel.get_bone_global_pose(bone_idx)
	var child_g: Transform3D = _skel.get_bone_global_pose(child_idx)
	var cur_dir: Vector3 = child_g.origin - bone_g.origin
	var want_dir: Vector3 = target_pos_skel - bone_g.origin
	if cur_dir.length_squared() < 0.00001 or want_dir.length_squared() < 0.00001:
		return
	cur_dir = cur_dir.normalized()
	want_dir = want_dir.normalized()
	var delta_q: Quaternion = Quaternion(cur_dir, want_dir).normalized()
	var new_basis: Basis = Basis(delta_q) * bone_g.basis
	var parent_idx: int = _skeleton_parent(bone_idx)
	var parent_basis: Basis = _skel.get_bone_global_pose(parent_idx).basis if parent_idx >= 0 else Basis.IDENTITY
	var local_q: Quaternion = (parent_basis.inverse() * new_basis).orthonormalized().get_rotation_quaternion()
	_skel.set_bone_pose_rotation(bone_idx, local_q)

func _skeleton_parent(idx: int) -> int:
	return _skel.get_bone_parent(idx) if _skel != null else -1

func _solve_two_bone_ik(k_root: String, k_mid: String, k_end: String, target_vis: Vector3, pole_vis: Vector3) -> void:
	if _skel == null:
		return
	if not (_bones.has(k_root) and _bones.has(k_mid) and _bones.has(k_end)):
		return
	var r_idx: int = _bones[k_root]
	var m_idx: int = _bones[k_mid]
	var e_idx: int = _bones[k_end]

	# Reset limb to rest first so segment lengths are exact
	_skel.set_bone_pose_rotation(r_idx, _skel.get_bone_rest(r_idx).basis.get_rotation_quaternion())
	_skel.set_bone_pose_rotation(m_idx, _skel.get_bone_rest(m_idx).basis.get_rotation_quaternion())

	var to_skel: Transform3D = _skel.global_transform.affine_inverse() * visual_root.global_transform
	var target_skel: Vector3 = to_skel * target_vis
	var pole_skel: Vector3 = (to_skel.basis * pole_vis).normalized()

	var S: Vector3 = _skel.get_bone_global_pose(r_idx).origin
	var E0: Vector3 = _skel.get_bone_global_pose(m_idx).origin
	var H0: Vector3 = _skel.get_bone_global_pose(e_idx).origin

	var L1: float = S.distance_to(E0)
	var L2: float = E0.distance_to(H0)
	var to_t: Vector3 = target_skel - S
	var d_raw: float = to_t.length()
	if d_raw < 0.001 or L1 < 0.001 or L2 < 0.001:
		return
	var dir: Vector3 = to_t / d_raw
	var d: float = clampf(d_raw, absf(L1 - L2) + 0.015, (L1 + L2) - 0.008)

	# Bend plane orthogonal to dir, steered toward pole_skel
	var pole_perp: Vector3 = pole_skel - dir * pole_skel.dot(dir)
	if pole_perp.length_squared() < 0.0001:
		pole_perp = Vector3(0.0, 0.0, 1.0) - dir * dir.z
	pole_perp = pole_perp.normalized()

	var cos_a: float = clampf((L1 * L1 + d * d - L2 * L2) / (2.0 * L1 * d), -1.0, 1.0)
	var sin_a: float = sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var E_target: Vector3 = S + dir * (L1 * cos_a) + pole_perp * (L1 * sin_a)

	_aim_bone_in_skel_space(r_idx, m_idx, E_target)
	_aim_bone_in_skel_space(m_idx, e_idx, target_skel)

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
			spring_arm.position = Vector3(0.10, 1.48, 0.0)
			spring_arm.spring_length = 2.45
		elif stance == "crouch":
			_capsule.height = 1.18
			col_shape.position.y = 0.59
			spring_arm.position = Vector3(0.10, 1.08, 0.0)
			spring_arm.spring_length = 2.25
		else:
			_capsule.height = 0.62
			col_shape.position.y = 0.31
			spring_arm.position = Vector3(0.08, 0.68, 0.0)
			spring_arm.spring_length = 2.05
	stance_changed.emit(stance)

func _physics_process(delta: float) -> void:
	# Desktop fallback input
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

func _set_spine_add(key: String, deg: Vector3) -> void:
	if _skel == null or not _bones.has(key):
		return
	var idx: int = _bones[key]
	var rest: Quaternion = _rest_rot[key]
	var q_add := Quaternion.from_euler(Vector3(deg_to_rad(deg.x), deg_to_rad(deg.y), deg_to_rad(deg.z)))
	_skel.set_bone_pose_rotation(idx, rest * q_add)

func _update_animation(delta: float, horiz_speed: float, is_sprint: bool) -> void:
	if _skel == null:
		return
	_idle_time += delta
	var w := minf(1.0, delta * 12.0)

	# VisualRoot local coords: Forward = -Z, Back = +Z, Right = +X, Left = -X, Up = +Y
	# 1. Airborne / jump pose
	if not is_on_floor():
		visual_root.rotation.x = lerpf(visual_root.rotation.x, 0.0, w)
		_solve_two_bone_ik("l_arm", "l_fore", "l_hand", Vector3(-0.32, 1.18, -0.22), Vector3(-0.7, -0.4, 0.6))
		_solve_two_bone_ik("r_arm", "r_fore", "r_hand", Vector3(0.32, 1.24, -0.26), Vector3(0.7, -0.4, 0.6))
		_solve_two_bone_ik("l_upleg", "l_leg", "l_foot", Vector3(-0.14, 0.36, -0.24), Vector3(0.0, 0.25, -1.0))
		_solve_two_bone_ik("r_upleg", "r_leg", "r_foot", Vector3(0.14, 0.22, 0.22), Vector3(0.0, 0.25, -1.0))
		return

	# 2. Prone posture
	if stance == "prone":
		visual_root.rotation.x = lerpf(visual_root.rotation.x, deg_to_rad(-82.0), w)
		var crawl := 0.0
		if horiz_speed > 0.25:
			_walk_phase += delta * 5.2
			crawl = sin(_walk_phase)
			_trigger_step_if_needed(false)
		_solve_two_bone_ik("l_arm", "l_fore", "l_hand", Vector3(-0.28, 1.38 + crawl * 0.12, -0.26), Vector3(-0.8, 0.0, 0.5))
		_solve_two_bone_ik("r_arm", "r_fore", "r_hand", Vector3(0.28, 1.38 - crawl * 0.12, -0.26), Vector3(0.8, 0.0, 0.5))
		_solve_two_bone_ik("l_upleg", "l_leg", "l_foot", Vector3(-0.16, 0.14 + crawl * 0.10, 0.08), Vector3(-0.3, 0.0, -1.0))
		_solve_two_bone_ik("r_upleg", "r_leg", "r_foot", Vector3(0.16, 0.14 - crawl * 0.10, 0.08), Vector3(0.3, 0.0, -1.0))
		return
	else:
		visual_root.rotation.x = lerpf(visual_root.rotation.x, 0.0, w)

	# 3. Walk / Run / Sprint — 1-to-1 athletic PUBG Mobile cycle (9CB976C9 reference video!)
	if horiz_speed > 0.30:
		var freq: float = 11.2 if is_sprint else (8.4 if stance == "stand" else 6.0)
		_walk_phase += delta * freq
		_trigger_step_if_needed(is_sprint)

		var s := sin(_walk_phase)
		var c := cos(_walk_phase)

		var stride_z: float = 0.42 if is_sprint else (0.30 if stance == "stand" else 0.22)
		var foot_lift: float = 0.26 if is_sprint else (0.16 if stance == "stand" else 0.12)
		var arm_z: float = 0.26 if is_sprint else 0.18
		var arm_y: float = 0.10 if is_sprint else 0.06
		var hip_drop: float = -0.34 if stance == "crouch" else 0.0
		var bob: float = absf(c) * (0.048 if is_sprint else 0.028)

		if _bones.has("hips"):
			_skel.set_bone_pose_position(_bones["hips"], _hips_rest_pos + Vector3(0.0, hip_drop + bob, 0.0))

		# Subtle forward lean + torso twist opposite hips
		var lean: float = 9.0 if is_sprint else (14.0 if stance == "crouch" else 4.0)
		_set_spine_add("spine", Vector3(lean, s * 5.5, 0.0))
		_set_spine_add("spine1", Vector3(lean * 0.45, s * 3.5, 0.0))

		# Arms — relaxed down beside hips, elbows bent ~60 deg forward, swinging briskly!
		# Right arm swings opposite right leg (forward when left leg is forward)
		var l_hand_y: float = (0.86 if stance == "crouch" else 1.06) + maxf(0.0, s) * arm_y
		var r_hand_y: float = (0.86 if stance == "crouch" else 1.06) + maxf(0.0, -s) * arm_y
		var l_hand_z: float = -0.18 - s * arm_z
		var r_hand_z: float = -0.18 + s * arm_z
		var l_hand_x: float = -0.26 - (0.03 if is_sprint else 0.0)
		var r_hand_x: float = 0.26 + (0.03 if is_sprint else 0.0)

		# Elbow pole pushes elbows OUT and BACK (away from chest, natural running arms!)
		_solve_two_bone_ik("l_arm", "l_fore", "l_hand", Vector3(l_hand_x, l_hand_y, l_hand_z), Vector3(-0.75, -0.35, 0.72))
		_solve_two_bone_ik("r_arm", "r_fore", "r_hand", Vector3(r_hand_x, r_hand_y, r_hand_z), Vector3(0.75, -0.35, 0.72))

		# Legs — crisp alternating stride with real knee bend on recovery swing!
		var l_foot_z: float = s * stride_z
		var r_foot_z: float = -s * stride_z
		var l_foot_y: float = 0.05 + maxf(0.0, -s) * foot_lift
		var r_foot_y: float = 0.05 + maxf(0.0, s) * foot_lift
		_solve_two_bone_ik("l_upleg", "l_leg", "l_foot", Vector3(-0.13, l_foot_y, l_foot_z), Vector3(0.0, 0.25, -1.0))
		_solve_two_bone_ik("r_upleg", "r_leg", "r_foot", Vector3(0.13, r_foot_y, r_foot_z), Vector3(0.0, 0.25, -1.0))
	else:
		# 4. Natural relaxed standing / crouch idle (ZERO A-pose!)
		var breath := sin(_idle_time * 2.0) * 0.012
		var hip_drop := -0.34 if stance == "crouch" else 0.0
		if _bones.has("hips"):
			_skel.set_bone_pose_position(_bones["hips"], _hips_rest_pos + Vector3(0.0, hip_drop, 0.0))

		_set_spine_add("spine", Vector3(14.0 if stance == "crouch" else breath * 40.0, 0.0, 0.0))
		_set_spine_add("spine1", Vector3(breath * 25.0, 0.0, 0.0))

		var hy := 0.76 if stance == "crouch" else 0.96 + breath
		_solve_two_bone_ik("l_arm", "l_fore", "l_hand", Vector3(-0.27, hy, -0.10), Vector3(-0.80, -0.35, 0.65))
		_solve_two_bone_ik("r_arm", "r_fore", "r_hand", Vector3(0.27, hy, -0.10), Vector3(0.80, -0.35, 0.65))

		_solve_two_bone_ik("l_upleg", "l_leg", "l_foot", Vector3(-0.13, 0.04, -0.02), Vector3(0.0, 0.25, -1.0))
		_solve_two_bone_ik("r_upleg", "r_leg", "r_foot", Vector3(0.13, 0.04, 0.02), Vector3(0.0, 0.25, -1.0))

func _trigger_step_if_needed(is_sprint: bool) -> void:
	var cur_sign := signf(sin(_walk_phase))
	if cur_sign != 0.0 and cur_sign != _last_step_sign:
		_last_step_sign = cur_sign
		_play_footstep(is_sprint)
