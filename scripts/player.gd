class_name Player
extends CharacterBody3D

const MODEL_PATH: String = "res://characters/player.glb"

enum GaitMode {
	WALK = 0,
	JOG = 1,
	SPRINT = 2
}

@export_group("Movement Speeds")
@export var walk_speed: float = 1.65
@export var jog_speed: float = 3.55
@export var sprint_speed: float = 5.85
@export var crouch_speed: float = 1.35
@export var jump_velocity: float = 5.6
@export var stick_release_reset_time: float = 0.25

@export_group("Inertia & Turning")
@export var acceleration: float = 14.0
@export var deceleration: float = 18.0
@export var turn_k_walk: float = 14.0
@export var turn_k_sprint: float = 10.5

@export_group("Physics & Grounding")
@export var gravity: float = 18.0
@export var max_slope_deg: float = 45.0
@export var floor_snap_dist: float = 0.35
@export var target_model_height: float = 1.8
@export var respawn_min_y: float = -2.0

@export_group("Audio & Footsteps")
@export var step_interval_walk: float = 0.54
@export var step_interval_jog: float = 0.37
@export var step_interval_sprint: float = 0.27
@export var carpet_rect: Rect2 = Rect2(-1.45, -3.45, 2.90, 3.15)

@onready var model_pivot: Node3D = $Model
@onready var anim_tree: AnimationTree = $AnimationTree
@onready var camera_rig: CameraRig = $CameraRig

var spawn_position: Vector3 = Vector3(0.12, 0.02, 2.25)
var gait_mode: GaitMode = GaitMode.JOG
var walk_locked: bool = false
var stick_input: Vector2 = Vector2.ZERO

# Игровые параметры для HUD
var hp: float = 100.0
var max_hp: float = 100.0
var armor: float = 78.0
var max_armor: float = 100.0
var money: int = 2450800
var wanted_stars: int = 3
var ammo_mag: int = 30
var ammo_mag_size: int = 30
var ammo_reserve: int = 120

var is_crouching: bool = false
var is_aiming: bool = false
var is_in_cover: bool = false
var is_reloading: bool = false
var is_on_phone: bool = false

var _anim_player: AnimationPlayer = null
var _state_machine: AnimationNodeStateMachinePlayback = null
var _current_state: StringName = &"Locomotion"
var _action_lock_timer: float = 0.0
var _melee_combo_idx: int = 0
var _melee_combo_reset: float = 0.0
var _anim_names: Dictionary = {}

var _time_since_stick_release: float = 1.0
var _last_move_dir: Vector3 = Vector3.BACK
var _using_fallback_idle: bool = false
var _footstep_timer: float = 0.0
var _was_moving: bool = false
var _reload_timer: float = 0.0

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

	# Точное сопоставление всех 19 анимаций нового персонажа
	var a_idle: String = _pick_anim(avail, ["idle", "wait", "stand"], "")
	var a_walk: String = _pick_anim(avail, ["walk"], "")
	var a_run: String = _pick_anim(avail, ["run", "sprint", "jog"], a_walk)
	var a_jump: String = _pick_anim(avail, ["jump"], "")
	var a_fall: String = _pick_anim(avail, ["fall"], a_jump)
	var a_fire: String = _pick_anim(avail, ["fire"], "")
	var a_shoot: String = _pick_anim(avail, ["shoot"], a_fire)
	var a_phone: String = _pick_anim(avail, ["make_a_call_02", "make_a_call", "call", "phone"], "")
	var a_sit: String = _pick_anim(avail, ["sit", "crouch"], a_idle)
	var a_box1: String = _pick_anim(avail, ["box_01"], "")
	var a_box2: String = _pick_anim(avail, ["box_02"], a_box1)
	var a_box3: String = _pick_anim(avail, ["box_03"], a_box1)
	var a_hit1: String = _pick_anim(avail, ["hit_to_stomach"], "")
	var a_hit2: String = _pick_anim(avail, ["hit_to_head"], a_hit1)
	var a_defeat: String = _pick_anim(avail, ["defeat_03", "defeat"], "")

	if a_walk == "" and avail.size() > 0:
		a_walk = avail[0]
	if a_idle == "":
		a_idle = a_walk
		_using_fallback_idle = true
	if a_run == "":
		a_run = a_walk

	_anim_names = {
		"idle": a_idle, "walk": a_walk, "run": a_run,
		"jump": a_jump, "fall": a_fall, "fire": a_fire,
		"shoot": a_shoot, "phone": a_phone, "sit": a_sit,
		"box_01": a_box1, "box_02": a_box2, "box_03": a_box3,
		"hit_1": a_hit1, "hit_2": a_hit2, "defeat": a_defeat
	}

	# Зацикливаем только непрерывные анимации
	for loop_name in [a_idle, a_walk, a_run, a_fall, a_shoot, a_sit, a_phone]:
		if loop_name != "" and _anim_player.has_animation(loop_name):
			var ar: Animation = _anim_player.get_animation(loop_name)
			if ar != null:
				ar.loop_mode = Animation.LOOP_LINEAR

	# Одноразовые анимации без цикла
	for once_name in [a_jump, a_fire, a_box1, a_box2, a_box3, a_hit1, a_hit2, a_defeat]:
		if once_name != "" and _anim_player.has_animation(once_name):
			var ao: Animation = _anim_player.get_animation(once_name)
			if ao != null:
				ao.loop_mode = Animation.LOOP_NONE

	# 1. Дерево Locomotion (idle -> walk -> jog -> sprint)
	var blend_space := AnimationNodeBlendSpace1D.new()
	blend_space.min_space = 0.0
	blend_space.max_space = sprint_speed
	blend_space.snap = 0.1

	var n_idle := AnimationNodeAnimation.new()
	n_idle.animation = a_idle
	blend_space.add_blend_point(n_idle, 0.0)

	var n_walk := AnimationNodeAnimation.new()
	n_walk.animation = a_walk
	blend_space.add_blend_point(n_walk, walk_speed)

	var n_jog := AnimationNodeAnimation.new()
	n_jog.animation = a_run
	blend_space.add_blend_point(n_jog, jog_speed)

	var n_sprint := AnimationNodeAnimation.new()
	n_sprint.animation = a_run
	blend_space.add_blend_point(n_sprint, sprint_speed)

	var time_scale := AnimationNodeTimeScale.new()
	var loco_tree := AnimationNodeBlendTree.new()
	loco_tree.add_node(&"BlendSpace", blend_space)
	loco_tree.add_node(&"TimeScale", time_scale)
	loco_tree.connect_node(&"TimeScale", 0, &"BlendSpace")
	loco_tree.connect_node(&"output", 0, &"TimeScale")

	var sm := AnimationNodeStateMachine.new()
	sm.add_node(&"Locomotion", loco_tree, Vector2(180, 120))

	var start_tr := AnimationNodeStateMachineTransition.new()
	start_tr.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
	sm.add_transition(&"Start", &"Locomotion", start_tr)

	# 2. Добавляем остальные состояния и плавные переходы
	var extra_states: Dictionary = {
		&"Jump": a_jump,
		&"Fall": a_fall,
		&"Fire": a_fire,
		&"Aim": a_shoot,
		&"Phone": a_phone,
		&"Crouch": a_sit,
		&"Box1": a_box1,
		&"Box2": a_box2,
		&"Box3": a_box3,
		&"Hit1": a_hit1,
		&"Hit2": a_hit2,
		&"Defeat": a_defeat,
	}

	var pos_y: float = 0.0
	for st_name in extra_states.keys():
		var anim_str: String = String(extra_states[st_name])
		if anim_str == "" or not _anim_player.has_animation(anim_str):
			continue
		var an := AnimationNodeAnimation.new()
		an.animation = anim_str
		sm.add_node(st_name, an, Vector2(460, pos_y))
		pos_y += 70.0

		var tr_to := AnimationNodeStateMachineTransition.new()
		tr_to.xfade_time = 0.14
		sm.add_transition(&"Locomotion", st_name, tr_to)

		if st_name != &"Defeat":
			var tr_back := AnimationNodeStateMachineTransition.new()
			tr_back.xfade_time = 0.18
			sm.add_transition(st_name, &"Locomotion", tr_back)

	anim_tree.tree_root = sm
	anim_tree.anim_player = anim_tree.get_path_to(_anim_player)
	anim_tree.active = true
	_state_machine = anim_tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
	if _state_machine != null:
		_state_machine.travel(&"Locomotion")
		_current_state = &"Locomotion"

func _travel_state(target: StringName, lock_sec: float = 0.0) -> void:
	if _state_machine == null:
		return
	var sm := anim_tree.tree_root as AnimationNodeStateMachine
	if sm == null or not sm.has_node(target):
		return
	if _current_state != target:
		_state_machine.travel(target)
		_current_state = target
	if lock_sec > 0.0:
		_action_lock_timer = lock_sec

func _get_anim_duration(key: String, fallback: float = 0.8) -> float:
	if _anim_player == null:
		return fallback
	var a_name: String = String(_anim_names.get(key, ""))
	if a_name != "" and _anim_player.has_animation(a_name):
		return maxf(0.2, _anim_player.get_animation(a_name).length)
	return fallback

func set_stick_input(v: Vector2) -> void:
	stick_input = v

func toggle_walk_mode() -> void:
	walk_locked = not walk_locked
	gait_mode = GaitMode.WALK if walk_locked else GaitMode.JOG

func cycle_gait_on_tap() -> void:
	walk_locked = false
	if gait_mode == GaitMode.SPRINT:
		gait_mode = GaitMode.JOG
	else:
		gait_mode = GaitMode.SPRINT

func toggle_crouch() -> void:
	is_crouching = not is_crouching
	is_on_phone = false
	if camera_rig != null:
		camera_rig.is_crouching = is_crouching
	AudioManager.play_crouch()
	if is_crouching:
		_travel_state(&"Crouch", 0.0)
	else:
		_travel_state(&"Locomotion", 0.0)

func toggle_aim() -> void:
	is_aiming = not is_aiming
	is_on_phone = false
	if is_aiming and is_crouching:
		is_crouching = false
		if camera_rig != null:
			camera_rig.is_crouching = false
	if camera_rig != null:
		camera_rig.is_aiming = is_aiming
	AudioManager.play_ui_apply(-6.0, 1.18)
	_travel_state(&"Aim" if is_aiming else &"Locomotion", 0.0)

func toggle_phone() -> void:
	is_on_phone = not is_on_phone
	is_aiming = false
	is_crouching = false
	if camera_rig != null:
		camera_rig.is_aiming = false
		camera_rig.is_crouching = false
	AudioManager.play_notification()
	_travel_state(&"Phone" if is_on_phone else &"Locomotion", 0.0)

func toggle_cover() -> void:
	is_in_cover = not is_in_cover
	if is_in_cover and not is_crouching:
		toggle_crouch()
	elif not is_in_cover and is_crouching:
		toggle_crouch()

func jump() -> void:
	if is_on_floor():
		is_crouching = false
		is_on_phone = false
		if camera_rig != null:
			camera_rig.is_crouching = false
		velocity.y = jump_velocity
		AudioManager.play_footstep(_detect_floor_surface(), 2)
		_travel_state(&"Jump", minf(_get_anim_duration("jump", 0.9), 0.95))

func melee_attack() -> void:
	if _action_lock_timer > 0.12:
		return
	is_on_phone = false
	is_aiming = false
	is_crouching = false
	if camera_rig != null:
		camera_rig.is_aiming = false
		camera_rig.is_crouching = false

	var keys := ["box_01", "box_02", "box_03"]
	var states := [&"Box1", &"Box2", &"Box3"]
	var idx: int = _melee_combo_idx % 3
	_melee_combo_idx = (idx + 1) % 3
	_melee_combo_reset = 1.6

	var dur: float = minf(_get_anim_duration(keys[idx], 0.75), 0.85)
	_travel_state(states[idx], dur)
	AudioManager.play_ui_back(-2.0, 0.82 + float(idx) * 0.08)

func fire_weapon() -> bool:
	if is_reloading or ammo_mag <= 0:
		if not is_reloading and ammo_reserve > 0:
			reload_weapon()
		return false
	is_on_phone = false
	ammo_mag -= 1
	if camera_rig != null:
		camera_rig.add_recoil(1.0)
	AudioManager.play_ui_back(-4.0, 0.72)
	_travel_state(&"Fire", minf(_get_anim_duration("fire", 0.55), 0.65))
	return true

func reload_weapon() -> bool:
	if is_reloading or ammo_mag >= ammo_mag_size or ammo_reserve <= 0:
		return false
	is_reloading = true
	_reload_timer = 2.6
	AudioManager.play_rifle_reload()
	return true

func take_damage(amount: float) -> void:
	if armor > 0.0:
		var absorbed := minf(armor, amount * 0.65)
		armor -= absorbed
		amount -= absorbed
	hp = maxf(0.0, hp - amount)
	if hp <= 0.0:
		_travel_state(&"Defeat", 99.0)
	else:
		_travel_state(&"Hit1" if randf() < 0.5 else &"Hit2", 0.65)

func use_medkit() -> bool:
	if hp >= max_hp:
		return false
	hp = minf(max_hp, hp + 30.0)
	AudioManager.play_ui_apply(-2.0, 1.08)
	return true

func use_armor() -> bool:
	if armor >= max_armor:
		return false
	armor = minf(max_armor, armor + 25.0)
	AudioManager.play_ui_apply(-2.0, 0.96)
	return true

func play_crouch_sfx() -> void:
	AudioManager.play_crouch()

func play_reload_sfx() -> void:
	AudioManager.play_rifle_reload()

func play_car_enter_sfx() -> void:
	AudioManager.play_car_door_start()

func get_gait_label() -> String:
	match gait_mode:
		GaitMode.WALK:
			return "ШАГ"
		GaitMode.JOG:
			return "БЕГ"
		GaitMode.SPRINT:
			return "СПРИНТ"
	return "БЕГ"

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
	if not is_crouching:
		if gait_mode == GaitMode.JOG:
			interval = step_interval_jog
		elif gait_mode == GaitMode.SPRINT:
			interval = step_interval_sprint
	else:
		interval = 0.62

	if not _was_moving:
		_was_moving = true
		AudioManager.play_footstep(_detect_floor_surface(), 0 if is_crouching else int(gait_mode))
		_footstep_timer = interval
		return

	_footstep_timer -= delta
	if _footstep_timer <= 0.0:
		AudioManager.play_footstep(_detect_floor_surface(), 0 if is_crouching else int(gait_mode))
		_footstep_timer = interval

func _physics_process(delta: float) -> void:
	if global_position.y < respawn_min_y:
		global_position = spawn_position
		velocity = Vector3.ZERO

	if _melee_combo_reset > 0.0:
		_melee_combo_reset -= delta
		if _melee_combo_reset <= 0.0:
			_melee_combo_idx = 0

	if _action_lock_timer > 0.0:
		_action_lock_timer -= delta
		if _action_lock_timer <= 0.0 and is_on_floor():
			if is_aiming:
				_travel_state(&"Aim", 0.0)
			elif is_crouching:
				_travel_state(&"Crouch", 0.0)
			else:
				_travel_state(&"Locomotion", 0.0)

	if is_reloading:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			var need: int = ammo_mag_size - ammo_mag
			var take: int = mini(need, ammo_reserve)
			ammo_mag += take
			ammo_reserve -= take
			is_reloading = false

	var combined: Vector2 = stick_input
	var kb: Vector2 = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if combined.length() < 0.01 and kb.length() > 0.01:
		combined = kb

	var stick_mag: float = clampf(combined.length(), 0.0, 1.0)
	if stick_mag < 0.01:
		_time_since_stick_release += delta
		if not walk_locked and gait_mode == GaitMode.SPRINT and _time_since_stick_release > stick_release_reset_time:
			gait_mode = GaitMode.JOG
	else:
		_time_since_stick_release = 0.0
		# Если игрок начал идти — отменяем телефон / сидение
		if is_on_phone:
			is_on_phone = false
			_travel_state(&"Locomotion", 0.0)
		elif is_crouching and _current_state == &"Crouch":
			is_crouching = false
			if camera_rig != null:
				camera_rig.is_crouching = false
			_travel_state(&"Locomotion", 0.0)

	var max_spd: float = jog_speed
	if is_crouching:
		max_spd = crouch_speed
	elif walk_locked or gait_mode == GaitMode.WALK:
		max_spd = walk_speed
	elif gait_mode == GaitMode.SPRINT:
		max_spd = sprint_speed
	elif stick_mag < 0.52:
		max_spd = walk_speed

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

			var turn_k: float = turn_k_sprint if gait_mode == GaitMode.SPRINT else turn_k_walk
			var target_yaw: float = atan2(move_dir.x, move_dir.z)
			if is_aiming:
				target_yaw = camera_rig.get_yaw_rad() + PI
			model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, target_yaw, 1.0 - exp(-turn_k * delta))
	elif is_aiming and camera_rig != null:
		var aim_yaw: float = camera_rig.get_yaw_rad() + PI
		model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, aim_yaw, 1.0 - exp(-16.0 * delta))

	var cur_h_vel: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	var rate: float = acceleration if desired_h_vel.length_squared() > cur_h_vel.length_squared() else deceleration
	cur_h_vel = cur_h_vel.move_toward(desired_h_vel, rate * delta)
	velocity.x = cur_h_vel.x
	velocity.z = cur_h_vel.z

	if not is_on_floor():
		velocity.y -= gravity * delta
		if velocity.y < -1.8 and _action_lock_timer <= 0.0:
			_travel_state(&"Fall", 0.0)
	elif velocity.y < 0.0:
		velocity.y = -0.1
		if _current_state == &"Fall":
			_travel_state(&"Locomotion", 0.0)

	move_and_slide()

	var actual_h_speed: float = Vector2(velocity.x, velocity.z).length()
	_update_animation_tree(actual_h_speed)
	_update_footsteps(delta, actual_h_speed)

	if camera_rig != null:
		camera_rig.step_camera(delta, combined, int(gait_mode), actual_h_speed, _last_move_dir)

func _update_animation_tree(h_speed: float) -> void:
	if anim_tree == null:
		return
	anim_tree.set("parameters/Locomotion/BlendSpace/blend_position", h_speed)

	var scale_val: float = 1.0
	if h_speed < 0.08:
		scale_val = 0.0 if _using_fallback_idle else 1.0
	elif h_speed <= walk_speed:
		scale_val = clampf(h_speed / maxf(walk_speed, 0.1), 0.55, 1.25)
	elif h_speed <= jog_speed:
		scale_val = clampf(h_speed / maxf(jog_speed, 0.1), 0.78, 1.22)
	else:
		scale_val = clampf(h_speed / maxf(sprint_speed, 0.1), 0.90, 1.45)

	anim_tree.set("parameters/Locomotion/TimeScale/scale", scale_val)

func _pick_anim(avail: PackedStringArray, keywords: Array[String], fallback: String) -> String:
	for kw in keywords:
		var kw_low: String = kw.to_lower()
		for a_name in avail:
			if a_name.to_lower() == kw_low:
				return a_name
		for a_name in avail:
			if kw_low in a_name.to_lower():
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
