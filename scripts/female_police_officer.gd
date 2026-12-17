extends CharacterBody3D
class_name FemalePoliceOfficer

signal died(cop: FemalePoliceOfficer, by_player: bool)

const MODEL_PATH := "res://assets/models/female_police_officer.glb"
const TARGET_HEIGHT := 1.72
const GRAVITY := 22.0

@export var patrol_points: Array[Vector3] = []
@export var patrol_speed := 1.38
@export var waypoint_pause_min := 1.1
@export var waypoint_pause_max := 2.4

var target_player: Node3D = null
var stand_down := true
var hp := 100.0
var is_dead := false

var _model_root: Node3D = null
var _skeleton: Skeleton3D = null
var _bone_map: Dictionary = {}
var _rest_rots: Dictionary = {}
var _hips_idx := -1
var _hips_rest_pos := Vector3.ZERO
var _hips_scale := 1.0

var _wp_idx := 0
var _pause_timer := 0.0
var _anim_t := 0.0
var _walk_blend := 0.0
var _death_t := 0.0
var _hit_flash := 0.0
var _turn_speed := 6.5
var _sfx_pain: AudioStreamPlayer3D = null

func _ready() -> void:
	add_to_group("police_cops")
	collision_layer = 2
	collision_mask = 1

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.66
	col.shape = cap
	col.position = Vector3(0.0, 0.83, 0.0)
	add_child(col)

	_sfx_pain = AudioStreamPlayer3D.new()
	var ps: AudioStream = load("res://assets/audio/pain_grunt.wav")
	if ps:
		_sfx_pain.stream = ps
	_sfx_pain.volume_db = -8.0
	_sfx_pain.max_distance = 18.0
	add_child(_sfx_pain)

	_load_model()
	_anim_t = randf() * FemaleAnimLibrary.TOUGH_WALK_DURATION
	if patrol_points.size() > 0:
		_wp_idx = 0

func _load_model() -> void:
	var packed: PackedScene = load(MODEL_PATH)
	if packed == null:
		return
	_model_root = packed.instantiate()
	add_child(_model_root)

	_skeleton = _find_skeleton(_model_root)
	if _skeleton:
		_build_bone_map()
		_auto_scale_model()

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var found: Skeleton3D = _find_skeleton(c)
		if found:
			return found
	return null

func _normalize_bone_name(raw: String) -> String:
	var s: String = raw
	var colon: int = s.find(":")
	if colon != -1:
		s = s.substr(colon + 1)
	if s.begins_with("mixamorig_"):
		s = s.substr(10)
	elif s.begins_with("mixamorig"):
		s = s.substr(9)
	# Strip trailing _NN numeric suffixes exported by Sketchfab/glTF
	var parts: PackedStringArray = s.split("_")
	if parts.size() >= 2:
		var last: String = parts[parts.size() - 1]
		if last.is_valid_int():
			parts.remove_at(parts.size() - 1)
			s = "_".join(parts)
	return s

func _build_bone_map() -> void:
	_bone_map.clear()
	_rest_rots.clear()
	for i in range(_skeleton.get_bone_count()):
		var raw_name: String = _skeleton.get_bone_name(i)
		var norm: String = _normalize_bone_name(raw_name)
		if not _bone_map.has(norm):
			_bone_map[norm] = i
		var rp: Transform3D = _skeleton.get_bone_rest(i)
		_rest_rots[i] = rp.basis.get_rotation_quaternion()
	if _bone_map.has("Hips"):
		_hips_idx = int(_bone_map["Hips"])
		_hips_rest_pos = _skeleton.get_bone_rest(_hips_idx).origin

func _auto_scale_model() -> void:
	if _model_root == null or _skeleton == null:
		return
	var min_y: float = 99999.0
	var max_y: float = -99999.0
	var skel_global: Transform3D = _skeleton.global_transform
	for i in range(_skeleton.get_bone_count()):
		var gp: Vector3 = (skel_global * _skeleton.get_bone_global_pose(i).origin)
		if gp.y < min_y:
			min_y = gp.y
		if gp.y > max_y:
			max_y = gp.y
	var h: float = max_y - min_y
	if h > 0.2:
		var sc: float = clampf(TARGET_HEIGHT / h, 0.005, 5.0)
		_model_root.scale = Vector3(sc, sc, sc)
		_hips_scale = sc
	# Compute vertical grounding offset so feet rest on floor y=0
	var foot_offset: float = 0.0
	if min_y < 9999.0:
		foot_offset = -(min_y - global_position.y) * _model_root.scale.y
		_model_root.position.y = clampf(foot_offset, -0.35, 0.35)

func _set_bone_quat(bone_norm: String, q: Quaternion, weight: float = 1.0) -> void:
	if _skeleton == null or not _bone_map.has(bone_norm):
		return
	var idx: int = int(_bone_map[bone_norm])
	var rest_q: Quaternion = _rest_rots[idx]
	var target_q: Quaternion = rest_q * q
	var cur_q: Quaternion = _skeleton.get_bone_pose_rotation(idx)
	_skeleton.set_bone_pose_rotation(idx, cur_q.slerp(target_q, clampf(weight, 0.0, 1.0)))

func take_damage(dmg: float, _hit_pos: Vector3 = Vector3.ZERO, headshot: bool = false) -> void:
	if is_dead:
		return
	hp -= dmg * (2.0 if headshot else 1.0)
	_hit_flash = 0.14
	if _sfx_pain and is_inside_tree():
		_sfx_pain.play()
	if hp <= 0.0:
		is_dead = true
		_death_t = 0.0
		collision_layer = 0
		collision_mask = 0
		velocity = Vector3.ZERO
		emit_signal("died", self, true)

func _physics_process(delta: float) -> void:
	if is_dead:
		_death_t += delta
		_apply_death_pose(delta)
		return

	if _hit_flash > 0.0:
		_hit_flash -= delta

	# Gravity
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	var move_dir := Vector3.ZERO
	var moving := false

	if not stand_down and target_player != null and is_instance_valid(target_player):
		var to_p: Vector3 = target_player.global_position - global_position
		to_p.y = 0.0
		var dist_p: float = to_p.length()
		if dist_p > 3.2 and dist_p < 42.0:
			move_dir = to_p.normalized()
			moving = true
	elif patrol_points.size() >= 2:
		if _pause_timer > 0.0:
			_pause_timer -= delta
		else:
			var wp: Vector3 = patrol_points[_wp_idx]
			var to_wp: Vector3 = wp - global_position
			to_wp.y = 0.0
			if to_wp.length() < 0.55:
				_wp_idx = (_wp_idx + 1) % patrol_points.size()
				_pause_timer = randf_range(waypoint_pause_min, waypoint_pause_max)
			else:
				move_dir = to_wp.normalized()
				moving = true

	var target_vx: float = move_dir.x * patrol_speed if moving else 0.0
	var target_vz: float = move_dir.z * patrol_speed if moving else 0.0
	velocity.x = lerpf(velocity.x, target_vx, clampf(delta * 7.0, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, target_vz, clampf(delta * 7.0, 0.0, 1.0))

	if moving and move_dir.length_squared() > 0.01:
		var target_yaw: float = atan2(move_dir.x, move_dir.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * _turn_speed, 0.0, 1.0))

	move_and_slide()

	if global_position.y < -0.5:
		global_position.y = 0.0
		velocity.y = 0.0

	_animate(delta, moving)

func _animate(delta: float, moving: bool) -> void:
	if _skeleton == null:
		return
	var target_w: float = 1.0 if moving else 0.0
	_walk_blend = lerpf(_walk_blend, target_w, clampf(delta * 6.0, 0.0, 1.0))
	_anim_t += delta * (1.05 if moving else 1.0)

	var walk_t: float = fmod(_anim_t, FemaleAnimLibrary.TOUGH_WALK_DURATION) / FemaleAnimLibrary.TOUGH_WALK_DURATION
	var idle_t: float = fmod(_anim_t, FemaleAnimLibrary.IDLE_DURATION) / FemaleAnimLibrary.IDLE_DURATION

	# Apply IDLE base, then blend in Female Tough Walk
	for bn in FemaleAnimLibrary.IDLE.keys():
		var q_idle: Quaternion = FemaleAnimLibrary.sample_quat(FemaleAnimLibrary.IDLE, bn, idle_t)
		_set_bone_quat(bn, q_idle, 1.0)

	if _walk_blend > 0.01:
		for bn in FemaleAnimLibrary.TOUGH_WALK.keys():
			var q_walk: Quaternion = FemaleAnimLibrary.sample_quat(FemaleAnimLibrary.TOUGH_WALK, bn, walk_t)
			_set_bone_quat(bn, q_walk, _walk_blend)

	if _hips_idx != -1:
		var dy_idle: float = FemaleAnimLibrary.sample_float(FemaleAnimLibrary.IDLE_HIPS_DY, idle_t)
		var dy_walk: float = FemaleAnimLibrary.sample_float(FemaleAnimLibrary.TOUGH_WALK_HIPS_DY, walk_t)
		var dy: float = lerpf(dy_idle, dy_walk, _walk_blend)
		# Keep hips Y bobbing subtle and scaled properly for centimeter or meter rest pose
		var bob_mult: float = 100.0 if _hips_rest_pos.length() > 10.0 else 1.0
		_skeleton.set_bone_pose_position(_hips_idx, _hips_rest_pos + Vector3(0.0, dy * bob_mult * 0.65, 0.0))

func _apply_death_pose(_delta: float) -> void:
	if _model_root == null:
		return
	var fall: float = clampf(_death_t / 0.65, 0.0, 1.0)
	_model_root.rotation.x = lerpf(0.0, -PI * 0.48, fall * fall)
	_model_root.position.y = lerpf(_model_root.position.y, 0.08, fall * 0.15)
