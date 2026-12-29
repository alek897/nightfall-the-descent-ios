class_name Player
extends CharacterBody3D

const MODEL_PATH: String = "res://characters/player.glb"
const AK74_MODEL_PATH: String = "res://assets/models/ak74.glb"
const HOODY_MODEL_PATH: String = "res://assets/models/hoody.glb"
const CombatVFX = preload("res://scripts/CombatVFX.gd")
const CopBody = preload("res://scripts/combat/CopBody.gd")
const KillCam = preload("res://scripts/combat/KillCam.gd")
const ScreenFX = preload("res://scripts/combat/ScreenFX.gd")
const PoliceSiren = preload("res://scripts/combat/PoliceSiren.gd")

# Комбо рукопашной: окно анимации (from → to), момент удара (hit), скорость и урон
const STRIKES: Array = [
	{"anim": "box_01", "from": 0.30, "hit": 0.55, "to": 0.88, "spd": 1.5, "dmg": 18.0, "sfx": "punch", "kick": false, "heavy": false},
	{"anim": "box_02", "from": 1.58, "hit": 1.80, "to": 2.06, "spd": 1.35, "dmg": 22.0, "sfx": "punch", "kick": false, "heavy": false},
	{"anim": "idle", "from": 0.0, "hit": 0.24, "to": 0.52, "spd": 1.0, "dmg": 26.0, "sfx": "punch_heavy", "kick": true, "heavy": false},
	{"anim": "box_02", "from": 1.98, "hit": 2.24, "to": 2.62, "spd": 1.2, "dmg": 45.0, "sfx": "punch_heavy", "kick": false, "heavy": true},
]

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
@export var target_model_height: float = 2.0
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
var money: int:
	get:
		return SettingsManager.player_money
	set(value):
		SettingsManager.player_money = maxi(0, value)
		SettingsManager.save_settings()
var hit_time: float = 0.0
var vehicle: Node3D = null
var kill_time: float = 0.0
var kill_reward: int = 0
var wanted_stars: int = 0
var equipped_weapon: String = "fist" # "ak74" или "fist"
var ammo_mag: int = 30
var ammo_mag_size: int = 30
var ammo_reserve: int = 120

var is_crouching: bool = false
var is_aiming: bool = false
var is_in_cover: bool = false
var is_reloading: bool = false
var is_on_phone: bool = false
var is_fire_held: bool = false
var is_dead: bool = false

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
var reload_duration := 1.0
var reload_empty := false
var _reload_cue := 0
var _reload_timer: float = 0.0
var _fire_cooldown: float = 0.0

# Бой
var in_combat: bool = false
var _combat_scan_t: float = 0.0
var _aim_hold: float = 0.0
var _twist: float = 0.0
var _burst: int = 0
var _since_shot: float = 10.0
var _smoke_left: float = 0.0
var _smoke_step: float = 0.0
var _shot_count: int = 0
var _screen_fx: CanvasLayer = null
var _killcam_cd: float = 0.0
var _strike: Dictionary = {}
var _strike_t: float = -1.0
var _strike_done: bool = false
var _queued: bool = false
var _melee_target: Node3D = null
var _td_t: float = -1.0
var _td_hit: bool = false
var _td_thrown: bool = false
var _td_side: float = 1.0
var _waist_idx: int = -1

# 3D-модель АК-74, привязка к руке и вспышка выстрела
var _model_scale: float = 1.0
var _weapon_attach: BoneAttachment3D = null
var _ak74_pivot: Node3D = null
var _skel: Skeleton3D = null
var _r_upper_idx: int = -1
var _r_fore_idx: int = -1
var _r_hand_idx: int = -1
var _l_upper_idx: int = -1
var _l_fore_idx: int = -1
var _l_hand_idx: int = -1
var _ak74_base_pos: Vector3 = Vector3.ZERO
var _ak74_kick: float = 0.0
var _muzzle_light: OmniLight3D = null
var _ak_muzzle := Vector3.ZERO
var _muzzle_timer: float = 0.0

# Одежда из магазина (худи)
var _hoody_pivot: Node3D = null
var cap: Node = null
var glasses: Node = null
var wounds: Node = null
var gun_pose: Node = null
var has_ak := true
var god_mode := false
var _gun_slot := "ak74" # чьи патроны сейчас в ammo_mag / ammo_reserve
var _stash := Vector2i.ZERO # патроны второго ствола
var _pm_mesh: Node3D = null
var _dropped_ak: Node = null
var _torso_idx: int = -1
var _torso_rest_y: float = 0.0

func _ready() -> void:
	process_priority = 2
	collision_layer = 2
	collision_mask = 1 | 4 | 8
	floor_max_angle = deg_to_rad(max_slope_deg)
	floor_snap_length = floor_snap_dist
	floor_stop_on_slope = true
	floor_constant_speed = true

	global_position = spawn_position
	_load_player_model()
	_motion_ready()
	_setup_animations()
	_update_weapon_visibility()
	update_clothing_visibility()

	if camera_rig != null:
		camera_rig.setup(self)

	_screen_fx = ScreenFX.new()
	add_child(_screen_fx)
	var siren := PoliceSiren.new()
	siren.player = self
	add_child(siren)
	if _skel != null:
		_waist_idx = _skel.find_bone("Waist")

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
	_attach_hoody(inst)
	preload("res://scripts/police/PlayerSkins.gd").apply(inst, SettingsManager.skin)
	cap = preload("res://scripts/Cap.gd").new()
	add_child(cap)
	cap.setup(self, _skel)
	glasses = preload("res://scripts/Cap.gd").new()
	glasses.item = "glasses"
	add_child(glasses)
	glasses.setup(self, _skel)
	wounds = preload("res://scripts/Wounds.gd").new()
	add_child(wounds)
	wounds.setup(_skel)
	gun_pose = preload("res://scripts/GunPose.gd").new()
	add_child(gun_pose)
	gun_pose.setup(self)
	update_clothing_visibility()


func _attach_hoody(char_root: Node3D) -> void:
	if _skel == null:
		_skel = _find_skeleton(char_root)
	if _skel != null:
		_torso_idx = _skel.find_bone("Spine01")
		if _torso_idx == -1:
			_torso_idx = _skel.find_bone("Spine02")
		if _torso_idx == -1:
			_torso_idx = _skel.find_bone("Hip")
		if _torso_idx != -1:
			_torso_rest_y = _skel.to_global(_skel.get_bone_global_pose(_torso_idx).origin).y - global_position.y

	var hoody_packed: PackedScene = load(HOODY_MODEL_PATH) as PackedScene
	if hoody_packed == null:
		return
	_hoody_pivot = Node3D.new()
	_hoody_pivot.name = "HoodyPivot"
	model_pivot.add_child(_hoody_pivot)

	var hoody_inst: Node3D = hoody_packed.instantiate() as Node3D
	hoody_inst.name = "HoodyMesh"
	# hoody.glb экспортирована в Z-up (Y=0.846..1.670 после поворота -90 по X)
	hoody_inst.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	hoody_inst.scale = Vector3.ONE * 1.04
	hoody_inst.position = Vector3(0.0, 0.01, -0.015)
	_hoody_pivot.add_child(hoody_inst)
	update_clothing_visibility()

func update_clothing_visibility() -> void:
	if cap != null:
		cap.refresh()
	if glasses != null:
		glasses.refresh()
	preload("res://scripts/Uniform.gd").set_on(_skel, SettingsManager.owns_uniform and SettingsManager.equipped_uniform)
	if _hoody_pivot == null:
		return
	var show_hoody := false
	if SettingsManager != null:
		show_hoody = SettingsManager.owns_hoody and SettingsManager.equipped_hoody
	_hoody_pivot.visible = show_hoody

func _update_hoody_pose() -> void:
	if _hoody_pivot == null or not _hoody_pivot.visible:
		return
	if _skel != null and _torso_idx != -1:
		var cur_y: float = _skel.to_global(_skel.get_bone_global_pose(_torso_idx).origin).y - global_position.y
		var dy: float = clampf(cur_y - _torso_rest_y, -0.55, 0.25)
		_hoody_pivot.position.y = dy

func _attach_ak74_to_hand(char_root: Node3D) -> void:
	_skel = _find_skeleton(char_root)
	if _skel == null:
		return

	_r_upper_idx = _skel.find_bone("R_Upperarm")
	if _r_upper_idx == -1:
		_r_upper_idx = _skel.find_bone("RightArm")
	_r_fore_idx = _skel.find_bone("R_Forearm")
	if _r_fore_idx == -1:
		_r_fore_idx = _skel.find_bone("RightForeArm")
	_r_hand_idx = _skel.find_bone("R_Hand")
	if _r_hand_idx == -1:
		_r_hand_idx = _skel.find_bone("RightHand")

	_l_upper_idx = _skel.find_bone("L_Upperarm")
	if _l_upper_idx == -1:
		_l_upper_idx = _skel.find_bone("LeftArm")
	_l_fore_idx = _skel.find_bone("L_Forearm")
	if _l_fore_idx == -1:
		_l_fore_idx = _skel.find_bone("LeftForeArm")
	_l_hand_idx = _skel.find_bone("L_Hand")
	if _l_hand_idx == -1:
		_l_hand_idx = _skel.find_bone("LeftHand")

	_ak74_pivot = Node3D.new()
	_ak74_pivot.name = "AK74Pivot"
	_ak74_pivot.top_level = true
	_ak74_pivot.scale = Vector3.ONE * 0.92
	add_child(_ak74_pivot)

	var wp_packed: PackedScene = load(AK74_MODEL_PATH) as PackedScene
	if wp_packed != null:
		var ak_inst: Node3D = wp_packed.instantiate() as Node3D
		ak_inst.name = "AK74Mesh"
		# В облегчённой ak74.glb: +X = дульный срез, +Y = верх, Y=0 = низ магазина.
		# Поворот Y=-90 разворачивает ствол вдоль +Z; смещение Y=-0.195 выводит ствол на ось рук.
		ak_inst.position = Vector3(0.0, -0.195, 0.0)
		ak_inst.rotation_degrees = Vector3(0.0, -90.0, 0.0)
		_ak74_pivot.add_child(ak_inst)

	_pm_mesh = load("res://assets/models/makarov_pm.glb").instantiate()
	var k := 0.18 / 2.485
	var turn := Basis(Vector3.UP, PI * 0.5)
	_pm_mesh.transform = Transform3D(turn * Basis.from_scale(Vector3.ONE * k), -(turn * Vector3(0.65, -0.87, 0.0)) * k) * _pm_mesh.transform
	_pm_mesh.visible = false
	_ak74_pivot.add_child(_pm_mesh)
	_load_pm()

	# Вспышка выстрела точно на дульном срезе
	_muzzle_light = OmniLight3D.new()
	_muzzle_light.name = "MuzzleFlash"
	_muzzle_light.position = Vector3(0.0, 0.022, 0.451)
	_muzzle_light.light_color = Color(1.0, 0.72, 0.30, 1.0)
	_muzzle_light.light_energy = 4.5
	_muzzle_light.omni_range = 5.0
	_muzzle_light.visible = false
	_ak74_pivot.add_child(_muzzle_light)
	_ak_muzzle = _muzzle_light.position

func _process(delta: float) -> void:
	hit_time = maxf(0.0, hit_time - delta)
	kill_time = maxf(0.0, kill_time - delta)
	var want_aim := is_aiming or is_fire_held or _aim_hold > 0.0 or _ak74_kick > 0.001
	_aim_blend = lerpf(_aim_blend, 1.0 if want_aim else 0.0, 1.0 - exp(-delta * (17.0 if want_aim else 8.0)))
	_update_pose()
	_update_hoody_pose()

var _aim_blend: float = 0.0
var _duck := 0.0
var _jump_delay := 0.0
var _landing := 0.0
var _travel_air := 0.0
var _air_weight := 0.0
var _jumping := false
var _legs: Array = []
var _stand_shape := CapsuleShape3D.new()
var _collider: CollisionShape3D

func _motion_ready() -> void:
	_collider = get_node_or_null("CollisionShape3D")
	if _collider and _collider.shape is CapsuleShape3D:
		_collider.shape = _collider.shape.duplicate()
		_stand_shape.radius = _collider.shape.radius - .025
		_stand_shape.height = 1.76
	else: _collider = null
	if _skel == null: return
	for side in ["L","R"]:
		var a := _skel.find_bone(side+"_Thigh")
		var b := _skel.find_bone(side+"_Calf")
		var c := _skel.find_bone(side+"_Foot")
		if mini(a,mini(b,c)) >= 0: _legs.append([a,b,c,1.0 if side=="L" else -1.0])

func _room_to_stand() -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _stand_shape
	q.transform = Transform3D(Basis.IDENTITY,global_position+Vector3.UP*.93)
	q.collision_mask = 1|8
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q,1).is_empty()

func _motion_tick(dt: float) -> void:
	_landing = maxf(0.0,_landing-dt)
	if vehicle!=null: _jump_delay=0
	if not is_crouching and _duck>0.05 and is_on_floor() and not _room_to_stand():
		is_crouching = true
		if camera_rig: camera_rig.is_crouching=true
	_duck = move_toward(_duck,1.0 if is_crouching else 0.0,dt*3.5)
	if _collider:
		var cap := _collider.shape as CapsuleShape3D
		var height := 1.80-.391*smoothstep(0.0,1.0,_duck)
		if not is_equal_approx(height,cap.height):
			cap.height = height
			_collider.position.y = height*.5
	if _jump_delay>0.0:
		_jump_delay=maxf(0.0,_jump_delay-dt)
		if _jump_delay<=0.0 and is_on_floor() and _room_to_stand():
			velocity.y=jump_velocity
			_jumping=true
			AudioManager.play_footstep(_detect_floor_surface(),2)
			_action_lock_timer=.51
			_play_anim("jump",.12,1.18,true)
	if not is_on_floor():
		_travel_air+=dt
	_air_weight=move_toward(_air_weight,1.0 if _jumping or _travel_air>.1 else 0.0,dt*7.8)

func motion_y() -> float:
	return -.097*sin(PI*_landing/.29) - .047*sin(PI*_jump_delay/.115)

func _stance() -> void:
	var low := smoothstep(.0,1.0,_duck)
	var compress := .162*sin(PI*_landing/.29)+.101*sin(PI*_jump_delay/.115)
	if low+compress+_air_weight < .0001: return
	var forward := model_pivot.global_basis.z.normalized()
	var right := forward.cross(Vector3.UP)
	var hip := _skel.find_bone("Hip")
	if hip<0: return
	var base := _skel.get_bone_global_pose(hip)
	var offsets: Array[Transform3D] = []
	for leg in _legs: offsets.append(_skel.get_bone_global_pose(leg[2]))
	base.origin += _skel.global_basis.inverse()*(Vector3.DOWN*(.414*low+compress)-forward*(.093*low+.18*compress))
	_skel.set_bone_global_pose_override(hip,base,1.0,true)
	for i in _legs.size():
		var leg: Array = _legs[i]
		var foot := offsets[i]
		var side: float = leg[3]
		var goal := _skel.to_global(foot.origin) + (-right*.057+forward*.095)*side*low
		if compress+low>.001:
			_solve_two_bone_ik(leg[0],leg[1],leg[2],goal,_skel.to_global(base.origin)+forward*1.25-right*side*.38)
			var solved := _skel.get_bone_global_pose(leg[2])
			_skel.set_bone_global_pose_override(leg[2],Transform3D(foot.basis,solved.origin),1.0,true)
	var flex := .255*low+.78*compress+.065*_air_weight
	CopBody.twist_bone(_skel,_skel.find_bone("Spine01"),-right,flex)
	CopBody.twist_bone(_skel,_skel.find_bone("NeckTwist01"),right,.74*flex)


# Слой поз поверх анимации: разворот корпуса при стрейфе, хват АК, удары ногой и захват
func _update_pose() -> void:
	if _skel == null:
		return
	_skel.clear_bones_global_pose_override()
	# во время удара руки свободны — АК "за спиной"
	var hands_busy: bool = is_dead or _strike_t >= 0.0 or _td_t >= 0.0
	if _ak74_pivot != null:
		_ak74_pivot.visible = equipped_weapon != "fist" and not hands_busy
	if hands_busy and gun_pose != null and gun_pose._sling != null:
		gun_pose._sling.visible = false
	if is_dead:
		if _fall != null: _fall.apply()
		return
	if not hands_busy: _stance()
	if absf(_twist) > 0.01:
		CopBody.twist_bone(_skel, _waist_idx, Vector3.UP, _twist)
	_update_melee_pose()
	if not hands_busy:
		if gun_pose != null:
			gun_pose.apply()

func _bell(t: float, peak: float, width: float) -> float:
	var u: float = clampf(1.0 - absf(t - peak) / width, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)

# нога в заданную точку мира с весом w (ступня сохраняет свой разворот)
func _leg_ik(side: String, target: Vector3, w: float) -> void:
	var thigh: int = _skel.find_bone(side + "_Thigh")
	var calf: int = _skel.find_bone(side + "_Calf")
	var foot: int = _skel.find_bone(side + "_Foot")
	if thigh == -1 or calf == -1 or foot == -1 or w <= 0.01:
		return
	var foot_pose: Transform3D = _skel.get_bone_global_pose(foot)
	var from: Vector3 = _skel.to_global(foot_pose.origin)
	var fwd: Vector3 = model_pivot.global_basis.z.normalized()
	var pole: Vector3 = global_position + fwd * 2.0 + Vector3.UP * 1.3
	_solve_two_bone_ik(thigh, calf, foot, from.lerp(target, w), pole)

func _update_melee_pose() -> void:
	var fwd: Vector3 = model_pivot.global_basis.z.normalized()
	var lean_axis: Vector3 = Vector3.UP.cross(fwd)
	if _strike_t >= 0.0 and bool(_strike.get("kick", false)):
		var hit_at: float = (float(_strike["hit"]) - float(_strike["from"])) / float(_strike["spd"])
		var w: float = _bell(_strike_t, hit_at, 0.24)
		CopBody.twist_bone(_skel, _waist_idx, lean_axis, -0.32 * w)
		_leg_ik("R", global_position + fwd * 0.85 + Vector3.UP * 1.0, w)
	elif _td_t >= 0.0 and is_instance_valid(_melee_target):
		var grab_w: float = smoothstep(0.08, 0.22, _td_t) * (1.0 - smoothstep(0.82, 0.98, _td_t))
		var knee_w: float = _bell(_td_t, 0.5, 0.22)
		CopBody.twist_bone(_skel, _waist_idx, lean_axis, 0.28 * grab_w - 0.3 * knee_w)
		_leg_ik("R", global_position + fwd * 0.42 + Vector3.UP * 0.62, knee_w)
		if grab_w > 0.01 and _r_hand_idx != -1 and _l_hand_idx != -1:
			var chest: Vector3 = _melee_target.call("chest_point")
			var right: Vector3 = fwd.cross(Vector3.UP).normalized()
			for arm in [[_r_upper_idx, _r_fore_idx, _r_hand_idx, 1.0], [_l_upper_idx, _l_fore_idx, _l_hand_idx, -1.0]]:
				var hand_now: Vector3 = _skel.to_global(_skel.get_bone_global_pose(arm[2]).origin)
				var shoulder: Vector3 = _skel.to_global(_skel.get_bone_global_pose(arm[0]).origin)
				var goal: Vector3 = chest + Vector3.UP * 0.12 + right * (0.17 * float(arm[3]))
				_solve_two_bone_ik(arm[0], arm[1], arm[2], hand_now.lerp(goal, grab_w), shoulder + Vector3.DOWN * 0.4 + right * (0.5 * float(arm[3])))

func _update_ak74_two_hand_pose() -> void:
	if _skel == null:
		return

	if _ak74_pivot == null or not _ak74_pivot.visible or equipped_weapon == "fist":
		return
	if _r_upper_idx == -1 or _r_fore_idx == -1 or _r_hand_idx == -1:
		return

	if equipped_weapon == "pm":
		_pm_pose()
		return

	# 1. Привязываем приклад AK-74M точно к правому плечу (как на обоих фото)
	var p_r_shoulder: Vector3 = _skel.to_global(_skel.get_bone_global_pose(_r_upper_idx).origin)
	var fwd: Vector3 = model_pivot.global_basis.z.normalized().rotated(Vector3.UP, _twist)
	var char_right: Vector3 = fwd.cross(Vector3.UP).normalized()

	# При прицеливании/стрельбе слегка учитываем наклон камеры по вертикали
	var pitch_off: float = 0.0
	if (is_aiming or is_fire_held or _aim_hold > 0.0) and camera_rig != null:
		pitch_off = clampf(camera_rig.pitch_rad * 0.55, deg_to_rad(-22.0), deg_to_rad(22.0))
	var aim_dir: Vector3 = (fwd + Vector3.UP * sin(pitch_off)).normalized()
	var run: float = clampf(Vector2(velocity.x, velocity.z).length() / 5.0, 0.0, 1.0)
	var sway: float = sin(Time.get_ticks_msec() * 0.012) * run * (1.0 - _aim_blend)
	var low_dir: Vector3 = (fwd * 0.62 - char_right * 0.55 - Vector3.UP * (0.5 - sway * 0.08)).normalized()
	var z_axis: Vector3 = low_dir.slerp(aim_dir, _aim_blend).normalized()
	var up_proj: Vector3 = Vector3.UP - z_axis * Vector3.UP.dot(z_axis)
	var y_axis: Vector3 = up_proj.normalized() if up_proj.length_squared() > 0.001 else Vector3.UP
	var x_axis: Vector3 = y_axis.cross(z_axis).normalized()
	var basis := Basis(x_axis, y_axis, z_axis)
	if _ak74_kick > 0.0005:
		basis = basis * Basis(Vector3.RIGHT, -_ak74_kick * 0.95)

	# Точка упора приклада в правое плечо (ниже ключицы, без прохода через шею/голову)
	var sc: float = 0.92
	var butt_world: Vector3 = (
		p_r_shoulder
		+ Vector3.UP * (-0.068 + _ak74_kick * 0.08)
		+ char_right * (-0.012)
		+ fwd * (0.045 - _ak74_kick * 0.55)
	)
	butt_world += (Vector3.UP * (-0.14 + sway * 0.02) + fwd * 0.07 + char_right * 0.02) * (1.0 - _aim_blend)
	# В локальных координатах AK74Pivot (до scale) тыльник приклада находится в (0, -0.037, -0.451)
	var local_butt := Vector3(0.0, -0.037, -0.451) * sc
	var pivot_origin: Vector3 = butt_world - (basis * local_butt)
	var gun_xform := Transform3D(basis.scaled(Vector3.ONE * sc), pivot_origin)
	_ak74_pivot.global_transform = gun_xform

	# 2. Точные мировые координаты пистолетной рукояти и деревянного цевья из ak74.glb
	var right_grip_world: Vector3 = gun_xform * Vector3(0.0, -0.060, -0.175)
	var left_handguard_world: Vector3 = gun_xform * Vector3(0.0, -0.018, 0.145)

	# 3. Двухкостная IK для ОБЕИХ рук: правая на рукоять, левая под цевьё (1в1 как на фото)
	var r_pole_world: Vector3 = p_r_shoulder + Vector3.DOWN * 0.45 + char_right * 0.50 - fwd * 0.25
	_solve_two_bone_ik(_r_upper_idx, _r_fore_idx, _r_hand_idx, right_grip_world - z_axis * 0.055, r_pole_world)

	if _l_upper_idx != -1 and _l_fore_idx != -1 and _l_hand_idx != -1:
		var p_l_shoulder: Vector3 = _skel.to_global(_skel.get_bone_global_pose(_l_upper_idx).origin)
		var l_pole_world: Vector3 = p_l_shoulder + Vector3.DOWN * 0.50 - char_right * 0.30 - fwd * 0.18
		_solve_two_bone_ik(_l_upper_idx, _l_fore_idx, _l_hand_idx, left_handguard_world - y_axis * 0.035 - x_axis * 0.02, l_pole_world)

func _pm_pose() -> void:
	var sh: Vector3 = _skel.to_global(_skel.get_bone_global_pose(_r_upper_idx).origin)
	var fwd: Vector3 = model_pivot.global_basis.z.normalized().rotated(Vector3.UP, _twist)
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()
	var pitch := 0.0
	if (is_aiming or _aim_hold > 0.0) and camera_rig != null:
		pitch = clampf(camera_rig.pitch_rad * 0.55, -0.38, 0.38)
	var aim := (fwd + Vector3.UP * sin(pitch)).normalized()
	var low := (fwd * 0.5 - Vector3.UP * 0.85).normalized()
	var z := low.slerp(aim, _aim_blend).normalized()
	var x := Vector3.UP.cross(z).normalized()
	var y := z.cross(x).normalized()
	var basis := Basis(x, y, z)
	if _ak74_kick > 0.0005:
		basis = basis * Basis(Vector3.RIGHT, -_ak74_kick * 2.5)
	var aimed := sh - right * 0.14 + aim * 0.44 + Vector3.DOWN * 0.04
	var lowered := sh + fwd * 0.16 + Vector3.DOWN * 0.48
	var grip := lowered.lerp(aimed, _aim_blend) - aim * _ak74_kick * 0.6
	_ak74_pivot.global_transform = Transform3D(basis, grip)
	_solve_two_bone_ik(_r_upper_idx, _r_fore_idx, _r_hand_idx, grip - z * 0.05, sh + Vector3.DOWN * 0.45 + right * 0.4)
	if _aim_blend > 0.4 and _l_upper_idx != -1:
		var ls: Vector3 = _skel.to_global(_skel.get_bone_global_pose(_l_upper_idx).origin)
		_solve_two_bone_ik(_l_upper_idx, _l_fore_idx, _l_hand_idx, grip - z * 0.05 - x * -0.04 - y * 0.03, ls + Vector3.DOWN * 0.5 - right * 0.35)

func _solve_two_bone_ik(upper_idx: int, fore_idx: int, hand_idx: int, target_world: Vector3, pole_world: Vector3) -> void:
	var t_up: Transform3D = _skel.get_bone_global_pose(upper_idx)
	var t_fo: Transform3D = _skel.get_bone_global_pose(fore_idx)
	var t_ha: Transform3D = _skel.get_bone_global_pose(hand_idx)

	var p_up: Vector3 = t_up.origin
	var p_fo: Vector3 = t_fo.origin
	var p_ha: Vector3 = t_ha.origin
	var target_s: Vector3 = _skel.to_local(target_world)
	var pole_s: Vector3 = _skel.to_local(pole_world)

	var len1: float = maxf(p_up.distance_to(p_fo), 0.01)
	var len2: float = maxf(p_fo.distance_to(p_ha), 0.01)
	var to_t: Vector3 = target_s - p_up
	var dist: float = clampf(to_t.length(), 0.02, (len1 + len2) * 0.995)
	var dir_t: Vector3 = to_t.normalized()

	# Закон косинусов для угла в плече
	var cos_a: float = clampf((len1 * len1 + dist * dist - len2 * len2) / (2.0 * len1 * dist), -1.0, 1.0)
	var sin_a: float = sqrt(maxf(0.0, 1.0 - cos_a * cos_a))

	# Направление сгиба локтя (к pole-точке)
	var to_pole: Vector3 = pole_s - p_up
	var bend_axis: Vector3 = to_pole - dir_t * to_pole.dot(dir_t)
	if bend_axis.length_squared() < 0.0001:
		bend_axis = Vector3.DOWN
	else:
		bend_axis = bend_axis.normalized()

	var new_elbow: Vector3 = p_up + dir_t * (len1 * cos_a) + bend_axis * (len1 * sin_a)
	var new_hand: Vector3 = p_up + dir_t * dist

	# Поворот плеча
	var old_up_dir: Vector3 = (p_fo - p_up).normalized()
	var new_up_dir: Vector3 = (new_elbow - p_up).normalized()
	var q_up := Quaternion(old_up_dir, new_up_dir)
	var new_t_up := Transform3D(Basis(q_up) * t_up.basis, p_up)
	_skel.set_bone_global_pose_override(upper_idx, new_t_up, 1.0, true)

	# Поворот предплечья
	var old_fo_dir: Vector3 = (p_ha - p_fo).normalized()
	var new_fo_dir: Vector3 = (new_hand - new_elbow).normalized()
	var q_fo := Quaternion(old_fo_dir, new_fo_dir)
	var new_t_fo := Transform3D(Basis(q_fo) * t_fo.basis, new_elbow)
	_skel.set_bone_global_pose_override(fore_idx, new_t_fo, 1.0, true)

	# Фиксация позиции кисти точно на рукояти/цевье
	var new_t_ha := Transform3D(Basis(q_fo) * t_ha.basis, new_hand)
	_skel.set_bone_global_pose_override(hand_idx, new_t_ha, 1.0, true)

const Shotgun = preload("res://scripts/Shotgun.gd")
var has_shotgun := false
var pump_slide: Node3D
var _fall: RefCounted
var _fall_layer := 0
var _fall_mask := 0

var _ak_stats := Vector2.ZERO

# АК занимает тот же слот, что и дробовик: возвращаем модель и параметры
func _restore_ak() -> void:
	if not has_shotgun:
		return
	has_shotgun = false
	pump_slide = null
	for c in _ak74_pivot.get_children():
		if String(c.name).begins_with("Shotgun"):
			c.free()
		elif c is Node3D and not c is Light3D:
			c.visible = true
	ak74_fire_rate = _ak_stats.x
	ak74_reload_time = _ak_stats.y
	ammo_mag_size = 30
	ammo_mag = 30
	ammo_reserve = 90

func _give_shotgun() -> void:
	if not has_shotgun:
		has_shotgun = true
		has_ak = true
		for c in _ak74_pivot.get_children():
			if c is Node3D and not c is Light3D:
				c.visible = false
		var model := Shotgun.mesh()
		model.position += Vector3(0,-0.091,-0.174)
		_ak74_pivot.add_child(model)
		pump_slide = model.find_child("PumpSlide",true,false) as Node3D
		_ak_stats = Vector2(ak74_fire_rate, ak74_reload_time)
		ak74_fire_rate = 0.9
		ak74_reload_time = 2.4
		equip_weapon("ak74")
		ammo_mag_size = 8
		ammo_mag = 8
		ammo_reserve = 40
	else:
		add_ammo("ak74", 8)

func equip_weapon(weapon_id: String) -> void:
	if (weapon_id == "ak74" and not has_ak) or (weapon_id == "pm" and not SettingsManager.owns_pm):
		return
	if weapon_id != "fist":
		_use_gun(weapon_id)
	equipped_weapon = weapon_id
	is_reloading = false
	if equipped_weapon == "fist":
		is_aiming = false
		if camera_rig != null:
			camera_rig.is_aiming = false
	_update_weapon_visibility()
	if gun_pose != null: gun_pose.change_weapon()

func _use_gun(id: String) -> void:
	if id == _gun_slot:
		return
	var other := _stash
	_stash = Vector2i(ammo_mag, ammo_reserve)
	ammo_mag = other.x
	ammo_reserve = other.y
	_gun_slot = id
	ammo_mag_size = 8 if id == "pm" or has_shotgun else 30

func add_ammo(id: String, n: int) -> void:
	if id == _gun_slot:
		ammo_reserve += n
	else:
		_stash.y += n
		if id == "pm" and _stash.x == 0:
			var m := mini(8, _stash.y)
			_stash = Vector2i(m, _stash.y - m)
	save_pm()

func save_pm() -> void:
	var a := Vector2i(ammo_mag, ammo_reserve) if _gun_slot == "pm" else _stash
	SettingsManager.pm_ammo = a.x + a.y
	SettingsManager.save_settings()

func _load_pm() -> void:
	var total: int = SettingsManager.pm_ammo
	_stash = Vector2i(mini(total, 8), maxi(total - 8, 0))

# дробь: ещё 7 лучей с разбросом
func _pellets(cam: Camera3D) -> void:
	var center := get_viewport().get_visible_rect().size * 0.5
	var from := cam.project_ray_origin(center)
	var forward := cam.project_ray_normal(center)
	for i in 7:
		var dir := (forward + Vector3(randf_range(-0.05, 0.05), randf_range(-0.04, 0.04), randf_range(-0.05, 0.05))).normalized()
		var res: Dictionary = CombatVFX.resolve_ray(get_world_3d().direct_space_state, from, from + dir * 30.0, 1 | 4, [get_rid()])
		if res.is_empty():
			continue
		var col: Object = res["collider"]
		if col != null and (col.is_in_group("police") or col.is_in_group("infected")) and col.has_method("take_damage") and col.get("hp") > 0.0:
			col.call("take_damage", 14.0, false, res["position"], dir)
			if col.get("hp") <= 0.0:
				_on_kill(col)
		elif col != null and col.has_method("on_shot"):
			col.call("on_shot", res["position"], dir)

func collect(kind: String) -> void:
	var msg := ""
	if kind == "ak74":
		_restore_ak()
	if kind == "shotgun":
		_give_shotgun()
		msg = "ДРОБОВИК И ПАТРОНЫ"
	elif kind == "ak74":
		has_ak = true
		_dropped_ak = null
		equip_weapon("ak74")
		msg = "АК-74 ПОДОБРАН"
	elif kind == "pm":
		if not SettingsManager.owns_pm:
			SettingsManager.owns_pm = true
			add_ammo("pm", 16)
			msg = "ПМ ТЕПЕРЬ ВАШ (ИНВЕНТАРЬ)"
		else:
			add_ammo("pm", 8)
			msg = "+8 ПАТР. ПМ"
	else:
		var n := randi_range(8, 16)
		add_ammo("pm", n)
		msg = "+%d ПАТР. ПМ" % n
	AudioManager.play_ui_apply(-4.0, 1.1)
	var tc := get_tree().current_scene.get_node_or_null("TouchControls")
	if tc != null:
		tc._show_toast(msg, 1.6)

## удар копа во время стрельбы выбивает автомат
func melee_from_cop(from: Vector3) -> void:
	if is_dead or god_mode or equipped_weapon != "ak74" or vehicle != null:
		return
	if (is_fire_held or _since_shot < 1.5) and randf() < 0.6:
		drop_ak(from)

func drop_ak(from: Vector3) -> void:
	if not has_ak:
		return
	has_ak = false
	is_fire_held = false
	var away := global_position - from
	away.y = 0.0
	away = away.normalized() * 2.5 if away.length() > 0.1 else -model_pivot.global_basis.z * 2.5
	_dropped_ak = preload("res://scripts/Pickup.gd").drop(get_parent(), "ak74", global_position + Vector3.UP * 1.3, away + Vector3.UP * 1.5)
	equip_weapon("fist")

func _update_weapon_visibility() -> void:
	if _ak74_pivot != null:
		var ak := _ak74_pivot.get_node_or_null("AK74Mesh")
		if ak != null:
			ak.visible = equipped_weapon != "pm" and not has_shotgun
		for part in _ak74_pivot.get_children():
			if part is Node3D and String(part.name).begins_with("Shotgun"):
				part.visible = has_shotgun and equipped_weapon == "ak74"
		if _pm_mesh != null:
			_pm_mesh.visible = equipped_weapon == "pm"
		if _muzzle_light != null:
			_muzzle_light.position = Vector3(0.0, 0.085, 0.16) if equipped_weapon == "pm" else (Vector3(0,0.014,0.616) if has_shotgun else _ak_muzzle)
	if _ak74_pivot != null:
		_ak74_pivot.visible = (equipped_weapon != "fist")
	if equipped_weapon == "fist" and _skel != null:
		_skel.clear_bones_global_pose_override()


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
		"dig": _pick_exact(avail, ["dig"], ""),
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

	for key in ["jump", "shoot", "dig", "box_01", "box_02", "box_03", "hit_1", "hit_2", "defeat"]:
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
	for key in ["idle", "walk", "run", "jump", "fall", "fire", "shoot", "dig", "phone", "box_01", "box_02", "box_03", "hit_1", "hit_2"]:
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
	if is_dead or vehicle!=null or not is_on_floor() or _jump_delay>0: return
	if is_crouching and not _room_to_stand(): return
	is_crouching = not is_crouching
	is_on_phone = false
	if camera_rig != null:
		camera_rig.is_crouching = is_crouching
	AudioManager.play_crouch()
	if not is_crouching: is_in_cover=false

func toggle_aim() -> void:
	if equipped_weapon == "fist":
		return
	is_aiming = not is_aiming
	is_on_phone = false
	if camera_rig != null:
		camera_rig.is_aiming = is_aiming
	AudioManager.play_ui_apply(-6.0, 1.18)
	if is_aiming:
		_play_anim("idle", 0.16, 1.0)

func toggle_phone() -> void:
	if not is_on_phone: equip_weapon("fist")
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
	if not is_on_floor() or is_dead or vehicle!=null or _jump_delay>0 or _td_t>=0 or _strike_t>=0: return
	if not _room_to_stand(): return
	is_crouching=false
	is_in_cover=false
	is_on_phone=false
	if camera_rig: camera_rig.is_crouching=false
	_jump_delay=.115

func melee_attack() -> void:
	if is_dead or vehicle != null or _td_t >= 0.0:
		return
	if _strike_t >= 0.0:
		_queued = true
		return
	is_on_phone = false
	is_aiming = false
	is_crouching = false
	if camera_rig != null:
		camera_rig.is_crouching = false
	_melee_target = _find_melee_target(3.2)
	if _melee_target != null and not _melee_target.is_in_group("infected") and equipped_weapon == "fist" and float(_melee_target.get("hp")) <= 45.0:
		_start_takedown()
	else:
		_start_strike()

func _find_melee_target(reach: float) -> Node3D:
	var best: Node3D = null
	var best_score: float = INF
	var fwd: Vector3 = model_pivot.global_basis.z.normalized()
	for node in get_tree().get_nodes_in_group("police")+get_tree().get_nodes_in_group("infected"):
		var cop := node as Node3D
		if cop == null or not cop.visible or not cop.has_method("melee_hit") or float(cop.get("hp")) <= 0.0:
			continue
		var to: Vector3 = cop.global_position - global_position
		if absf(to.y) > 1.2:
			continue
		to.y = 0.0
		var d: float = to.length()
		if d > reach:
			continue
		var score: float = d - fwd.dot(to.normalized()) * 0.8
		if score < best_score:
			best_score = score
			best = cop
	return best

func _start_strike() -> void:
	var idx: int = _melee_combo_idx % STRIKES.size()
	_strike = STRIKES[idx]
	_melee_combo_idx = (idx + 1) % STRIKES.size()
	_melee_combo_reset = 1.6
	_strike_t = 0.0
	_strike_done = false
	_queued = false
	var spd: float = _strike["spd"]
	_action_lock_timer = (float(_strike["to"]) - float(_strike["from"])) / spd
	_play_anim(String(_strike["anim"]), 0.08, spd, true)
	if _anim_player != null and float(_strike["from"]) > 0.0:
		_anim_player.seek(float(_strike["from"]), true)
	AudioManager.play_sfx("whoosh", -7.0)

func _update_strike(delta: float) -> void:
	_strike_t += delta
	var spd: float = _strike["spd"]
	var hit_at: float = (float(_strike["hit"]) - float(_strike["from"])) / spd
	var end_at: float = (float(_strike["to"]) - float(_strike["from"])) / spd
	if not _strike_done and _strike_t >= hit_at:
		_strike_done = true
		_resolve_hit()
	if _queued and _strike_done and _strike_t >= hit_at + 0.09:
		_strike_t = -1.0
		melee_attack()
		return
	if _strike_t >= end_at:
		_strike_t = -1.0
		_action_lock_timer = 0.0

func _resolve_hit() -> void:
	if not is_instance_valid(_melee_target) or float(_melee_target.get("hp")) <= 0.0:
		_melee_target = _find_melee_target(1.8)
	if _melee_target == null:
		return
	var to: Vector3 = _melee_target.global_position - global_position
	to.y = 0.0
	if to.length() > 1.75:
		return
	var dir: Vector3 = to.normalized() if to.length() > 0.01 else model_pivot.global_basis.z
	var heavy: bool = _strike["heavy"]
	var kick: bool = _strike["kick"]
	var at: Vector3 = _melee_target.call("head_point")
	if kick:
		at = _melee_target.call("chest_point")
	at -= dir * 0.12
	hit_time = 0.18
	AudioManager.play_at(String(_strike["sfx"]), at, 3.0)
	if heavy or randf() < 0.45:
		CombatVFX.spawn_blood_burst(get_parent(), at, -dir, dir)
	if camera_rig != null:
		camera_rig.add_shake(0.75 if heavy else 0.42)
		camera_rig.punch_in(6.0 if heavy else 3.0)
	_hit_stop(0.11 if heavy else 0.055)
	_melee_target.call("melee_hit", float(_strike["dmg"]), heavy, dir, at)
	if float(_melee_target.get("hp")) <= 0.0:
		_on_kill(_melee_target)

# короткая "заморозка" кадра на ударе
func _hit_stop(duration: float) -> void:
	if Engine.time_scale < 0.9:
		return
	Engine.time_scale = 0.08
	get_tree().create_timer(duration, true, false, true).timeout.connect(_end_hit_stop)

func _end_hit_stop() -> void:
	# не трогаем замедление убийства / кино-камеры
	if Engine.time_scale < 0.1:
		Engine.time_scale = 1.0

# Добивание, как в референсе: захват → колено → бросок на землю
func _start_takedown() -> void:
	_td_t = 0.0
	_td_hit = false
	_td_thrown = false
	_td_side = 1.0 if randf() < 0.5 else -1.0
	_strike_t = -1.0
	_queued = false
	_melee_combo_idx = 0
	_action_lock_timer = 1.25
	_play_anim("idle", 0.1, 1.0, true)
	_melee_target.call("grab", self)
	AudioManager.play_sfx("whoosh", -4.0, 0.8)

func _update_takedown(delta: float) -> void:
	if not is_instance_valid(_melee_target):
		_td_t = -1.0
		_action_lock_timer = 0.0
		return
	_td_t += delta
	var to: Vector3 = _melee_target.global_position - global_position
	to.y = 0.0
	var dir: Vector3 = to.normalized() if to.length() > 0.05 else model_pivot.global_basis.z
	if not _td_thrown:
		_melee_target.call("set_bend", smoothstep(0.2, 0.52, _td_t))
	if not _td_hit and _td_t >= 0.5:
		_td_hit = true
		var at: Vector3 = _melee_target.call("head_point")
		AudioManager.play_at("punch_heavy", at, 4.0)
		AudioManager.play_at("cop_pain", at, 2.0)
		CombatVFX.spawn_blood_burst(get_parent(), at, -dir, dir)
		hit_time = 0.18
		if camera_rig != null:
			camera_rig.add_shake(0.65)
			camera_rig.punch_in(5.0)
		_hit_stop(0.1)
	if not _td_thrown and _td_t >= 0.86:
		_td_thrown = true
		_melee_target.call("execute", dir.rotated(Vector3.UP, 1.3 * _td_side))
		AudioManager.play_sfx("whoosh", -3.0, 0.9)
		if camera_rig != null:
			camera_rig.add_shake(0.5)
		_on_kill(_melee_target)
	if _td_t >= 1.25:
		_td_t = -1.0
		_action_lock_timer = 0.0

func _cancel_melee() -> void:
	_strike_t = -1.0
	_td_t = -1.0
	_queued = false
	_melee_target = null

# скорость и разворот во время удара: рывок к цели
func _melee_motion(delta: float) -> Vector3:
	var fwd: Vector3 = model_pivot.global_basis.z.normalized()
	var alive: bool = is_instance_valid(_melee_target) and (float(_melee_target.get("hp")) > 0.0 or _td_t >= 0.0)
	if not alive:
		return fwd * 1.3 if _strike_t >= 0.0 and not _strike_done else Vector3.ZERO
	var to: Vector3 = _melee_target.global_position - global_position
	to.y = 0.0
	var d: float = to.length()
	if d < 0.01 or d > 3.6:
		return Vector3.ZERO
	var dir: Vector3 = to / d
	var face: Vector3 = dir
	if _td_thrown:
		face = dir.rotated(Vector3.UP, 0.9 * _td_side)
	model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, atan2(face.x, face.z), 1.0 - exp(-18.0 * delta))
	if _td_t >= 0.0:
		if _td_t < 0.22:
			return dir * clampf((d - 0.68) / maxf(0.22 - _td_t, 0.04), -2.0, 6.5)
		return Vector3.ZERO
	var want: float = 1.15 if bool(_strike["kick"]) else 0.95
	var hit_at: float = (float(_strike["hit"]) - float(_strike["from"])) / float(_strike["spd"])
	if d > want and not _strike_done:
		return dir * minf((d - want) / maxf(hit_at - _strike_t, 0.04), 7.5)
	if d < 0.7:
		return -dir * 1.2
	return Vector3.ZERO

# кто-то из копов в бою рядом?
func _scan_combat(delta: float) -> void:
	_combat_scan_t -= delta
	if _combat_scan_t > 0.0:
		return
	_combat_scan_t = 0.3
	in_combat = false
	for enemy in get_tree().get_nodes_in_group("infected"):
		if global_position.distance_squared_to(enemy.position)<484:
			in_combat=true
			return
	for node in get_tree().get_nodes_in_group("police"):
		var cop := node as Node3D
		if cop != null and cop.visible and bool(cop.get("is_aggro")) and float(cop.get("hp")) > 0.0:
			if cop.global_position.distance_to(global_position) < 30.0:
				in_combat = true
				return

func _is_fighting() -> bool:
	if equipped_weapon == "fist":
		return false
	return is_aiming or is_fire_held or _aim_hold > 0.0 or (in_combat and gait_mode != GaitMode.SPRINT)

# режимы камеры: кадрирование, доворот на противника в рукопашной
func _update_camera_flags() -> void:
	if camera_rig == null:
		return
	var armed: bool = equipped_weapon != "fist"
	camera_rig.is_aiming = is_aiming and not is_dead
	camera_rig.is_firing = armed and not is_dead and (is_fire_held or _aim_hold > 0.0)
	camera_rig.is_armed = armed
	camera_rig.hold_yaw = armed and in_combat
	var target: Node3D = null
	if not is_dead and equipped_weapon == "fist":
		if _strike_t >= 0.0 or _td_t >= 0.0:
			target = _melee_target if is_instance_valid(_melee_target) else null
		elif in_combat:
			target = _find_melee_target(2.6)
	camera_rig.in_melee = not is_dead and equipped_weapon == "fist" and (target != null or _strike_t >= 0.0)
	camera_rig.lock_strength = 0.0
	if target != null:
		var to: Vector3 = target.global_position - global_position
		to.y = 0.0
		if to.length() > 0.2:
			var side: float = -0.8 * _td_side if _td_t >= 0.0 else 0.22
			var look: Vector3 = to.normalized().rotated(Vector3.UP, side)
			camera_rig.lock_yaw = atan2(-look.x, -look.z)
			camera_rig.lock_strength = 6.0 if _td_t >= 0.0 else 2.6

func fire_weapon() -> bool:
	if gun_pose != null and gun_pose.draw_t > 0.0:
		return false
	if equipped_weapon == "fist":
		melee_attack()
		return true
	if is_reloading and has_shotgun and equipped_weapon == "ak74" and ammo_mag > 0 and _fire_cooldown <= 0.0 and not is_dead:
		is_reloading = false
	if _fire_cooldown > 0.0 or is_reloading or is_dead:
		return false
	# во время кино-камеры не стреляем
	if camera_rig != null and vehicle == null and get_viewport().get_camera_3d() != camera_rig.camera:
		return false
	if ammo_mag <= 0:
		if ammo_reserve > 0 and not (has_shotgun and equipped_weapon == "ak74"):
			reload_weapon()
		return false

	is_on_phone = false
	ammo_mag -= 1
	var pm := equipped_weapon == "pm"
	_fire_cooldown = 0.28 if pm else ak74_fire_rate
	_ak74_kick = 0.082 if pm else (0.108 if has_shotgun else 0.053)
	_muzzle_timer = 0.045
	_aim_hold = 0.9
	_since_shot = 0.0
	_burst += 1
	_shot_count += 1
	if _muzzle_light != null:
		_muzzle_light.visible = true
	if camera_rig != null:
		camera_rig.add_recoil(1.35 if pm else (2.2 if has_shotgun else 0.84 + minf(_burst * 0.045, 0.38)))
		camera_rig.add_shake(0.105 if not has_shotgun or pm else 0.21)
		camera_rig.yaw_rad += deg_to_rad(randf_range(-0.22, 0.22))
	Input.vibrate_handheld(10)
	if pm:
		AudioManager.play_pm_shot()
		save_pm()
	elif has_shotgun:
		Shotgun.sound(self, "shot")
	else:
		AudioManager.play_ak74_shot()
	_action_lock_timer = 0.05
	# GTA 6 стрельба: рейкаст строго из центра перекрестия, трассер — из дула АК-74М
	var vfx_root: Node = get_parent()
	var muzzle_pos: Vector3 = _muzzle_light.global_position if _muzzle_light != null else (global_position + Vector3(0.0, 1.35, 0.0))
	var cam: Camera3D = get_viewport().get_camera_3d()
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var hit_end: Vector3 = muzzle_pos + model_pivot.global_basis.z.normalized() * 35.0
	var shot_dir: Vector3 = model_pivot.global_basis.z.normalized()
	var hit_cop: bool = false

	if cam != null and space != null:
		var center: Vector2 = get_viewport().get_visible_rect().size * 0.5
		var ray_origin: Vector3 = cam.project_ray_origin(center)
		var ray_dir: Vector3 = cam.project_ray_normal(center)
		# начинаем луч на уровне персонажа, чтобы не цеплять то, что позади него
		ray_origin += ray_dir * maxf(0.0, (global_position + Vector3.UP * 1.4 - ray_origin).dot(ray_dir))
		var res: Dictionary = CombatVFX.resolve_ray(space, ray_origin, ray_origin + ray_dir * 60.0, 1 | 4, [get_rid()])
		shot_dir = ray_dir
		if not res.is_empty():
			hit_end = res["position"]
			var hit_n: Vector3 = res["normal"]
			var col: Object = res["collider"]
			if col != null and (col.is_in_group("police") or col.is_in_group("infected")) and col.has_method("take_damage") and col.get("hp") > 0.0:
				hit_cop = true
				var is_head: bool = col.call("is_head_hit", hit_end)
				CombatVFX.spawn_blood_burst(vfx_root, hit_end, hit_n, ray_dir)
				AudioManager.play_at("impact_flesh", hit_end, 2.0)
				col.call("take_damage", 20.0 if pm else 25.0, is_head, hit_end, ray_dir)
				hit_time = 0.18
				if col.get("hp") <= 0.0:
					_on_kill(col)
			else:
				if col != null and col.has_method("on_shot"):
					col.call("on_shot", hit_end, ray_dir)
				else:
					CombatVFX.bullet_impact(vfx_root, res, ray_dir)
		else:
			hit_end = ray_origin + ray_dir * 35.0

	if has_shotgun and not pm and cam != null:
		_pellets(cam)

	var flash_dir: Vector3 = (hit_end - muzzle_pos).normalized()
	if flash_dir.dot(shot_dir) < 0.6:
		flash_dir = shot_dir
	CombatVFX.muzzle(vfx_root, muzzle_pos, flash_dir)
	if cam != null:
		CombatVFX.shell(vfx_root, muzzle_pos - flash_dir * 0.4, cam.global_basis.x)
	if _shot_count % 2 == 0:
		CombatVFX.spawn_tracer(vfx_root, muzzle_pos, hit_end)

	if not hit_cop:
		for cop in get_tree().get_nodes_in_group("police"):
			if cop != null and cop.has_method("trigger_aggro") and cop.global_position.distance_to(global_position) < 35.0:
				cop.call("trigger_aggro", 2)
	return true

func reload_weapon() -> bool:
	if is_dead or (gun_pose != null and gun_pose.draw_t > 0.0) or equipped_weapon == "fist" or is_reloading or ammo_mag >= ammo_mag_size or ammo_reserve <= 0:
		return false
	if has_shotgun and equipped_weapon == "ak74" and _fire_cooldown > 0.2:
		return false
	is_reloading = true
	reload_empty = ammo_mag == 0
	reload_duration = ak74_reload_time
	if equipped_weapon == "pm":
		reload_duration = 1.78 if reload_empty else 1.4
	elif has_shotgun:
		reload_duration = 0.64
	else:
		reload_duration = 2.32 if reload_empty else 1.86
	_reload_timer = reload_duration
	_reload_cue = 0
	if gun_pose != null:
		gun_pose.begin_reload()
	if has_shotgun and equipped_weapon == "ak74":
		AudioManager.play_sfx("whoosh",-17.0)
	else:
		AudioManager.play_sfx("whoosh", -14.0, 1.18)
	return true

# подъём на ступеньки до 45 см
func _try_step_up(delta: float) -> void:
	if not is_on_floor() or velocity.y > 0.0:
		return
	var motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	if motion.length() < 0.001 or not test_move(global_transform, motion):
		return
	var up := global_transform.translated(Vector3.UP * 0.45)
	var ahead := motion.normalized() * maxf(motion.length(), 0.25)
	if test_move(global_transform, Vector3.UP * 0.45) or test_move(up, ahead):
		return
	var down := KinematicCollision3D.new()
	if test_move(up.translated(ahead), Vector3.DOWN * 0.45, down) and down.get_normal().y > 0.7:
		global_position += Vector3.UP * (0.45 + down.get_travel().y + 0.02) + motion

func _on_kill(victim: Object) -> void:
	var v := victim as Node3D
	if v.is_in_group("infected"): return
	kill_reward = 25000 if v.is_in_group("omon") else 15000
	kill_time = 0.9
	ammo_reserve += 30
	Input.vibrate_handheld(35)
	# последний противник рядом — киношная камера, иначе короткое замедление
	var last: bool = true
	for node in get_tree().get_nodes_in_group("police"):
		var cop := node as Node3D
		if cop != null and cop != v and cop.visible and bool(cop.get("is_aggro")) and float(cop.get("hp")) > 0.0:
			if cop.global_position.distance_to(global_position) < 35.0:
				last = false
				break
	if last and _killcam_cd <= 0.0 and _td_t < 0.0 and vehicle == null:
		_killcam_cd = 12.0
		var kc := KillCam.new()
		get_parent().add_child(kc)
		kc.start(v, global_position)
	else:
		Engine.time_scale = 0.35
		get_tree().create_timer(0.3, true, false, true).timeout.connect(_end_kill_slowmo)

# не сбиваем замедление киношной камеры, если она уже началась
func _end_kill_slowmo() -> void:
	if not get_tree().has_group("killcam"):
		Engine.time_scale = 1.0

func take_damage(amount: float) -> void:
	if is_dead or god_mode or _td_t >= 0.0:
		return
	if _screen_fx != null:
		_screen_fx.hurt(clampf(amount * 0.07, 0.22, 0.6))
	if camera_rig != null:
		camera_rig.add_shake(clampf(amount * 0.055, 0.18, 0.5))
	var heavy_blow: bool = amount >= 6.0
	# сильный удар может сбить кепку
	if heavy_blow and cap != null and randf() < 0.4:
		cap.knock_off(Vector3(randf_range(-1.5, 1.5), 0.0, randf_range(-1.5, 1.5)))
	if heavy_blow and glasses != null and randf() < 0.55:
		glasses.knock_off(Vector3(randf_range(-1.8, 1.8), 0.0, randf_range(-1.8, 1.8)))
	if armor > 0.0:
		var absorbed := minf(armor, amount * 0.65)
		armor -= absorbed
		amount -= absorbed
	hp = maxf(0.0, hp - amount)
	if hp <= 0.0:
		is_dead = true
		if cap != null:
			cap.knock_off(-model_pivot.global_basis.z.normalized() * 1.2)
		if glasses != null:
			glasses.knock_off(model_pivot.global_basis.z.normalized() * 1.0)
		is_fire_held = false
		is_aiming = false
		_cancel_melee()
		if camera_rig != null:
			camera_rig.is_aiming = false
		_action_lock_timer = 99.0
		is_reloading = false
		var rag := preload("res://scripts/combat/Ragdoll.gd").new()
		if vehicle == null and rag.setup(_skel,global_position.y):
			_fall = rag
			_fall_layer = collision_layer
			_fall_mask = collision_mask
			collision_layer = 0
			collision_mask = 0
			if _anim_player: _anim_player.pause()
			rag.inherit_motion(velocity)
			rag.push("chest",-model_pivot.global_basis.z)
			velocity = Vector3.ZERO
		else:
			_play_anim("defeat", 0.15, 1.0, true)
		AudioManager.play_sfx("player_pain", 0.0, 0.85)
	else:
		if randf() < (0.8 if heavy_blow else 0.3):
			AudioManager.play_sfx("player_pain", -5.0)
		# пули не сбивают анимацию, а вот удар кулаком/ногой — да
		if heavy_blow and _strike_t < 0.0:
			_action_lock_timer = 0.3
			_play_anim("hit_1" if randf() < 0.5 else "hit_2", 0.1, 1.6, true)

## пуля попала в игрока
func bullet_wound(at: Vector3, dir: Vector3) -> void:
	if god_mode or vehicle != null or wounds == null:
		return
	wounds.add_wound(at, dir)
	CombatVFX.spawn_blood_burst(get_parent(), at, -dir, dir)

func use_medkit() -> bool:
	if hp >= max_hp:
		return false
	hp = minf(max_hp, hp + 30.0)
	AudioManager.play_ui_apply(-2.0, 1.08)
	return true

func loot_cop(cop: Node3D) -> String:
	if is_dead or cop == null or not cop.has_method("loot_body"):
		return ""
	is_on_phone = false
	is_aiming = false
	is_fire_held = false
	if camera_rig != null:
		camera_rig.is_aiming = false
	var to_c: Vector3 = cop.global_position - global_position
	to_c.y = 0.0
	if to_c.length_squared() > 0.01:
		model_pivot.rotation.y = atan2(to_c.x, to_c.z)
	# Плавно садимся и включаем анимацию dig у тела копа
	_action_lock_timer = 1.65
	_play_anim("dig", 0.18, 1.2, true)
	AudioManager.play_crouch()
	var msg: String = String(cop.call("loot_body", self))
	AudioManager.play_ui_apply(-2.0, 1.12)
	return msg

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
	if get_parent().has_meta("quarantine"): return "grit"
	if get_parent().has_meta("kvartal"):
		if get_meta("under_roof",false): return "tile"
		if absf(global_position.z-56.7)<1.2: return "paving"
		return "asphalt"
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

func respawn() -> void:
	_jumping=false
	_jump_delay=0.0
	_landing=0.0
	_duck=0.0
	_travel_air=0.0
	_air_weight=0.0
	_restore_ak()
	if _fall != null:
		_fall = null
		collision_layer = _fall_layer
		collision_mask = _fall_mask
		_skel.clear_bones_global_pose_override()
		_skel.reset_bone_poses()
	is_crouching = false
	is_in_cover = false
	if camera_rig != null:
		camera_rig.is_crouching = false
		camera_rig.is_aiming = false
	is_dead = false
	if is_instance_valid(_dropped_ak):
		_dropped_ak.queue_free()
	has_ak = true
	if equipped_weapon != "fist":
		equipped_weapon = "fist"
		_update_weapon_visibility()
	_gun_slot = "ak74"
	ammo_mag_size = 30
	_load_pm()
	if cap != null:
		cap.refresh()
	if glasses != null:
		glasses.refresh()
	if wounds != null:
		wounds.clear()
	Engine.time_scale = 1.0
	is_aiming = false
	is_on_phone = false
	kill_time = 0.0
	hp = max_hp
	armor = max_armor * 0.78
	wanted_stars = 0
	ammo_mag = ammo_mag_size
	ammo_reserve = 120
	is_reloading = false
	is_fire_held = false
	_action_lock_timer = 0.0
	_cancel_melee()
	_aim_hold = 0.0
	_twist = 0.0
	global_position = spawn_position
	velocity = Vector3.ZERO
	_play_anim("idle", 0.1, 1.0, true)
	for cop in get_tree().get_nodes_in_group("police"):
		if cop != null and cop.has_method("reset_peaceful"):
			cop.call("reset_peaceful")

func _physics_process(delta: float) -> void:
	if is_dead:
		if _fall != null:
			_fall.step(delta,get_world_3d().direct_space_state)
			var hip: Vector3 = _fall.hip_pos()
			global_position = Vector3(hip.x,_fall.floor_y,hip.z)
			_update_camera_flags()
			if camera_rig: camera_rig.step_camera(delta,Vector2.ZERO,0,0.0,_last_move_dir)
			return
		velocity.x = lerpf(velocity.x, 0.0, 1.0 - exp(-10.0 * delta))
		velocity.z = lerpf(velocity.z, 0.0, 1.0 - exp(-10.0 * delta))
		if not is_on_floor():
			velocity.y -= gravity * delta
		move_and_slide()
		_update_camera_flags()
		if camera_rig != null:
			camera_rig.step_camera(delta, Vector2.ZERO, 0, 0.0, _last_move_dir)
		return
	if global_position.y < respawn_min_y:
		global_position = spawn_position
		velocity = Vector3.ZERO

	# Автоматическая стрельба при удержании ОГОНЬ (как в GTA 6)
	if _fire_cooldown > 0.0:
		_fire_cooldown -= delta
	if is_fire_held and not has_shotgun and equipped_weapon == "ak74" and not is_reloading:
		fire_weapon()

	_aim_hold = maxf(0.0, _aim_hold - delta)
	_killcam_cd = maxf(0.0, _killcam_cd - delta)
	_since_shot += delta
	_scan_combat(delta)
	# дымок из ствола после очереди
	if _since_shot > 0.16 and _burst > 0:
		if _burst >= 3:
			_smoke_left = 1.1
		_burst = 0
	if _smoke_left > 0.0 and _muzzle_light != null and equipped_weapon != "fist":
		_smoke_left -= delta
		_smoke_step -= delta
		if _smoke_step <= 0.0:
			_smoke_step = 0.085
			CombatVFX.barrel_smoke(get_parent(), _muzzle_light.global_position)
	if _strike_t >= 0.0:
		_update_strike(delta)
	if _td_t >= 0.0:
		_update_takedown(delta)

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
		if has_shotgun and equipped_weapon == "ak74":
			if _reload_cue == 0 and _reload_timer <= 0.31:
				_reload_cue = 1
				Shotgun.sound(self,"reload")
		else:
			var phase := 1.0 - _reload_timer / reload_duration
			if _reload_cue == 0 and phase >= 0.20:
				AudioManager.play_sfx("detach", -3.0)
				_reload_cue = 1
			if _reload_cue == 1 and phase >= 0.69:
				AudioManager.play_sfx("insert", -1.0)
				_reload_cue = 2
			if _reload_cue == 2 and reload_empty and phase >= 0.83:
				AudioManager.play_sfx("snap", -2.0)
				_reload_cue = 3
		if _reload_timer <= 0.0:
			var need: int = ammo_mag_size - ammo_mag
			var take: int = mini(1 if has_shotgun and equipped_weapon == "ak74" else need, ammo_reserve)
			ammo_mag += take
			ammo_reserve -= take
			is_reloading = has_shotgun and equipped_weapon == "ak74" and ammo_mag < ammo_mag_size and ammo_reserve > 0
			if is_reloading:
				_reload_timer += reload_duration
				_reload_cue = 0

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

	var max_spd: float = jog_speed
	if is_crouching: max_spd = crouch_speed
	elif walk_locked or gait_mode == GaitMode.WALK: max_spd = walk_speed
	elif gait_mode == GaitMode.SPRINT: max_spd = sprint_speed
	elif stick_mag < 0.52: max_spd = walk_speed

	if is_aiming:
		max_spd = minf(max_spd, walk_speed)
	elif is_fire_held or _aim_hold > 0.0:
		max_spd = minf(max_spd, 2.3)

	var move_dir: Vector3 = Vector3.ZERO
	var desired_h_vel: Vector3 = Vector3.ZERO
	if stick_mag > 0.01 and camera_rig != null:
		var yaw_basis: Basis = Basis(Vector3.UP, camera_rig.get_yaw_rad())
		var cam_fwd: Vector3 = -yaw_basis.z
		cam_fwd.y = 0.0
		cam_fwd = cam_fwd.normalized()
		var cam_right: Vector3 = yaw_basis.x
		cam_right.y = 0.0
		cam_right = cam_right.normalized()
		move_dir = cam_right * combined.x + cam_fwd * (-combined.y)
		if move_dir.length_squared() > 0.0001:
			move_dir = move_dir.normalized()
			_last_move_dir = move_dir
			desired_h_vel = move_dir * (max_spd * stick_mag)

	var in_blow: bool = _strike_t >= 0.0 or _td_t >= 0.0
	if in_blow:
		desired_h_vel = _melee_motion(delta)
		_twist = lerpf(_twist, 0.0, 1.0 - exp(-12.0 * delta))
	elif _is_fighting() and camera_rig != null:
		# стрейф: ноги идут по направлению движения, корпус и ствол смотрят в прицел
		var aim_yaw: float = camera_rig.get_yaw_rad() + PI
		var body_yaw: float = aim_yaw
		if move_dir != Vector3.ZERO:
			var rel: float = wrapf(atan2(move_dir.x, move_dir.z) - aim_yaw, -PI, PI)
			if absf(rel) > PI * 0.6:
				rel = wrapf(rel + PI, -PI, PI)
			body_yaw = aim_yaw + clampf(rel, -0.9, 0.9)
		model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, body_yaw, 1.0 - exp(-16.0 * delta))
		_twist = clampf(wrapf(aim_yaw - model_pivot.rotation.y, -PI, PI), -1.4, 1.4)
	else:
		_twist = lerpf(_twist, 0.0, 1.0 - exp(-10.0 * delta))
		if move_dir != Vector3.ZERO:
			var turn_k: float = turn_k_sprint if gait_mode == GaitMode.SPRINT else turn_k_walk
			model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, atan2(move_dir.x, move_dir.z), 1.0 - exp(-turn_k * delta))

	var cur_h_vel: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	var rate: float = acceleration if desired_h_vel.length_squared() > cur_h_vel.length_squared() else deceleration
	cur_h_vel = desired_h_vel if in_blow else cur_h_vel.move_toward(desired_h_vel, rate * delta)
	velocity.x = cur_h_vel.x
	velocity.z = cur_h_vel.z

	if not is_on_floor():
		velocity.y -= gravity * delta
	elif velocity.y < 0.0:
		velocity.y = -0.1

	_motion_tick(delta)
	var fall_speed := -velocity.y
	_try_step_up(delta)
	move_and_slide()
	if is_on_floor():
		if _travel_air>.12 and fall_speed>2.2:
			_landing=.29
			_action_lock_timer=0.0
			AudioManager.play_sfx("land",clampf(fall_speed*1.25-16.0,-14.0,-4.5))
			if camera_rig: camera_rig.add_shake(.052)
		_travel_air=0.0
		_jumping=false

	var actual_h_speed: float = Vector2(velocity.x, velocity.z).length()
	_update_locomotion_anim(actual_h_speed)
	_update_footsteps(delta, actual_h_speed)

	_update_camera_flags()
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
		if h_speed>.12:
			var back := -1.0 if velocity.dot(model_pivot.global_basis.z)<-.18 else 1.0
			_play_anim("walk",.19,back*clampf(h_speed/1.65,.45,.95))
		else: _play_anim("idle",.23,.85)
		return
	if _is_fighting() and h_speed >= 0.12:
		var back: float = -1.0 if Vector3(velocity.x, 0.0, velocity.z).dot(model_pivot.global_basis.z) < -0.2 else 1.0
		if h_speed > walk_speed + 0.5:
			_play_anim("run", 0.16, back * clampf(h_speed / maxf(jog_speed, 0.1), 0.65, 1.15))
		else:
			_play_anim("walk", 0.16, back * clampf(h_speed / maxf(walk_speed, 0.1), 0.7, 1.35))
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
