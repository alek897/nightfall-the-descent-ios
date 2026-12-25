extends CharacterBody3D

signal yaw_changed(yaw_deg: float)
signal stance_changed(stance: String)

const WALK_SPEED: float = 4.4
const SPRINT_SPEED: float = 7.4
const CROUCH_SPEED: float = 2.6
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
var _pitch: float = -0.22
var _walk_phase: float = 0.0
var _last_step_sign: float = 1.0
var _idle_time: float = 0.0

# Audio players (clean, voice-free footsteps from reference video)
var _step_player_a: AudioStreamPlayer = null
var _step_player_b: AudioStreamPlayer = null
var _use_alt_step: bool = false

# Mixamo skeleton & rest poses for procedural animation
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
	_setup_footstep_audio()
	_build_house_collisions()
	_setup_character_skeleton()
	yaw_changed.emit(rad_to_deg(_yaw))

func _setup_footstep_audio() -> void:
	_step_player_a = AudioStreamPlayer.new()
	_step_player_a.volume_db = -2.0
	var s1 := load("res://assets/audio/footstep.wav")
	if s1 != null:
		_step_player_a.stream = s1
	add_child(_step_player_a)

	_step_player_b = AudioStreamPlayer.new()
	_step_player_b.volume_db = -2.0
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
	p.pitch_scale = randf_range(0.93, 1.07)
	if stance == "crouch":
		p.volume_db = -7.5
	elif stance == "prone":
		p.volume_db = -10.5
	elif is_sprint:
		p.volume_db = -1.0
	else:
		p.volume_db = -3.0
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
			# Skip if already has a StaticBody3D child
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
		"l_upleg": "leftupleg",
		"r_upleg": "rightupleg",
		"l_leg": "leftleg",
		"r_leg": "rightleg",
		"l_foot": "leftfoot",
		"r_foot": "rightfoot",
		"l_arm": "leftarm",
		"r_arm": "rightarm",
		"l_fore": "leftforearm",
		"r_fore": "rightforearm",
	}
	for i in range(_skel.get_bone_count()):
		var bname := _skel.get_bone_name(i).to_lower()
		for key in targets.keys():
			if _bones.has(key):
				continue
			if targets[key] in bname:
				_bones[key] = i
				_rest_rot[key] = _skel.get_bone_pose_rotation(i)
				if key == "hips":
					_hips_rest_pos = _skel.get_bone_pose_position(i)

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var found := _find_skeleton(c)
		if found != null:
			return found
	return null

func add_camera_delta(dx: float, dy: float) -> void:
	_yaw -= dx * 0.0055
	_pitch = clampf(_pitch - dy * 0.0045, -0.68, 0.52)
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
			spring_arm.position.y = 1.56
		elif stance == "crouch":
			_capsule.height = 1.18
			col_shape.position.y = 0.59
			spring_arm.position.y = 1.16
		else: # prone
			_capsule.height = 0.62
			col_shape.position.y = 0.31
			spring_arm.position.y = 0.72
	stance_changed.emit(stance)

func _physics_process(delta: float) -> void:
	# Desktop fallback input (WASD / Space / C)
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

	# Camera basis
	camera_pivot.rotation = Vector3(_pitch, _yaw, 0.0)
	var cam_basis := Basis(Vector3.UP, _yaw)
	var dir := (cam_basis * Vector3(inp.x, 0.0, inp.y))
	dir.y = 0.0
	if dir.length() > 0.001:
		dir = dir.normalized() * inp.length()

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	var horiz := dir * target_speed
	velocity.x = lerpf(velocity.x, horiz.x, minf(1.0, delta * 12.0))
	velocity.z = lerpf(velocity.z, horiz.z, minf(1.0, delta * 12.0))

	# Smooth stair step-up assist BEFORE move_and_slide
	if is_on_floor() and is_moving:
		_try_step_up(dir)

	move_and_slide()

	# Smoothly orient character mesh toward movement direction
	if is_moving:
		var target_yaw := atan2(-dir.x, -dir.z)
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_yaw, minf(1.0, delta * 11.0))

	# Procedural animations + synced footstep SFX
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
	# Check if wall is steep enough to be a stair riser
	var n: Vector3 = hit_low.normal
	if absf(n.y) > 0.45:
		return
	# Check if there is clear space above the step
	var origin_high := global_position + Vector3(0.0, STEP_HEIGHT + 0.18, 0.0)
	var q_high := PhysicsRayQueryParameters3D.create(origin_high, origin_high + forward * 0.58)
	q_high.exclude = [get_rid()]
	var hit_high := space.intersect_ray(q_high)
	if not hit_high.is_empty():
		return
	# Raycast down onto the tread surface to find exact height
	var down_start := origin_high + forward * 0.48
	var q_down := PhysicsRayQueryParameters3D.create(down_start, down_start - Vector3(0.0, STEP_HEIGHT + 0.16, 0.0))
	q_down.exclude = [get_rid()]
	var hit_down := space.intersect_ray(q_down)
	if hit_down.is_empty():
		return
	var step_delta: float = hit_down.position.y - global_position.y
	if step_delta > 0.03 and step_delta <= STEP_HEIGHT:
		global_position.y = lerpf(global_position.y, hit_down.position.y, 0.62)

func _set_bone_euler(key: String, deg: Vector3, weight: float = 1.0) -> void:
	if _skel == null or not _bones.has(key):
		return
	var idx: int = _bones[key]
	var rest: Quaternion = _rest_rot[key]
	var q_add := Quaternion.from_euler(Vector3(deg_to_rad(deg.x), deg_to_rad(deg.y), deg_to_rad(deg.z)))
	var target := rest * q_add
	var cur := _skel.get_bone_pose_rotation(idx)
	_skel.set_bone_pose_rotation(idx, cur.slerp(target, weight))

func _update_animation(delta: float, horiz_speed: float, is_sprint: bool) -> void:
	if _skel == null:
		return
	_idle_time += delta
	var w := minf(1.0, delta * 12.0)

	# Airborne / jump pose
	if not is_on_floor():
		_set_bone_euler("l_upleg", Vector3(-34.0, 0.0, 0.0), w)
		_set_bone_euler("l_leg", Vector3(42.0, 0.0, 0.0), w)
		_set_bone_euler("r_upleg", Vector3(18.0, 0.0, 0.0), w)
		_set_bone_euler("r_leg", Vector3(26.0, 0.0, 0.0), w)
		_set_bone_euler("l_arm", Vector3(12.0, 0.0, -28.0), w)
		_set_bone_euler("r_arm", Vector3(12.0, 0.0, 28.0), w)
		_set_bone_euler("spine", Vector3(8.0, 0.0, 0.0), w)
		return

	# Prone posture
	if stance == "prone":
		visual_root.rotation.x = lerpf(visual_root.rotation.x, deg_to_rad(82.0), w)
		var crawl := sin(_walk_phase) if horiz_speed > 0.25 else 0.0
		if horiz_speed > 0.25:
			_walk_phase += delta * 5.2
			_trigger_step_if_needed(false)
		_set_bone_euler("l_arm", Vector3(-30.0 + crawl * 22.0, 0.0, -22.0), w)
		_set_bone_euler("r_arm", Vector3(-30.0 - crawl * 22.0, 0.0, 22.0), w)
		_set_bone_euler("l_upleg", Vector3(crawl * 14.0, 0.0, -6.0), w)
		_set_bone_euler("r_upleg", Vector3(-crawl * 14.0, 0.0, 6.0), w)
		return
	else:
		visual_root.rotation.x = lerpf(visual_root.rotation.x, 0.0, w)

	# Standing or crouch walk/run/sprint cycle
	if horiz_speed > 0.35:
		var freq: float = 11.4 if is_sprint else (8.4 if stance == "stand" else 6.0)
		_walk_phase += delta * freq
		_trigger_step_if_needed(is_sprint)

		var amp_leg: float = 44.0 if is_sprint else (30.0 if stance == "stand" else 22.0)
		var amp_arm: float = 42.0 if is_sprint else (26.0 if stance == "stand" else 14.0)
		var s := sin(_walk_phase)
		var c := cos(_walk_phase)

		var hip_drop := -0.26 if stance == "crouch" else 0.0
		var bob := absf(c) * (0.055 if is_sprint else 0.032)
		if _bones.has("hips"):
			_skel.set_bone_pose_position(_bones["hips"], _hips_rest_pos + Vector3(0.0, hip_drop + bob, 0.0))

		var crouch_bias := -28.0 if stance == "crouch" else 0.0
		var lean := 13.0 if is_sprint else (18.0 if stance == "crouch" else 5.0)
		_set_bone_euler("spine", Vector3(lean, s * 5.0, 0.0), w)
		_set_bone_euler("spine1", Vector3(lean * 0.4, s * 4.0, 0.0), w)

		# Legs
		_set_bone_euler("l_upleg", Vector3(s * amp_leg + crouch_bias, 0.0, 0.0), w)
		_set_bone_euler("r_upleg", Vector3(-s * amp_leg + crouch_bias, 0.0, 0.0), w)
		var l_knee := maxf(0.0, -c) * (54.0 if is_sprint else 36.0) + (38.0 if stance == "crouch" else 0.0)
		var r_knee := maxf(0.0, c) * (54.0 if is_sprint else 36.0) + (38.0 if stance == "crouch" else 0.0)
		_set_bone_euler("l_leg", Vector3(l_knee, 0.0, 0.0), w)
		_set_bone_euler("r_leg", Vector3(r_knee, 0.0, 0.0), w)

		# Arms (counter-swing matching reference video)
		_set_bone_euler("l_arm", Vector3(-s * amp_arm, 0.0, -14.0), w)
		_set_bone_euler("r_arm", Vector3(s * amp_arm, 0.0, 14.0), w)
		_set_bone_euler("l_fore", Vector3(-28.0 - maxf(0.0, -s) * 20.0, 0.0, 0.0), w)
		_set_bone_euler("r_fore", Vector3(-28.0 - maxf(0.0, s) * 20.0, 0.0, 0.0), w)
	else:
		# Idle breathing
		var breath := sin(_idle_time * 2.0) * 1.4
		var hip_drop := -0.26 if stance == "crouch" else 0.0
		if _bones.has("hips"):
			_skel.set_bone_pose_position(_bones["hips"], _hips_rest_pos + Vector3(0.0, hip_drop, 0.0))
		var crouch_bias := -28.0 if stance == "crouch" else 0.0
		_set_bone_euler("spine", Vector3(14.0 if stance == "crouch" else breath, 0.0, 0.0), w)
		_set_bone_euler("spine1", Vector3(breath * 0.6, 0.0, 0.0), w)
		_set_bone_euler("l_upleg", Vector3(crouch_bias, 0.0, 0.0), w)
		_set_bone_euler("r_upleg", Vector3(crouch_bias, 0.0, 0.0), w)
		_set_bone_euler("l_leg", Vector3(38.0 if stance == "crouch" else 0.0, 0.0, 0.0), w)
		_set_bone_euler("r_leg", Vector3(38.0 if stance == "crouch" else 0.0, 0.0, 0.0), w)
		_set_bone_euler("l_arm", Vector3(0.0, 0.0, -10.0), w)
		_set_bone_euler("r_arm", Vector3(0.0, 0.0, 10.0), w)
		_set_bone_euler("l_fore", Vector3(-12.0, 0.0, 0.0), w)
		_set_bone_euler("r_fore", Vector3(-12.0, 0.0, 0.0), w)

func _trigger_step_if_needed(is_sprint: bool) -> void:
	var cur_sign := signf(sin(_walk_phase))
	if cur_sign != 0.0 and cur_sign != _last_step_sign:
		_last_step_sign = cur_sign
		_play_footstep(is_sprint)
