class_name Player
extends CharacterBody3D

const MODEL_PATH: String = "res://characters/player.glb"
const AK74_MODEL_PATH: String = "res://assets/models/ak74.glb"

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

@export_group("AK-74 Weapon")
@export var ak74_fire_rate: float = 0.105
@export var ak74_reload_time: float = 2.6

@onready var model_pivot: Node3D = $Model
@onready var anim_tree: AnimationTree = $AnimationTree
@onready var camera_rig: CameraRig = $CameraRig

var spawn_position: Vector3 = Vector3(0.12, 0.02, 2.25)
var gait_mode: GaitMode = GaitMode.JOG
var walk_locked: bool = false
var stick_input: Vector2 = Vector2.ZERO

# Игровые параметры для HUD и кругового меню оружия
var hp: float = 100.0
var max_hp: float = 100.0
var armor: float = 78.0
var max_armor: float = 100.0
var money: int = 2450800
var wanted_stars: int = 3
var equipped_weapon: String = "ak74" # "ak74" или "fist"
var ammo_mag: int = 30
var ammo_mag_size: int = 30
var ammo_reserve: int = 120

var is_crouching: bool = false
var is_aiming: bool = false
var is_in_cover: bool = false
var is_reloading: bool = false
var is_on_phone: bool = false
var is_fire_held: bool = false

var _anim_player: AnimationPlayer = null
var _anim_names: Dictionary = {}
var _current_anim: String = ""
var _action_lock_timer: float = 0.0
var _melee_combo_idx: int = 0
var _melee_combo_reset: float = 0.0

var _time_since_stick_release: float = 1.0
var _last_move_dir: Vector3 = Vector3.BACK
var _footstep_timer: float = 0.0
var _was_moving: bool = false
var _reload_timer: float = 0.0
var _fire_cooldown: float = 0.0

# 3D-модель АК-74, привязка к руке и вспышка выстрела
var _model_scale: float = 1.0
var _weapon_attach: BoneAttachment3D = null
var _ak74_pivot: Node3D = null
var _skel: Skeleton3D = null
var _r_hand_idx: int = -1
var _l_hand_idx: int = -1
var _ak74_base_pos: Vector3 = Vector3.ZERO
var _ak74_kick: float = 0.0
var _muzzle_light: OmniLight3D = null
var _muzzle_timer: float = 0.0

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	floor_max_angle = deg_to_rad(max_slope_deg)
	floor_snap_length = floor_snap_dist
	floor_stop_on_slope = true
	floor_constant_speed = true

	global_position = spawn_position
	_load_player_model()
	_setup_animations()
	_update_weapon_visibility()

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
		_model_scale = target_model_height / aabb.size.y
		inst.scale = Vector3.ONE * _model_scale
		inst.position.y = -aabb.position.y * _model_scale

	_anim_player = _find_animation_player(inst)
	_attach_ak74_to_hand(inst)

func _attach_ak74_to_hand(char_root: Node3D) -> void:
	_skel = _find_skeleton(char_root)
	if _skel == null:
		return

	_r_hand_idx = _skel.find_bone("R_Hand")
	if _r_hand_idx == -1:
		_r_hand_idx = _skel.find_bone("RightHand")
	_l_hand_idx = _skel.find_bone("L_Hand")
	if _l_hand_idx == -1:
		_l_hand_idx = _skel.find_bone("LeftHand")
	if _r_hand_idx == -1:
		return

	_ak74_pivot = Node3D.new()
	_ak74_pivot.name = "AK74Pivot"
	_ak74_pivot.top_level = true
	_ak74_pivot.scale = Vector3.ONE * 0.94
	add_child(_ak74_pivot)

	var wp_packed: PackedScene = load(AK74_MODEL_PATH) as PackedScene
	if wp_packed != null:
		var ak_inst: Node3D = wp_packed.instantiate() as Node3D
		ak_inst.name = "AK74Mesh"
		# В облегчённой ak74.glb: +X = дульный срез (ствол), +Y = верх (прицел), Y=0 = низ магазина.
		# Поворот Y=-90 разворачивает ствол вдоль +Z; смещение Y=-0.195 ставит ось ствола на центр ладоней.
		ak_inst.position = Vector3(0.0, -0.195, 0.0)
		ak_inst.rotation_degrees = Vector3(0.0, -90.0, 0.0)
		_ak74_pivot.add_child(ak_inst)

	# Вспышка выстрела точно на дульном срезе
	_muzzle_light = OmniLight3D.new()
	_muzzle_light.name = "MuzzleFlash"
	_muzzle_light.position = Vector3(0.0, 0.02, 0.49)
	_muzzle_light.light_color = Color(1.0, 0.72, 0.30, 1.0)
	_muzzle_light.light_energy = 4.5
	_muzzle_light.omni_range = 5.0
	_muzzle_light.visible = false
	_ak74_pivot.add_child(_muzzle_light)

func _process(_delta: float) -> void:
	_update_ak74_two_hand_pose()

func _update_ak74_two_hand_pose() -> void:
	if _ak74_pivot == null or not _ak74_pivot.visible or _skel == null or _r_hand_idx == -1:
		return
	var p_r: Vector3 = _skel.to_global(_skel.get_bone_global_pose(_r_hand_idx).origin)
	var char_fwd: Vector3 = model_pivot.global_basis.z.normalized()
	var aim_dir: Vector3 = char_fwd

	# Привязка к ОБЕИМ рукам: ствол проходит от правой ладони (пистолетная рукоять) к левой (цевьё)
	if _l_hand_idx != -1:
		var p_l: Vector3 = _skel.to_global(_skel.get_bone_global_pose(_l_hand_idx).origin)
		var span: Vector3 = p_l - p_r
		var span_len: float = span.length()
		if span_len > 0.14:
			var hand_dir: Vector3 = span / span_len
			if hand_dir.dot(char_fwd) > 0.35:
				aim_dir = hand_dir.lerp(char_fwd, 0.30).normalized()
			else:
				# Во время бега/прыжка держим ствол ровно вперёд вдоль корпуса
				aim_dir = Vector3(char_fwd.x, -0.04, char_fwd.z).normalized()

	var z_axis: Vector3 = aim_dir
	var up_proj: Vector3 = Vector3.UP - z_axis * Vector3.UP.dot(z_axis)
	var y_axis: Vector3 = up_proj.normalized() if up_proj.length_squared() > 0.001 else Vector3.UP
	var x_axis: Vector3 = y_axis.cross(z_axis).normalized()
	var basis := Basis(x_axis, y_axis, z_axis)
	# Лёгкий подброс ствола при отдаче
	if _ak74_kick > 0.0005:
		basis = basis * Basis(Vector3.RIGHT, -_ak74_kick * 1.15)
	_ak74_pivot.global_transform = Transform3D(
		basis.scaled(Vector3.ONE * 0.94),
		p_r + z_axis * (0.14 - _ak74_kick * 0.65) + y_axis * (-0.01 + _ak74_kick * 0.10)
	)

func equip_weapon(weapon_id: String) -> void:
	if weapon_id != "ak74" and weapon_id != "fist":
		return
	equipped_weapon = weapon_id
	is_reloading = false
	if equipped_weapon == "fist":
		is_aiming = false
		if camera_rig != null:
			camera_rig.is_aiming = false
	_update_weapon_visibility()
	AudioManager.play_ui_apply(-2.0, 1.08 if weapon_id == "ak74" else 0.92)

func _update_weapon_visibility() -> void:
	if _ak74_pivot != null:
		_ak74_pivot.visible = (equipped_weapon == "ak74")

func _setup_animations() -> void:
	if anim_tree != null:
		anim_tree.active = false
	if _anim_player == null:
		return

	var avail: PackedStringArray = _anim_player.get_animation_list()
	_anim_names = {
		"idle": _pick_exact(avail, ["idle", "wait"], ""),
		"walk": _pick_exact(avail, ["walk"], ""),
		"run": _pick_exact(avail, ["run", "sprint", "jog"], ""),
		"jump": _pick_exact(avail, ["jump"], ""),
		"fall": _pick_exact(avail, ["fall"], ""),
		"fire": _pick_exact(avail, ["fire"], ""),
		"shoot": _pick_exact(avail, ["shoot"], ""),
		"phone": _pick_exact(avail, ["make_a_call_02", "make_a_call", "call"], ""),
		"sit": _pick_exact(avail, ["sit", "crouch"], ""),
		"box_01": _pick_exact(avail, ["box_01"], ""),
		"box_02": _pick_exact(avail, ["box_02"], ""),
		"box_03": _pick_exact(avail, ["box_03"], ""),
		"hit_1": _pick_exact(avail, ["hit_to_stomach"], ""),
		"hit_2": _pick_exact(avail, ["hit_to_head"], ""),
		"defeat": _pick_exact(avail, ["defeat_03", "defeat"], ""),
	}

	if _anim_names["walk"] == "" and avail.size() > 0:
		_anim_names["walk"] = avail[0]
	if _anim_names["idle"] == "":
		_anim_names["idle"] = _anim_names["walk"]
	if _anim_names["run"] == "":
		_anim_names["run"] = _anim_names["walk"]

	for key in ["idle", "walk", "run", "fall", "fire", "sit", "phone"]:
		var a_name: String = String(_anim_names[key])
		if a_name != "" and _anim_player.has_animation(a_name):
			_anim_player.get_animation(a_name).loop_mode = Animation.LOOP_LINEAR

	for key in ["jump", "shoot", "box_01", "box_02", "box_03", "hit_1", "hit_2", "defeat"]:
		var a_name: String = String(_anim_names[key])
		if a_name != "" and _anim_player.has_animation(a_name):
			_anim_player.get_animation(a_name).loop_mode = Animation.LOOP_NONE

	# Полностью убираем baked root motion (смещение кости Hip) во всех анимациях,
	# чтобы персонаж НИКОГДА не убегал от капсулы и камеры (walk/run/shoot/fire)
	var skel: Skeleton3D = _find_skeleton(model_pivot)
	var hip_rest: Vector3 = Vector3.ZERO
	if skel != null:
		var hi: int = skel.find_bone("Hip")
		if hi == -1:
			hi = skel.find_bone("Hips")
		if hi != -1:
			hip_rest = skel.get_bone_rest(hi).origin
	for key in ["idle", "walk", "run", "jump", "fall", "fire", "shoot", "phone", "box_01", "box_02", "box_03", "hit_1", "hit_2"]:
		var a_name: String = String(_anim_names.get(key, ""))
		if a_name != "" and _anim_player.has_animation(a_name):
			_strip_root_motion(_anim_player.get_animation(a_name), hip_rest)

	_play_anim("idle", 0.0, 1.0)

func _strip_root_motion(anim: Animation, rest_pos: Vector3) -> void:
	if anim == null:
		return
	for t in anim.get_track_count():
		if anim.track_get_type(t) != Animation.TYPE_POSITION_3D:
			continue
		var path_str: String = String(anim.track_get_path(t))
		if path_str.ends_with(":Hip") or path_str.ends_with(":Hips"):
			var kcount: int = anim.track_get_key_count(t)
			for k in kcount:
				anim.track_set_key_value(t, k, rest_pos)

func _play_anim(key: String, blend: float = 0.16, speed: float = 1.0, force: bool = false) -> void:
	if _anim_player == null:
		return
	var a_name: String = String(_anim_names.get(key, ""))
	if a_name == "" or not _anim_player.has_animation(a_name):
		return
	_anim_player.speed_scale = speed
	if force or _current_anim != a_name or not _anim_player.is_playing():
		_anim_player.play(a_name, blend)
		_current_anim = a_name

func _get_anim_duration(key: String, fallback: float = 0.7) -> float:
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
		_play_anim("sit", 0.2, 1.0)

func toggle_aim() -> void:
	if equipped_weapon == "fist":
		return
	is_aiming = not is_aiming
	is_on_phone = false
	if is_aiming and is_crouching:
		is_crouching = false
		if camera_rig != null:
			camera_rig.is_crouching = false
	if camera_rig != null:
		camera_rig.is_aiming = is_aiming
	AudioManager.play_ui_apply(-6.0, 1.18)
	if is_aiming:
		_play_anim("shoot", 0.16, 1.0)

func toggle_phone() -> void:
	is_on_phone = not is_on_phone
	is_aiming = false
	is_crouching = false
	if camera_rig != null:
		camera_rig.is_aiming = false
		camera_rig.is_crouching = false
	AudioManager.play_notification()
	if is_on_phone:
		_play_anim("phone", 0.2, 1.0)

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
		_action_lock_timer = minf(_get_anim_duration("jump", 0.85), 0.90)
		_play_anim("jump", 0.12, 1.15, true)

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
	var idx: int = _melee_combo_idx % 3
	_melee_combo_idx = (idx + 1) % 3
	_melee_combo_reset = 1.6

	_action_lock_timer = minf(_get_anim_duration(keys[idx], 0.72), 0.82)
	_play_anim(keys[idx], 0.12, 1.2, true)
	AudioManager.play_ui_back(-2.0, 0.82 + float(idx) * 0.08)

func fire_weapon() -> bool:
	if equipped_weapon == "fist":
		melee_attack()
		return true
	if _fire_cooldown > 0.0 or is_reloading:
		return false
	if ammo_mag <= 0:
		if ammo_reserve > 0:
			reload_weapon()
		return false

	is_on_phone = false
	ammo_mag -= 1
	_fire_cooldown = ak74_fire_rate
	_ak74_kick = 0.065
	_muzzle_timer = 0.045
	if _muzzle_light != null:
		_muzzle_light.visible = true
	if camera_rig != null:
		camera_rig.add_recoil(1.15)
	AudioManager.play_ak74_shot()
	_play_anim("fire", 0.05, 1.6, true)
	_action_lock_timer = 0.18
	return true

func reload_weapon() -> bool:
	if equipped_weapon != "ak74" or is_reloading or ammo_mag >= ammo_mag_size or ammo_reserve <= 0:
		return false
	is_reloading = true
	_reload_timer = ak74_reload_time
	AudioManager.play_rifle_reload()
	return true

func take_damage(amount: float) -> void:
	if armor > 0.0:
		var absorbed := minf(armor, amount * 0.65)
		armor -= absorbed
		amount -= absorbed
	hp = maxf(0.0, hp - amount)
	if hp <= 0.0:
		_action_lock_timer = 99.0
		_play_anim("defeat", 0.15, 1.0, true)
	else:
		_action_lock_timer = 0.6
		_play_anim("hit_1" if randf() < 0.5 else "hit_2", 0.1, 1.0, true)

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

func get_gait_label() -> String:
	match gait_mode:
		GaitMode.WALK: return "ШАГ"
		GaitMode.JOG: return "БЕГ"
		GaitMode.SPRINT: return "СПРИНТ"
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
		if gait_mode == GaitMode.JOG: interval = step_interval_jog
		elif gait_mode == GaitMode.SPRINT: interval = step_interval_sprint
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

	# Автоматическая стрельба при удержании ОГОНЬ (как в GTA 6)
	if _fire_cooldown > 0.0:
		_fire_cooldown -= delta
	if is_fire_held and equipped_weapon == "ak74" and not is_reloading:
		fire_weapon()

	# Отдача и вспышка АК-74
	if _ak74_kick > 0.001:
		_ak74_kick = lerpf(_ak74_kick, 0.0, 1.0 - exp(-22.0 * delta))
	if _muzzle_timer > 0.0:
		_muzzle_timer -= delta
		if _muzzle_timer <= 0.0 and _muzzle_light != null:
			_muzzle_light.visible = false

	if _melee_combo_reset > 0.0:
		_melee_combo_reset -= delta
		if _melee_combo_reset <= 0.0:
			_melee_combo_idx = 0

	if _action_lock_timer > 0.0:
		_action_lock_timer -= delta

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
		if is_on_phone:
			is_on_phone = false
		elif is_crouching:
			is_crouching = false
			if camera_rig != null:
				camera_rig.is_crouching = false

	var max_spd: float = jog_speed
	if is_crouching: max_spd = crouch_speed
	elif walk_locked or gait_mode == GaitMode.WALK: max_spd = walk_speed
	elif gait_mode == GaitMode.SPRINT: max_spd = sprint_speed
	elif stick_mag < 0.52: max_spd = walk_speed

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
			if is_aiming or is_fire_held:
				target_yaw = camera_rig.get_yaw_rad() + PI
			model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, target_yaw, 1.0 - exp(-turn_k * delta))
	elif (is_aiming or is_fire_held) and camera_rig != null:
		var aim_yaw: float = camera_rig.get_yaw_rad() + PI
		model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, aim_yaw, 1.0 - exp(-16.0 * delta))

	var cur_h_vel: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	var rate: float = acceleration if desired_h_vel.length_squared() > cur_h_vel.length_squared() else deceleration
	cur_h_vel = cur_h_vel.move_toward(desired_h_vel, rate * delta)
	velocity.x = cur_h_vel.x
	velocity.z = cur_h_vel.z

	if not is_on_floor():
		velocity.y -= gravity * delta
	elif velocity.y < 0.0:
		velocity.y = -0.1

	move_and_slide()

	var actual_h_speed: float = Vector2(velocity.x, velocity.z).length()
	_update_locomotion_anim(actual_h_speed)
	_update_footsteps(delta, actual_h_speed)

	if camera_rig != null:
		camera_rig.step_camera(delta, combined, int(gait_mode), actual_h_speed, _last_move_dir)

func _update_locomotion_anim(h_speed: float) -> void:
	if _action_lock_timer > 0.0:
		return
	if not is_on_floor() and velocity.y < -1.8:
		_play_anim("fall", 0.16, 1.0)
		return
	if is_on_phone:
		_play_anim("phone", 0.2, 1.0)
		return
	if is_crouching:
		_play_anim("sit", 0.2, 1.0)
		return
	if is_aiming or (equipped_weapon == "ak74" and h_speed < 0.12):
		# Используем строго in-place анимацию fire (вместо shoot, где он убегает вдаль и садится)
		_play_anim("fire" if equipped_weapon == "ak74" else "idle", 0.16, 1.0)
		return

	if h_speed < 0.12:
		_play_anim("idle", 0.20, 1.0)
	elif h_speed <= walk_speed + 0.35:
		_play_anim("walk", 0.18, clampf(h_speed / maxf(walk_speed, 0.1), 0.70, 1.25))
	elif h_speed <= jog_speed + 0.55:
		_play_anim("run", 0.16, clampf(h_speed / maxf(jog_speed, 0.1), 0.85, 1.15))
	else:
		_play_anim("run", 0.14, clampf(h_speed / maxf(jog_speed, 0.1), 1.15, 1.50))

func _pick_exact(avail: PackedStringArray, names: Array[String], fallback: String) -> String:
	for n in names:
		var nl: String = n.to_lower()
		for a in avail:
			if a.to_lower() == nl:
				return a
		for a in avail:
			if nl in a.to_lower():
				return a
	return fallback

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for ch in node.get_children():
		var res := _find_skeleton(ch)
		if res != null:
			return res
	return null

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
