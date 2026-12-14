extends CharacterBody3D
class_name PlayerController

const WALK_SPEED := 3.6
const SPRINT_SPEED := 6.0
const CROUCH_SPEED := 1.85
const GRAVITY := 18.0

@export var is_indoor: bool = false

@onready var model_pivot: Node3D = $ModelPivot
@onready var cam_pivot: Node3D = $CamPivot
@onready var spring_arm: SpringArm3D = $CamPivot/SpringArm3D
@onready var camera: Camera3D = $CamPivot/SpringArm3D/Camera3D
@onready var flashlight: SpotLight3D = $ModelPivot/FlashlightSpot
@onready var muzzle_light: OmniLight3D = $ModelPivot/MuzzleLight

var glock_node: Node3D = null
var shell_pool: Array[MeshInstance3D] = []
var shell_vel: Array[Vector3] = []
var shell_life: Array[float] = []
var shell_bounces: Array[int] = []

var move_input := Vector2.ZERO
var yaw := 0.0
var pitch := -0.12
var is_aiming := false
var is_sprinting := false
var is_crouching := false
var light_on := false
var reloading := false
var reload_timer := 0.0
var step_timer := 0.0
var muzzle_timer := 0.0
var in_car := false
var current_car: Node = null

var _mag_out_done := false
var _mag_in_done := false
var _slide_done := false

func _ready() -> void:
	_setup_glock()
	_setup_shell_pool()
	flashlight.visible = false

func _setup_glock() -> void:
	var scene: PackedScene = load("res://assets/models/glock_17.glb")
	if scene:
		glock_node = scene.instantiate()
		glock_node.scale = Vector3.ONE * 0.0022
		glock_node.position = Vector3(0.24, 1.32, -0.35)
		glock_node.rotation_degrees = Vector3(0, 90, 0)
		glock_node.visible = false
		model_pivot.add_child(glock_node)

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

func _physics_process(delta: float) -> void:
	if GameManager.is_paused or in_car:
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	var kb_dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	var inp := move_input if move_input.length() > 0.05 else kb_dir

	var speed := WALK_SPEED
	if is_crouching:
		speed = CROUCH_SPEED
	elif is_sprinting and GameManager.stamina > 5.0 and inp.length() > 0.1:
		speed = SPRINT_SPEED
		GameManager.stamina = max(0.0, GameManager.stamina - 24.0 * delta)
	else:
		GameManager.stamina = min(100.0, GameManager.stamina + 15.0 * delta)

	var basis_yaw := Basis(Vector3.UP, yaw)
	var forward := -basis_yaw.z
	var right := basis_yaw.x
	var move_dir := (right * inp.x - forward * inp.y).normalized()

	if inp.length() > 0.08:
		velocity.x = move_dir.x * speed
		velocity.z = move_dir.z * speed
		if not is_aiming:
			var target_ang := atan2(-move_dir.x, -move_dir.z)
			model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, target_ang, delta * 10.0)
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
	cam_pivot.rotation = Vector3(pitch, yaw, 0.0)

	if glock_node:
		glock_node.visible = GameManager.has_gear and (is_aiming or reloading)

	if muzzle_timer > 0.0:
		muzzle_timer -= delta
		muzzle_light.light_energy = 4.0 if muzzle_timer > 0.0 else 0.0

	_update_reload(delta)
	_update_shells(delta)

func _update_reload(delta: float) -> void:
	if not reloading:
		return
	reload_timer -= delta
	var prog := 1.0 - max(0.0, reload_timer) / 1.45
	if prog >= 0.14 and not _mag_out_done:
		_mag_out_done = true
		GameManager.play_sfx("mag_out.wav", -5.0)
	if prog >= 0.62 and not _mag_in_done:
		_mag_in_done = true
		GameManager.play_sfx("mag_in.wav", -4.0)
	if prog >= 0.78 and not _slide_done:
		_slide_done = true
		GameManager.play_sfx("slide_rack.wav", -4.0)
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
			if shell_bounces[i] < 2 and abs(shell_vel[i].y) > 0.4:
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
		GameManager.play_sfx("glock_empty.wav", -6.0)
		return
	GameManager.ammo -= 1
	muzzle_timer = 0.085
	GameManager.play_sfx("glock_shot.wav", -2.0, randf_range(0.97, 1.03))
	_spawn_shell()

func _spawn_shell() -> void:
	for i in range(shell_pool.size()):
		if shell_life[i] <= 0.0:
			var m := shell_pool[i]
			m.global_position = model_pivot.global_position + Vector3(0, 1.35, 0) + model_pivot.global_transform.basis.x * 0.25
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
