extends CharacterBody3D
class_name JasonController

const WALK_SPEED := 1.55
const JOG_SPEED := 3.35
const SPRINT_SPEED := 4.95
const GRAVITY := 18.0

@onready var model_pivot: Node3D = $ModelPivot
@onready var cam_pivot: Node3D = $CamPivot
@onready var spring_arm: SpringArm3D = $CamPivot/SpringArm3D
@onready var camera: Camera3D = $CamPivot/SpringArm3D/Camera3D
@onready var step_audio: AudioStreamPlayer = $StepAudio

var jason_root: Node3D = null
var skel: Skeleton3D = null
var bone_idx: Dictionary = {}
var rest_rot: Dictionary = {}
var rest_pos: Dictionary = {}
var _aligned := false

var move_input := Vector2.ZERO
var yaw := 0.0
var pitch := -0.14
var target_yaw := 0.0
var target_pitch := -0.14
var is_sprinting := false
var walk_phase := 0.0
var step_timer := 0.0
var cur_speed := 0.0

func _ready() -> void:
	collision_layer = 2
	if spring_arm:
		spring_arm.collision_mask = 1
		spring_arm.add_excluded_object(get_rid())
	_load_jason()

func _load_jason() -> void:
	var j_scene: PackedScene = load("res://assets/models/jason_duval.glb")
	if j_scene == null:
		return
	jason_root = j_scene.instantiate()
	jason_root.scale = Vector3.ONE * 2.77
	jason_root.rotation_degrees.y = 180.0
	jason_root.position = Vector3(-0.526, 0.0, 0.914)
	model_pivot.add_child(jason_root)

	skel = jason_root.find_child("Skeleton3D", true, false)
	if skel:
		_bind_meshes(jason_root, skel)
		var bnames := [
			"ValveBiped.Bip01_Pelvis_86",
			"ValveBiped.Bip01_Spine_54",
			"ValveBiped.Bip01_Spine1_53",
			"ValveBiped.Bip01_Spine2_52",
			"ValveBiped.Bip01_Head1_29",
			"ValveBiped.Bip01_L_UpperArm_26",
			"ValveBiped.Bip01_L_Forearm_25",
			"ValveBiped.Bip01_R_UpperArm_49",
			"ValveBiped.Bip01_R_Forearm_48",
			"ValveBiped.Bip01_L_Thigh_3",
			"ValveBiped.Bip01_L_Calf_2",
			"ValveBiped.Bip01_L_Foot_1",
			"ValveBiped.Bip01_R_Thigh_7",
			"ValveBiped.Bip01_R_Calf_6",
			"ValveBiped.Bip01_R_Foot_5"
		]
		for bn in bnames:
			var idx := skel.find_bone(bn)
			bone_idx[bn] = idx
			if idx != -1:
				rest_rot[bn] = skel.get_bone_rest(idx).basis.get_rotation_quaternion()
				rest_pos[bn] = skel.get_bone_rest(idx).origin

func _bind_meshes(root: Node, sk: Skeleton3D) -> void:
	for c in root.get_children():
		if c is MeshInstance3D:
			c.skeleton = c.get_path_to(sk)
		_bind_meshes(c, sk)

func _align_feet() -> void:
	if _aligned or skel == null or jason_root == null:
		return
	var lf: int = bone_idx.get("ValveBiped.Bip01_L_Foot_1", -1)
	if lf != -1:
		var fg := skel.global_transform * skel.get_bone_global_pose(lf)
		var dy := (global_position.y + 0.08) - fg.origin.y
		jason_root.global_position.y += dy
	_aligned = true

func add_look_delta(dx: float, dy: float) -> void:
	var sens := GameSettings.cam_sensitivity if Engine.has_singleton("GameSettings") or get_node_or_null("/root/GameSettings") != null else 1.0
	target_yaw -= dx * 0.0046 * sens
	target_pitch = clamp(target_pitch - dy * 0.0042 * sens, -0.55, 0.45)

func _physics_process(delta: float) -> void:
	if not _aligned:
		_align_feet()

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	var input_vec := move_input
	if input_vec.length() < 0.08:
		input_vec = Vector2(
			Input.get_action_strength("ui_right") - Input.get_action_strength("ui_left"),
			Input.get_action_strength("ui_down") - Input.get_action_strength("ui_up")
		)

	var mag := clampf(input_vec.length(), 0.0, 1.0)
	var cam_basis := Basis(Vector3.UP, yaw)
	var move_dir := cam_basis * Vector3(input_vec.x, 0.0, input_vec.y)
	move_dir.y = 0.0

	var target_spd := 0.0
	if mag > 0.10 and move_dir.length() > 0.05:
		move_dir = move_dir.normalized()
		if is_sprinting:
			target_spd = SPRINT_SPEED
		elif mag > 0.62:
			target_spd = JOG_SPEED
		else:
			target_spd = WALK_SPEED

		var target_ang := atan2(-move_dir.x, -move_dir.z)
		model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, target_ang, delta * 9.5)
		velocity.x = move_dir.x * target_spd
		velocity.z = move_dir.z * target_spd
	else:
		velocity.x = move_toward(velocity.x, 0.0, 10.5 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 10.5 * delta)

	cur_speed = Vector2(velocity.x, velocity.z).length()
	move_and_slide()
	_update_gta_camera(delta)
	_animate_jason(delta)

func _update_gta_camera(delta: float) -> void:
	yaw = lerp_angle(yaw, target_yaw, delta * 14.0)
	pitch = lerp(pitch, target_pitch, delta * 14.0)
	cam_pivot.rotation = Vector3(pitch, yaw, 0.0)
	cam_pivot.position.y = 1.42
	var desired_len := 2.45 if cur_speed < 0.2 else (2.65 if cur_speed < 2.2 else 2.95)
	spring_arm.spring_length = lerp(spring_arm.spring_length, desired_len, delta * 5.0)
	camera.position.x = lerp(camera.position.x, 0.34, delta * 6.0)

func _set_bone(bn: String, euler_delta: Vector3, weight: float = 0.25) -> void:
	var idx: int = bone_idx.get(bn, -1)
	if idx == -1 or skel == null:
		return
	var rq: Quaternion = rest_rot.get(bn, Quaternion.IDENTITY)
	var target_q := rq * Quaternion.from_euler(euler_delta)
	var cur_q := skel.get_bone_pose_rotation(idx)
	skel.set_bone_pose_rotation(idx, cur_q.slerp(target_q, weight))

func _animate_jason(delta: float) -> void:
	if skel == null:
		return

	var moving := cur_speed > 0.25
	var run_ratio := clampf((cur_speed - WALK_SPEED) / (SPRINT_SPEED - WALK_SPEED), 0.0, 1.0) if moving else 0.0
	var freq := lerpf(6.8, 11.2, run_ratio)
	var leg_amp := lerpf(0.42, 0.78, run_ratio)
	var arm_amp := lerpf(0.28, 0.68, run_ratio)
	var w := clampf(delta * 12.0, 0.0, 1.0)
	var t := Time.get_ticks_msec() * 0.001

	if moving:
		walk_phase += delta * freq
		step_timer -= delta
		if step_timer <= 0.0:
			step_timer = lerpf(0.48, 0.30, run_ratio)
			if step_audio:
				step_audio.pitch_scale = randf_range(0.92, 1.08)
				step_audio.play()
	else:
		walk_phase = lerp(walk_phase, round(walk_phase / PI) * PI, delta * 6.0)

	var sw := sin(walk_phase) if moving else 0.0
	var sw2 := sin(walk_phase * 2.0) if moving else 0.0

	# GTA 6 Jason relaxed swagger + jog/sprint posture
	var breath := sin(t * 2.1) * 0.025
	var lean := lerpf(0.03, 0.16, run_ratio) if moving else 0.015

	_set_bone("ValveBiped.Bip01_Pelvis_86", Vector3(sw * 0.05 if moving else 0.0, 0, 0), w)
	_set_bone("ValveBiped.Bip01_Spine_54", Vector3(-sw * 0.06 if moving else 0.0, 0, -lean), w)
	_set_bone("ValveBiped.Bip01_Spine1_53", Vector3(-sw * 0.05 if moving else 0.0, 0, breath), w)
	_set_bone("ValveBiped.Bip01_Spine2_52", Vector3(0, 0, breath * 0.8), w)
	_set_bone("ValveBiped.Bip01_Head1_29", Vector3(0, 0, lean * 0.5 - breath), w)

	# Legs (Z = forward/back swing in ValveBiped)
	var l_hip := sw * leg_amp
	var r_hip := -sw * leg_amp
	var l_knee := -maxf(0.0, -sw) * lerpf(0.65, 1.15, run_ratio) - (0.08 if moving else 0.0)
	var r_knee := -maxf(0.0, sw) * lerpf(0.65, 1.15, run_ratio) - (0.08 if moving else 0.0)

	_set_bone("ValveBiped.Bip01_L_Thigh_3", Vector3(0, 0, l_hip), w)
	_set_bone("ValveBiped.Bip01_R_Thigh_7", Vector3(0, 0, r_hip), w)
	_set_bone("ValveBiped.Bip01_L_Calf_2", Vector3(0, 0, l_knee), w)
	_set_bone("ValveBiped.Bip01_R_Calf_6", Vector3(0, 0, r_knee), w)
	_set_bone("ValveBiped.Bip01_L_Foot_1", Vector3(0, 0, -l_hip * 0.35), w)
	_set_bone("ValveBiped.Bip01_R_Foot_5", Vector3(0, 0, -r_hip * 0.35), w)

	# Arms: relaxed slight abduction + natural Rockstar swing
	var arm_splay := 0.14
	var l_arm_sw := -sw * arm_amp
	var r_arm_sw := sw * arm_amp
	var elbow_bend := lerpf(0.22, 0.88, run_ratio) if moving else 0.16

	_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(0, l_arm_sw, -arm_splay), w)
	_set_bone("ValveBiped.Bip01_R_UpperArm_49", Vector3(0, -r_arm_sw, arm_splay), w)
	_set_bone("ValveBiped.Bip01_L_Forearm_25", Vector3(0, elbow_bend, 0), w)
	_set_bone("ValveBiped.Bip01_R_Forearm_48", Vector3(0, -elbow_bend, 0), w)
