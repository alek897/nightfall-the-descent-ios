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

# Articulated bones
var hips: Node3D
var spine: Node3D
var head: Node3D
var left_arm: Node3D
var left_hand: Node3D
var right_arm: Node3D
var right_hand: Node3D
var left_up_leg: Node3D
var left_leg: Node3D
var right_up_leg: Node3D
var right_leg: Node3D
var left_mag: MeshInstance3D

var glock_node: Node3D = null
var glock_slide: Node3D = null
var glock_mag: Node3D = null
var glock_slide_base := Vector3.ZERO
var glock_mag_base := Vector3.ZERO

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
var wake_timer := 0.0
var dress_timer := 0.0
var pickup_timer := 0.0

var _mag_out_done := false
var _mag_in_done := false
var _slide_done := false

func _ready() -> void:
	_build_articulated_rig(start_in_underwear)
	_setup_shell_pool()
	flashlight.visible = false
	if start_in_underwear:
		wake_timer = 2.0

func rebuild_uniform_rig() -> void:
	_build_articulated_rig(false)

func _make_box(sz: Vector3, col: Color, metal: float = 0.05, rough: float = 0.78) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.metallic = metal
	mat.roughness = rough
	mi.mesh = bm
	mi.material_override = mat
	return mi

func _build_articulated_rig(underwear: bool) -> void:
	for c in model_pivot.get_children():
		if c != flashlight and c != muzzle_light:
			c.queue_free()

	var skin_col := Color(0.84, 0.67, 0.56)
	var shirt_col := skin_col if underwear else Color(0.11, 0.17, 0.28)
	var pants_col := Color(0.92, 0.92, 0.94) if underwear else Color(0.09, 0.12, 0.19)
	var leg_col := skin_col if underwear else pants_col
	var boot_col := skin_col if underwear else Color(0.07, 0.07, 0.08)

	hips = Node3D.new()
	hips.position = Vector3(0, 0.90, 0)
	model_pivot.add_child(hips)

	var pelvis := _make_box(Vector3(0.32, 0.16, 0.20), pants_col)
	hips.add_child(pelvis)

	if not underwear:
		var belt := _make_box(Vector3(0.34, 0.06, 0.22), Color(0.08, 0.08, 0.09), 0.3, 0.45)
		belt.position = Vector3(0, 0.06, 0)
		hips.add_child(belt)

	spine = Node3D.new()
	spine.position = Vector3(0, 0.08, 0)
	hips.add_child(spine)

	var torso := _make_box(Vector3(0.36, 0.48, 0.21), shirt_col)
	torso.position = Vector3(0, 0.24, 0)
	spine.add_child(torso)

	if not underwear:
		var badge := _make_box(Vector3(0.06, 0.07, 0.02), Color(0.85, 0.72, 0.25), 0.85, 0.25)
		badge.position = Vector3(-0.09, 0.35, -0.11)
		spine.add_child(badge)

	head = Node3D.new()
	head.position = Vector3(0, 0.52, 0)
	spine.add_child(head)

	var skull := _make_box(Vector3(0.20, 0.23, 0.21), skin_col)
	skull.position = Vector3(0, 0.11, 0)
	head.add_child(skull)

	var hair := _make_box(Vector3(0.21, 0.08, 0.22), Color(0.16, 0.11, 0.08) if underwear else Color(0.10, 0.15, 0.26))
	hair.position = Vector3(0, 0.21, 0)
	head.add_child(hair)

	# Left Arm + Hand + Reload Magazine
	left_arm = Node3D.new()
	left_arm.position = Vector3(-0.23, 0.44, 0)
	spine.add_child(left_arm)
	var l_sleeve := _make_box(Vector3(0.10, 0.44, 0.10), shirt_col)
	l_sleeve.position = Vector3(0, -0.20, 0)
	left_arm.add_child(l_sleeve)

	left_hand = Node3D.new()
	left_hand.position = Vector3(0, -0.44, 0)
	left_arm.add_child(left_hand)
	var l_palm := _make_box(Vector3(0.075, 0.10, 0.075), skin_col)
	l_palm.position = Vector3(0, -0.04, 0)
	left_hand.add_child(l_palm)

	# Tactical flashlight in left hand
	var flash_body := _make_box(Vector3(0.04, 0.04, 0.20), Color(0.12, 0.13, 0.15), 0.7, 0.3)
	flash_body.position = Vector3(0, -0.05, -0.08)
	left_hand.add_child(flash_body)

	left_mag = _make_box(Vector3(0.025, 0.10, 0.036), Color(0.12, 0.13, 0.15), 0.7, 0.3)
	left_mag.position = Vector3(0, -0.04, -0.03)
	left_mag.visible = false
	left_hand.add_child(left_mag)

	# Right Arm + Hand + Glock-17
	right_arm = Node3D.new()
	right_arm.position = Vector3(0.23, 0.44, 0)
	spine.add_child(right_arm)
	var r_sleeve := _make_box(Vector3(0.10, 0.44, 0.10), shirt_col)
	r_sleeve.position = Vector3(0, -0.20, 0)
	right_arm.add_child(r_sleeve)

	right_hand = Node3D.new()
	right_hand.position = Vector3(0, -0.44, 0)
	right_arm.add_child(right_hand)
	var r_palm := _make_box(Vector3(0.075, 0.10, 0.075), skin_col)
	r_palm.position = Vector3(0, -0.04, 0)
	right_hand.add_child(r_palm)

	_attach_glock_to_right_hand()

	# Legs
	left_up_leg = Node3D.new()
	left_up_leg.position = Vector3(-0.095, -0.06, 0)
	hips.add_child(left_up_leg)
	var l_thigh := _make_box(Vector3(0.13, 0.40, 0.14), leg_col)
	l_thigh.position = Vector3(0, -0.20, 0)
	left_up_leg.add_child(l_thigh)
	left_leg = Node3D.new()
	left_leg.position = Vector3(0, -0.40, 0)
	left_up_leg.add_child(left_leg)
	var l_shin := _make_box(Vector3(0.11, 0.40, 0.12), leg_col)
	l_shin.position = Vector3(0, -0.20, 0)
	var l_boot := _make_box(Vector3(0.12, 0.10, 0.22), boot_col)
	l_boot.position = Vector3(0, -0.40, -0.04)
	left_leg.add_child(l_shin)
	left_leg.add_child(l_boot)

	right_up_leg = Node3D.new()
	right_up_leg.position = Vector3(0.095, -0.06, 0)
	hips.add_child(right_up_leg)
	var r_thigh := _make_box(Vector3(0.13, 0.40, 0.14), leg_col)
	r_thigh.position = Vector3(0, -0.20, 0)
	right_up_leg.add_child(r_thigh)
	right_leg = Node3D.new()
	right_leg.position = Vector3(0, -0.40, 0)
	right_up_leg.add_child(right_leg)
	var r_shin := _make_box(Vector3(0.11, 0.40, 0.12), leg_col)
	r_shin.position = Vector3(0, -0.20, 0)
	var r_boot := _make_box(Vector3(0.12, 0.10, 0.22), boot_col)
	r_boot.position = Vector3(0, -0.40, -0.04)
	right_leg.add_child(r_shin)
	right_leg.add_child(r_boot)

func _attach_glock_to_right_hand() -> void:
	var scene: PackedScene = load("res://assets/models/glock_17.glb")
	if scene:
		glock_node = scene.instantiate()
		glock_node.scale = Vector3.ONE * 0.00075
		glock_node.position = Vector3(0, -0.03, -0.08)
		glock_node.rotation_degrees = Vector3(90, 90, 0)
		glock_node.visible = false
		right_hand.add_child(glock_node)
		glock_slide = glock_node.find_child("Cube.015", true, false)
		if glock_slide:
			glock_slide_base = glock_slide.position

func _setup_shell_pool() -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.006
	cyl.bottom_radius = 0.006
	cyl.height = 0.022
	cyl.radial_segments = 6
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.68, 0.25)
	mat.metallic = 0.9
	mat.roughness = 0.25
	for i in range(12):
		var m := MeshInstance3D.new()
		m.mesh = cyl
		m.material_override = mat
		m.visible = false
		get_tree().current_scene.call_deferred("add_child", m)
		shell_pool.append(m)
		shell_vel.append(Vector3.ZERO)
		shell_life.append(0.0)
		shell_bounces.append(0)

func add_look_delta(dx: float, dy: float) -> void:
	var sens := 0.0042 * GameManager.cam_sensitivity
	yaw -= dx * sens
	pitch = clamp(pitch - dy * sens, -0.65, 0.52)

func _physics_process(delta: float) -> void:
	if GameManager.is_paused or in_car:
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	if wake_timer > 0.0:
		wake_timer = max(0.0, wake_timer - delta)
		var k := 1.0 - wake_timer / 2.0
		var sit := minf(1.0, k / 0.5)
		hips.position.y = lerpf(0.42, 0.90, clampf((k - 0.35) / 0.65, 0.0, 1.0))
		spine.rotation.x = -(1.0 - sit) * 1.15
		left_up_leg.rotation.x = (1.0 - clampf((k - 0.35) / 0.65, 0.0, 1.0)) * 1.1
		right_up_leg.rotation.x = left_up_leg.rotation.x
		cam_pivot.rotation = Vector3(pitch, yaw, 0.0)
		return

	if dress_timer > 0.0:
		dress_timer = max(0.0, dress_timer - delta)
	if pickup_timer > 0.0:
		pickup_timer = max(0.0, pickup_timer - delta)

	var kb_dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	var inp := move_input if move_input.length() > 0.05 else kb_dir
	var anim_locked := dress_timer > 0.0 or pickup_timer > 0.0

	var speed := WALK_SPEED
	if is_crouching:
		speed = CROUCH_SPEED
	elif is_sprinting and GameManager.stamina > 5.0 and inp.length() > 0.1 and not is_aiming:
		speed = SPRINT_SPEED
		GameManager.stamina = max(0.0, GameManager.stamina - 24.0 * delta)
	else:
		GameManager.stamina = min(100.0, GameManager.stamina + 15.0 * delta)

	var basis_yaw := Basis(Vector3.UP, yaw)
	var forward := -basis_yaw.z
	var right := basis_yaw.x
	var move_dir := (right * inp.x - forward * inp.y).normalized()

	var moving := not anim_locked and inp.length() > 0.08
	if moving:
		velocity.x = move_dir.x * speed
		velocity.z = move_dir.z * speed
		if not is_aiming and not reloading:
			var target_ang := atan2(-move_dir.x, -move_dir.z)
			model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, target_ang, delta * 10.0)
		walk_phase += delta * (12.0 if is_sprinting else 7.8)
		step_timer -= delta
		if step_timer <= 0.0:
			step_timer = 0.265 if is_sprinting else 0.43
			var wav := "step_wood.wav" if is_indoor else "step_out.wav"
			GameManager.play_sfx(wav, -6.0 if is_sprinting else -11.0, randf_range(0.94, 1.06))
	else:
		velocity.x = move_toward(velocity.x, 0.0, speed * delta * 8.0)
		velocity.z = move_toward(velocity.z, 0.0, speed * delta * 8.0)

	if is_aiming or reloading:
		model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, yaw, delta * 14.0)

	move_and_slide()

	# RE2R Over-The-Shoulder Camera (Right Shoulder + Aim Zoom)
	aim_anim = lerpf(aim_anim, 1.0 if is_aiming else 0.0, delta * 12.0)
	recoil_anim = maxf(0.0, recoil_anim - delta * 6.5)
	cam_pivot.position = Vector3(0, 1.48 - (0.28 if is_crouching else 0.0), 0)
	cam_pivot.rotation = Vector3(pitch, yaw, 0.0)
	spring_arm.spring_length = lerpf(2.20, 1.45, aim_anim)
	camera.position.x = lerpf(0.46, 0.56, aim_anim)

	_animate_rig(moving, delta)

	if glock_node:
		glock_node.visible = GameManager.has_gear and (aim_anim > 0.25 or reloading)

	if muzzle_timer > 0.0:
		muzzle_timer -= delta
		muzzle_light.light_energy = 4.5 if muzzle_timer > 0.0 else 0.0

	_update_reload(delta)
	_update_shells(delta)

func _animate_rig(moving: bool, delta: float) -> void:
	var crouch_off := 0.24 if is_crouching else 0.0
	var bob := absf(sin(walk_phase)) * (0.05 if is_sprinting else 0.025) if moving else 0.0
	hips.position.y = lerpf(hips.position.y, 0.90 - crouch_off + bob, delta * 12.0)

	var leg_amp := (0.68 if is_sprinting else 0.42) if moving else 0.0
	var s := sin(walk_phase)
	left_up_leg.rotation.x = s * leg_amp + crouch_off * 1.4
	right_up_leg.rotation.x = -s * leg_amp + crouch_off * 1.4
	left_leg.rotation.x = -maxf(0.0, -s * leg_amp) * 0.85 - crouch_off * 1.8
	right_leg.rotation.x = -maxf(0.0, s * leg_amp) * 0.85 - crouch_off * 1.8

	if pickup_timer > 0.0:
		var reach := sin((1.0 - pickup_timer / 1.3) * PI)
		spine.rotation.x = -reach * 0.45
		right_arm.rotation.x = reach * 1.35
		left_arm.rotation.x = reach * 1.25
		return

	if reloading:
		var r_prog := 1.0 - maxf(0.0, reload_timer) / 1.45
		var tilt := sin(minf(1.0, r_prog / 0.18) * PI * 0.5)
		right_arm.rotation = Vector3(1.18, 0.42 * tilt, -0.36 * tilt)
		right_hand.rotation = Vector3(-0.2, 0, 0)
		if r_prog < 0.35:
			var k := r_prog / 0.35
			left_arm.rotation = Vector3(1.34 * (1.0 - k) + 0.35 * k, -0.3 * k, 0.18 * k)
			left_mag.visible = r_prog > 0.24
		elif r_prog < 0.65:
			var k := (r_prog - 0.35) / 0.30
			left_arm.rotation = Vector3(0.35 + k * 0.92, -0.22 - k * 0.32, 0.14)
			left_mag.visible = true
		else:
			var k := (r_prog - 0.65) / 0.35
			left_arm.rotation = Vector3(1.48 - sin(k * PI) * 0.24, -0.52, 0.14)
			left_mag.visible = false
		return

	left_mag.visible = false
	var recoil_kick := sin(recoil_anim * PI) * 0.22
	var ready := aim_anim
	var swing := s * leg_amp * 0.72
	# RE2R Harries Two-Handed Pistol + Flashlight Grip
	right_arm.rotation = Vector3(
		lerpf(swing, 1.48 + pitch * 0.7 + recoil_kick, ready),
		lerpf(0.0, 0.22, ready),
		lerpf(0.04, -0.10, ready)
	)
	right_hand.rotation = Vector3(lerpf(0.0, -0.08, ready), 0, 0)
	left_arm.rotation = Vector3(
		lerpf(-swing, 1.34 + pitch * 0.7 + recoil_kick * 0.5, ready),
		lerpf(0.0, -0.46, ready),
		lerpf(-0.04, 0.14, ready)
	)
	if glock_slide:
		var slide_pull := sin(recoil_anim * PI) * 3.8 if recoil_anim > 0.1 else 0.0
		glock_slide.position.x = glock_slide_base.x - slide_pull

func _update_reload(delta: float) -> void:
	if not reloading:
		return
	reload_timer -= delta
	var prog := 1.0 - maxf(0.0, reload_timer) / 1.45
	if prog >= 0.14 and not _mag_out_done:
		_mag_out_done = true
		GameManager.play_sfx("mag_out.wav", -4.0)
	if prog >= 0.62 and not _mag_in_done:
		_mag_in_done = true
		GameManager.play_sfx("mag_in.wav", -3.0)
	if prog >= 0.78 and not _slide_done:
		_slide_done = true
		GameManager.play_sfx("slide_rack.wav", -3.0)
	if reload_timer <= 0.0:
		reloading = false
		GameManager.ammo = GameManager.max_ammo

func _update_shells(delta: float) -> void:
	for i in range(shell_pool.size()):
		if shell_life[i] <= 0.0:
			continue
		shell_life[i] -= delta
		var m := shell_pool[i]
		if shell_life[i] <= 0.0:
			m.visible = false
			continue
		shell_vel[i].y -= 9.8 * delta
		m.global_position += shell_vel[i] * delta
		m.rotate_x(16.0 * delta)
		m.rotate_z(12.0 * delta)
		if m.global_position.y <= global_position.y + 0.02:
			m.global_position.y = global_position.y + 0.02
			if shell_bounces[i] < 2 and absf(shell_vel[i].y) > 0.4:
				GameManager.play_sfx("shell_clink.wav", -10.0, randf_range(0.92, 1.12))
				shell_bounces[i] += 1
			shell_vel[i].y = -shell_vel[i].y * 0.42
			shell_vel[i].x *= 0.6
			shell_vel[i].z *= 0.6

func fire_glock() -> void:
	if not GameManager.has_gear or reloading or in_car:
		return
	if not is_aiming:
		is_aiming = true
		return
	if GameManager.ammo <= 0:
		GameManager.play_sfx("glock_empty.wav", -5.0)
		return
	GameManager.ammo -= 1
	recoil_anim = 1.0
	muzzle_timer = 0.085
	GameManager.play_sfx("glock_shot.wav", -2.0, randf_range(0.97, 1.03))
	_spawn_shell()

func _spawn_shell() -> void:
	for i in range(shell_pool.size()):
		if shell_life[i] <= 0.0:
			var m := shell_pool[i]
			m.global_position = model_pivot.global_position + Vector3(0, 1.38, 0) + model_pivot.global_transform.basis.x * 0.25
			m.visible = true
			shell_vel[i] = model_pivot.global_transform.basis.x * randf_range(1.5, 2.4) + Vector3(0, randf_range(1.6, 2.2), 0)
			shell_life[i] = 2.4
			shell_bounces[i] = 0
			break

func start_reload() -> void:
	if not GameManager.has_gear or reloading or GameManager.ammo >= GameManager.max_ammo:
		return
	reloading = true
	reload_timer = 1.45
	_mag_out_done = false
	_mag_in_done = false
	_slide_done = false
