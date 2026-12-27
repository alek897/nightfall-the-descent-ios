class_name Player
extends CharacterBody3D

const Ragdoll = preload("res://scripts/Ragdoll.gd")
var _ragdoll: Ragdoll = null
var _hoody_was: bool = false

const MODEL_PATH: String = "res://characters/player.glb"
const AK74_MODEL_PATH: String = "res://assets/models/ak74.glb"
const HOODY_MODEL_PATH: String = "res://assets/models/hoody.glb"
const CombatVFX = preload("res://scripts/CombatVFX.gd")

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
var _reload_timer: float = 0.0
var _fire_cooldown: float = 0.0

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
var _muzzle_timer: float = 0.0

# Одежда из магазина (худи)
var _hoody_pivot: Node3D = null
var _torso_idx: int = -1
var _torso_rest_y: float = 0.0

func _ready() -> void:
	if not has_ak:
		ammo_mag = 0
		ammo_reserve = 0
		_stash = [0, 0, 8]
	collision_layer = 2
	collision_mask = 1 | 4
	floor_max_angle = deg_to_rad(max_slope_deg)
	floor_snap_length = floor_snap_dist
	floor_stop_on_slope = true
	floor_constant_speed = true

	global_position = spawn_position
	_load_player_model()
	_setup_animations()
	_update_weapon_visibility()
	update_clothing_visibility()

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
	_attach_hoody(inst)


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

	# Вспышка выстрела точно на дульном срезе
	_muzzle_light = OmniLight3D.new()
	_muzzle_light.name = "MuzzleFlash"
	_muzzle_light.position = Vector3(0.0, 0.022, 0.451)
	_muzzle_light.light_color = Color(1.0, 0.72, 0.30, 1.0)
	_muzzle_light.light_energy = 4.5
	_muzzle_light.omni_range = 5.0
	_muzzle_light.visible = false
	_ak74_pivot.add_child(_muzzle_light)

func _process(delta: float) -> void:
	hit_time = maxf(0.0, hit_time - delta)
	kill_time = maxf(0.0, kill_time - delta)
	var want_aim := is_aiming or is_fire_held or _ak74_kick > 0.001
	_aim_blend = move_toward(_aim_blend, 1.0 if want_aim else 0.0, delta * 7.0)
	_update_ak74_two_hand_pose()
	_update_hoody_pose()

var _aim_blend: float = 0.0

func _update_ak74_two_hand_pose() -> void:
	if is_dead:
		return
	# позу рук ставим ПОСЛЕ анимации, иначе она затирает IK
	if _anim_player == null:
		_pose_arms()
	elif not _anim_player.mixer_applied.is_connected(_pose_arms):
		_anim_player.mixer_applied.connect(_pose_arms)

func _pose_arms() -> void:
	if _skel == null:
		return
	# Всегда сбрасываем прошлый оверрайд, чтобы не накапливалась ошибка IK
	_skel.clear_bones_global_pose_override()

	if _ak74_pivot == null or _r_upper_idx == -1 or _r_fore_idx == -1 or _r_hand_idx == -1 or _l_upper_idx == -1:
		return
	if equipped_weapon != "ak74":
		_ak_on_back()
		if equipped_weapon == "pm":
			_pose_pistol()
		return

	# 1. Привязываем приклад AK-74M точно к правому плечу (как на обоих фото)
	var p_r_shoulder: Vector3 = _skel.to_global(_skel.get_bone_global_pose(_r_upper_idx).origin)
	var fwd: Vector3 = model_pivot.global_basis.z.normalized()
	var char_right: Vector3 = fwd.cross(Vector3.UP).normalized()

	# При прицеливании/стрельбе слегка учитываем наклон камеры по вертикали
	var pitch_off: float = 0.0
	if (is_aiming or is_fire_held) and camera_rig != null:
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

	# крутим кости (а не подменяем позы) — так твист-кости не рвут сетку рук
	_aim_bone(upper_idx, fore_idx, new_elbow - p_up)
	_aim_bone(fore_idx, hand_idx, new_hand - _skel.get_bone_global_pose(fore_idx).origin)

func _aim_bone(bone: int, child: int, want: Vector3) -> void:
	var g: Transform3D = _skel.get_bone_global_pose(bone)
	var cur: Vector3 = (_skel.get_bone_global_pose(child).origin - g.origin).normalized()
	if cur.length() < 0.5 or want.length() < 0.001:
		return
	var turned: Basis = Basis(Quaternion(cur, want.normalized())) * g.basis.orthonormalized()
	var parent: Basis = _skel.get_bone_global_pose(_skel.get_bone_parent(bone)).basis.orthonormalized()
	_skel.set_bone_pose_rotation(bone, (parent.inverse() * turned).get_rotation_quaternion())

static var has_pm: bool = false
static var has_ak: bool = false
var in_jail: bool = false

func pick_up_ak() -> void:
	has_ak = true
	equip_weapon("ak74")

func add_ammo(id: String, n: int) -> void:
	if (equipped_weapon == "pm") == (id == "pm"):
		ammo_reserve += n
	else:
		_stash[1] += n

func _go_to_jail() -> void:
	equip_weapon("fist")
	has_ak = false
	has_pm = false
	ammo_mag = 0
	ammo_reserve = 0
	_stash = [0, 0, 8]
	_update_weapon_visibility()
	in_jail = true
	get_tree().call_group("jail_yard", "queue_free")
	var yard := Node3D.new()
	yard.add_to_group("jail_yard")
	get_parent().add_child(yard)
	yard.position = Vector3(600.0, 0.0, 600.0)
	for d in [[Vector3(0, -0.5, 0), Vector3(30, 1, 30)], [Vector3(15, 3, 0), Vector3(1, 6, 30)], [Vector3(-15, 3, 0), Vector3(1, 6, 30)], [Vector3(0, 3, 15), Vector3(30, 6, 1)], [Vector3(0, 3, -15), Vector3(30, 6, 1)]]:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = d[1]
		cs.shape = box
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = d[1]
		mi.mesh = bm
		body.add_child(cs)
		body.add_child(mi)
		body.position = d[0]
		yard.add_child(body)
	global_position = yard.position + Vector3.UP
	var covers: Array = []
	for c in [Vector3(-7, 0.6, -4), Vector3(0, 0.6, -6), Vector3(7, 0.6, -4), Vector3(-8, 0.6, 5), Vector3(8, 0.6, 5), Vector3(0, 0.6, 8)]:
		_jail_box(yard, c, Vector3(2.4, 1.2, 0.8))
		covers.append(yard.position + Vector3(c.x, 0.0, c.z))
	var guard := func(at: Vector3, ak: bool, on_tower: bool, slot: int):
		var g: CharacterBody3D = load("res://scripts/prison_guard.gd").new()
		g.player = self
		g.rifle = ak
		g.tower = on_tower
		g.covers = covers
		g.slot = slot
		g.position = at
		yard.add_child(g)
	for x in [-12.5, 12.5]:
		for z in [-12.5, 12.5]:
			_jail_box(yard, Vector3(x, 2.0, z), Vector3(3, 4, 3))
			guard.call(Vector3(x, 4.05, z), true, true, 0)
	for i in 6:
		guard.call(Vector3(-10 + i * 4, 0.1, -13), i % 2 == 0, false, i)
	var spawner := Timer.new()
	spawner.wait_time = 4.0
	spawner.autostart = true
	yard.add_child(spawner)
	spawner.timeout.connect(func():
		var alive := 0
		for g in yard.get_children():
			if g is CharacterBody3D and not g.tower and g.state != 4:
				alive += 1
		if wanted_stars > 0 and alive < 8:
			var n := randi() % 6
			guard.call(Vector3(-10 + n * 4, 0.1, 13 if global_position.z < yard.position.z else -13), randf() < 0.5, false, n))
	var layer := CanvasLayer.new()
	var label := Label.new()
	label.position = Vector2(560, 20)
	label.add_theme_font_size_override("font_size", 30)
	layer.add_child(label)
	yard.add_child(layer)
	var tw := yard.create_tween()
	tw.tween_method(func(t: float): label.text = "ТЮРЬМА: %d:%02d" % [int(t) / 60, int(t) % 60], 300.0, 0.0, 300.0)
	tw.tween_callback(func():
		in_jail = false
		global_position = spawn_position
		yard.queue_free())
var _pm_pivot: Node3D = null
var _stash: Array[int] = [8, 32, 8] # запас второго оружия: магазин, резерв, размер

func pick_up_pm() -> void:
	has_pm = true
	equip_weapon("pm")

func _swap_ammo() -> void:
	var t: Array[int] = [ammo_mag, ammo_reserve, ammo_mag_size]
	ammo_mag = _stash[0]
	ammo_reserve = _stash[1]
	ammo_mag_size = _stash[2]
	_stash = t

func _pose_pistol() -> void:
	if _pm_pivot == null:
		_pm_pivot = Node3D.new()
		add_child(_pm_pivot)
		var gun: Node3D = (load("res://assets/models/makarov_pm.glb") as PackedScene).instantiate()
		var b := Basis(Vector3.UP, PI * 0.5).scaled(Vector3.ONE * 0.068)
		gun.transform = Transform3D(b, -(b * Vector3(0.45, -0.6, 0.0)))
		_pm_pivot.add_child(gun)
	_pm_pivot.visible = true
	var fwd: Vector3 = model_pivot.global_basis.z.normalized()
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()
	var sh: Vector3 = _skel.to_global(_skel.get_bone_global_pose(_r_upper_idx).origin)
	var pitch: float = 0.0
	if camera_rig != null:
		pitch = clampf(camera_rig.pitch_rad * 0.55, -0.4, 0.4) * _aim_blend
	var z: Vector3 = (fwd + Vector3.UP * lerpf(-0.45, sin(pitch), _aim_blend)).normalized()
	var x: Vector3 = Vector3.UP.cross(z).normalized()
	var grip: Vector3 = sh + fwd * lerpf(0.40, 0.48, _aim_blend) - right * 0.15 + Vector3.UP * lerpf(-0.24, -0.02, _aim_blend)
	_pm_pivot.global_transform = Transform3D(Basis(x, z.cross(x), z), grip)
	_solve_two_bone_ik(_r_upper_idx, _r_fore_idx, _r_hand_idx, grip - z * 0.05, sh + Vector3.DOWN * 0.5 + right * 0.4)
	if _l_upper_idx != -1:
		var ls: Vector3 = _skel.to_global(_skel.get_bone_global_pose(_l_upper_idx).origin)
		_solve_two_bone_ik(_l_upper_idx, _l_fore_idx, _l_hand_idx, grip - z * 0.04 - x * -0.04 + Vector3.DOWN * 0.04, ls + Vector3.DOWN * 0.5 - right * 0.4)

func _ak_on_back() -> void:
	var fwd: Vector3 = model_pivot.global_basis.z.normalized()
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()
	var a: Vector3 = _skel.to_global(_skel.get_bone_global_pose(_r_upper_idx).origin)
	var c: Vector3 = _skel.to_global(_skel.get_bone_global_pose(_l_upper_idx).origin)
	var z: Vector3 = (Vector3.UP * 0.8 - right * 0.6).normalized() # ствол вверх к левому плечу
	var y: Vector3 = -fwd
	var b := Basis(y.cross(z).normalized(), y, z).orthonormalized()
	_ak74_pivot.global_transform = Transform3D(b.scaled(Vector3.ONE * 0.92), (a + c) * 0.5 - fwd * 0.135 + Vector3.DOWN * 0.17)

func _jail_box(yard: Node3D, at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	body.add_child(cs)
	body.add_child(mi)
	body.position = at
	yard.add_child(body)

func equip_weapon(weapon_id: String) -> void:
	if weapon_id == "ak74" and equipped_weapon == "ak74" and has_pm:
		weapon_id = "pm" # повторный выбор АК достаёт пистолет
	if weapon_id == "ak74" and not has_ak:
		weapon_id = "pm"
	if weapon_id == "pm" and not has_pm:
		return
	if (weapon_id == "pm") != (equipped_weapon == "pm") and (weapon_id == "pm" or weapon_id == "ak74" or weapon_id == "fist"):
		_swap_ammo()
	if weapon_id != "ak74" and weapon_id != "fist" and weapon_id != "pm":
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
		_ak74_pivot.visible = has_ak
	if _pm_pivot != null:
		_pm_pivot.visible = (equipped_weapon == "pm")
	if equipped_weapon == "fist" and _skel != null:
		_skel.clear_bones_global_pose_override()


func _try_load_custom_walk_anim() -> void:
	if _anim_player == null:
		return
	if not ResourceLoader.exists("res://assets/animations/walk_custom.fbx"):
		return
	var packed := load("res://assets/animations/walk_custom.fbx") as PackedScene
	if packed == null:
		return
	var inst := packed.instantiate()
	var ext_ap := _find_animation_player(inst)
	if ext_ap != null:
		var ext_list := ext_ap.get_animation_list()
		if ext_list.size() > 0:
			var anim := ext_ap.get_animation(ext_list[0])
			if anim != null:
				var dup := anim.duplicate() as Animation
				dup.loop_mode = Animation.LOOP_LINEAR
				var lib: AnimationLibrary = _anim_player.get_animation_library("")
				if lib == null:
					lib = AnimationLibrary.new()
					_anim_player.add_animation_library("", lib)
				if lib.has_animation("walk_custom"):
					lib.remove_animation("walk_custom")
				lib.add_animation("walk_custom", dup)
				_anim_names["walk"] = "walk_custom"
	inst.queue_free()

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

	_try_load_custom_walk_anim()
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
		_play_anim("idle", 0.16, 1.0)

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
	var target: Node3D = null
	var best: float = 2.8
	for cop in get_tree().get_nodes_in_group("police"):
		if float(cop.get("hp")) > 0.0 and global_position.distance_to(cop.global_position) < best:
			best = global_position.distance_to(cop.global_position)
			target = cop
	if target == null:
		return
	var to: Vector3 = target.global_position - global_position
	to.y = 0.0
	model_pivot.rotation.y = atan2(to.x, to.z)
	camera_rig.melee_time = 2.0
	var step: Vector3 = to.normalized() * maxf(0.0, best - 0.95)
	for i in 10:
		move_and_collide(step / 10.0)
		await get_tree().physics_frame
	if is_dead or not is_instance_valid(target) or float(target.get("hp")) <= 0.0 or global_position.distance_to(target.global_position) > 1.8:
		return
	var finisher: bool = idx == 2
	var hit_pos: Vector3 = target.global_position + Vector3(0.0, 1.45, 0.0)
	target.call("take_damage", 40.0 if finisher else 20.0, idx != 1)
	target.call("knockback", to.normalized() * (4.0 if finisher else 1.5))
	hit_time = 0.18
	CombatVFX.play_sfx(get_parent(), "punch", hit_pos, 3.0)
	camera_rig.punch(finisher)
	if float(target.get("hp")) <= 0.0:
		CombatVFX.spawn_blood_burst(get_parent(), hit_pos, -to.normalized())
		_on_kill(target)
	else:
		CombatVFX.slowmo(get_tree(), 0.08, 0.08 if finisher else 0.045)

func flinch() -> void:
	if is_dead:
		return
	_action_lock_timer = 0.25
	_play_anim("hit_1", 0.06, 1.4, true)
	camera_rig.punch(false)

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
	_fire_cooldown = 0.28 if equipped_weapon == "pm" else ak74_fire_rate
	_ak74_kick = 0.065
	_muzzle_timer = 0.045
	if _muzzle_light != null:
		_muzzle_light.visible = true
	if camera_rig != null:
		camera_rig.add_recoil(1.15)
	AudioManager.play_ak74_shot()
	_action_lock_timer = 0.05
	# GTA 6 стрельба: рейкаст строго из центра перекрестия, трассер — из дула АК-74М
	var vfx_root: Node = get_parent()
	var muzzle_pos: Vector3 = _muzzle_light.global_position if _muzzle_light != null else (global_position + Vector3(0.0, 1.35, 0.0))
	if equipped_weapon == "pm" and _pm_pivot != null:
		muzzle_pos = _pm_pivot.to_global(Vector3(0.0, 0.062, 0.128))
	wanted_stars = maxi(wanted_stars, 2) # стрельба в городе = розыск
	var cam: Camera3D = get_viewport().get_camera_3d()
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var hit_end: Vector3 = muzzle_pos + model_pivot.global_basis.z.normalized() * 35.0
	var hit_cop: bool = false

	if cam != null and space != null:
		var center: Vector2 = get_viewport().get_visible_rect().size * 0.5
		var ray_origin: Vector3 = cam.project_ray_origin(center)
		var ray_dir: Vector3 = cam.project_ray_normal(center)
		var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_origin + ray_dir * 60.0, 1 | 4)
		query.exclude = [get_rid()]
		var res: Dictionary = space.intersect_ray(query)
		if not res.is_empty():
			hit_end = res["position"]
			var hit_n: Vector3 = res["normal"]
			var col: Object = res["collider"]
			if col != null and col.is_in_group("police") and col.has_method("take_damage") and col.get("hp") > 0.0:
				hit_cop = true
				var is_head: bool = (hit_end.y - (col as Node3D).global_position.y) >= 1.48
				col.call("take_damage", 25.0, is_head)
				hit_time = 0.18
				if col.get("hp") <= 0.0:
					_on_kill(col)
				CombatVFX.spawn_blood_burst(vfx_root, hit_end, hit_n)
			else:
				CombatVFX.spawn_bullet_hole(vfx_root, hit_end, hit_n)
				CombatVFX.spawn_impact_sparks(vfx_root, hit_end, hit_n)
		else:
			hit_end = ray_origin + ray_dir * 35.0

	CombatVFX.spawn_tracer(vfx_root, muzzle_pos, hit_end)

	if not hit_cop:
		for cop in get_tree().get_nodes_in_group("police"):
			if cop != null and cop.has_method("trigger_aggro") and cop.global_position.distance_to(global_position) < 35.0:
				cop.call("trigger_aggro", 2)
	return true

func reload_weapon() -> bool:
	if equipped_weapon != "ak74" or is_reloading or ammo_mag >= ammo_mag_size or ammo_reserve <= 0:
		return false
	is_reloading = true
	_reload_timer = ak74_reload_time
	AudioManager.play_rifle_reload()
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
	kill_reward = 25000 if (victim as Node).is_in_group("omon") else 15000
	kill_time = 0.9
	Engine.time_scale = 0.35
	get_tree().create_timer(0.3, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)

func take_damage(amount: float) -> void:
	amount *= 0.75 # баланс боя: урон по игроку -25%
	if is_dead:
		return
	if armor > 0.0:
		var absorbed := minf(armor, amount * 0.65)
		armor -= absorbed
		amount -= absorbed
	hp = maxf(0.0, hp - amount)
	if hp <= 0.0:
		is_dead = true
		is_fire_held = false
		is_aiming = false
		if camera_rig != null:
			camera_rig.is_aiming = false
		_action_lock_timer = 99.0
		var rd: Ragdoll = Ragdoll.new()
		if _skel != null:
			_skel.clear_bones_global_pose_override()
		if vehicle == null and _skel != null and rd.setup(_skel, get_world_3d(), global_position.y, -model_pivot.global_basis.z.normalized() * 2.2, false):
			_ragdoll = rd
			if _anim_player != null:
				_anim_player.stop(true)
			if _hoody_pivot != null:
				_hoody_was = _hoody_pivot.visible
				_hoody_pivot.visible = false
		else:
			_play_anim("defeat", 0.15, 1.0, true)
		AudioManager.play_crouch()
	else:
		_action_lock_timer = 0.35
		_play_anim("hit_1" if randf() < 0.5 else "hit_2", 0.1, 1.2, true)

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
	is_crouching = false
	is_in_cover = false
	if camera_rig != null:
		camera_rig.is_crouching = false
		camera_rig.is_aiming = false
	is_dead = false
	Engine.time_scale = 1.0
	is_aiming = false
	is_on_phone = false
	kill_time = 0.0
	hp = max_hp
	armor = max_armor * 0.78
	var jailed := wanted_stars > 0 or in_jail
	wanted_stars = 0
	is_reloading = false
	is_fire_held = false
	_action_lock_timer = 0.0
	global_position = spawn_position
	velocity = Vector3.ZERO
	if _ragdoll != null:
		_ragdoll = null
		_skel.reset_bone_poses()
		_current_anim = ""
		if _hoody_pivot != null:
			_hoody_pivot.visible = _hoody_was
	_play_anim("idle", 0.1, 1.0, true)
	if jailed:
		_go_to_jail()
	for cop in get_tree().get_nodes_in_group("police"):
		if cop != null and cop.has_method("reset_peaceful"):
			cop.call("reset_peaceful")

func _physics_process(delta: float) -> void:
	if is_dead:
		if _ragdoll != null and not _ragdoll.sleeping:
			_ragdoll.step(delta)
			global_position = Vector3(_ragdoll.pos[0].x, global_position.y, _ragdoll.pos[0].z)
			_ragdoll.apply()
		velocity.x = lerpf(velocity.x, 0.0, 1.0 - exp(-10.0 * delta))
		velocity.z = lerpf(velocity.z, 0.0, 1.0 - exp(-10.0 * delta))
		if not is_on_floor():
			velocity.y -= gravity * delta
		move_and_slide()
		if camera_rig != null:
			camera_rig.step_camera(delta, Vector2.ZERO, 0, 0.0, _last_move_dir)
		return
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

	if is_aiming or is_fire_held:
		max_spd = minf(max_spd, walk_speed)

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

	_try_step_up(delta)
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
	if (is_aiming or is_fire_held) and h_speed >= 0.12:
		var back: float = -1.0 if Vector3(velocity.x, 0.0, velocity.z).dot(model_pivot.global_basis.z) < -0.2 else 1.0
		_play_anim("walk", 0.16, back * clampf(h_speed / maxf(walk_speed, 0.1), 0.7, 1.25))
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
