extends CharacterBody3D
class_name JasonController

const WALK_SPEED := 1.50
const JOG_SPEED := 3.15
const SPRINT_SPEED := 4.75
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
var stamina := 1.0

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
			"ValveBiped.Bip01_L_Clavicle_27",
			"ValveBiped.Bip01_L_UpperArm_26",
			"ValveBiped.Bip01_L_Forearm_25",
			"ValveBiped.Bip01_R_Clavicle_50",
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
	var sens := GameSettings.cam_sensitivity if get_node_or_null("/root/GameSettings") != null else 1.0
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
		if is_sprinting and stamina > 0.05:
			target_spd = SPRINT_SPEED
			stamina = maxf(0.0, stamina - delta * 0.22)
		elif mag > 0.62:
			target_spd = JOG_SPEED
			stamina = minf(1.0, stamina + delta * 0.15)
		else:
			target_spd = WALK_SPEED
			stamina = minf(1.0, stamina + delta * 0.22)

		var target_ang := atan2(-move_dir.x, -move_dir.z)
		model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, target_ang, delta * 9.5)
		velocity.x = move_dir.x * target_spd
		velocity.z = move_dir.z * target_spd
	else:
		stamina = minf(1.0, stamina + delta * 0.30)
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
	var freq := lerpf(6.2, 10.2, run_ratio)
	var leg_amp := lerpf(0.32, 0.54, run_ratio)
	var arm_amp := lerpf(0.22, 0.48, run_ratio)
	var w := clampf(delta * 13.0, 0.0, 1.0)
	var t := Time.get_ticks_msec() * 0.001

	if moving:
		walk_phase += delta * freq
		step_timer -= delta
		if step_timer <= 0.0:
			step_timer = lerpf(0.50, 0.31, run_ratio)
			if step_audio:
				step_audio.pitch_scale = randf_range(0.92, 1.08)
				step_audio.play()
	else:
		walk_phase = lerp(walk_phase, round(walk_phase / PI) * PI, delta * 7.0)

	var sw := sin(walk_phase) if moving else 0.0
	var cw := cos(walk_phase) if moving else 0.0

	# Torso & Head: natural GTA posture + subtle breathing
	var breath := sin(t * 2.0) * 0.022
	var lean := lerpf(0.04, 0.14, run_ratio) if moving else 0.015

	_set_bone("ValveBiped.Bip01_Pelvis_86", Vector3(sw * 0.04 if moving else 0.0, 0.0, 0.0), w)
	_set_bone("ValveBiped.Bip01_Spine_54", Vector3(-sw * 0.05 if moving else 0.0, 0.0, -lean), w)
	_set_bone("ValveBiped.Bip01_Spine1_53", Vector3(-sw * 0.04 if moving else 0.0, 0.0, breath), w)
	_set_bone("ValveBiped.Bip01_Spine2_52", Vector3(0.0, 0.0, breath * 0.7), w)
	_set_bone("ValveBiped.Bip01_Head1_29", Vector3(0.0, 0.0, lean * 0.65 - breath), w)

	# Legs: -Z swings thigh FORWARD, +Z swings thigh BACKWARD; +Z bends knee BACKWARD!
	var l_hip := -sw * leg_amp
	var r_hip := sw * leg_amp
	var l_knee := maxf(0.0, sw + 0.15 * absf(cw)) * lerpf(0.55, 0.92, run_ratio) if moving else 0.04
	var r_knee := maxf(0.0, -sw + 0.15 * absf(cw)) * lerpf(0.55, 0.92, run_ratio) if moving else 0.04

	_set_bone("ValveBiped.Bip01_L_Thigh_3", Vector3(0.0, 0.0, l_hip), w)
	_set_bone("ValveBiped.Bip01_R_Thigh_7", Vector3(0.0, 0.0, r_hip), w)
	_set_bone("ValveBiped.Bip01_L_Calf_2", Vector3(0.0, 0.0, l_knee), w)
	_set_bone("ValveBiped.Bip01_R_Calf_6", Vector3(0.0, 0.0, r_knee), w)
	_set_bone("ValveBiped.Bip01_L_Foot_1", Vector3(0.0, 0.0, -l_hip * 0.30 - l_knee * 0.25), w)
	_set_bone("ValveBiped.Bip01_R_Foot_5", Vector3(0.0, 0.0, -r_hip * 0.30 - r_knee * 0.25), w)

	# Arms: Y lowers arms from A-pose down to sides (+0.56 Left, -0.56 Right).
	# Z swings arms forward (-Z) and backward (+Z) in BOTH left and right local frames!
	var arm_down := 0.56
	var l_arm_z := sw * arm_amp - (0.06 if moving else 0.03)
	var r_arm_z := -sw * arm_amp - (0.06 if moving else 0.03)
	var elbow_z := -lerpf(0.24, 0.72, run_ratio) if moving else -0.16

	_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(0.0, arm_down, l_arm_z), w)
	_set_bone("ValveBiped.Bip01_R_UpperArm_49", Vector3(0.0, -arm_down, r_arm_z), w)
	_set_bone("ValveBiped.Bip01_L_Forearm_25", Vector3(0.0, 0.0, elbow_z), w)
	_set_bone("ValveBiped.Bip01_R_Forearm_48", Vector3(0.0, 0.0, elbow_z), w)
