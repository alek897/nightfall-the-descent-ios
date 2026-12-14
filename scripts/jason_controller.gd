extends CharacterBody3D
class_name JasonController

const WALK_SPEED := 1.50
const CROUCH_SPEED := 1.05
const JOG_SPEED := 3.15
const SPRINT_SPEED := 4.75
const JUMP_VELOCITY := 5.2
const GRAVITY := 18.0

const SEATS := [
	{"name": "Кресло", "sit_pos": Vector3(1.82, 0.24, -3.55), "rot": 2.35, "exit": Vector3(1.15, 0.0, -2.95)},
	{"name": "Диван", "sit_pos": Vector3(-1.95, 0.24, -2.05), "rot": -1.57, "exit": Vector3(-1.15, 0.0, -2.05)},
	{"name": "Диван", "sit_pos": Vector3(0.0, 0.24, 0.05), "rot": 0.0, "exit": Vector3(0.0, 0.0, 0.82)}
]

@onready var col_shape: CollisionShape3D = $Col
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
var is_crouching := false
var is_sitting := false
var active_seat_idx := -1
var nearby_seat_idx := -1
var walk_phase := 0.0
var step_timer := 0.0
var cur_speed := 0.0
var stamina := 1.0
var _intro_timer := 1.05
var _was_on_floor := true

func _ready() -> void:
	collision_layer = 2
	if spring_arm:
		spring_arm.collision_mask = 1
		spring_arm.add_excluded_object(get_rid())
		spring_arm.spring_length = 4.2
	if cam_pivot:
		cam_pivot.position.y = 2.35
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

func toggle_crouch() -> void:
	if is_sitting:
		stand_up()
	is_crouching = not is_crouching
	if is_crouching:
		is_sprinting = false

func jump() -> void:
	if is_sitting:
		stand_up()
		return
	if is_crouching:
		is_crouching = false
	if is_on_floor():
		velocity.y = JUMP_VELOCITY

func toggle_sit() -> void:
	if is_sitting:
		stand_up()
	elif nearby_seat_idx != -1:
		is_sitting = true
		is_crouching = false
		is_sprinting = false
		active_seat_idx = nearby_seat_idx
		velocity = Vector3.ZERO
		if col_shape:
			col_shape.disabled = true

func stand_up() -> void:
	if not is_sitting:
		return
	var seat: Dictionary = SEATS[active_seat_idx] if active_seat_idx >= 0 else {}
	is_sitting = false
	active_seat_idx = -1
	if seat.has("exit"):
		global_position = seat["exit"]
	if col_shape:
		col_shape.disabled = false

func get_nearby_seat_name() -> String:
	if is_sitting:
		return "ВСТАТЬ"
	if nearby_seat_idx >= 0 and nearby_seat_idx < SEATS.size():
		return "СЕСТЬ (" + str(SEATS[nearby_seat_idx]["name"]) + ")"
	return ""

func _update_nearby_seat() -> void:
	nearby_seat_idx = -1
	var best_d := 1.65
	var p_xz := Vector2(global_position.x, global_position.z)
	for i in range(SEATS.size()):
		var sp: Vector3 = SEATS[i]["sit_pos"]
		var d := p_xz.distance_to(Vector2(sp.x, sp.z))
		if d < best_d:
			best_d = d
			nearby_seat_idx = i

func _physics_process(delta: float) -> void:
	if not _aligned:
		_align_feet()

	if _intro_timer > 0.0:
		_intro_timer = maxf(0.0, _intro_timer - delta)

	_update_nearby_seat()

	var input_vec := move_input
	if input_vec.length() < 0.08:
		input_vec = Vector2(
			Input.get_action_strength("ui_right") - Input.get_action_strength("ui_left"),
			Input.get_action_strength("ui_down") - Input.get_action_strength("ui_up")
		)

	if is_sitting:
		if input_vec.length() > 0.45:
			stand_up()
		else:
			var seat: Dictionary = SEATS[active_seat_idx]
			global_position = global_position.lerp(seat["sit_pos"], delta * 8.0)
			model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, seat["rot"], delta * 8.0)
			cur_speed = 0.0
			_update_gta_camera(delta)
			_animate_jason(delta)
			return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		if not _was_on_floor and step_audio:
			step_audio.volume_db = -8.0
			step_audio.pitch_scale = 0.85
			step_audio.play()
		velocity.y = 0.0
	_was_on_floor = is_on_floor()

	var mag := clampf(input_vec.length(), 0.0, 1.0)
	var cam_basis := Basis(Vector3.UP, yaw)
	var move_dir := cam_basis * Vector3(input_vec.x, 0.0, input_vec.y)
	move_dir.y = 0.0

	var target_spd := 0.0
	if mag > 0.10 and move_dir.length() > 0.05:
		move_dir = move_dir.normalized()
		if is_crouching:
			target_spd = CROUCH_SPEED
			stamina = minf(1.0, stamina + delta * 0.25)
		elif is_sprinting and stamina > 0.05:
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

	var target_y := 1.04 if (is_crouching or is_sitting) else 1.42
	var desired_len := 2.45 if cur_speed < 0.2 else (2.65 if cur_speed < 2.2 else 2.95)
	if is_sitting:
		desired_len = 2.25

	if _intro_timer > 0.0:
		cam_pivot.position.y = lerp(cam_pivot.position.y, target_y, delta * 3.2)
		spring_arm.spring_length = lerp(spring_arm.spring_length, desired_len, delta * 3.2)
	else:
		cam_pivot.position.y = lerp(cam_pivot.position.y, target_y, delta * 8.0)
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

	var w := clampf(delta * 13.0, 0.0, 1.0)
	var t := Time.get_ticks_msec() * 0.001
	var breath := sin(t * 2.0) * 0.022

	# Lower visual pivot slightly when crouching so bent knees stay planted on floor
	var target_pivot_y := -0.34 if is_crouching else (-0.16 if is_sitting else 0.0)
	model_pivot.position.y = lerp(model_pivot.position.y, target_pivot_y, delta * 10.0)

	# 1. GTA 6 SITTING POSE
	if is_sitting:
		var look_sway := sin(t * 0.7) * 0.14
		_set_bone("ValveBiped.Bip01_Pelvis_86", Vector3(0.0, 0.0, 0.08), w)
		_set_bone("ValveBiped.Bip01_Spine_54", Vector3(0.0, 0.0, 0.12), w)
		_set_bone("ValveBiped.Bip01_Spine1_53", Vector3(0.0, 0.0, breath), w)
		_set_bone("ValveBiped.Bip01_Spine2_52", Vector3(0.0, 0.0, breath * 0.6), w)
		_set_bone("ValveBiped.Bip01_Head1_29", Vector3(look_sway, 0.0, -0.10 - breath), w)

		_set_bone("ValveBiped.Bip01_L_Thigh_3", Vector3(0.0, 0.0, -1.48), w)
		_set_bone("ValveBiped.Bip01_R_Thigh_7", Vector3(0.0, 0.0, -1.48), w)
		_set_bone("ValveBiped.Bip01_L_Calf_2", Vector3(0.0, 0.0, 1.42), w)
		_set_bone("ValveBiped.Bip01_R_Calf_6", Vector3(0.0, 0.0, 1.42), w)
		_set_bone("ValveBiped.Bip01_L_Foot_1", Vector3(0.0, 0.0, 0.08), w)
		_set_bone("ValveBiped.Bip01_R_Foot_5", Vector3(0.0, 0.0, 0.08), w)

		_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(0.0, 0.52, -0.38), w)
		_set_bone("ValveBiped.Bip01_R_UpperArm_49", Vector3(0.0, -0.52, -0.38), w)
		_set_bone("ValveBiped.Bip01_L_Forearm_25", Vector3(0.0, 0.0, -0.58), w)
		_set_bone("ValveBiped.Bip01_R_Forearm_48", Vector3(0.0, 0.0, -0.58), w)
		return

	# 2. AIRBORNE JUMP POSE
	if not is_on_floor():
		_set_bone("ValveBiped.Bip01_Spine_54", Vector3(0.0, 0.0, -0.12), w)
		_set_bone("ValveBiped.Bip01_L_Thigh_3", Vector3(0.0, 0.0, -0.58), w)
		_set_bone("ValveBiped.Bip01_R_Thigh_7", Vector3(0.0, 0.0, 0.15), w)
		_set_bone("ValveBiped.Bip01_L_Calf_2", Vector3(0.0, 0.0, 0.95), w)
		_set_bone("ValveBiped.Bip01_R_Calf_6", Vector3(0.0, 0.0, 0.45), w)
		_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(0.0, 0.35, -0.45), w)
		_set_bone("ValveBiped.Bip01_R_UpperArm_49", Vector3(0.0, -0.35, 0.30), w)
		_set_bone("ValveBiped.Bip01_L_Forearm_25", Vector3(0.0, 0.0, -0.55), w)
		_set_bone("ValveBiped.Bip01_R_Forearm_48", Vector3(0.0, 0.0, -0.55), w)
		return

	# 3. CROUCH / STEALTH & STANDING WALK / JOG / SPRINT
	var moving := cur_speed > 0.20
	var run_ratio := clampf((cur_speed - WALK_SPEED) / (SPRINT_SPEED - WALK_SPEED), 0.0, 1.0) if (moving and not is_crouching) else 0.0
	var freq := 5.4 if is_crouching else lerpf(6.2, 10.2, run_ratio)
	var leg_amp := 0.24 if is_crouching else lerpf(0.32, 0.54, run_ratio)
	var arm_amp := 0.16 if is_crouching else lerpf(0.22, 0.48, run_ratio)

	if moving:
		walk_phase += delta * freq
		step_timer -= delta
		if step_timer <= 0.0:
			step_timer = 0.54 if is_crouching else lerpf(0.50, 0.31, run_ratio)
			if step_audio:
				step_audio.volume_db = -18.0 if is_crouching else -10.0
				step_audio.pitch_scale = randf_range(0.92, 1.08)
				step_audio.play()
	else:
		walk_phase = lerp(walk_phase, round(walk_phase / PI) * PI, delta * 7.0)

	var sw := sin(walk_phase) if moving else 0.0
	var cw := cos(walk_phase) if moving else 0.0

	var lean := 0.24 if is_crouching else (lerpf(0.04, 0.14, run_ratio) if moving else 0.015)

	_set_bone("ValveBiped.Bip01_Pelvis_86", Vector3(sw * 0.04 if moving else 0.0, 0.0, 0.0), w)
	_set_bone("ValveBiped.Bip01_Spine_54", Vector3(-sw * 0.05 if moving else 0.0, 0.0, -lean), w)
	_set_bone("ValveBiped.Bip01_Spine1_53", Vector3(-sw * 0.04 if moving else 0.0, 0.0, breath - (0.08 if is_crouching else 0.0)), w)
	_set_bone("ValveBiped.Bip01_Spine2_52", Vector3(0.0, 0.0, breath * 0.7), w)
	_set_bone("ValveBiped.Bip01_Head1_29", Vector3(0.0, 0.0, lean * 0.75 - breath), w)

	var hip_base := -0.76 if is_crouching else 0.0
	var knee_base := 1.24 if is_crouching else 0.04
	var l_hip := hip_base - sw * leg_amp
	var r_hip := hip_base + sw * leg_amp
	var l_knee := knee_base + (maxf(0.0, sw + 0.15 * absf(cw)) * (0.35 if is_crouching else lerpf(0.55, 0.92, run_ratio)) if moving else 0.0)
	var r_knee := knee_base + (maxf(0.0, -sw + 0.15 * absf(cw)) * (0.35 if is_crouching else lerpf(0.55, 0.92, run_ratio)) if moving else 0.0)

	_set_bone("ValveBiped.Bip01_L_Thigh_3", Vector3(0.0, 0.0, l_hip), w)
	_set_bone("ValveBiped.Bip01_R_Thigh_7", Vector3(0.0, 0.0, r_hip), w)
	_set_bone("ValveBiped.Bip01_L_Calf_2", Vector3(0.0, 0.0, l_knee), w)
	_set_bone("ValveBiped.Bip01_R_Calf_6", Vector3(0.0, 0.0, r_knee), w)
	_set_bone("ValveBiped.Bip01_L_Foot_1", Vector3(0.0, 0.0, -l_hip * 0.30 - l_knee * 0.25), w)
	_set_bone("ValveBiped.Bip01_R_Foot_5", Vector3(0.0, 0.0, -r_hip * 0.30 - r_knee * 0.25), w)

	var arm_down := 0.56
	var arm_fwd_bias := -0.26 if is_crouching else (-0.06 if moving else -0.03)
	var l_arm_z := sw * arm_amp + arm_fwd_bias
	var r_arm_z := -sw * arm_amp + arm_fwd_bias
	var elbow_z := -0.62 if is_crouching else (-lerpf(0.24, 0.72, run_ratio) if moving else -0.16)

	_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(0.0, arm_down, l_arm_z), w)
	_set_bone("ValveBiped.Bip01_R_UpperArm_49", Vector3(0.0, -arm_down, r_arm_z), w)
	_set_bone("ValveBiped.Bip01_L_Forearm_25", Vector3(0.0, 0.0, elbow_z), w)
	_set_bone("ValveBiped.Bip01_R_Forearm_48", Vector3(0.0, 0.0, elbow_z), w)
