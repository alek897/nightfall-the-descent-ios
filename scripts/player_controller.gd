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
var _anim_time: float = 0.0
var _walk_blend: float = 0.0
var _last_step_half: int = -1
var _idle_time: float = 0.0

# Audio players (clean, voice-free footsteps ONLY — no UI button clicks!)
var _step_player_a: AudioStreamPlayer = null
var _step_player_b: AudioStreamPlayer = null
var _use_alt_step: bool = false

# Mixamo skeleton + baked Walk 3.fbx animation data
var _skel: Skeleton3D = null
var _bone_map: Dictionary = {}      # short_lowercase_name -> bone_idx
var _rest_rot: Dictionary = {}      # bone_idx -> rest Quaternion
var _hips_idx: int = -1
var _hips_rest_pos: Vector3 = Vector3.ZERO
var _hips_unit_scale: float = 1.0   # 100.0 for Mixamo cm rigs, 1.0 for meters
var _capsule: CapsuleShape3D = null

var _walk_duration: float = 1.0
var _walk_num_frames: int = 0
var _walk_hips_y: Array = []
var _walk_tracks: Dictionary = {}   # short_name -> Array[Quaternion]

func _ready() -> void:
	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.38
	floor_stop_on_slope = true
	floor_constant_speed = true

	_capsule = col_shape.shape as CapsuleShape3D

	# Camera framing matching PUBG Mobile third-person view
	spring_arm.add_excluded_object(get_rid())
	var arm_shape := SphereShape3D.new()
	arm_shape.radius = 0.22
	spring_arm.shape = arm_shape
	spring_arm.margin = 0.20
	spring_arm.spring_length = 2.45
	spring_arm.position = Vector3(0.08, 1.48, 0.0)

	_setup_footstep_audio()
	_build_house_collisions()
	_setup_character_skeleton()
	_load_walk_anim()
	_reset_to_upright_rest(1.0)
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

func _normalize_bone_key(raw_name: String) -> String:
	# Convert "mixamorigHips_01_18" or "mixamorig:LeftUpLeg" -> "hips" / "leftupleg"
	var s := raw_name.to_lower()
	s = s.replace("mixamorig:", "").replace("mixamorig", "")
	var idx := s.find("_")
	if idx > 0:
		# Keep "headtop_end" intact, strip numeric suffixes like "_01_18"
		var parts := s.split("_")
		if parts.size() >= 2 and parts[1].is_valid_int():
			s = parts[0]
	return s

func _setup_character_skeleton() -> void:
	_skel = _find_skeleton(visual_root)
	if _skel == null:
		return
	for i in range(_skel.get_bone_count()):
		var bname := _skel.get_bone_name(i)
		var key := _normalize_bone_key(bname)
		if not _bone_map.has(key):
			_bone_map[key] = i
		_rest_rot[i] = _skel.get_bone_rest(i).basis.get_rotation_quaternion()
		if key == "hips":
			_hips_idx = i
			_hips_rest_pos = _skel.get_bone_rest(i).origin
			_hips_unit_scale = 100.0 if absf(_hips_rest_pos.y) > 10.0 else 1.0

func _load_walk_anim() -> void:
	var f := FileAccess.open("res://assets/data/walk_anim.json", FileAccess.READ)
	if f == null:
		push_warning("walk_anim.json not found!")
		return
	var text := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	_walk_duration = float(parsed.get("duration", 1.0))
	_walk_num_frames = int(parsed.get("num_frames", 0))
	_walk_hips_y = parsed.get("hips_y_m", [])
	var raw_tracks: Dictionary = parsed.get("tracks", {})
	for k in raw_tracks.keys():
		var arr: Array = raw_tracks[k]
		var qlist: Array[Quaternion] = []
		for item in arr:
			if typeof(item) == TYPE_ARRAY and item.size() == 4:
				qlist.append(Quaternion(float(item[0]), float(item[1]), float(item[2]), float(item[3])).normalized())
		if qlist.size() >= 2:
			_walk_tracks[str(k).to_lower()] = qlist
	print("Loaded Walk 3.fbx animation: %d tracks, %d frames, %.2fs" % [_walk_tracks.size(), _walk_num_frames, _walk_duration])

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var found := _find_skeleton(c)
		if found != null:
			return found
	return null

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
			spring_arm.spring_length = 2.45
		elif stance == "crouch":
			_capsule.height = 1.18
			col_shape.position.y = 0.59
			spring_arm.position = Vector3(0.08, 1.08, 0.0)
			spring_arm.spring_length = 2.25
		else:
			_capsule.height = 0.62
			col_shape.position.y = 0.31
			spring_arm.position = Vector3(0.08, 0.68, 0.0)
			spring_arm.spring_length = 2.05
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

func _reset_to_upright_rest(weight: float) -> void:
	if _skel == null:
		return
	for i in range(_skel.get_bone_count()):
		var rq: Quaternion = _rest_rot[i]
		if weight >= 0.99:
			_skel.set_bone_pose_rotation(i, rq)
		else:
			var cur := _skel.get_bone_pose_rotation(i)
			_skel.set_bone_pose_rotation(i, cur.slerp(rq, weight))
	if _hips_idx >= 0:
		var target_pos := _hips_rest_pos
		if stance == "crouch":
			target_pos += Vector3(0.0, -0.32 * _hips_unit_scale, 0.0)
		_skel.set_bone_pose_position(_hips_idx, target_pos)

func _apply_walk_fbx_frame(phase_norm: float, blend: float) -> void:
	if _skel == null or _walk_num_frames < 2:
		return
	var f_pos: float = phase_norm * float(_walk_num_frames - 1)
	var i0: int = clampi(int(floor(f_pos)), 0, _walk_num_frames - 1)
	var i1: int = mini(i0 + 1, _walk_num_frames - 1)
	var frac: float = f_pos - float(i0)

	for key in _walk_tracks.keys():
		if not _bone_map.has(key):
			continue
		var bidx: int = _bone_map[key]
		var qlist: Array[Quaternion] = _walk_tracks[key]
		var q_anim: Quaternion = qlist[i0].slerp(qlist[i1], frac).normalized()
		var q_rest: Quaternion = _rest_rot[bidx]
		var q_target: Quaternion = q_rest.slerp(q_anim, blend).normalized()
		_skel.set_bone_pose_rotation(bidx, q_target)

	# Keep character strictly upright on floor + gentle Walk 3.fbx vertical bob
	if _hips_idx >= 0:
		var bob_m: float = 0.0
		if _walk_hips_y.size() >= _walk_num_frames:
			bob_m = lerpf(float(_walk_hips_y[i0]), float(_walk_hips_y[i1]), frac) * blend
		var crouch_m: float = -0.32 if stance == "crouch" else 0.0
		_skel.set_bone_pose_position(_hips_idx, _hips_rest_pos + Vector3(0.0, (crouch_m + bob_m) * _hips_unit_scale, 0.0))

func _update_animation(delta: float, horiz_speed: float, is_sprint: bool) -> void:
	if _skel == null:
		return
	_idle_time += delta
	var w := minf(1.0, delta * 11.0)

	# Prone: smoothly pitch VisualRoot forward ONLY (never flip hips bone!)
	if stance == "prone":
		visual_root.rotation.x = lerpf(visual_root.rotation.x, deg_to_rad(-82.0), w)
		_walk_blend = lerpf(_walk_blend, 0.45 if horiz_speed > 0.25 else 0.0, w)
		if horiz_speed > 0.25:
			_anim_time = fmod(_anim_time + delta * 0.85, _walk_duration)
			_trigger_step_if_needed(false)
		_apply_walk_fbx_frame(_anim_time / maxf(0.01, _walk_duration), _walk_blend)
		return
	else:
		visual_root.rotation.x = lerpf(visual_root.rotation.x, 0.0, w)

	var is_moving := horiz_speed > 0.30 and is_on_floor()
	var target_blend: float = 1.0 if is_moving else 0.0
	_walk_blend = lerpf(_walk_blend, target_blend, minf(1.0, delta * 10.0))

	if is_moving:
		var speed_mul: float = 1.48 if is_sprint else (1.05 if stance == "stand" else 0.78)
		_anim_time = fmod(_anim_time + delta * speed_mul, _walk_duration)
		_trigger_step_if_needed(is_sprint)
		_apply_walk_fbx_frame(_anim_time / maxf(0.01, _walk_duration), _walk_blend)
	elif _walk_blend > 0.02:
		_apply_walk_fbx_frame(_anim_time / maxf(0.01, _walk_duration), _walk_blend)
	else:
		# Guaranteed upright idle pose!
		_last_step_half = -1
		_reset_to_upright_rest(w)

func _trigger_step_if_needed(is_sprint: bool) -> void:
	# Walk 3.fbx has 2 footsteps per 1.0s loop (at phase ~0.0 and ~0.5)
	var half: int = 0 if (_anim_time < _walk_duration * 0.5) else 1
	if half != _last_step_half:
		_last_step_half = half
		_play_footstep(is_sprint)
