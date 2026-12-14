extends CharacterBody3D
class_name PlayerController

const WALK_SPEED := 3.5
const SPRINT_SPEED := 5.8
const CROUCH_SPEED := 1.85
const GRAVITY := 18.0

@export var is_indoor: bool = false
@export var start_in_underwear: bool = false

@onready var model_pivot: Node3D = $ModelPivot
@onready var cam_pivot: Node3D = $CamPivot
@onready var spring_arm: SpringArm3D = $CamPivot/SpringArm3D
@onready var camera: Camera3D = $CamPivot/SpringArm3D/Camera3D
@onready var flashlight: SpotLight3D = $ModelPivot/FlashlightSpot
@onready var muzzle_light: OmniLight3D = $ModelPivot/MuzzleLight

var skel: Skeleton3D = null
var bone_idx: Dictionary = {}
var _base_pose_pos: Dictionary = {}

var glock_node: Node3D = null
var glock_slide: Node3D = null
var glock_mag: Node3D = null
var glock_slide_base := Vector3.ZERO
var glock_mag_base := Vector3.ZERO
var left_mag: MeshInstance3D = null
var flash_body: MeshInstance3D = null

var shell_pool: Array[MeshInstance3D] = []
var shell_vel: Array[Vector3] = []
var shell_life: Array[float] = []
var shell_bounces: Array[int] = []

var move_input := Vector2.ZERO
var yaw := 0.0
var pitch := -0.10
var is_aiming := false
var is_sprinting := false
var is_crouching := false
var light_on := false
var reloading := false
var reload_timer := 0.0
var recoil_anim := 0.0
var aim_anim := 0.0
var walk_phase := 0.0
var step_timer := 0.0
var muzzle_timer := 0.0
var in_car := false
var car_ref: Node3D = null
var wake_timer := 0.0
var dress_timer := 0.0
var pickup_timer := 0.0

var _mag_out_done := false
var _mag_in_done := false
var _slide_done := false

func _ready() -> void:
	collision_layer = 2
	if spring_arm:
		spring_arm.collision_mask = 1
		spring_arm.add_excluded_object(get_rid())
	_load_police_rig()
	_setup_shell_pool()
	flashlight.visible = false
	if start_in_underwear:
		wake_timer = 1.6

func _bind_meshes_to_skeleton(root: Node, sk: Skeleton3D) -> void:
	for c in root.get_children():
		if c is MeshInstance3D:
			c.skeleton = c.get_path_to(sk)
		_bind_meshes_to_skeleton(c, sk)

func rebuild_uniform_rig() -> void:
	if model_pivot:
		model_pivot.visible = true

func _load_police_rig() -> void:
	for c in model_pivot.get_children():
		if c != flashlight and c != muzzle_light:
			c.queue_free()

	var p_scene: PackedScene = load("res://assets/models/police.glb")
	if p_scene:
		var m := p_scene.instantiate()
		model_pivot.add_child(m)
		skel = m.find_child("Skeleton3D", true, false)

	if skel:
		_bind_meshes_to_skeleton(model_pivot, skel)
		var bnames := [
			"Hips", "Spine", "Chest", "Neck", "Head",
			"LeftShoulder", "LeftUpperArm", "LeftForearm", "LeftHand",
			"RightShoulder", "RightUpperArm", "RightForearm", "RightHand",
			"LeftUpperLeg", "LeftLowerLeg", "LeftFoot",
			"RightUpperLeg", "RightLowerLeg", "RightFoot"
		]
		for bn in bnames:
			var idx := skel.find_bone(bn)
			bone_idx[bn] = idx
			if idx != -1:
				_base_pose_pos[bn] = skel.get_bone_pose_position(idx)

		# Right Hand BoneAttachment3D -> Glock-17
		var rh_attach := BoneAttachment3D.new()
		rh_attach.bone_name = "RightHand"
		skel.add_child(rh_attach)

		var g_scene: PackedScene = load("res://assets/models/glock_17.glb")
		if g_scene:
			glock_node = g_scene.instantiate()
			glock_node.scale = Vector3.ONE * 0.022
			glock_node.position = Vector3(0.0, -0.04, -0.05)
			glock_node.rotation_degrees = Vector3(-90, 180, 0)
			rh_attach.add_child(glock_node)
			glock_slide = glock_node.find_child("Slide", true, false)
			glock_mag = glock_node.find_child("Magazine", true, false)
			if glock_slide:
				glock_slide_base = glock_slide.position
			if glock_mag:
				glock_mag_base = glock_mag.position

		# Left Hand BoneAttachment3D -> Tactical Flashlight + Spare Mag
		var lh_attach := BoneAttachment3D.new()
		lh_attach.bone_name = "LeftHand"
		skel.add_child(lh_attach)

		flash_body = MeshInstance3D.new()
		var fbm := BoxMesh.new()
		fbm.size = Vector3(0.035, 0.035, 0.18)
		var fmat := StandardMaterial3D.new()
		fmat.albedo_color = Color(0.12, 0.13, 0.15)
		fmat.metallic = 0.75
		fmat.roughness = 0.3
		flash_body.mesh = fbm
		flash_body.material_override = fmat
		flash_body.position = Vector3(0.0, -0.04, -0.06)
		lh_attach.add_child(flash_body)

		left_mag = MeshInstance3D.new()
		var mbm := BoxMesh.new()
		mbm.size = Vector3(0.024, 0.10, 0.036)
		left_mag.mesh = mbm
		left_mag.material_override = fmat
		left_mag.position = Vector3(0.0, -0.04, -0.03)
		left_mag.visible = false
		lh_attach.add_child(left_mag)

func _setup_shell_pool() -> void:
	var smesh := CylinderMesh.new()
	smesh.top_radius = 0.0055
	smesh.bottom_radius = 0.0055
	smesh.height = 0.022
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.85, 0.68, 0.25)
	smat.metallic = 0.9
	smat.roughness = 0.22
	for i in 12:
		var mi := MeshInstance3D.new()
		mi.mesh = smesh
		mi.material_override = smat
		mi.visible = false
		get_tree().current_scene.call_deferred("add_child", mi)
		shell_pool.append(mi)
		shell_vel.append(Vector3.ZERO)
		shell_life.append(0.0)
		shell_bounces.append(0)

func _eject_shell() -> void:
	for i in shell_pool.size():
		if shell_life[i] <= 0.0:
			var mi := shell_pool[i]
			if not mi.is_inside_tree():
				return
			mi.global_position = model_pivot.global_position + Vector3(0, 1.38, 0) + model_pivot.global_transform.basis.x * 0.22
			mi.visible = true
			shell_vel[i] = model_pivot.global_transform.basis.x * randf_range(1.6, 2.4) + Vector3.UP * randf_range(1.5, 2.2) + model_pivot.global_transform.basis.z * randf_range(-0.3, 0.5)
			shell_life[i] = 2.4
			shell_bounces[i] = 0
			break

func add_look_delta(dx: float, dy: float) -> void:
	var sens := 0.0042 * GameManager.cam_sensitivity
	yaw -= dx * sens
	pitch = clamp(pitch - dy * sens, -0.58, 0.58)

func fire_glock() -> void:
	if in_car or GameManager.is_paused or not GameManager.has_gear or reloading:
		return
	if GameManager.ammo <= 0:
		GameManager.play_sfx("glock_empty.wav", -2.0)
		start_reload()
		return
	GameManager.ammo -= 1
	recoil_anim = 1.0
	muzzle_timer = 0.055
	muzzle_light.light_energy = 5.5
	GameManager.play_sfx("glock_shot.wav", -1.5, randf_range(0.96, 1.05))
	_eject_shell()

	var space := get_world_3d().direct_space_state
	var origin := camera.global_position
	var dir := -camera.global_transform.basis.z
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 65.0)
	q.exclude = [self]
	var hit := space.intersect_ray(q)
	if hit and hit.collider and hit.collider.name == "Stranger":
		if hit.collider.has_method("on_shot"):
			hit.collider.on_shot()

func start_reload() -> void:
	if in_car or reloading or GameManager.ammo >= GameManager.max_ammo or not GameManager.has_gear:
		return
	reloading = true
	reload_timer = 1.65
	_mag_out_done = false
	_mag_in_done = false
	_slide_done = false

func _physics_process(delta: float) -> void:
	if GameManager.is_paused:
		return

	if muzzle_timer > 0.0:
		muzzle_timer -= delta
		if muzzle_timer <= 0.0:
			muzzle_light.light_energy = 0.0

	for i in shell_pool.size():
		if shell_life[i] > 0.0:
			shell_life[i] -= delta
			shell_vel[i].y -= 13.0 * delta
			var mi := shell_pool[i]
			mi.global_position += shell_vel[i] * delta
			mi.rotate_x(12.0 * delta)
			mi.rotate_z(8.0 * delta)
			if mi.global_position.y < global_position.y + 0.02 and shell_vel[i].y < 0.0:
				mi.global_position.y = global_position.y + 0.02
				shell_vel[i].y = -shell_vel[i].y * 0.42
				shell_vel[i].x *= 0.65
				shell_vel[i].z *= 0.65
				if shell_bounces[i] < 2:
					shell_bounces[i] += 1
					GameManager.play_sfx("shell_clink.wav", -12.0, randf_range(0.95, 1.12))
			if shell_life[i] <= 0.0:
				mi.visible = false

	if in_car:
		if car_ref and is_instance_valid(car_ref):
			# Seat player in driver's seat of Dodge Charger
			var seat_pos: Vector3 = car_ref.global_position + car_ref.global_transform.basis.x * -0.36 + Vector3(0, 0.25, 0) - car_ref.global_transform.basis.z * 0.05
			global_position = seat_pos
			model_pivot.global_rotation = Vector3(0, car_ref.global_rotation.y, 0)
			if glock_node:
				glock_node.visible = false
		_update_camera(delta)
		_animate_skeleton(delta, false)
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	var input_vec := move_input
	if input_vec.length() < 0.12:
		input_vec = Vector2(
			Input.get_action_strength("ui_right") - Input.get_action_strength("ui_left"),
			Input.get_action_strength("ui_down") - Input.get_action_strength("ui_up")
		)

	var cam_basis := Basis(Vector3.UP, yaw)
	var move_dir := (cam_basis * Vector3(input_vec.x, 0.0, input_vec.y))
	move_dir.y = 0.0
	var moving := move_dir.length() > 0.1
	if moving:
		move_dir = move_dir.normalized()
		var spd := WALK_SPEED
		if is_crouching:
			spd = CROUCH_SPEED
		elif is_sprinting and not is_aiming:
			spd = SPRINT_SPEED
		velocity.x = move_dir.x * spd
		velocity.z = move_dir.z * spd

		if is_aiming:
			model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, yaw, delta * 14.0)
		else:
			var target_ang := atan2(-move_dir.x, -move_dir.z)
			model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, target_ang, delta * 11.0)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)
		if is_aiming:
			model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, yaw, delta * 14.0)

	move_and_slide()
	_update_camera(delta)
	_animate_skeleton(delta, moving)

func _update_camera(delta: float) -> void:
	if in_car:
		cam_pivot.rotation = Vector3(pitch, yaw, 0.0)
		cam_pivot.position.y = lerp(cam_pivot.position.y, 1.45, delta * 8.0)
		spring_arm.spring_length = lerp(spring_arm.spring_length, 4.6, delta * 6.0)
		camera.position.x = lerp(camera.position.x, 0.0, delta * 8.0)
		camera.fov = lerp(camera.fov, 64.0, delta * 8.0)
		return

	cam_pivot.rotation = Vector3(pitch, yaw, 0.0)
	var target_h := 1.10 if is_crouching else 1.48
	cam_pivot.position.y = lerp(cam_pivot.position.y, target_h, delta * 10.0)

	aim_anim = lerp(aim_anim, 1.0 if is_aiming else 0.0, delta * 12.0)
	spring_arm.spring_length = lerp(2.25, 1.15, aim_anim)
	camera.position.x = lerp(0.45, 0.56, aim_anim)
	camera.fov = lerp(60.0, 48.0, aim_anim)

func _set_bone_rot(bname: String, euler: Vector3, weight: float = 1.0) -> void:
	var idx: int = bone_idx.get(bname, -1)
	if idx == -1 or skel == null:
		return
	var target_q := Quaternion.from_euler(euler)
	if weight >= 0.99:
		skel.set_bone_pose_rotation(idx, target_q)
	else:
		var cur := skel.get_bone_pose_rotation(idx)
		skel.set_bone_pose_rotation(idx, cur.slerp(target_q, weight))

func _animate_skeleton(delta: float, moving: bool) -> void:
	if skel == null:
		return

	if glock_node:
		glock_node.visible = GameManager.has_gear and not in_car
	if flash_body:
		flash_body.visible = GameManager.has_gear and not in_car

	if in_car:
		var hips_i: int = bone_idx.get("Hips", -1)
		if hips_i != -1:
			var bp: Vector3 = _base_pose_pos.get("Hips", Vector3(0, 0.88, 0))
			skel.set_bone_pose_position(hips_i, bp + Vector3(0, -0.28, 0))
		_set_bone_rot("Spine", Vector3(0.08, 0, 0))
		_set_bone_rot("Chest", Vector3(0.05, 0, 0))
		_set_bone_rot("Head", Vector3(0.0, 0, 0))
		_set_bone_rot("LeftUpperLeg", Vector3(-1.35, 0.08, 0))
		_set_bone_rot("LeftLowerLeg", Vector3(1.25, 0, 0))
		_set_bone_rot("RightUpperLeg", Vector3(-1.35, -0.08, 0))
		_set_bone_rot("RightLowerLeg", Vector3(1.25, 0, 0))
		var st: float = car_ref.steer if (car_ref and "steer" in car_ref) else 0.0
		_set_bone_rot("LeftUpperArm", Vector3(-0.95, 0.15, 0.12 - st * 0.25))
		_set_bone_rot("LeftForearm", Vector3(-0.55, 0, 0))
		_set_bone_rot("RightUpperArm", Vector3(-0.95, -0.15, -0.12 - st * 0.25))
		_set_bone_rot("RightForearm", Vector3(-0.55, 0, 0))
		return

	if wake_timer > 0.0:
		wake_timer = max(0.0, wake_timer - delta)
	if dress_timer > 0.0:
		dress_timer = max(0.0, dress_timer - delta)
	if pickup_timer > 0.0:
		pickup_timer = max(0.0, pickup_timer - delta)
	if recoil_anim > 0.0:
		recoil_anim = max(0.0, recoil_anim - delta * 6.5)

	if reloading:
		reload_timer -= delta
		if reload_timer < 1.35 and not _mag_out_done:
			_mag_out_done = true
			GameManager.play_sfx("mag_out.wav", -3.0)
			if left_mag: left_mag.visible = true
			if glock_mag: glock_mag.visible = false
		if reload_timer < 0.72 and not _mag_in_done:
			_mag_in_done = true
			GameManager.play_sfx("mag_in.wav", -3.0)
			if left_mag: left_mag.visible = false
			if glock_mag: glock_mag.visible = true
		if reload_timer < 0.28 and not _slide_done:
			_slide_done = true
			GameManager.play_sfx("slide_rack.wav", -2.5)
		if reload_timer <= 0.0:
			reloading = false
			GameManager.ammo = GameManager.max_ammo

	if glock_slide:
		var slide_back := 0.0
		if recoil_anim > 0.25:
			slide_back = (recoil_anim - 0.25) * 0.8
		elif reloading and reload_timer < 0.35 and reload_timer > 0.12:
			slide_back = 0.65
		glock_slide.position = glock_slide_base + Vector3(0, 0, slide_back * 0.25)

	var t := Time.get_ticks_msec() * 0.001
	var freq := 10.5 if is_sprinting else (6.5 if is_crouching else 8.2)
	var amp := 0.58 if is_sprinting else (0.36 if is_crouching else 0.48)

	if moving:
		walk_phase += delta * freq
		step_timer -= delta
		if step_timer <= 0.0:
			step_timer = 0.34 if is_sprinting else 0.48
			GameManager.play_sfx("step_wood.wav" if is_indoor else "step_out.wav", -10.0, randf_range(0.92, 1.08))
	else:
		walk_phase = lerp(walk_phase, round(walk_phase / PI) * PI, delta * 8.0)

	var sw := sin(walk_phase) * amp if moving else 0.0
	var bob := abs(sin(walk_phase)) * (0.045 if is_sprinting else 0.025) if moving else sin(t * 2.0) * 0.008

	var hips_idx: int = bone_idx.get("Hips", -1)
	if hips_idx != -1:
		var base_h: Vector3 = _base_pose_pos.get("Hips", Vector3(0, 0.88, 0))
		var crouch_drop := -0.26 if is_crouching else 0.0
		skel.set_bone_pose_position(hips_idx, base_h + Vector3(0, crouch_drop + bob, 0))

	_set_bone_rot("Hips", Vector3(0, sw * 0.12 if moving else 0.0, 0))
	_set_bone_rot("Spine", Vector3((0.26 if is_crouching else (0.12 if is_sprinting else 0.04)) + recoil_anim * 0.08, -sw * 0.08 if moving else 0.0, 0))
	_set_bone_rot("Chest", Vector3(0.03 * sin(t * 2.1), -sw * 0.08 if moving else 0.0, 0))
	_set_bone_rot("Head", Vector3(pitch * 0.35, 0, 0))

	# Legs
	var crouch_hip := -0.68 if is_crouching else 0.0
	var crouch_knee := 0.95 if is_crouching else 0.0
	_set_bone_rot("LeftUpperLeg", Vector3(crouch_hip + sw, 0, 0))
	_set_bone_rot("RightUpperLeg", Vector3(crouch_hip - sw, 0, 0))
	_set_bone_rot("LeftLowerLeg", Vector3(crouch_knee + max(0.0, -sw) * 0.95, 0, 0))
	_set_bone_rot("RightLowerLeg", Vector3(crouch_knee + max(0.0, sw) * 0.95, 0, 0))

	# Arms: RE2R Harries stance when aiming/light, or natural swing when walking
	if reloading:
		var p := 1.0 - (reload_timer / 1.65)
		_set_bone_rot("RightUpperArm", Vector3(-1.15, -0.15, -0.1))
		_set_bone_rot("RightForearm", Vector3(-0.65, 0, 0))
		if p < 0.45:
			_set_bone_rot("LeftUpperArm", Vector3(-0.35, 0.25, 0.1))
			_set_bone_rot("LeftForearm", Vector3(-0.55, 0, 0))
		elif p < 0.78:
			_set_bone_rot("LeftUpperArm", Vector3(-1.12, 0.32, 0.08))
			_set_bone_rot("LeftForearm", Vector3(-0.72, 0, 0))
		else:
			_set_bone_rot("LeftUpperArm", Vector3(-1.25, 0.25, 0.05))
			_set_bone_rot("LeftForearm", Vector3(-0.85, 0, 0))
	elif is_aiming and GameManager.has_gear:
		_set_bone_rot("RightUpperArm", Vector3(-1.38 + pitch * 0.65 + recoil_anim * 0.22, -0.06, -0.05))
		_set_bone_rot("RightForearm", Vector3(-0.18, 0, 0))
		_set_bone_rot("LeftUpperArm", Vector3(-1.26 + pitch * 0.65, 0.36, 0.14))
		_set_bone_rot("LeftForearm", Vector3(-0.42, 0, 0))
	elif light_on and GameManager.has_gear:
		_set_bone_rot("LeftUpperArm", Vector3(-1.15 + pitch * 0.4, 0.18, 0.08))
		_set_bone_rot("LeftForearm", Vector3(-0.35, 0, 0))
		_set_bone_rot("RightUpperArm", Vector3(-0.22 - sw * 0.45, 0, -0.08))
		_set_bone_rot("RightForearm", Vector3(-0.35, 0, 0))
	else:
		_set_bone_rot("LeftUpperArm", Vector3(sw * 0.65, 0, 0.08))
		_set_bone_rot("LeftForearm", Vector3(-0.22, 0, 0))
		_set_bone_rot("RightUpperArm", Vector3(-sw * 0.65, 0, -0.08))
		_set_bone_rot("RightForearm", Vector3(-0.22, 0, 0))

	if flashlight.visible:
		flashlight.rotation.x = pitch * 0.7
