extends CharacterBody3D
class_name PlayerController

const MODEL_PATH := "res://assets/models/player.glb"
const TARGET_HEIGHT := 1.78

@export var spawn_position: Vector3 = Vector3(0.12, 0.05, 2.25)
@export var walk_speed: float = 1.65
@export var jog_speed: float = 2.65
@export var sprint_speed: float = 4.25
@export var crouch_speed: float = 1.20
@export var jump_velocity: float = 4.6
@export var rotation_speed: float = 10.0

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

# Input state (driven by GameHUD touch controls or desktop keyboard)
var move_input: Vector2 = Vector2.ZERO
var is_crouching: bool = false
var is_walking: bool = false
var is_sprinting: bool = false

# Player stats for HUD
var health: float = 100.0
var max_health: float = 100.0
var armor: float = 100.0
var max_armor: float = 100.0
var wanted_level: int = 0
var money: int = 2450800
var weapon_equipped: bool = false
var ammo_in_mag: int = 30
var ammo_reserve: int = 120

# Camera rig
var _cam_pivot: Node3D
var _spring_arm: SpringArm3D
var _camera: Camera3D
var _cam_yaw: float = 0.0
var _cam_pitch: float = -0.26

# Character model & animations
var _visual_root: Node3D
var _model_instance: Node3D
var _anim_player: AnimationPlayer
var _anim_walk: String = ""
var _anim_run: String = ""
var _current_anim: String = ""
var _base_model_scale: float = 1.0
var _col_shape: CollisionShape3D
var _capsule: CapsuleShape3D
var _idle_time: float = 0.0
var _punch_timer: float = 0.0

func _ready() -> void:
	global_position = spawn_position
	_build_collision()
	_build_camera_rig()
	_load_character_model()

func _build_collision() -> void:
	_col_shape = CollisionShape3D.new()
	_capsule = CapsuleShape3D.new()
	_capsule.radius = 0.28
	_capsule.height = 1.72
	_col_shape.shape = _capsule
	_col_shape.position = Vector3(0.0, 0.86, 0.0)
	add_child(_col_shape)

func _build_camera_rig() -> void:
	_cam_pivot = Node3D.new()
	_cam_pivot.name = "CameraPivot"
	_cam_pivot.position = Vector3(0.0, 1.48, 0.0)
	add_child(_cam_pivot)

	_spring_arm = SpringArm3D.new()
	_spring_arm.spring_length = 2.65
	_spring_arm.margin = 0.22
	var arm_shape := SphereShape3D.new()
	arm_shape.radius = 0.16
	_spring_arm.shape = arm_shape
	_cam_pivot.add_child(_spring_arm)

	_camera = Camera3D.new()
	_camera.fov = 68.0
	_camera.near = 0.08
	_camera.far = 120.0
	_camera.current = true
	_spring_arm.add_child(_camera)

	_apply_camera_rotation()

func _load_character_model() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	var packed := load(MODEL_PATH) as PackedScene
	if packed == null:
		push_error("Не удалось загрузить модель персонажа: " + MODEL_PATH)
		return

	_model_instance = packed.instantiate()
	_visual_root.add_child(_model_instance)

	# Normalize model scale to human height (1.78 m) and seat feet at y = 0
	var aabb := _compute_mesh_aabb(_model_instance)
	if aabb.size.y > 0.01:
		_base_model_scale = TARGET_HEIGHT / aabb.size.y
		_model_instance.scale = Vector3.ONE * _base_model_scale
		_model_instance.position.y = -aabb.position.y * _base_model_scale

	# Find built-in AnimationPlayer & map animations
	_anim_player = _find_animation_player(_model_instance)
	if _anim_player:
		var anims := _anim_player.get_animation_list()
		for a_name in anims:
			var low := a_name.to_lower()
			if "run" in low or "sprint" in low:
				_anim_run = a_name
			elif "walk" in low:
				_anim_walk = a_name
			# Loop walk and run animations seamlessly
			var anim_res := _anim_player.get_animation(a_name)
			if anim_res:
				anim_res.loop_mode = Animation.LOOP_LINEAR
		if _anim_walk == "" and anims.size() > 0:
			_anim_walk = anims[0]
		if _anim_run == "":
			_anim_run = _anim_walk
		# Start in neutral standing pose (frame 0 of walk)
		if _anim_walk != "":
			_anim_player.play(_anim_walk)
			_anim_player.pause()
			_anim_player.seek(0.0, true)

func _compute_mesh_aabb(node: Node) -> AABB:
	var found := false
	var result := AABB()
	var stack: Array[Node] = [node]
	while stack.size() > 0:
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh:
				var m_aabb := mi.mesh.get_aabb()
				if not found:
					result = m_aabb
					found = true
				else:
					result = result.merge(m_aabb)
		for ch in cur.get_children():
			stack.append(ch)
	return result if found else AABB(Vector3(-0.3, 0, -0.2), Vector3(0.6, 1.0, 0.4))

func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for ch in node.get_children():
		var res := _find_animation_player(ch)
		if res:
			return res
	return null

func rotate_camera(rel: Vector2) -> void:
	var sens_factor := lerpf(0.0018, 0.0085, clampf(SettingsManager.look_sensitivity / 100.0, 0.0, 1.0))
	_cam_yaw -= rel.x * sens_factor
	_cam_pitch = clampf(_cam_pitch - rel.y * sens_factor, -0.82, 0.36)
	_apply_camera_rotation()

func _apply_camera_rotation() -> void:
	if _cam_pivot:
		_cam_pivot.rotation = Vector3(_cam_pitch, _cam_yaw, 0.0)

func get_camera_yaw() -> float:
	return _cam_yaw

func trigger_jump() -> void:
	if is_on_floor():
		if is_crouching:
			is_crouching = false
		velocity.y = jump_velocity

func toggle_crouch() -> void:
	is_crouching = not is_crouching
	if is_crouching:
		is_sprinting = false

func toggle_walk() -> void:
	is_walking = not is_walking
	if is_walking:
		is_sprinting = false

func set_sprinting(val: bool) -> void:
	is_sprinting = val
	if val:
		is_crouching = false
		is_walking = false

func trigger_punch() -> void:
	if _punch_timer <= 0.0:
		_punch_timer = 0.28

func _physics_process(delta: float) -> void:
	# Anti-fall safety clamp
	if global_position.y < -1.5:
		global_position = spawn_position
		velocity = Vector3.ZERO

	# Gravity
	if not is_on_floor():
		velocity.y -= gravity * delta

	# Combine touch joystick with desktop keyboard WASD
	var combined_input := move_input
	var kb := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if combined_input.length() < 0.05 and kb.length() > 0.05:
		combined_input = kb

	# Smooth crouch capsule + camera height
	var target_h := 1.18 if is_crouching else 1.72
	_capsule.height = lerpf(_capsule.height, target_h, clampf(delta * 10.0, 0.0, 1.0))
	_col_shape.position.y = _capsule.height * 0.5
	_cam_pivot.position.y = lerpf(_cam_pivot.position.y, 1.05 if is_crouching else 1.48, clampf(delta * 10.0, 0.0, 1.0))

	# Movement speed
	var spd := jog_speed
	if is_crouching:
		spd = crouch_speed
	elif is_walking:
		spd = walk_speed
	elif is_sprinting:
		spd = sprint_speed

	# Direction relative to camera yaw
	var input_len := clampf(combined_input.length(), 0.0, 1.0)
	var move_dir := Vector3.ZERO
	if input_len > 0.05:
		var basis_cam := Basis(Vector3.UP, _cam_yaw)
		var forward := -basis_cam.z
		var right := basis_cam.x
		move_dir = (right * combined_input.x + forward * (-combined_input.y)).normalized()

		velocity.x = lerpf(velocity.x, move_dir.x * spd * input_len, clampf(delta * 12.0, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, move_dir.z * spd * input_len, clampf(delta * 12.0, 0.0, 1.0))

		# Smoothly rotate visual model to face movement direction
		var target_yaw := atan2(move_dir.x, move_dir.z)
		_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, target_yaw, clampf(delta * rotation_speed, 0.0, 1.0))
	else:
		velocity.x = lerpf(velocity.x, 0.0, clampf(delta * 14.0, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, 0.0, clampf(delta * 14.0, 0.0, 1.0))

	move_and_slide()
	_update_animations(delta, input_len)

func _update_animations(delta: float, input_len: float) -> void:
	_idle_time += delta

	# Procedural crouch squash & punch lunge so every action feels alive
	var target_sy := 0.78 if is_crouching else 1.0
	var punch_lean := 0.0
	if _punch_timer > 0.0:
		_punch_timer = maxf(0.0, _punch_timer - delta)
		punch_lean = sin((_punch_timer / 0.28) * PI) * 0.22

	_visual_root.scale.y = lerpf(_visual_root.scale.y, target_sy, clampf(delta * 10.0, 0.0, 1.0))
	_visual_root.rotation.x = punch_lean

	if _anim_player == null:
		return

	if input_len > 0.10:
		var use_run := is_sprinting or (input_len > 0.85 and not is_walking and not is_crouching)
		var target_anim := _anim_run if (use_run and _anim_run != "") else _anim_walk
		var speed_scale := 1.0
		if use_run:
			speed_scale = 1.05
		elif is_crouching:
			speed_scale = 0.72
		elif is_walking:
			speed_scale = 0.78
		else:
			speed_scale = clampf(input_len * 1.15, 0.65, 1.25)

		if target_anim != "" and (_current_anim != target_anim or not _anim_player.is_playing()):
			_anim_player.play(target_anim, 0.18)
			_current_anim = target_anim
		_anim_player.speed_scale = speed_scale
	else:
		# No built-in idle animation in player.glb -> pause cleanly at standing frame + subtle breathing
		if _current_anim != "idle":
			if _anim_walk != "":
				_anim_player.play(_anim_walk, 0.18)
				_anim_player.pause()
			_current_anim = "idle"
		var breath := 1.0 + sin(_idle_time * 2.1) * 0.012
		_visual_root.scale.y = lerpf(_visual_root.scale.y, target_sy * breath, clampf(delta * 6.0, 0.0, 1.0))

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			trigger_jump()
		elif event.keycode == KEY_C:
			toggle_crouch()
		elif event.keycode == KEY_V:
			toggle_walk()
		elif event.keycode == KEY_SHIFT:
			set_sprinting(true)
	elif event is InputEventKey and not event.pressed and event.keycode == KEY_SHIFT:
		set_sprinting(false)
