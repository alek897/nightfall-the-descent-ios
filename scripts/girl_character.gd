extends CharacterBody3D
class_name GirlCharacter

signal outfit_changed(idx: int, label: String)

const OUTFITS := [
	{"name": "КЭЖУАЛ (Guffy)",        "path": "res://assets/models/girl_guffy.glb",      "scale": 0.96},
	{"name": "ОГРАБЛЕНИЕ (Heist)",    "path": "res://assets/models/girl_heist.glb",      "scale": 0.96},
	{"name": "НОЧНОЙ ВЫХОД",          "path": "res://assets/models/girl_night_out.glb",  "scale": 0.95},
	{"name": "КАРГО (Cargo)",         "path": "res://assets/models/girl_cargo.glb",      "scale": 0.96},
	{"name": "ИСКАТЕЛЬ (Adventurer)", "path": "res://assets/models/girl_adventurer.glb", "scale": 0.94},
]

const WALK_SPEED := 2.45
const RUN_SPEED := 5.10
const JUMP_VEL := 5.6
const GRAVITY := 18.0

var is_active_player := false
var is_sitting := true
var is_aiming := false
var is_sprinting := false
var outfit_idx := 0

var move_input := Vector2.ZERO
var yaw := 0.0
var target_yaw := 0.0
var _pitch := -0.16

var model_pivot: Node3D = null
var model_inst: Node3D = null
var skel: Skeleton3D = null
var bone_idx: Dictionary = {}
var rest_rot: Dictionary = {}

var cam_pivot: Node3D = null
var spring_arm: SpringArm3D = null
var camera: Camera3D = null

var _anim_t := 0.0
var _clip_u := 0.0
var _jump_timer := 0.0
var _cur_speed := 0.0
var _last_inp := Vector2.ZERO
var _turn_rate := 0.0

# AI wandering state (when player is controlling Jason)
var _ai_state := "sit" # "sit", "walk", "idle"
var _ai_timer := 6.5
var _ai_target := Vector3.ZERO
var _sofa_pos := Vector3(0.0, -0.12, -0.18)
var _sofa_rot := 0.0
var _sofa_exit := Vector3(0.0, -0.12, 0.78)
var _wander_points: Array[Vector3] = [
	Vector3(0.0, -0.12, 0.85),
	Vector3(1.15, -0.12, 1.35),
	Vector3(1.65, -0.12, -1.25),
	Vector3(-0.95, -0.12, -1.45),
	Vector3(0.55, -0.12, 2.15),
	Vector3(-0.85, -0.12, 1.15),
]

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	add_to_group("characters")

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.23
	cap.height = 1.66
	col.shape = cap
	col.position = Vector3(0.0, 0.83, 0.0)
	add_child(col)

	model_pivot = Node3D.new()
	add_child(model_pivot)

	cam_pivot = Node3D.new()
	cam_pivot.position = Vector3(0.0, 1.48, 0.0)
	add_child(cam_pivot)

	spring_arm = SpringArm3D.new()
	spring_arm.spring_length = 2.65
	spring_arm.margin = 0.16
	spring_arm.collision_mask = 1
	cam_pivot.add_child(spring_arm)

	camera = Camera3D.new()
	camera.position = Vector3(0.36, 0.0, 0.0)
	camera.fov = 58.0
	camera.near = 0.08
	camera.far = 140.0
	spring_arm.add_child(camera)

	outfit_idx = clampi(GameSettings.girl_outfit_idx, 0, OUTFITS.size() - 1)
	set_outfit(outfit_idx)
	sit_on_sofa_instant()

func set_outfit(idx: int) -> void:
	outfit_idx = clampi(idx, 0, OUTFITS.size() - 1)
	GameSettings.girl_outfit_idx = outfit_idx
	if model_inst and is_instance_valid(model_inst):
		model_inst.queue_free()
		model_inst = null
	skel = null
	bone_idx.clear()
	rest_rot.clear()

	var data: Dictionary = OUTFITS[outfit_idx]
	var sc_res: PackedScene = load(data["path"])
	if sc_res:
		model_inst = sc_res.instantiate()
		model_inst.scale = Vector3.ONE * float(data["scale"])
		model_inst.position = Vector3.ZERO
		# Rigged outfits stand Y-up facing +Z; rotate 180 deg so forward is -Z in Godot
		model_inst.rotation_degrees.y = 180.0
		model_pivot.add_child(model_inst)

		skel = model_inst.find_child("Skeleton3D", true, false)
		if skel:
			_bind_meshes(model_inst, skel)
			for i in range(skel.get_bone_count()):
				var bn := skel.get_bone_name(i)
				bone_idx[bn] = i
				rest_rot[bn] = skel.get_bone_rest(i).basis.get_rotation_quaternion()
	emit_signal("outfit_changed", outfit_idx, String(data["name"]))

func _bind_meshes(root: Node, sk: Skeleton3D) -> void:
	for c in root.get_children():
		if c is MeshInstance3D:
			if c.skeleton.is_empty():
				c.skeleton = c.get_path_to(sk)
		_bind_meshes(c, sk)

func _set_bone_quat(bn: String, anim_q: Quaternion, weight: float) -> void:
	if skel == null or not bone_idx.has(bn):
		return
	var idx: int = bone_idx[bn]
	var cur := skel.get_bone_pose_rotation(idx)
	var base: Quaternion = rest_rot.get(bn, Quaternion.IDENTITY)
	skel.set_bone_pose_rotation(idx, cur.slerp(base * anim_q, weight))

func _set_bone_euler(bn: String, euler: Vector3, weight: float) -> void:
	_set_bone_quat(bn, Quaternion.from_euler(euler), weight)

func sit_on_sofa_instant() -> void:
	is_sitting = true
	global_position = _sofa_pos
	velocity = Vector3.ZERO
	yaw = _sofa_rot
	target_yaw = _sofa_rot
	if model_pivot:
		model_pivot.rotation.y = _sofa_rot
	_ai_state = "sit"
	_ai_timer = randf_range(7.0, 12.0)

func stand_up() -> void:
	if not is_sitting:
		return
	is_sitting = false
	global_position = _sofa_exit

func add_look_delta(dx: float, dy: float) -> void:
	var old_t := target_yaw
	target_yaw -= dx * 0.0046 * GameSettings.cam_sensitivity
	_turn_rate = clampf((target_yaw - old_t) * 18.0, -1.0, 1.0)
	_pitch = clampf(_pitch - dy * 0.0040 * GameSettings.cam_sensitivity, -0.52, 0.42)

func set_active(active: bool) -> void:
	is_active_player = active
	move_input = Vector2.ZERO
	if active:
		if camera:
			camera.current = true
	else:
		is_aiming = false
		is_sprinting = false
		_ai_timer = randf_range(4.0, 8.0)

func jump() -> void:
	if is_sitting:
		stand_up()
		return
	if is_on_floor():
		velocity.y = JUMP_VEL
		_jump_timer = 0.0

func _physics_process(delta: float) -> void:
	_anim_t += delta
	_turn_rate = lerpf(_turn_rate, 0.0, delta * 8.0)
	yaw = lerp_angle(yaw, target_yaw, delta * 12.0)

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
		_jump_timer += delta
	else:
		velocity.y = maxf(velocity.y, 0.0)
		_jump_timer = 0.0

	var move_dir := Vector3.ZERO
	var spd_target := 0.0
	var inp := Vector2.ZERO

	if is_active_player:
		inp = move_input
		if Input.is_action_pressed("ui_up"): inp.y += 1.0
		if Input.is_action_pressed("ui_down"): inp.y -= 1.0
		if Input.is_action_pressed("ui_left"): inp.x -= 1.0
		if Input.is_action_pressed("ui_right"): inp.x += 1.0
		if inp.length() > 1.0:
			inp = inp.normalized()

		if inp.length() > 0.14:
			if is_sitting:
				stand_up()
			var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
			var right := Vector3(cos(yaw), 0.0, -sin(yaw))
			move_dir = (fwd * inp.y + right * inp.x).normalized()
			spd_target = (RUN_SPEED if is_sprinting else WALK_SPEED) * inp.length()
	else:
		move_dir = _update_companion_ai(delta)
		spd_target = 1.65 if move_dir.length() > 0.1 else 0.0

	_last_inp = inp

	if is_sitting:
		velocity.x = 0.0
		velocity.z = 0.0
	else:
		velocity.x = lerpf(velocity.x, move_dir.x * spd_target, delta * 10.0)
		velocity.z = lerpf(velocity.z, move_dir.z * spd_target, delta * 10.0)
		move_and_slide()

	_cur_speed = Vector2(velocity.x, velocity.z).length()
	if _cur_speed > 0.18 and model_pivot:
		var ang := atan2(-velocity.x, -velocity.z)
		model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, ang, delta * 10.0)

	_animate_girl(delta)

	if is_active_player and cam_pivot:
		cam_pivot.rotation = Vector3(_pitch, yaw, 0.0)
		if spring_arm:
			var want_len := 1.95 if is_aiming else 2.65
			spring_arm.spring_length = lerpf(spring_arm.spring_length, want_len, delta * 8.0)

func _update_companion_ai(delta: float) -> Vector3:
	_ai_timer -= delta
	if _ai_state == "sit":
		global_position = _sofa_pos
		if model_pivot:
			model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, _sofa_rot, delta * 6.0)
		if _ai_timer <= 0.0:
			stand_up()
			_ai_state = "walk"
			_ai_target = _wander_points[randi() % _wander_points.size()]
			_ai_timer = randf_range(5.0, 9.0)
		return Vector3.ZERO
	elif _ai_state == "walk":
		var to_t := _ai_target - global_position
		to_t.y = 0.0
		if to_t.length() < 0.35 or _ai_timer <= 0.0:
			if randf() < 0.42:
				sit_on_sofa_instant()
			else:
				_ai_state = "idle"
				_ai_timer = randf_range(2.2, 4.8)
			return Vector3.ZERO
		return to_t.normalized()
	else:
		if _ai_timer <= 0.0:
			if randf() < 0.38:
				sit_on_sofa_instant()
			else:
				_ai_state = "walk"
				_ai_target = _wander_points[randi() % _wander_points.size()]
				_ai_timer = randf_range(5.0, 9.0)
		return Vector3.ZERO

func _apply_track(track: Dictionary, u: float, w: float) -> void:
	for bn in track.keys():
		_set_bone_quat(bn, FemaleAnimLibrary.sample_quat(track, bn, u), w)

func _animate_girl(delta: float) -> void:
	if model_pivot == null:
		return
	var w := clampf(delta * 14.0, 0.0, 1.0)

	# 1. Sitting on sofa watching TV (idle upper body + seated hips/knees)
	if is_sitting:
		model_pivot.position.y = lerpf(model_pivot.position.y, -0.34, delta * 10.0)
		model_pivot.rotation.x = lerpf(model_pivot.rotation.x, 0.0, delta * 8.0)
		if skel:
			var iu := fmod(_anim_t / maxf(0.1, FemaleAnimLibrary.IDLE_DURATION), 1.0)
			_apply_track(FemaleAnimLibrary.IDLE, iu, w * 0.5)
			_set_bone_euler("LeftUpLeg", Vector3(-1.42, 0.0, 0.0), w)
			_set_bone_euler("RightUpLeg", Vector3(-1.42, 0.0, 0.0), w)
			_set_bone_euler("LeftLeg", Vector3(1.38, 0.0, 0.0), w)
			_set_bone_euler("RightLeg", Vector3(1.38, 0.0, 0.0), w)
			_set_bone_euler("LeftArm", Vector3(-0.32, 0.0, -0.22), w)
			_set_bone_euler("RightArm", Vector3(-0.32, 0.0, 0.22), w)
		return

	# 2. Jumping (Female Locomotion Pack jump.fbx)
	if not is_on_floor():
		model_pivot.position.y = lerpf(model_pivot.position.y, 0.0, delta * 10.0)
		var ju := clampf(_jump_timer / maxf(0.1, FemaleAnimLibrary.JUMP_DURATION * 0.72), 0.0, 1.0)
		if skel:
			_apply_track(FemaleAnimLibrary.JUMP, ju, clampf(delta * 16.0, 0.0, 1.0))
		return

	# 3. Aiming (Female Peek And Aim.fbx)
	if is_aiming:
		model_pivot.position.y = lerpf(model_pivot.position.y, 0.0, delta * 10.0)
		var au := fmod(_anim_t / maxf(0.1, FemaleAnimLibrary.PEEK_AIM_DURATION), 1.0)
		if skel:
			_apply_track(FemaleAnimLibrary.PEEK_AIM, au, w)
		return

	# 4. Moving: Run / Tough Walk / Strafe L & R
	if _cur_speed > 0.25:
		var run_ratio := clampf((_cur_speed - WALK_SPEED) / maxf(0.1, RUN_SPEED - WALK_SPEED), 0.0, 1.0)
		var track: Dictionary = FemaleAnimLibrary.TOUGH_WALK
		var dur: float = FemaleAnimLibrary.TOUGH_WALK_DURATION
		var dy_arr: Array = FemaleAnimLibrary.TOUGH_WALK_HIPS_DY

		if run_ratio > 0.45:
			if absf(_last_inp.x) > absf(_last_inp.y) * 1.25:
				track = FemaleAnimLibrary.STRAFE_L if _last_inp.x < 0.0 else FemaleAnimLibrary.STRAFE_R
				dur = FemaleAnimLibrary.STRAFE_L_DURATION
				dy_arr = FemaleAnimLibrary.STRAFE_L_HIPS_DY
			else:
				track = FemaleAnimLibrary.RUN
				dur = FemaleAnimLibrary.RUN_DURATION
				dy_arr = FemaleAnimLibrary.RUN_HIPS_DY
		elif absf(_last_inp.x) > absf(_last_inp.y) * 1.25:
			track = FemaleAnimLibrary.STRAFE_WALK_L if _last_inp.x < 0.0 else FemaleAnimLibrary.STRAFE_WALK_R
			dur = FemaleAnimLibrary.STRAFE_WALK_L_DURATION
			dy_arr = FemaleAnimLibrary.STRAFE_WALK_L_HIPS_DY

		_clip_u = fmod(_clip_u + delta / maxf(0.15, dur), 1.0)
		var dy := FemaleAnimLibrary.sample_float(dy_arr, _clip_u) * 0.5
		model_pivot.position.y = lerpf(model_pivot.position.y, dy, delta * 12.0)
		if skel:
			_apply_track(track, _clip_u, w)
		return

	# 5. Turning in place (left turn / right turn)
	if absf(_turn_rate) > 0.28 and skel:
		var t_track: Dictionary = FemaleAnimLibrary.TURN_L if _turn_rate > 0.0 else FemaleAnimLibrary.TURN_R
		var tu := fmod(_anim_t / maxf(0.1, FemaleAnimLibrary.TURN_L_DURATION), 1.0)
		_apply_track(t_track, tu, w)
		return

	# 6. Idle (Female Locomotion Pack idle.fbx)
	model_pivot.position.y = lerpf(model_pivot.position.y, 0.0, delta * 10.0)
	if skel:
		var iu := fmod(_anim_t / maxf(0.1, FemaleAnimLibrary.IDLE_DURATION), 1.0)
		_apply_track(FemaleAnimLibrary.IDLE, iu, w)
