extends CharacterBody3D
class_name PoliceOfficer

signal died(cop: PoliceOfficer, by_player: bool)

var is_female := false
var hp := 110.0
var is_dead := false
var target_player: JasonController = null
var has_los := false
var in_vehicle := false
var stand_down := false
var _exiting_vehicle := false
var _exit_t := 0.0
var _exit_start := Vector3.ZERO
var _exit_end := Vector3.ZERO
var _rag_pitch := -1.50
var _rag_roll := 0.0
var _rag_arm_l := -1.6
var _rag_arm_r := -1.2
var _rag_knee_l := 0.65
var _rag_knee_r := 0.95
var _rag_head := 0.35

var model_root: Node3D = null
var skel: Skeleton3D = null
var bone_idx: Dictionary = {}
var rest_rot: Dictionary = {}

var muzzle_light: OmniLight3D = null
var muzzle_mesh: MeshInstance3D = null
var sfx_shot: AudioStreamPlayer3D = null

var _walk_phase := 0.0
var _walk_u := 0.0
var _fire_cd := 0.9
var _muzzle_timer := 0.0
var _death_t := 0.0
var _stagger_t := 0.0
var _strafe_dir := 1.0
var _strafe_timer := 2.0

const CHASE_SPEED := 4.35
const GRAVITY := 18.0

func _ready() -> void:
	collision_layer = 8
	collision_mask = 1
	add_to_group("police_cops")

	var col := CollisionShape3D.new()
	col.name = "Col"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.30
	cap.height = 1.80
	col.shape = cap
	col.position.y = 0.90
	add_child(col)

	sfx_shot = AudioStreamPlayer3D.new()
	sfx_shot.stream = load("res://assets/audio/cop_shot.wav")
	sfx_shot.volume_db = -2.0
	sfx_shot.max_distance = 38.0
	add_child(sfx_shot)

	_load_cop_model()

func _load_cop_model() -> void:
	var path := "res://assets/models/police_female.glb" if is_female else "res://assets/models/police_male.glb"
	var scene: PackedScene = load(path)
	if scene == null:
		return
	model_root = scene.instantiate()
	add_child(model_root)

	skel = model_root.find_child("Skeleton3D", true, false)
	if skel:
		_bind_meshes(model_root, skel)
		var bnames := [
			"Pelvis", "Spine", "Chest", "Head",
			"L_UpperArm", "L_Forearm", "R_UpperArm", "R_Forearm",
			"L_Thigh", "L_Calf", "L_Foot", "R_Thigh", "R_Calf", "R_Foot"
		]
		for bn in bnames:
			var idx := skel.find_bone(bn)
			bone_idx[bn] = idx
			if idx != -1:
				rest_rot[bn] = skel.get_bone_rest(idx).basis.get_rotation_quaternion()
		_attach_pistol()

func _bind_meshes(root: Node, sk: Skeleton3D) -> void:
	for c in root.get_children():
		if c is MeshInstance3D:
			c.skeleton = c.get_path_to(sk)
		_bind_meshes(c, sk)

func _attach_pistol() -> void:
	if skel == null:
		return
	var att := BoneAttachment3D.new()
	att.bone_name = "R_Forearm"
	skel.add_child(att)

	var gun := Node3D.new()
	gun.position = Vector3(0.0, -0.24, 0.03)
	gun.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	att.add_child(gun)

	var slide := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.04, 0.05, 0.20)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.10, 0.11, 0.13)
	gm.metallic = 0.7
	bm.material = gm
	slide.mesh = bm
	slide.position = Vector3(0, 0.03, 0.08)
	gun.add_child(slide)

	var grip := MeshInstance3D.new()
	var gm_b := BoxMesh.new()
	gm_b.size = Vector3(0.035, 0.10, 0.045)
	gm_b.material = gm
	grip.mesh = gm_b
	grip.position = Vector3(0, -0.03, 0.0)
	gun.add_child(grip)

	muzzle_light = OmniLight3D.new()
	muzzle_light.position = Vector3(0, 0.04, 0.22)
	muzzle_light.light_color = Color(1.0, 0.75, 0.28)
	muzzle_light.light_energy = 3.5
	muzzle_light.omni_range = 4.0
	muzzle_light.visible = false
	gun.add_child(muzzle_light)

	muzzle_mesh = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.06
	sm.height = 0.12
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.albedo_color = Color(1.0, 0.88, 0.42)
	sm.material = mm
	muzzle_mesh.mesh = sm
	muzzle_mesh.position = Vector3(0, 0.04, 0.22)
	muzzle_mesh.visible = false
	gun.add_child(muzzle_mesh)

func set_seated_in_vehicle(seated: bool) -> void:
	in_vehicle = seated
	var col := get_node_or_null("Col") as CollisionShape3D
	if col:
		col.disabled = false
		var cap := col.shape as CapsuleShape3D
		if cap:
			if seated:
				cap.radius = 0.24
				cap.height = 0.78
				col.position.y = 0.72
			else:
				cap.radius = 0.30
				cap.height = 1.80
				col.position.y = 0.90
	if model_root:
		model_root.position.y = -0.58 if seated else 0.0
		model_root.scale = Vector3.ONE * (0.86 if seated else 1.0)
	if seated and skel:
		# Snap seated pose immediately so head never pokes through car roof on spawn
		_set_bone("L_Thigh", Vector3(-1.46, 0.0, 0.0), 1.0)
		_set_bone("R_Thigh", Vector3(-1.46, 0.0, 0.0), 1.0)
		_set_bone("L_Calf", Vector3(1.44, 0.0, 0.0), 1.0)
		_set_bone("R_Calf", Vector3(1.44, 0.0, 0.0), 1.0)
		_set_bone("Spine", Vector3(0.08, 0.0, 0.0), 1.0)
		_set_bone("Chest", Vector3(0.08, 0.0, 0.0), 1.0)
		_set_bone("Head", Vector3(0.06, 0.0, 0.0), 1.0)

func start_vehicle_exit(target_exit: Vector3, world_parent: Node) -> void:
	var g_pos := global_position
	var g_rot := global_rotation
	if get_parent() != world_parent:
		get_parent().remove_child(self)
		world_parent.add_child(self)
	global_position = g_pos
	global_rotation = g_rot
	in_vehicle = false
	if model_root:
		model_root.position.y = 0.0
		model_root.scale = Vector3.ONE
	_exiting_vehicle = true
	_exit_t = 0.0
	_exit_start = g_pos
	_exit_end = target_exit
	_exit_end.y = 0.0

func take_damage(amount: float, _hit_pos: Vector3, from_player: bool = true) -> void:
	if is_dead:
		return
	hp -= amount
	_stagger_t = 0.22
	var away := global_position - _hit_pos
	away.y = 0.0
	if away.length() < 0.05:
		away = Vector3(0, 0, 1)
	away = away.normalized()
	if hp <= 0.0:
		is_dead = true
		has_los = false
		_exiting_vehicle = false
		velocity = away * randf_range(3.5, 5.5) + Vector3(0, 1.7, 0)
		_rag_pitch = -PI * 0.47 if randf() < 0.7 else PI * 0.47
		_rag_roll = randf_range(-0.42, 0.42)
		_rag_arm_l = randf_range(-2.1, -0.7)
		_rag_arm_r = randf_range(-2.2, -0.6)
		_rag_knee_l = randf_range(0.35, 1.15)
		_rag_knee_r = randf_range(0.45, 1.30)
		_rag_head = randf_range(-0.55, 0.55)
		for c in get_children():
			if c is CollisionShape3D:
				c.disabled = true
		emit_signal("died", self, from_player)

func _check_los() -> bool:
	if target_player == null or is_dead:
		return false
	var dist := global_position.distance_to(target_player.global_position)
	if dist > 26.0:
		return false
	var space := get_world_3d().direct_space_state
	var p0 := global_position + Vector3(0, 1.50, 0)
	var p1 := target_player.global_position + Vector3(0, 1.30, 0)
	var q := PhysicsRayQueryParameters3D.create(p0, p1)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return true
	return hit.get("collider") == target_player

func _fire_at_player() -> void:
	if target_player == null or target_player.hp <= 0.0:
		return
	_fire_cd = randf_range(0.65, 1.05)
	_muzzle_timer = 0.06
	if muzzle_light: muzzle_light.visible = true
	if muzzle_mesh: muzzle_mesh.visible = true
	if sfx_shot:
		sfx_shot.pitch_scale = randf_range(0.92, 1.08)
		sfx_shot.play()

	var start := global_position + Vector3(0, 1.38, 0)
	var target := target_player.global_position + Vector3(0, 1.15, 0)
	var spread := Vector3(randf_range(-0.35, 0.35), randf_range(-0.22, 0.22), randf_range(-0.35, 0.35))
	_spawn_tracer(start, target + spread)

	# GTA 5 accuracy: harder to hit if Jason is sprinting or crouching
	var hit_chance := 0.56
	if target_player.is_sprinting:
		hit_chance = 0.32
	elif target_player.is_crouching:
		hit_chance = 0.44
	if randf() < hit_chance:
		target_player.take_damage(8.5)

func _spawn_tracer(p0: Vector3, p1: Vector3) -> void:
	var dir := p1 - p0
	var dist := dir.length()
	if dist < 0.2:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.025, 0.025, dist)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.84, 0.32, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.material = mat
	mi.mesh = bm
	get_tree().current_scene.add_child(mi)
	mi.global_position = (p0 + p1) * 0.5
	mi.look_at(p1, Vector3.UP)
	var tw := mi.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.09)
	tw.tween_callback(func():
		if is_instance_valid(mi): mi.queue_free()
	)

func _set_bone(bn: String, euler: Vector3, w: float) -> void:
	var idx: int = bone_idx.get(bn, -1)
	if idx == -1 or skel == null:
		return
	var rq: Quaternion = rest_rot.get(bn, Quaternion.IDENTITY)
	var tq := rq * Quaternion.from_euler(euler)
	skel.set_bone_pose_rotation(idx, skel.get_bone_pose_rotation(idx).slerp(tq, w))

func _set_bone_quat(bn: String, target_q: Quaternion, w: float) -> void:
	var idx: int = bone_idx.get(bn, -1)
	if idx == -1 or skel == null:
		return
	skel.set_bone_pose_rotation(idx, skel.get_bone_pose_rotation(idx).slerp(target_q, w))

func _physics_process(delta: float) -> void:
	if _muzzle_timer > 0.0:
		_muzzle_timer -= delta
		if _muzzle_timer <= 0.0:
			if muzzle_light: muzzle_light.visible = false
			if muzzle_mesh: muzzle_mesh.visible = false

	if is_dead:
		if in_vehicle:
			_death_t = minf(1.0, _death_t + delta * 5.0)
			if model_root:
				model_root.rotation.x = lerpf(0.0, 0.42, _death_t)
				model_root.rotation.z = lerpf(0.0, _rag_roll * 0.65, _death_t)
				model_root.position.y = lerpf(-0.58, -0.72, _death_t)
			var rw_v := clampf(delta * 10.0, 0.0, 1.0)
			_set_bone("Head", Vector3(0.45, _rag_head, 0.35), rw_v)
			_set_bone("Spine", Vector3(0.32, 0.0, 0.15), rw_v)
			return
		_death_t = minf(1.0, _death_t + delta * 5.0)
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		else:
			velocity.y = 0.0
		velocity.x = move_toward(velocity.x, 0.0, 9.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 9.0 * delta)
		move_and_slide()
		if model_root:
			model_root.rotation.x = lerpf(0.0, _rag_pitch, _death_t)
			model_root.rotation.z = lerpf(0.0, _rag_roll, _death_t)
			model_root.position.y = lerpf(0.0, 0.14, _death_t)
		var rw := clampf(delta * 14.0, 0.0, 1.0)
		_set_bone("L_Thigh", Vector3(-0.25, 0.0, 0.18), rw)
		_set_bone("R_Thigh", Vector3(0.28, 0.0, -0.18), rw)
		_set_bone("L_Calf", Vector3(_rag_knee_l, 0.0, 0.0), rw)
		_set_bone("R_Calf", Vector3(_rag_knee_r, 0.0, 0.0), rw)
		_set_bone("L_UpperArm", Vector3(_rag_arm_l, 0.0, 0.55), rw)
		_set_bone("R_UpperArm", Vector3(_rag_arm_r, 0.0, -0.55), rw)
		_set_bone("L_Forearm", Vector3(-0.65, 0.0, 0.0), rw)
		_set_bone("R_Forearm", Vector3(-0.55, 0.0, 0.0), rw)
		_set_bone("Head", Vector3(0.25, _rag_head, 0.22), rw)
		return

	if in_vehicle:
		var sw := clampf(delta * 15.0, 0.0, 1.0)
		_set_bone("L_Thigh", Vector3(-1.42, 0.0, 0.0), sw)
		_set_bone("R_Thigh", Vector3(-1.42, 0.0, 0.0), sw)
		_set_bone("L_Calf", Vector3(1.42, 0.0, 0.0), sw)
		_set_bone("R_Calf", Vector3(1.42, 0.0, 0.0), sw)
		_set_bone("L_UpperArm", Vector3(-0.95, 0.0, 0.15), sw)
		_set_bone("R_UpperArm", Vector3(-0.95, 0.0, -0.15), sw)
		_set_bone("L_Forearm", Vector3(-0.45, 0.0, 0.0), sw)
		_set_bone("R_Forearm", Vector3(-0.45, 0.0, 0.0), sw)
		return

	if _exiting_vehicle:
		_exit_t = minf(1.0, _exit_t + delta / 0.65)
		global_position = _exit_start.lerp(_exit_end, _exit_t)
		var side_dir := (_exit_end - _exit_start)
		side_dir.y = 0.0
		if side_dir.length() > 0.05:
			rotation.y = lerp_angle(rotation.y, atan2(side_dir.x, side_dir.z), delta * 10.0)
		var sw := clampf(delta * 12.0, 0.0, 1.0)
		var sit_fade := 1.0 - _exit_t
		_set_bone("L_Thigh", Vector3(-1.35 * sit_fade - sin(_exit_t * PI) * 0.45, 0.0, 0.0), sw)
		_set_bone("R_Thigh", Vector3(-1.35 * sit_fade + sin(_exit_t * PI) * 0.45, 0.0, 0.0), sw)
		_set_bone("L_Calf", Vector3(1.35 * sit_fade + 0.35 * _exit_t, 0.0, 0.0), sw)
		_set_bone("R_Calf", Vector3(1.35 * sit_fade + 0.35 * _exit_t, 0.0, 0.0), sw)
		_set_bone("R_UpperArm", Vector3(-1.1 * _exit_t, 0.0, -0.1), sw)
		_set_bone("L_UpperArm", Vector3(-0.8 * _exit_t, 0.0, 0.1), sw)
		if _exit_t >= 1.0:
			_exiting_vehicle = false
			var col := get_node_or_null("Col") as CollisionShape3D
			if col:
				col.disabled = false
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	if _stagger_t > 0.0:
		_stagger_t -= delta

	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_timer = randf_range(1.6, 3.0)
		_strafe_dir = -_strafe_dir

	has_los = _check_los()
	var moving := false
	var aim_mode := false

	if not stand_down and target_player and target_player.hp > 0.0:
		var to_p := target_player.global_position - global_position
		to_p.y = 0.0
		var dist := to_p.length()
		var dir := to_p.normalized() if dist > 0.05 else Vector3.FORWARD

		# Police model faces +Z
		var target_ang := atan2(dir.x, dir.z)
		rotation.y = lerp_angle(rotation.y, target_ang, delta * 9.0)

		if dist > 8.0 or not has_los:
			velocity.x = dir.x * CHASE_SPEED
			velocity.z = dir.z * CHASE_SPEED
			moving = true
			aim_mode = has_los and dist < 14.0
		elif dist < 5.0:
			var side := Vector3(-dir.z, 0, dir.x) * _strafe_dir
			velocity.x = side.x * 1.8
			velocity.z = side.z * 1.8
			moving = true
			aim_mode = true
		else:
			var adv := dir * 1.45 + Vector3(-dir.z, 0, dir.x) * (_strafe_dir * 0.9)
			velocity.x = adv.x
			velocity.z = adv.z
			moving = true
			aim_mode = true

		if has_los and dist <= 22.0:
			_fire_cd -= delta
			if _fire_cd <= 0.0:
				_fire_at_player()
	else:
		velocity.x = 0.0
		velocity.z = 0.0

	move_and_slide()
	_animate_cop(delta, moving, aim_mode)

func _animate_cop(delta: float, moving: bool, aim_mode: bool) -> void:
	if skel == null:
		return
	var w := clampf(delta * 15.0, 0.0, 1.0)
	var spd_ratio := clampf(Vector2(velocity.x, velocity.z).length() / CHASE_SPEED, 0.0, 1.0)
	if moving:
		var rate := lerpf(0.95, 1.75, spd_ratio) / AnimLibrary.WALK_DURATION
		_walk_u = fmod(_walk_u + delta * rate, 1.0)
		for bn in ["Pelvis", "Spine", "Chest", "Head", "L_Thigh", "L_Calf", "L_Foot", "R_Thigh", "R_Calf", "R_Foot"]:
			_set_bone_quat(bn, AnimLibrary.sample_quat(AnimLibrary.POLICE_WALK, bn, _walk_u), w)
		if _stagger_t > 0.0:
			_set_bone("Spine", Vector3(-0.22, 0, 0), w)
	else:
		for bn in ["Pelvis", "Spine", "Chest", "Head", "L_Thigh", "L_Calf", "L_Foot", "R_Thigh", "R_Calf", "R_Foot"]:
			_set_bone_quat(bn, rest_rot.get(bn, Quaternion.IDENTITY), w)
		if _stagger_t > 0.0:
			_set_bone("Spine", Vector3(-0.22, 0, 0), w)

	if aim_mode or has_los:
		# Two-handed GTA 5 police pistol aim toward +Z
		_set_bone("R_UpperArm", Vector3(-1.42, -0.10, -0.08), w)
		_set_bone("R_Forearm", Vector3(-0.12, 0.0, 0.0), w)
		_set_bone("L_UpperArm", Vector3(-1.35, 0.28, 0.14), w)
		_set_bone("L_Forearm", Vector3(-0.32, 0.0, 0.0), w)
	elif moving:
		for bn in ["L_UpperArm", "L_Forearm", "R_UpperArm", "R_Forearm"]:
			_set_bone_quat(bn, AnimLibrary.sample_quat(AnimLibrary.POLICE_WALK, bn, _walk_u), w)
	else:
		for bn in ["L_UpperArm", "L_Forearm", "R_UpperArm", "R_Forearm"]:
			_set_bone_quat(bn, rest_rot.get(bn, Quaternion.IDENTITY), w)
