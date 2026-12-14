extends CharacterBody3D
class_name PlayerController

const WALK_SPEED := 3.6
const SPRINT_SPEED := 6.0
const CROUCH_SPEED := 1.9
const GRAVITY := 18.0

@export var is_indoor: bool = false
@export var start_in_underwear: bool = false

@onready var model_pivot: Node3D = $ModelPivot
@onready var cam_pivot: Node3D = $CamPivot
@onready var spring_arm: SpringArm3D = $CamPivot/SpringArm3D
@onready var camera: Camera3D = $CamPivot/SpringArm3D/Camera3D
@onready var flashlight: SpotLight3D = $ModelPivot/FlashlightSpot
@onready var muzzle_light: OmniLight3D = $ModelPivot/MuzzleLight

# Articulated 3D Skeleton Joints (100% native Godot nodes for guaranteed rendering & smooth 60 FPS)
var hips: Node3D
var spine: Node3D
var chest: Node3D
var head: Node3D
var left_upper_arm: Node3D
var left_forearm: Node3D
var left_hand: Node3D
var right_upper_arm: Node3D
var right_forearm: Node3D
var right_hand: Node3D
var left_thigh: Node3D
var left_shin: Node3D
var left_foot: Node3D
var right_thigh: Node3D
var right_shin: Node3D
var right_foot: Node3D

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
	_build_police_character()
	_setup_shell_pool()
	flashlight.visible = false
	if start_in_underwear:
		wake_timer = 1.6

func rebuild_uniform_rig() -> void:
	_build_police_character()

func _mat(col: Color, metal: float = 0.08, rough: float = 0.72) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metal
	m.roughness = rough
	return m

func _cap(r: float, h: float, col: Color, metal: float = 0.08, rough: float = 0.72) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = r
	cm.height = h
	cm.radial_segments = 12
	cm.rings = 4
	mi.mesh = cm
	mi.material_override = _mat(col, metal, rough)
	return mi

func _cyl(rt: float, rb: float, h: float, col: Color, metal: float = 0.1, rough: float = 0.65) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = rt
	cm.bottom_radius = rb
	cm.height = h
	cm.radial_segments = 14
	mi.mesh = cm
	mi.material_override = _mat(col, metal, rough)
	return mi

func _sph(r: float, col: Color, sx: float = 1.0, sy: float = 1.0, sz: float = 1.0, metal: float = 0.05, rough: float = 0.6) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 14
	sm.rings = 8
	mi.mesh = sm
	mi.scale = Vector3(sx, sy, sz)
	mi.material_override = _mat(col, metal, rough)
	return mi

func _box(sz: Vector3, col: Color, metal: float = 0.15, rough: float = 0.5) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = _mat(col, metal, rough)
	return mi

func _build_police_character() -> void:
	for c in model_pivot.get_children():
		if c != flashlight and c != muzzle_light:
			c.queue_free()

	var navy := Color(0.08, 0.12, 0.21)
	var vest_col := Color(0.06, 0.07, 0.09)
	var pants_col := Color(0.07, 0.09, 0.15)
	var skin_col := Color(0.84, 0.66, 0.54)
	var glove_col := Color(0.09, 0.09, 0.11)
	var boot_col := Color(0.05, 0.05, 0.06)
	var gold_col := Color(0.88, 0.72, 0.22)
	var leather_col := Color(0.07, 0.06, 0.05)

	# HIPS
	hips = Node3D.new()
	hips.position = Vector3(0, 0.92, 0)
	model_pivot.add_child(hips)

	var pelvis := _cyl(0.145, 0.135, 0.18, pants_col)
	pelvis.scale = Vector3(1.12, 1.0, 0.78)
	hips.add_child(pelvis)

	# Duty Belt + Buckle + Pouches
	var belt := _cyl(0.155, 0.155, 0.055, leather_col, 0.25, 0.38)
	belt.scale = Vector3(1.14, 1.0, 0.82)
	belt.position = Vector3(0, 0.06, 0)
	hips.add_child(belt)

	var buckle := _box(Vector3(0.055, 0.048, 0.02), gold_col, 0.85, 0.22)
	buckle.position = Vector3(0, 0.06, -0.13)
	hips.add_child(buckle)

	var radio_pouch := _box(Vector3(0.05, 0.10, 0.05), vest_col, 0.2, 0.6)
	radio_pouch.position = Vector3(-0.17, 0.04, 0.01)
	hips.add_child(radio_pouch)

	# SPINE & CHEST
	spine = Node3D.new()
	spine.position = Vector3(0, 0.09, 0)
	hips.add_child(spine)

	var abdomen := _cyl(0.15, 0.14, 0.22, navy)
	abdomen.scale = Vector3(1.08, 1.0, 0.76)
	abdomen.position = Vector3(0, 0.11, 0)
	spine.add_child(abdomen)

	chest = Node3D.new()
	chest.position = Vector3(0, 0.22, 0)
	spine.add_child(chest)

	var torso := _cyl(0.175, 0.15, 0.28, navy)
	torso.scale = Vector3(1.16, 1.0, 0.78)
	torso.position = Vector3(0, 0.14, 0)
	chest.add_child(torso)

	# Tactical Police Vest
	var vest := _cyl(0.185, 0.165, 0.30, vest_col, 0.12, 0.65)
	vest.scale = Vector3(1.12, 1.0, 0.84)
	vest.position = Vector3(0, 0.10, 0)
	chest.add_child(vest)

	var badge := _cyl(0.032, 0.032, 0.012, gold_col, 0.9, 0.2)
	badge.rotation_degrees.x = 90
	badge.position = Vector3(-0.085, 0.18, -0.155)
	chest.add_child(badge)

	var patch_back := _box(Vector3(0.18, 0.065, 0.015), Color(0.88, 0.88, 0.92), 0.1, 0.8)
	patch_back.position = Vector3(0, 0.18, 0.145)
	chest.add_child(patch_back)

	# Shoulders
	var sh_l := _sph(0.068, navy)
	sh_l.position = Vector3(-0.20, 0.24, 0)
	chest.add_child(sh_l)
	var sh_r := _sph(0.068, navy)
	sh_r.position = Vector3(0.20, 0.24, 0)
	chest.add_child(sh_r)

	# NECK & HEAD
	head = Node3D.new()
	head.position = Vector3(0, 0.30, 0)
	chest.add_child(head)

	var neck := _cyl(0.055, 0.062, 0.10, skin_col, 0.02, 0.75)
	neck.position = Vector3(0, 0.04, 0)
	head.add_child(neck)

	var skull := _sph(0.105, skin_col, 0.92, 1.12, 1.0, 0.02, 0.72)
	skull.position = Vector3(0, 0.16, -0.01)
	head.add_child(skull)

	# Tactical Sunglasses
	var glasses := _box(Vector3(0.14, 0.035, 0.05), Color(0.04, 0.04, 0.06), 0.7, 0.15)
	glasses.position = Vector3(0, 0.175, -0.095)
	head.add_child(glasses)

	# Police Peaked Cap
	var cap_crown := _cyl(0.115, 0.105, 0.085, navy, 0.1, 0.65)
	cap_crown.scale = Vector3(0.96, 1.0, 1.08)
	cap_crown.position = Vector3(0, 0.255, 0.0)
	head.add_child(cap_crown)

	var cap_visor := _cyl(0.11, 0.11, 0.015, Color(0.04, 0.04, 0.05), 0.3, 0.3)
	cap_visor.scale = Vector3(0.95, 1.0, 0.85)
	cap_visor.position = Vector3(0, 0.218, -0.085)
	cap_visor.rotation_degrees.x = 12
	head.add_child(cap_visor)

	var cap_badge := _cyl(0.02, 0.02, 0.01, gold_col, 0.9, 0.2)
	cap_badge.rotation_degrees.x = 90
	cap_badge.position = Vector3(0, 0.26, -0.118)
	head.add_child(cap_badge)

	# LEFT ARM
	left_upper_arm = Node3D.new()
	left_upper_arm.position = Vector3(-0.22, 0.23, 0)
	chest.add_child(left_upper_arm)
	var lua_mesh := _cap(0.052, 0.28, navy)
	lua_mesh.position = Vector3(0, -0.13, 0)
	left_upper_arm.add_child(lua_mesh)

	left_forearm = Node3D.new()
	left_forearm.position = Vector3(0, -0.26, 0)
	left_upper_arm.add_child(left_forearm)
	var lfa_mesh := _cap(0.044, 0.25, skin_col, 0.02, 0.72)
	lfa_mesh.position = Vector3(0, -0.12, 0)
	left_forearm.add_child(lfa_mesh)

	left_hand = Node3D.new()
	left_hand.position = Vector3(0, -0.25, 0)
	left_forearm.add_child(left_hand)
	var l_glove := _sph(0.042, glove_col, 0.9, 1.25, 0.85, 0.1, 0.6)
	l_glove.position = Vector3(0, -0.03, 0)
	left_hand.add_child(l_glove)

	flash_body = _cyl(0.018, 0.016, 0.18, Color(0.12, 0.13, 0.15), 0.8, 0.25)
	flash_body.rotation_degrees.x = 90
	flash_body.position = Vector3(0, -0.04, -0.06)
	left_hand.add_child(flash_body)

	left_mag = _box(Vector3(0.024, 0.10, 0.036), Color(0.12, 0.13, 0.15), 0.7, 0.3)
	left_mag.position = Vector3(0, -0.04, -0.03)
	left_mag.visible = false
	left_hand.add_child(left_mag)

	# RIGHT ARM
	right_upper_arm = Node3D.new()
	right_upper_arm.position = Vector3(0.22, 0.23, 0)
	chest.add_child(right_upper_arm)
	var rua_mesh := _cap(0.052, 0.28, navy)
	rua_mesh.position = Vector3(0, -0.13, 0)
	right_upper_arm.add_child(rua_mesh)

	right_forearm = Node3D.new()
	right_forearm.position = Vector3(0, -0.26, 0)
	right_upper_arm.add_child(right_forearm)
	var rfa_mesh := _cap(0.044, 0.25, skin_col, 0.02, 0.72)
	rfa_mesh.position = Vector3(0, -0.12, 0)
	right_forearm.add_child(rfa_mesh)

	right_hand = Node3D.new()
	right_hand.position = Vector3(0, -0.25, 0)
	right_forearm.add_child(right_hand)
	var r_glove := _sph(0.042, glove_col, 0.9, 1.25, 0.85, 0.1, 0.6)
	r_glove.position = Vector3(0, -0.03, 0)
	right_hand.add_child(r_glove)

	var g_scene: PackedScene = load("res://assets/models/glock_17.glb")
	if g_scene:
		glock_node = g_scene.instantiate()
		glock_node.scale = Vector3.ONE * 0.022
		glock_node.position = Vector3(0.0, -0.04, -0.06)
		glock_node.rotation_degrees = Vector3(-90, 180, 0)
		right_hand.add_child(glock_node)
		glock_slide = glock_node.find_child("Slide", true, false)
		glock_mag = glock_node.find_child("Magazine", true, false)
		if glock_slide: glock_slide_base = glock_slide.position
		if glock_mag: glock_mag_base = glock_mag.position

	# LEFT LEG
	left_thigh = Node3D.new()
	left_thigh.position = Vector3(-0.10, -0.05, 0)
	hips.add_child(left_thigh)
	var lt_mesh := _cap(0.072, 0.44, pants_col)
	lt_mesh.position = Vector3(0, -0.21, 0)
	left_thigh.add_child(lt_mesh)

	left_shin = Node3D.new()
	left_shin.position = Vector3(0, -0.43, 0)
	left_thigh.add_child(left_shin)
	var l_knee := _sph(0.06, vest_col, 1.0, 1.0, 1.1)
	l_knee.position = Vector3(0, 0, -0.02)
	left_shin.add_child(l_knee)
	var ls_mesh := _cap(0.058, 0.42, pants_col)
	ls_mesh.position = Vector3(0, -0.20, 0)
	left_shin.add_child(ls_mesh)

	left_foot = Node3D.new()
	left_foot.position = Vector3(0, -0.42, 0)
	left_shin.add_child(left_foot)
	var l_boot := _cap(0.056, 0.22, boot_col, 0.2, 0.4)
	l_boot.rotation_degrees.x = 90
	l_boot.position = Vector3(0, -0.02, -0.05)
	left_foot.add_child(l_boot)

	# RIGHT LEG
	right_thigh = Node3D.new()
	right_thigh.position = Vector3(0.10, -0.05, 0)
	hips.add_child(right_thigh)
	var rt_mesh := _cap(0.072, 0.44, pants_col)
	rt_mesh.position = Vector3(0, -0.21, 0)
	right_thigh.add_child(rt_mesh)
	var holster := _box(Vector3(0.05, 0.14, 0.08), leather_col, 0.2, 0.4)
	holster.position = Vector3(0.075, -0.14, 0)
	right_thigh.add_child(holster)

	right_shin = Node3D.new()
	right_shin.position = Vector3(0, -0.43, 0)
	right_thigh.add_child(right_shin)
	var r_knee := _sph(0.06, vest_col, 1.0, 1.0, 1.1)
	r_knee.position = Vector3(0, 0, -0.02)
	right_shin.add_child(r_knee)
	var rs_mesh := _cap(0.058, 0.42, pants_col)
	rs_mesh.position = Vector3(0, -0.20, 0)
	right_shin.add_child(rs_mesh)

	right_foot = Node3D.new()
	right_foot.position = Vector3(0, -0.42, 0)
	right_shin.add_child(right_foot)
	var r_boot := _cap(0.056, 0.22, boot_col, 0.2, 0.4)
	r_boot.rotation_degrees.x = 90
	r_boot.position = Vector3(0, -0.02, -0.05)
	right_foot.add_child(r_boot)

func _setup_shell_pool() -> void:
	var smesh := CylinderMesh.new()
	smesh.top_radius = 0.0055
	smesh.bottom_radius = 0.0055
	smesh.height = 0.022
	var smat := _mat(Color(0.85, 0.68, 0.25), 0.9, 0.22)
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
	var sens := 0.0045 * GameManager.cam_sensitivity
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
			var seat_pos: Vector3 = car_ref.global_position + car_ref.global_transform.basis.x * -0.36 + Vector3(0, 0.25, 0) - car_ref.global_transform.basis.z * 0.05
			global_position = seat_pos
			model_pivot.global_rotation = Vector3(0, car_ref.global_rotation.y, 0)
		_update_camera(delta)
		_animate_character(delta, false)
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	var input_vec := move_input
	if input_vec.length() < 0.10:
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
	_animate_character(delta, moving)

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

func _animate_character(delta: float, moving: bool) -> void:
	if hips == null:
		return

	if glock_node:
		glock_node.visible = GameManager.has_gear and not in_car
	if flash_body:
		flash_body.visible = GameManager.has_gear and not in_car

	if in_car:
		hips.position.y = lerp(hips.position.y, 0.55, delta * 12.0)
		spine.rotation = Vector3(0.08, 0, 0)
		chest.rotation = Vector3(0.04, 0, 0)
		head.rotation = Vector3(0, 0, 0)
		left_thigh.rotation = Vector3(1.32, 0.08, 0)
		left_shin.rotation = Vector3(-1.25, 0, 0)
		right_thigh.rotation = Vector3(1.32, -0.08, 0)
		right_shin.rotation = Vector3(-1.25, 0, 0)
		var st: float = car_ref.steer if (car_ref and "steer" in car_ref) else 0.0
		left_upper_arm.rotation = Vector3(0.95, 0.15, 0.10 - st * 0.25)
		left_forearm.rotation = Vector3(0.55, 0, 0)
		right_upper_arm.rotation = Vector3(0.95, -0.15, -0.10 - st * 0.25)
		right_forearm.rotation = Vector3(0.55, 0, 0)
		return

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
	var amp := 0.62 if is_sprinting else (0.38 if is_crouching else 0.48)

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

	var target_hip_y := (0.64 if is_crouching else 0.92) + bob
	hips.position.y = lerp(hips.position.y, target_hip_y, delta * 12.0)
	hips.rotation.y = lerp(hips.rotation.y, sw * 0.12 if moving else 0.0, delta * 12.0)

	spine.rotation.x = lerp(spine.rotation.x, (0.28 if is_crouching else (0.12 if is_sprinting else 0.03)) + recoil_anim * 0.08, delta * 12.0)
	chest.rotation.y = lerp(chest.rotation.y, -sw * 0.10 if moving else 0.0, delta * 12.0)
	chest.rotation.x = lerp(chest.rotation.x, 0.02 * sin(t * 2.0), delta * 10.0)
	head.rotation.x = lerp(head.rotation.x, pitch * 0.35, delta * 12.0)

	var crouch_hip := 0.72 if is_crouching else 0.0
	var crouch_knee := -1.05 if is_crouching else 0.0
	left_thigh.rotation.x = lerp(left_thigh.rotation.x, crouch_hip + sw, delta * 14.0)
	right_thigh.rotation.x = lerp(right_thigh.rotation.x, crouch_hip - sw, delta * 14.0)
	left_shin.rotation.x = lerp(left_shin.rotation.x, crouch_knee - max(0.0, sw) * 0.85, delta * 14.0)
	right_shin.rotation.x = lerp(right_shin.rotation.x, crouch_knee - max(0.0, -sw) * 0.85, delta * 14.0)

	if reloading:
		var p := 1.0 - (reload_timer / 1.65)
		right_upper_arm.rotation = right_upper_arm.rotation.lerp(Vector3(1.15, -0.15, -0.1), delta * 14.0)
		right_forearm.rotation = right_forearm.rotation.lerp(Vector3(0.65, 0, 0), delta * 14.0)
		if p < 0.45:
			left_upper_arm.rotation = left_upper_arm.rotation.lerp(Vector3(0.35, 0.25, 0.1), delta * 14.0)
			left_forearm.rotation = left_forearm.rotation.lerp(Vector3(0.55, 0, 0), delta * 14.0)
		elif p < 0.78:
			left_upper_arm.rotation = left_upper_arm.rotation.lerp(Vector3(1.12, 0.32, 0.08), delta * 14.0)
			left_forearm.rotation = left_forearm.rotation.lerp(Vector3(0.72, 0, 0), delta * 14.0)
		else:
			left_upper_arm.rotation = left_upper_arm.rotation.lerp(Vector3(1.25, 0.25, 0.05), delta * 14.0)
			left_forearm.rotation = left_forearm.rotation.lerp(Vector3(0.85, 0, 0), delta * 14.0)
	elif is_aiming and GameManager.has_gear:
		right_upper_arm.rotation = right_upper_arm.rotation.lerp(Vector3(1.42 + pitch * 0.65 + recoil_anim * 0.22, -0.06, -0.05), delta * 16.0)
		right_forearm.rotation = right_forearm.rotation.lerp(Vector3(0.18, 0, 0), delta * 16.0)
		left_upper_arm.rotation = left_upper_arm.rotation.lerp(Vector3(1.28 + pitch * 0.65, 0.36, 0.14), delta * 16.0)
		left_forearm.rotation = left_forearm.rotation.lerp(Vector3(0.42, 0, 0), delta * 16.0)
	elif light_on and GameManager.has_gear:
		left_upper_arm.rotation = left_upper_arm.rotation.lerp(Vector3(1.15 + pitch * 0.4, 0.18, 0.08), delta * 12.0)
		left_forearm.rotation = left_forearm.rotation.lerp(Vector3(0.35, 0, 0), delta * 12.0)
		right_upper_arm.rotation = right_upper_arm.rotation.lerp(Vector3(0.22 - sw * 0.45, 0, -0.08), delta * 12.0)
		right_forearm.rotation = right_forearm.rotation.lerp(Vector3(0.35, 0, 0), delta * 12.0)
	else:
		left_upper_arm.rotation = left_upper_arm.rotation.lerp(Vector3(-sw * 0.65, 0, 0.10), delta * 12.0)
		left_forearm.rotation = left_forearm.rotation.lerp(Vector3(0.24, 0, 0), delta * 12.0)
		right_upper_arm.rotation = right_upper_arm.rotation.lerp(Vector3(sw * 0.65, 0, -0.10), delta * 12.0)
		right_forearm.rotation = right_forearm.rotation.lerp(Vector3(0.24, 0, 0), delta * 12.0)

	if flashlight.visible:
		flashlight.rotation.x = pitch * 0.7
