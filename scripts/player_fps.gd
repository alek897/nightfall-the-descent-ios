class_name PlayerFPS
extends CharacterBody3D

signal player_died(killer_name: String, killer_team: String, is_headshot: bool)
signal kill_scored(victim_name: String, victim_team: String, is_headshot: bool)

var team: String = "CT"
var player_name: String = "YOU"
var hp: int = 100
var armor: int = 100
var money: int = 16000
var is_dead: bool = false

var current_weapon: String = "m4_gucci"
var owned_weapons: Dictionary = {"m4_gucci": true, "rifle_fpv": false, "akm_fpv": false}

var mag_ammo: int = 30
var reserve_ammo: int = 90
var is_reloading: bool = false
var is_equipping: bool = false
var is_inspecting: bool = false
var is_firing: bool = false
var is_scoped: bool = false
var is_crouching: bool = false

var _fire_cd: float = 0.0
var _recoil_pitch: float = 0.0
var _bob_t: float = 0.0
var _pitch: float = 0.0
var _yaw: float = 0.0
var _wall_push: float = 0.0

var cam: Camera3D
var vm_anchor: Node3D
var vm_anim_node: Node3D
var left_arm_node: Node3D
var m4_anim: AnimationPlayer
var rifle_fpv_node: Node3D
var rifle_anim: AnimationPlayer
var akm_fpv_node: Node3D
var akm_anim: AnimationPlayer
var muzzle_light: OmniLight3D
var muzzle_flash: MeshInstance3D
var muzzle_m4: Marker3D
var muzzle_rifle: Marker3D
var muzzle_akm: Marker3D
var col_shape: CollisionShape3D
var hud: HudSO2

const WALK_SPEED: float = 5.4
const CROUCH_SPEED: float = 2.9
const JUMP_VEL: float = 5.2
const GRAVITY: float = 16.0
const VM_BASE_POS: Vector3 = Vector3(0.20, -0.19, -0.40)
const VM_SCOPE_POS: Vector3 = Vector3(0.06, -0.135, -0.30)
const RIFLE_BASE_POS: Vector3 = Vector3(0.10, -1.31, -0.12)
const AKM_BASE_POS: Vector3 = Vector3(0.16, -0.20, -0.06)

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4
	team = GameState.player_team
	player_name = GameState.player_name

	col_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.48
	cap.height = 1.76
	col_shape.shape = cap
	col_shape.position = Vector3(0, 0.88, 0)
	add_child(col_shape)

	cam = Camera3D.new()
	cam.position = Vector3(0, 1.60, 0)
	cam.fov = 72.0
	cam.near = 0.03
	add_child(cam)

	# 1. Existing M4 Gucci viewmodel + animated hands
	vm_anchor = Node3D.new()
	vm_anchor.position = VM_BASE_POS
	vm_anchor.rotation_degrees = Vector3(2.0, 5.5, -2.5)
	cam.add_child(vm_anchor)

	vm_anim_node = Node3D.new()
	vm_anim_node.name = "M4AnimPivot"
	vm_anchor.add_child(vm_anim_node)

	var m4_res: PackedScene = load("res://assets/models/weapons/m4_gucci.glb") as PackedScene
	if m4_res:
		var m4 := m4_res.instantiate()
		vm_anim_node.add_child(m4)

	muzzle_m4 = Marker3D.new()
	muzzle_m4.name = "MuzzleM4"
	muzzle_m4.position = Vector3(0.0, 0.04, -0.48)
	vm_anim_node.add_child(muzzle_m4)

	_build_fpv_hands()
	_build_m4_animations()

	# 2. New Animated Rifle (HandWithGloves) viewmodel
	var r_res: PackedScene = load("res://assets/models/weapons/rifle_fpv.glb") as PackedScene
	if r_res:
		rifle_fpv_node = r_res.instantiate() as Node3D
		if rifle_fpv_node:
			rifle_fpv_node.position = RIFLE_BASE_POS
			rifle_fpv_node.rotation_degrees = Vector3(0.0, 180.0, 0.0)
			rifle_fpv_node.scale = Vector3(0.038, 0.038, 0.038)
			rifle_fpv_node.visible = false
			cam.add_child(rifle_fpv_node)
			muzzle_rifle = Marker3D.new()
			muzzle_rifle.name = "MuzzleRifle"
			muzzle_rifle.position = Vector3(-0.3, 31.8, 17.5)
			rifle_fpv_node.add_child(muzzle_rifle)
			rifle_anim = _find_anim(rifle_fpv_node)
			if rifle_anim:
				if rifle_anim.has_animation("Idle"):
					rifle_anim.get_animation("Idle").loop_mode = Animation.LOOP_LINEAR
				for non_loop in ["Take", "Shoot", "Reload", "Watch", "Hide"]:
					if rifle_anim.has_animation(non_loop):
						rifle_anim.get_animation(non_loop).loop_mode = Animation.LOOP_NONE
				rifle_anim.animation_finished.connect(_on_rifle_anim_finished)

	# 3. New Animated AKM viewmodel
	var a_res: PackedScene = load("res://assets/models/weapons/akm_fpv.glb") as PackedScene
	if a_res:
		akm_fpv_node = a_res.instantiate() as Node3D
		if akm_fpv_node:
			akm_fpv_node.position = AKM_BASE_POS
			akm_fpv_node.rotation_degrees = Vector3(0.0, 0.0, 0.0)
			akm_fpv_node.scale = Vector3(1.0, 1.0, 1.0)
			akm_fpv_node.visible = false
			cam.add_child(akm_fpv_node)
			muzzle_akm = Marker3D.new()
			muzzle_akm.name = "MuzzleAKM"
			muzzle_akm.position = Vector3(-0.02, 0.075, -0.75)
			akm_fpv_node.add_child(muzzle_akm)
			akm_anim = _find_anim(akm_fpv_node)
			if akm_anim:
				if akm_anim.has_animation("Idle"):
					akm_anim.get_animation("Idle").loop_mode = Animation.LOOP_LINEAR
				for non_loop in ["Take", "Shoot", "Reload", "Watch"]:
					if akm_anim.has_animation(non_loop):
						akm_anim.get_animation(non_loop).loop_mode = Animation.LOOP_NONE
				akm_anim.animation_finished.connect(_on_akm_anim_finished)

	muzzle_light = OmniLight3D.new()
	muzzle_light.position = Vector3(0.14, -0.14, -0.95)
	muzzle_light.light_color = Color(1.0, 0.78, 0.35)
	muzzle_light.light_energy = 0.0
	muzzle_light.omni_range = 4.5
	cam.add_child(muzzle_light)

	muzzle_flash = MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.055
	sph.height = 0.11
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.86, 0.32)
	sph.material = mat
	muzzle_flash.mesh = sph
	muzzle_flash.position = Vector3(0.14, -0.14, -0.95)
	muzzle_flash.visible = false
	cam.add_child(muzzle_flash)

	_play_equip_anim()

func _find_anim(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var found := _find_anim(c)
		if found:
			return found
	return null

func _build_fpv_hands() -> void:
	var glove_mat := StandardMaterial3D.new()
	glove_mat.albedo_color = Color(0.13, 0.14, 0.16) if team == "CT" else Color(0.18, 0.15, 0.12)
	glove_mat.roughness = 0.78

	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.76, 0.60, 0.48)
	skin_mat.roughness = 0.72

	var sleeve_mat := StandardMaterial3D.new()
	sleeve_mat.albedo_color = Color(0.15, 0.21, 0.33) if team == "CT" else Color(0.36, 0.27, 0.18)
	sleeve_mat.roughness = 0.88

	left_arm_node = Node3D.new()
	left_arm_node.name = "LeftArmNode"
	left_arm_node.position = Vector3(-0.005, -0.028, -0.17)
	vm_anim_node.add_child(left_arm_node)

	var l_palm := MeshInstance3D.new()
	var lp_box := BoxMesh.new()
	lp_box.size = Vector3(0.062, 0.032, 0.085)
	lp_box.material = glove_mat
	l_palm.mesh = lp_box
	l_palm.position = Vector3(-0.008, -0.004, 0.0)
	l_palm.rotation_degrees = Vector3(6, 12, -16)
	left_arm_node.add_child(l_palm)

	var l_fingers := MeshInstance3D.new()
	var lf_box := BoxMesh.new()
	lf_box.size = Vector3(0.022, 0.044, 0.072)
	lf_box.material = glove_mat if team == "CT" else skin_mat
	l_fingers.mesh = lf_box
	l_fingers.position = Vector3(0.024, 0.016, 0.0)
	l_fingers.rotation_degrees = Vector3(4, 10, 12)
	left_arm_node.add_child(l_fingers)

	var l_wrist := MeshInstance3D.new()
	var lw_cyl := CylinderMesh.new()
	lw_cyl.top_radius = 0.028
	lw_cyl.bottom_radius = 0.034
	lw_cyl.height = 0.10
	lw_cyl.material = glove_mat
	l_wrist.mesh = lw_cyl
	l_wrist.position = Vector3(-0.042, -0.036, 0.068)
	l_wrist.rotation_degrees = Vector3(58, -32, 22)
	left_arm_node.add_child(l_wrist)

	var l_sleeve := MeshInstance3D.new()
	var s_cyl := CylinderMesh.new()
	s_cyl.top_radius = 0.038
	s_cyl.bottom_radius = 0.048
	s_cyl.height = 0.34
	s_cyl.material = sleeve_mat
	l_sleeve.mesh = s_cyl
	l_sleeve.position = Vector3(-0.155, -0.14, 0.195)
	l_sleeve.rotation_degrees = Vector3(58, -34, 24)
	left_arm_node.add_child(l_sleeve)

	var r_arm := Node3D.new()
	r_arm.position = Vector3(0.0, -0.068, 0.095)
	vm_anim_node.add_child(r_arm)

	var r_palm := MeshInstance3D.new()
	var rp_box := BoxMesh.new()
	rp_box.size = Vector3(0.056, 0.068, 0.072)
	rp_box.material = glove_mat
	r_palm.mesh = rp_box
	r_palm.rotation_degrees = Vector3(18, -6, 6)
	r_arm.add_child(r_palm)

	var r_thumb := MeshInstance3D.new()
	var rt_box := BoxMesh.new()
	rt_box.size = Vector3(0.022, 0.024, 0.056)
	rt_box.material = glove_mat if team == "CT" else skin_mat
	r_thumb.mesh = rt_box
	r_thumb.position = Vector3(-0.026, 0.024, -0.015)
	r_thumb.rotation_degrees = Vector3(12, 16, 0)
	r_arm.add_child(r_thumb)

	var r_sleeve := MeshInstance3D.new()
	var rs_cyl := CylinderMesh.new()
	rs_cyl.top_radius = 0.036
	rs_cyl.bottom_radius = 0.048
	rs_cyl.height = 0.32
	rs_cyl.material = sleeve_mat
	r_sleeve.mesh = rs_cyl
	r_sleeve.position = Vector3(0.055, -0.095, 0.165)
	r_sleeve.rotation_degrees = Vector3(56, 18, -14)
	r_arm.add_child(r_sleeve)

func _build_m4_animations() -> void:
	m4_anim = AnimationPlayer.new()
	vm_anchor.add_child(m4_anim)
	var lib := AnimationLibrary.new()

	# Idle
	var idle := Animation.new()
	idle.length = 1.6
	idle.loop_mode = Animation.LOOP_LINEAR
	var t_p := idle.add_track(Animation.TYPE_VALUE)
	idle.track_set_path(t_p, "M4AnimPivot:position")
	idle.track_insert_key(t_p, 0.0, Vector3.ZERO)
	idle.track_insert_key(t_p, 0.8, Vector3(0.0, -0.004, 0.0))
	idle.track_insert_key(t_p, 1.6, Vector3.ZERO)
	lib.add_animation("Idle", idle)

	# Take (Equip - matching HandWithGloves 0.83s Take)
	var take := Animation.new()
	take.length = 0.83
	var tp := take.add_track(Animation.TYPE_VALUE)
	take.track_set_path(tp, "M4AnimPivot:position")
	take.track_insert_key(tp, 0.0, Vector3(0.05, -0.24, 0.14))
	take.track_insert_key(tp, 0.28, Vector3(-0.01, 0.01, -0.02))
	take.track_insert_key(tp, 0.50, Vector3(0.0, -0.01, 0.03))
	take.track_insert_key(tp, 0.83, Vector3.ZERO)
	var tr := take.add_track(Animation.TYPE_VALUE)
	take.track_set_path(tr, "M4AnimPivot:rotation_degrees")
	take.track_insert_key(tr, 0.0, Vector3(-26, 24, 18))
	take.track_insert_key(tr, 0.28, Vector3(6, 10, -10))
	take.track_insert_key(tr, 0.50, Vector3(10, 14, -14))
	take.track_insert_key(tr, 0.83, Vector3.ZERO)
	var tl := take.add_track(Animation.TYPE_VALUE)
	take.track_set_path(tl, "M4AnimPivot/LeftArmNode:position")
	take.track_insert_key(tl, 0.0, Vector3(-0.04, -0.10, 0.02))
	take.track_insert_key(tl, 0.28, Vector3(-0.01, 0.03, -0.04))
	take.track_insert_key(tl, 0.50, Vector3(-0.01, 0.03, 0.06))
	take.track_insert_key(tl, 0.83, Vector3(-0.005, -0.028, -0.17))
	lib.add_animation("Take", take)

	# Shoot (matching HandWithGloves 0.42s Shoot)
	var shoot := Animation.new()
	shoot.length = 0.42
	var sp := shoot.add_track(Animation.TYPE_VALUE)
	shoot.track_set_path(sp, "M4AnimPivot:position")
	shoot.track_insert_key(sp, 0.0, Vector3(0.0, 0.0, 0.0))
	shoot.track_insert_key(sp, 0.05, Vector3(0.003, 0.008, 0.048))
	shoot.track_insert_key(sp, 0.16, Vector3(0.0, 0.003, 0.018))
	shoot.track_insert_key(sp, 0.42, Vector3.ZERO)
	var sr := shoot.add_track(Animation.TYPE_VALUE)
	shoot.track_set_path(sr, "M4AnimPivot:rotation_degrees")
	shoot.track_insert_key(sr, 0.0, Vector3.ZERO)
	shoot.track_insert_key(sr, 0.05, Vector3(3.4, 0.4, -1.6))
	shoot.track_insert_key(sr, 0.18, Vector3(1.1, 0.0, 0.8))
	shoot.track_insert_key(sr, 0.42, Vector3.ZERO)
	lib.add_animation("Shoot", shoot)

	# Reload (matching HandWithGloves Reload magazine drop, insert, bolt rack)
	var rel := Animation.new()
	rel.length = 2.2
	var rp := rel.add_track(Animation.TYPE_VALUE)
	rel.track_set_path(rp, "M4AnimPivot:position")
	rel.track_insert_key(rp, 0.0, Vector3.ZERO)
	rel.track_insert_key(rp, 0.30, Vector3(-0.04, -0.03, 0.04))
	rel.track_insert_key(rp, 1.35, Vector3(-0.03, -0.01, 0.05))
	rel.track_insert_key(rp, 1.75, Vector3(0.01, -0.02, 0.03))
	rel.track_insert_key(rp, 2.2, Vector3.ZERO)
	var rr := rel.add_track(Animation.TYPE_VALUE)
	rel.track_set_path(rr, "M4AnimPivot:rotation_degrees")
	rel.track_insert_key(rr, 0.0, Vector3.ZERO)
	rel.track_insert_key(rr, 0.30, Vector3(18, 22, -26))
	rel.track_insert_key(rr, 1.35, Vector3(16, 18, -22))
	rel.track_insert_key(rr, 1.75, Vector3(-8, 12, 10))
	rel.track_insert_key(rr, 2.2, Vector3.ZERO)
	var rl := rel.add_track(Animation.TYPE_VALUE)
	rel.track_set_path(rl, "M4AnimPivot/LeftArmNode:position")
	rel.track_insert_key(rl, 0.0, Vector3(-0.005, -0.028, -0.17))
	rel.track_insert_key(rl, 0.35, Vector3(-0.05, -0.18, -0.05))
	rel.track_insert_key(rl, 0.90, Vector3(-0.10, -0.32, 0.06))
	rel.track_insert_key(rl, 1.35, Vector3(-0.03, -0.12, -0.06))
	rel.track_insert_key(rl, 1.75, Vector3(-0.02, 0.03, 0.05))
	rel.track_insert_key(rl, 2.2, Vector3(-0.005, -0.028, -0.17))
	lib.add_animation("Reload", rel)

	# Watch (Inspect - matching HandWithGloves 5.0s Watch)
	var watch := Animation.new()
	watch.length = 3.6
	var wp := watch.add_track(Animation.TYPE_VALUE)
	watch.track_set_path(wp, "M4AnimPivot:position")
	watch.track_insert_key(wp, 0.0, Vector3.ZERO)
	watch.track_insert_key(wp, 0.7, Vector3(-0.06, 0.02, -0.04))
	watch.track_insert_key(wp, 1.8, Vector3(-0.04, 0.03, -0.02))
	watch.track_insert_key(wp, 2.8, Vector3(-0.07, 0.01, -0.03))
	watch.track_insert_key(wp, 3.6, Vector3.ZERO)
	var wr := watch.add_track(Animation.TYPE_VALUE)
	watch.track_set_path(wr, "M4AnimPivot:rotation_degrees")
	watch.track_insert_key(wr, 0.0, Vector3.ZERO)
	watch.track_insert_key(wr, 0.7, Vector3(8, 38, -24))
	watch.track_insert_key(wr, 1.8, Vector3(12, 46, -32))
	watch.track_insert_key(wr, 2.8, Vector3(-10, -28, 22))
	watch.track_insert_key(wr, 3.6, Vector3.ZERO)
	lib.add_animation("Watch", watch)

	# Hide
	var hide := Animation.new()
	hide.length = 0.45
	var hp_t := hide.add_track(Animation.TYPE_VALUE)
	hide.track_set_path(hp_t, "M4AnimPivot:position")
	hide.track_insert_key(hp_t, 0.0, Vector3.ZERO)
	hide.track_insert_key(hp_t, 0.45, Vector3(0.05, -0.24, 0.14))
	lib.add_animation("Hide", hide)

	m4_anim.add_animation_library("", lib)
	m4_anim.animation_finished.connect(_on_m4_anim_finished)

func _active_anim() -> AnimationPlayer:
	if current_weapon == "rifle_fpv" and rifle_anim != null:
		return rifle_anim
	if current_weapon == "akm_fpv" and akm_anim != null:
		return akm_anim
	return m4_anim

func _play_vm_anim(anim_name: String, speed: float = 1.0) -> void:
	var ap: AnimationPlayer = _active_anim()
	if ap and ap.has_animation(anim_name):
		ap.play(anim_name, 0.08, speed)
		if anim_name == "Shoot":
			ap.seek(0.0, true)

func _on_m4_anim_finished(anim_name: StringName) -> void:
	if current_weapon != "m4_gucci":
		return
	_handle_anim_finished(String(anim_name))

func _on_rifle_anim_finished(anim_name: StringName) -> void:
	if current_weapon != "rifle_fpv":
		return
	_handle_anim_finished(String(anim_name))

func _on_akm_anim_finished(anim_name: StringName) -> void:
	if current_weapon != "akm_fpv":
		return
	_handle_anim_finished(String(anim_name))

func _handle_anim_finished(anim_name: String) -> void:
	if anim_name == "Take":
		is_equipping = false
		_play_vm_anim("Idle")
	elif anim_name == "Reload":
		var need: int = 30 - mag_ammo
		var take: int = mini(need, reserve_ammo)
		mag_ammo += take
		reserve_ammo -= take
		is_reloading = false
		if hud:
			hud.update_ammo(mag_ammo, reserve_ammo, false)
		_play_vm_anim("Idle")
	elif anim_name in ["Shoot", "Watch"]:
		if anim_name == "Watch":
			is_inspecting = false
		if not is_reloading and not is_equipping:
			_play_vm_anim("Idle")

func bind_hud(h: HudSO2) -> void:
	hud = h
	hud.fire_pressed.connect(func(act: bool): is_firing = act)
	hud.scope_toggled.connect(func(sc: bool): is_scoped = sc)
	hud.jump_pressed.connect(_try_jump)
	hud.crouch_toggled.connect(func(cr: bool): is_crouching = cr)
	hud.reload_pressed.connect(_start_reload)
	hud.inspect_pressed.connect(_start_inspect)
	hud.buy_item_requested.connect(_on_buy_item)
	hud.update_vitals(hp, armor)
	hud.update_ammo(mag_ammo, reserve_ammo, is_reloading)
	hud.update_shop_state(money, current_weapon, owned_weapons)

func _on_buy_item(item_id: String) -> void:
	if item_id in ["m4_gucci", "rifle_fpv", "akm_fpv"]:
		if owned_weapons.get(item_id, false):
			equip_weapon(item_id)
		else:
			var prices := {"m4_gucci": 3100, "rifle_fpv": 3500, "akm_fpv": 2700}
			var price: int = prices.get(item_id, 3100)
			if money >= price:
				money -= price
				owned_weapons[item_id] = true
				equip_weapon(item_id)
	elif item_id == "armor":
		if money >= 1000 and armor < 100:
			money -= 1000
			armor = 100
			if hud:
				hud.update_vitals(hp, armor)
	elif item_id == "ammo":
		if money >= 300:
			money -= 300
			mag_ammo = 30
			reserve_ammo = 90
			is_reloading = false
			if hud:
				hud.update_ammo(mag_ammo, reserve_ammo, false)
	if hud:
		hud.update_shop_state(money, current_weapon, owned_weapons)

func equip_weapon(weapon_id: String) -> void:
	if weapon_id == "rifle_fpv" and rifle_fpv_node == null:
		return
	if weapon_id == "akm_fpv" and akm_fpv_node == null:
		return
	current_weapon = weapon_id
	is_reloading = false
	is_inspecting = false
	mag_ammo = 30
	reserve_ammo = 90
	vm_anchor.visible = (current_weapon == "m4_gucci")
	if rifle_fpv_node:
		rifle_fpv_node.visible = (current_weapon == "rifle_fpv")
	if akm_fpv_node:
		akm_fpv_node.visible = (current_weapon == "akm_fpv")
	if hud:
		hud.update_ammo(mag_ammo, reserve_ammo, false)
		hud.update_shop_state(money, current_weapon, owned_weapons)
	_play_equip_anim()

func _play_equip_anim() -> void:
	is_equipping = true
	is_inspecting = false
	_play_vm_anim("Take", 1.0)

func _start_inspect() -> void:
	if is_dead or is_reloading or is_equipping or is_firing:
		return
	is_inspecting = true
	_play_vm_anim("Watch", 1.0)

func _try_jump() -> void:
	if not is_dead and is_on_floor():
		velocity.y = JUMP_VEL

func _start_reload() -> void:
	if is_dead or is_reloading or mag_ammo >= 30 or reserve_ammo <= 0:
		return
	is_reloading = true
	is_inspecting = false
	if hud:
		hud.update_ammo(mag_ammo, reserve_ammo, true)
	var spd: float = 1.85 if current_weapon == "rifle_fpv" else 1.0
	_play_vm_anim("Reload", spd)

func _physics_process(delta: float) -> void:
	if is_dead:
		return

	if hud and hud.look_delta.length_squared() > 0.0:
		var sens: float = GameState.look_sensitivity
		_yaw -= hud.look_delta.x * sens * 0.012
		_pitch = clampf(_pitch - hud.look_delta.y * sens * 0.012, -1.35, 1.35)
		hud.look_delta = Vector2.ZERO
		rotation.y = _yaw
		cam.rotation.x = _pitch + _recoil_pitch

	var target_cam_y: float = 1.05 if is_crouching else 1.60
	cam.position.y = lerpf(cam.position.y, target_cam_y, delta * 12.0)
	var cap: CapsuleShape3D = col_shape.shape as CapsuleShape3D
	cap.height = lerpf(cap.height, 1.18 if is_crouching else 1.76, delta * 12.0)
	col_shape.position.y = cap.height * 0.5

	var target_fov: float = 45.0 if is_scoped else 72.0
	cam.fov = lerpf(cam.fov, target_fov, delta * 14.0)

	var joy: Vector2 = hud.move_vec if hud else Vector2.ZERO
	var spd: float = CROUCH_SPEED if is_crouching else WALK_SPEED
	var wish: Vector3 = (transform.basis.x * joy.x + transform.basis.z * joy.y)
	if wish.length() > 1.0:
		wish = wish.normalized()
	velocity.x = lerpf(velocity.x, wish.x * spd, delta * 14.0)
	velocity.z = lerpf(velocity.z, wish.z * spd, delta * 14.0)

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	move_and_slide()

	_recoil_pitch = lerpf(_recoil_pitch, 0.0, delta * 11.0)
	cam.rotation.x = _pitch + _recoil_pitch

	# Pull viewmodel back when facing a wall so hands/gun never clip through geometry
	var w_space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var w_origin: Vector3 = cam.global_position
	var w_fwd: Vector3 = -cam.global_transform.basis.z
	var w_query := PhysicsRayQueryParameters3D.create(w_origin, w_origin + w_fwd * 0.95, 1, [get_rid()])
	var w_hit: Dictionary = w_space.intersect_ray(w_query)
	var target_push: float = 0.0
	if not w_hit.is_empty():
		var w_dist: float = w_origin.distance_to(w_hit["position"])
		target_push = clampf((0.85 - w_dist) / 0.65, 0.0, 1.0)
	_wall_push = lerpf(_wall_push, target_push, delta * 14.0)

	if current_weapon == "m4_gucci":
		var target_m4_rot := Vector3(2.0 + 18.0 * _wall_push, 5.5, -2.5)
		vm_anchor.rotation_degrees = vm_anchor.rotation_degrees.lerp(target_m4_rot, delta * 14.0)
		var horiz_spd: float = Vector2(velocity.x, velocity.z).length()
		if is_on_floor() and horiz_spd > 0.3:
			_bob_t += delta * (9.5 if not is_crouching else 6.0)
		var target_vm: Vector3 = VM_SCOPE_POS if is_scoped else VM_BASE_POS
		target_vm.x += sin(_bob_t) * 0.008 * minf(horiz_spd / WALK_SPEED, 1.0)
		target_vm.y += absf(cos(_bob_t)) * 0.009 * minf(horiz_spd / WALK_SPEED, 1.0)
		target_vm.y -= 0.08 * _wall_push
		target_vm.z += 0.34 * _wall_push
		vm_anchor.position = vm_anchor.position.lerp(target_vm, delta * 15.0)
	elif current_weapon == "rifle_fpv" and rifle_fpv_node:
		var target_rf := RIFLE_BASE_POS + Vector3(0.0, -0.12 * _wall_push, 0.36 * _wall_push)
		rifle_fpv_node.position = rifle_fpv_node.position.lerp(target_rf, delta * 15.0)
		rifle_fpv_node.rotation_degrees = rifle_fpv_node.rotation_degrees.lerp(Vector3(16.0 * _wall_push, 180.0, 0.0), delta * 14.0)
	elif current_weapon == "akm_fpv" and akm_fpv_node:
		var target_ak := AKM_BASE_POS + Vector3(0.0, -0.10 * _wall_push, 0.34 * _wall_push)
		akm_fpv_node.position = akm_fpv_node.position.lerp(target_ak, delta * 15.0)
		akm_fpv_node.rotation_degrees = akm_fpv_node.rotation_degrees.lerp(Vector3(16.0 * _wall_push, 0.0, 0.0), delta * 14.0)

	if _fire_cd > 0.0:
		_fire_cd -= delta
	if is_firing and _fire_cd <= 0.0 and not is_reloading and not is_equipping:
		_fire_shot()

func _get_muzzle_global_pos() -> Vector3:
	if current_weapon == "rifle_fpv" and is_instance_valid(muzzle_rifle):
		return muzzle_rifle.global_position
	if current_weapon == "akm_fpv" and is_instance_valid(muzzle_akm):
		return muzzle_akm.global_position
	if is_instance_valid(muzzle_m4):
		return muzzle_m4.global_position
	return cam.global_position + cam.global_transform.basis.x * 0.14 - cam.global_transform.basis.y * 0.12 - cam.global_transform.basis.z * 0.80

func _fire_shot() -> void:
	if mag_ammo <= 0:
		_start_reload()
		return
	mag_ammo -= 1
	_fire_cd = 0.102
	is_inspecting = false
	if hud:
		hud.update_ammo(mag_ammo, reserve_ammo, false)
		hud.pulse_crosshair()

	_play_vm_anim("Shoot", 1.4)
	_recoil_pitch = minf(_recoil_pitch + 0.022, 0.18)
	if current_weapon == "m4_gucci":
		vm_anchor.position.z += 0.032
		vm_anchor.rotation_degrees.x += 2.2
	var muzzle_pos: Vector3 = _get_muzzle_global_pos()
	muzzle_light.global_position = muzzle_pos
	muzzle_flash.global_position = muzzle_pos
	muzzle_light.light_energy = 2.6
	muzzle_flash.visible = true
	get_tree().create_timer(0.042).timeout.connect(func():
		if is_instance_valid(muzzle_light): muzzle_light.light_energy = 0.0
		if is_instance_valid(muzzle_flash): muzzle_flash.visible = false
	)

	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var origin: Vector3 = cam.global_position
	var forward: Vector3 = -cam.global_transform.basis.z
	var spread: float = 0.004 if is_scoped else 0.013
	var dir: Vector3 = (forward + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), 0)).normalized()
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * 120.0, 1 | 4, [get_rid()])
	var hit: Dictionary = space.intersect_ray(query)
	var end_pos: Vector3 = origin + dir * 80.0
	if not hit.is_empty():
		end_pos = hit["position"]
		var collider: Object = hit["collider"]
		if collider is BotAI:
			var bot: BotAI = collider as BotAI
			if bot.team != team and not bot.is_dead:
				var is_hs: bool = end_pos.y >= bot.global_position.y + 1.38
				var base_dmg: int = 38 if current_weapon == "akm_fpv" else 34
				var dmg: int = (base_dmg * 3) if is_hs else base_dmg
				var killed: bool = bot.take_damage(dmg, player_name, team, is_hs)
				if killed:
					money += 300
					if hud:
						hud.show_kill_badge(is_hs)
						hud.update_shop_state(money, current_weapon, owned_weapons)
					kill_scored.emit(bot.bot_name, bot.team, is_hs)
	if (end_pos - muzzle_pos).dot(forward) > 0.15:
		_spawn_tracer(muzzle_pos, end_pos)

func _spawn_tracer(a: Vector3, b: Vector3) -> void:
	var dist: float = a.distance_to(b)
	if dist < 0.25:
		return
	var dir: Vector3 = (b - a).normalized()
	var bolt_len: float = clampf(dist * 0.55, 0.35, 3.0)
	var start_mid: Vector3 = a + dir * (bolt_len * 0.5)
	var end_mid: Vector3 = b - dir * (bolt_len * 0.5)
	var fly_time: float = clampf(dist / 135.0, 0.035, 0.16)

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.012, 0.012, bolt_len)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.90, 0.42, 0.92)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.material = mat
	mi.mesh = bm
	get_tree().current_scene.add_child(mi)
	mi.global_position = start_mid
	mi.look_at(b, Vector3.UP)

	var tw := mi.create_tween()
	tw.tween_property(mi, "global_position", end_mid, fly_time)
	tw.finished.connect(func():
		if is_instance_valid(mi):
			mi.queue_free()
	)

func take_damage(amount: int, attacker_name: String, attacker_team: String, is_headshot: bool) -> void:
	if is_dead:
		return
	var absorbed: int = mini(armor, int(amount * 0.35))
	armor -= absorbed
	hp -= (amount - absorbed)
	if hud:
		hud.update_vitals(hp, armor)
		hud.flash_damage()
	if hp <= 0:
		is_dead = true
		is_firing = false
		_play_vm_anim("Hide", 1.0)
		if hud:
			hud.show_death(attacker_name)
		player_died.emit(attacker_name, attacker_team, is_headshot)

func respawn_at(pos: Vector3, yaw_rad: float) -> void:
	global_position = pos
	_yaw = yaw_rad
	_pitch = 0.0
	rotation.y = _yaw
	cam.rotation.x = 0.0
	hp = 100
	armor = 100
	mag_ammo = 30
	reserve_ammo = 90
	is_dead = false
	is_reloading = false
	is_inspecting = false
	if hud:
		hud.hide_death()
		hud.update_vitals(hp, armor)
		hud.update_ammo(mag_ammo, reserve_ammo, false)
	_play_equip_anim()
