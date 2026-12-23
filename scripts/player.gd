class_name Player
extends CharacterBody3D

const MODEL_PATH: String = "res://characters/player.glb"

enum GaitMode {
	WALK = 0,
	JOG = 1,
	SPRINT = 2
}

@export_group("Movement Speeds")
@export var walk_speed: float = 1.5
@export var jog_speed: float = 3.5
@export var sprint_speed: float = 6.0
@export var stick_release_reset_time: float = 0.25

@export_group("Inertia & Turning")
@export var acceleration: float = 8.0
@export var deceleration: float = 10.0
@export var turn_k_walk: float = 10.0
@export var turn_k_sprint: float = 7.0

@export_group("Physics & Grounding")
@export var gravity: float = 18.0
@export var max_slope_deg: float = 45.0
@export var floor_snap_dist: float = 0.35
@export var target_model_height: float = 1.8
@export var respawn_min_y: float = -2.0

@onready var model_pivot: Node3D = $Model
@onready var anim_tree: AnimationTree = $AnimationTree
@onready var camera_rig: CameraRig = $CameraRig

var spawn_position: Vector3 = Vector3(0.12, 0.05, 2.25)
var gait_mode: GaitMode = GaitMode.WALK
var stick_input: Vector2 = Vector2.ZERO

var _anim_player: AnimationPlayer = null
var _state_machine: AnimationNodeStateMachinePlayback = null
var _time_since_stick_release: float = 1.0
var _last_move_dir: Vector3 = Vector3.BACK
var _using_fallback_idle: bool = false
var _idle_phase: float = 0.0
var _footstep_timer: float = 0.0
var _was_moving: bool = false

@export_group("Audio & Footsteps")
@export var step_interval_walk: float = 0.56
@export var step_interval_jog: float = 0.39
@export var step_interval_sprint: float = 0.28
# Зона ковра в гостиной (центр комнаты у столика и камина)
@export var carpet_rect: Rect2 = Rect2(-1.45, -3.45, 2.90, 3.15)

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	floor_max_angle = deg_to_rad(max_slope_deg)
	floor_snap_length = floor_snap_dist
	floor_stop_on_slope = true
	floor_constant_speed = true

	global_position = spawn_position
	_load_player_model()
	_setup_animation_tree()

	if camera_rig != null:
		camera_rig.setup(self)

func _load_player_model() -> void:
	var packed: PackedScene = load(MODEL_PATH) as PackedScene
	if packed == null:
		push_error("Не удалось загрузить модель: " + MODEL_PATH)
		return
	var inst: Node3D = packed.instantiate() as Node3D
	inst.name = "CharacterGLB"
	model_pivot.add_child(inst)

	# Масштабируем строго до 1.8 м и ставим ступни на y = 0
	var aabb: AABB = _compute_mesh_aabb(inst)
	if aabb.size.y > 0.01:
		var scale_f: float = target_model_height / aabb.size.y
		inst.scale = Vector3.ONE * scale_f
		inst.position.y = -aabb.position.y * scale_f

	_anim_player = _find_animation_player(inst)

func _setup_animation_tree() -> void:
	if _anim_player == null or anim_tree == null:
		return

	var avail: PackedStringArray = _anim_player.get_animation_list()
	var anim_idle: String = _pick_anim(avail, ["idle", "stand"], "")
	var anim_walk: String = _pick_anim(avail, ["walk"], "")
	var anim_jog: String = _pick_anim(avail, ["jog", "run"], anim_walk)
	var anim_run: String = _pick_anim(avail, ["run", "sprint"], anim_jog)

	if anim_walk == "" and avail.size() > 0:
		anim_walk = avail[0]
	if anim_idle == "":
		anim_idle = anim_walk
		_using_fallback_idle = true
	if anim_jog == "":
		anim_jog = anim_walk
	if anim_run == "":
		anim_run = anim_jog

	# Зацикливаем найденные анимации
	for a_name in [anim_idle, anim_walk, anim_jog, anim_run]:
		if a_name != "" and _anim_player.has_animation(a_name):
			var anim_res: Animation = _anim_player.get_animation(a_name)
			if anim_res != null:
				anim_res.loop_mode = Animation.LOOP_LINEAR

	# BlendSpace1D внутри Locomotion BlendTree с TimeScale против скольжения ног
	var blend_space: AnimationNodeBlendSpace1D = AnimationNodeBlendSpace1D.new()
	blend_space.min_space = 0.0
	blend_space.max_space = sprint_speed
	blend_space.snap = 0.1

	var node_idle: AnimationNodeAnimation = AnimationNodeAnimation.new()
	node_idle.animation = anim_idle
	blend_space.add_blend_point(node_idle, 0.0)

	var node_walk: AnimationNodeAnimation = AnimationNodeAnimation.new()
	node_walk.animation = anim_walk
	blend_space.add_blend_point(node_walk, walk_speed)

	var node_jog: AnimationNodeAnimation = AnimationNodeAnimation.new()
	node_jog.animation = anim_jog
	blend_space.add_blend_point(node_jog, jog_speed)

	var node_run: AnimationNodeAnimation = AnimationNodeAnimation.new()
	node_run.animation = anim_run
	blend_space.add_blend_point(node_run, sprint_speed)

	var time_scale: AnimationNodeTimeScale = AnimationNodeTimeScale.new()

	var loco_tree: AnimationNodeBlendTree = AnimationNodeBlendTree.new()
	loco_tree.add_node(&"BlendSpace", blend_space)
	loco_tree.add_node(&"TimeScale", time_scale)
	loco_tree.connect_node(&"TimeScale", 0, &"BlendSpace")
	loco_tree.connect_node(&"output", 0, &"TimeScale")

	var sm: AnimationNodeStateMachine = AnimationNodeStateMachine.new()
	sm.add_node(&"Locomotion", loco_tree, Vector2(220.0, 120.0))

	# Зарезервированный переход со старта в Locomotion
	# Позже сюда добавляются состояния Jump, Crouch, Attack
	var start_tr: AnimationNodeStateMachineTransition = AnimationNodeStateMachineTransition.new()
	start_tr.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
	sm.add_transition(&"Start", &"Locomotion", start_tr)

	anim_tree.tree_root = sm
	anim_tree.anim_player = anim_tree.get_path_to(_anim_player)
	anim_tree.active = true
	_state_machine = anim_tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
	if _state_machine != null:
		_state_machine.travel(&"Locomotion")

func set_stick_input(v: Vector2) -> void:
	stick_input = v

func _detect_floor_surface() -> String:
	if carpet_rect.has_point(Vector2(global_position.x, global_position.z)):
		return "carpet"
	return "wood"

func _update_footsteps(delta: float, h_speed: float) -> void:
	if not is_on_floor() or h_speed < 0.22:
		_was_moving = false
		_footstep_timer = 0.08
		return

	var interval: float = step_interval_walk
	if gait_mode == GaitMode.JOG:
		interval = step_interval_jog
	elif gait_mode == GaitMode.SPRINT:
		interval = step_interval_sprint

	if not _was_moving:
		_was_moving = true
		AudioManager.play_footstep(_detect_floor_surface(), int(gait_mode))
		_footstep_timer = interval
		return

	_footstep_timer -= delta
	if _footstep_timer <= 0.0:
		AudioManager.play_footstep(_detect_floor_surface(), int(gait_mode))
		_footstep_timer = interval

func play_crouch_sfx() -> void:
	AudioManager.play_crouch()

func play_reload_sfx() -> void:
	AudioManager.play_rifle_reload()

func play_car_enter_sfx() -> void:
	AudioManager.play_car_door_start()

## Тапы по кнопке бега: ХОДЬБА -> БЕГ (3.5) -> СПРИНТ (6.0) -> БЕГ (3.5)
func cycle_gait_on_tap() -> void:
	match gait_mode:
		GaitMode.WALK:
			gait_mode = GaitMode.JOG
		GaitMode.JOG:
			gait_mode = GaitMode.SPRINT
		GaitMode.SPRINT:
			gait_mode = GaitMode.JOG

func get_gait_label() -> String:
	match gait_mode:
		GaitMode.WALK:
			return "ШАГ"
		GaitMode.JOG:
			return "БЕГ"
		GaitMode.SPRINT:
			return "СПРИНТ"
	return "ШАГ"

func _physics_process(delta: float) -> void:
	# Страховка от падения под карту
	if global_position.y < respawn_min_y:
		global_position = spawn_position
		velocity = Vector3.ZERO

	# Комбинируем сенсорный стик и клавиатуру (для теста на ПК)
	var combined: Vector2 = stick_input
	var kb: Vector2 = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if combined.length() < 0.01 and kb.length() > 0.01:
		combined = kb

	var stick_mag: float = clampf(combined.length(), 0.0, 1.0)
	if stick_mag < 0.01:
		_time_since_stick_release += delta
		if _time_since_stick_release > stick_release_reset_time:
			gait_mode = GaitMode.WALK
	else:
		_time_since_stick_release = 0.0

	# Целевая горизонтальная скорость относительно поворота камеры
	var max_spd: float = walk_speed
	if gait_mode == GaitMode.JOG:
		max_spd = jog_speed
	elif gait_mode == GaitMode.SPRINT:
		max_spd = sprint_speed

	var desired_h_vel: Vector3 = Vector3.ZERO
	if stick_mag > 0.01 and camera_rig != null:
		var yaw_basis: Basis = Basis(Vector3.UP, camera_rig.get_yaw_rad())
		var cam_fwd: Vector3 = -yaw_basis.z
		cam_fwd.y = 0.0
		cam_fwd = cam_fwd.normalized()
		var cam_right: Vector3 = yaw_basis.x
		cam_right.y = 0.0
		cam_right = cam_right.normalized()

		var move_dir: Vector3 = (cam_right * combined.x + cam_fwd * (-combined.y))
		if move_dir.length_squared() > 0.0001:
			move_dir = move_dir.normalized()
			_last_move_dir = move_dir
			desired_h_vel = move_dir * (max_spd * stick_mag)

			# Плавный поворот модели (+Z) по направлению движения
			var turn_k: float = turn_k_sprint if gait_mode == GaitMode.SPRINT else turn_k_walk
			var target_model_yaw: float = atan2(move_dir.x, move_dir.z)
			model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, target_model_yaw, 1.0 - exp(-turn_k * delta))

	# Инерционный разгон (8 м/с²) и торможение (10 м/с²)
	var cur_h_vel: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	var rate: float = acceleration if desired_h_vel.length_squared() > cur_h_vel.length_squared() else deceleration
	cur_h_vel = cur_h_vel.move_toward(desired_h_vel, rate * delta)
	velocity.x = cur_h_vel.x
	velocity.z = cur_h_vel.z

	# Гравитация и прилипание к полу
	if not is_on_floor():
		velocity.y -= gravity * delta
	elif velocity.y < 0.0:
		velocity.y = -0.1

	move_and_slide()

	var actual_h_speed: float = Vector2(velocity.x, velocity.z).length()
	_update_animation_tree(delta, actual_h_speed)
	_update_footsteps(delta, actual_h_speed)

	# Логика камеры выполняется строго ПОСЛЕ движения игрока
	if camera_rig != null:
		camera_rig.step_camera(delta, combined, int(gait_mode), actual_h_speed, _last_move_dir)

func _update_animation_tree(delta: float, h_speed: float) -> void:
	if anim_tree == null:
		return
	anim_tree.set("parameters/Locomotion/BlendSpace/blend_position", h_speed)

	# TimeScale убирает скольжение ног при промежуточных скоростях
	var scale_val: float = 1.0
	if h_speed < 0.08:
		scale_val = 0.0 if _using_fallback_idle else 1.0
		_idle_phase += delta
		model_pivot.scale.y = 1.0 + sin(_idle_phase * 2.1) * 0.008
	else:
		model_pivot.scale.y = lerpf(model_pivot.scale.y, 1.0, 1.0 - exp(-10.0 * delta))
		if h_speed <= walk_speed:
			scale_val = clampf(h_speed / maxf(walk_speed, 0.1), 0.35, 1.15)
		elif h_speed <= jog_speed:
			scale_val = clampf(h_speed / maxf(jog_speed, 0.1), 0.72, 1.18)
		else:
			scale_val = clampf(h_speed / maxf(sprint_speed, 0.1), 0.78, 1.25)

	anim_tree.set("parameters/Locomotion/TimeScale/scale", scale_val)

func _pick_anim(avail: PackedStringArray, keywords: Array[String], fallback: String) -> String:
	for a_name in avail:
		var low: String = a_name.to_lower()
		for kw in keywords:
			if kw in low:
				return a_name
	return fallback

func _compute_mesh_aabb(node: Node) -> AABB:
	var found: bool = false
	var result: AABB = AABB()
	var stack: Array[Node] = [node]
	while stack.size() > 0:
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null:
				var ma: AABB = mi.mesh.get_aabb()
				if not found:
					result = ma
					found = true
				else:
					result = result.merge(ma)
		for ch in cur.get_children():
			stack.append(ch)
	return result if found else AABB(Vector3(-0.3, 0.0, -0.2), Vector3(0.6, 1.0, 0.4))

func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for ch in node.get_children():
		var res: AnimationPlayer = _find_animation_player(ch)
		if res != null:
			return res
	return null
