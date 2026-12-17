extends CharacterBody3D
class_name GirlCharacter

signal outfit_changed(idx: int, label: String)
signal combat_hit()
signal ammo_updated(mag: int, res: int, wid: int)
signal player_wasted()

const OUTFITS := [
	{"name": "КЭЖУАЛ (Guffy)",        "path": "res://assets/models/girl_guffy.glb",      "scale": 0.96},
	{"name": "ОГРАБЛЕНИЕ (Heist)",    "path": "res://assets/models/girl_heist.glb",      "scale": 0.96},
	{"name": "НОЧНОЙ ВЫХОД",          "path": "res://assets/models/girl_night_out.glb",  "scale": 0.95},
	{"name": "КАРГО (Cargo)",         "path": "res://assets/models/girl_cargo.glb",      "scale": 0.96},
	{"name": "ИСКАТЕЛЬ (Adventurer)", "path": "res://assets/models/girl_adventurer.glb", "scale": 0.94},
]

const WALK_SPEED := 2.45
const RUN_SPEED := 5.10
const CROUCH_SPEED := 1.45
const JUMP_VEL := 5.6
const GRAVITY := 18.0
const RIFLE_MAG_MAX := 30
const PISTOL_MAG_MAX := 12

var is_active_player := false
var is_sitting := true
var is_lying := false
var is_aiming := false
var is_crouching := false
var is_sprinting := false
var is_firing := false
var is_dead := false
var cutscene_lock := false
var outfit_idx := 0

var hp := 100.0
var max_hp := 100.0
var stamina := 1.0

var weapon_id := 0 # 0 = fists, 1 = SG 553, 2 = Pistol
var ammo_mag := 30
var ammo_reserve := 150
var pistol_mag := 12
var pistol_reserve := 84
var _recoil_kick := 0.0
var _fire_cd := 0.0
var _reload_timer := 0.0
var _punch_timer := 0.0
var _open_anim_timer := 0.0
var _punch_combo := 0
var _death_timer := 0.0

var move_input := Vector2.ZERO
var yaw := 0.0
var target_yaw := 0.0
var _pitch := -0.16

var model_pivot: Node3D = null
var model_inst: Node3D = null
var skel: Skeleton3D = null
var bone_idx: Dictionary = {}
var rest_rot: Dictionary = {}

var weapon_mount: Node3D = null
var rifle_node: Node3D = null
var pistol_node: Node3D = null
var muzzle_light: OmniLight3D = null
var _muzzle_t := 0.0

var cam_pivot: Node3D = null
var spring_arm: SpringArm3D = null
var camera: Camera3D = null

var _sfx_shot: AudioStreamPlayer = null
var _sfx_reload: AudioStreamPlayer = null
var _sfx_whoosh: AudioStreamPlayer = null
var _sfx_hit: AudioStreamPlayer = null

var _anim_t := 0.0
var _clip_u := 0.0
var _jump_timer := 0.0
var _cur_speed := 0.0
var _last_inp := Vector2.ZERO
var _turn_rate := 0.0

# Neutral standing arm/leg offsets so Mixamo T-pose quats never twist A-pose meshes
var _base_arm_q: Dictionary = {}

# Door portal & seat references
var _door_pos := Vector3.ZERO
var _door_prompt := ""
var _door_scene := ""
var _has_door := false
signal door_requested(target_scene: String)

# Companion AI state (when player controls Jason)
var companion_mode := "room" # "room" or "partner"
var partner_target: Node3D = null
var partner_enemies_group := "police"
var _ai_state := "sit" # "sit", "walk", "idle", "approach_jason"
var _ai_timer := 6.5
var _ai_target := Vector3.ZERO
var _ai_shoot_cd := 0.0
var _sofa_pos := Vector3(1.80, -0.12, -3.55)
var _sofa_rot := 2.35
var _sofa_exit := Vector3(1.15, -0.12, -2.95)
var _wander_points: Array[Vector3] = [
	Vector3(0.0, -0.12, 0.85),
	Vector3(1.15, -0.12, 1.35),
	Vector3(1.65, -0.12, -1.25),
	Vector3(-0.95, -0.12, -1.45),
	Vector3(0.55, -0.12, 2.15),
	Vector3(-0.85, -0.12, 1.15),
]

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	add_to_group("characters")

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.23
	cap.height = 1.66
	col.shape = cap
	col.position = Vector3(0.0, 0.83, 0.0)
	add_child(col)

	model_pivot = Node3D.new()
	add_child(model_pivot)

	# Weapon mount attached to model_pivot right hand area (zero mesh-twist risk)
	weapon_mount = Node3D.new()
	weapon_mount.position = Vector3(0.20, 1.08, -0.28)
	model_pivot.add_child(weapon_mount)

	_build_weapons()
	_setup_audio()

	cam_pivot = Node3D.new()
	cam_pivot.position = Vector3(0.0, 1.48, 0.0)
	add_child(cam_pivot)

	spring_arm = SpringArm3D.new()
	spring_arm.spring_length = 2.65
	spring_arm.margin = 0.16
	spring_arm.collision_mask = 1
	cam_pivot.add_child(spring_arm)

	camera = Camera3D.new()
	camera.position = Vector3(0.36, 0.0, 0.0)
	camera.fov = 58.0
	camera.near = 0.08
	camera.far = 180.0
	spring_arm.add_child(camera)

	# Precompute neutral arm deltas from IDLE frame 0 so T-pose Mixamo arms become relaxed A-pose deltas
	_base_arm_q["LeftArm"] = FemaleAnimLibrary.sample_quat(FemaleAnimLibrary.IDLE, "LeftArm", 0.0).inverse()
	_base_arm_q["RightArm"] = FemaleAnimLibrary.sample_quat(FemaleAnimLibrary.IDLE, "RightArm", 0.0).inverse()
	_base_arm_q["LeftForeArm"] = FemaleAnimLibrary.sample_quat(FemaleAnimLibrary.IDLE, "LeftForeArm", 0.0).inverse()
	_base_arm_q["RightForeArm"] = FemaleAnimLibrary.sample_quat(FemaleAnimLibrary.IDLE, "RightForeArm", 0.0).inverse()

	outfit_idx = clampi(GameSettings.girl_outfit_idx, 0, OUTFITS.size() - 1)
	set_outfit(outfit_idx)
	equip_weapon(0)
	if companion_mode == "room":
		sit_on_sofa_instant()

func _build_weapons() -> void:
	var r_sc: PackedScene = load("res://assets/models/sg553.glb")
	if r_sc:
		rifle_node = r_sc.instantiate()
		rifle_node.scale = Vector3.ONE * 0.42
		rifle_node.rotation_degrees = Vector3(0.0, -90.0, 0.0)
		rifle_node.position = Vector3(0.0, 0.0, -0.08)
		rifle_node.visible = false
		weapon_mount.add_child(rifle_node)

	var p_sc: PackedScene = load("res://assets/models/pistol.glb")
	if p_sc:
		pistol_node = p_sc.instantiate()
		pistol_node.scale = Vector3.ONE * 0.14
		pistol_node.rotation_degrees = Vector3(0.0, 90.0, 0.0)
		pistol_node.position = Vector3(0.0, 0.0, -0.04)
		pistol_node.visible = false
		weapon_mount.add_child(pistol_node)

	muzzle_light = OmniLight3D.new()
	muzzle_light.position = Vector3(0.0, 0.02, -0.45)
	muzzle_light.light_color = Color(1.0, 0.80, 0.35)
	muzzle_light.light_energy = 0.0
	muzzle_light.omni_range = 5.5
	muzzle_light.shadow_enabled = false
	weapon_mount.add_child(muzzle_light)

func _setup_audio() -> void:
	_sfx_shot = AudioStreamPlayer.new()
	_sfx_shot.stream = load("res://assets/audio/rifle_shot.wav")
	_sfx_shot.volume_db = -4.0
	add_child(_sfx_shot)

	_sfx_reload = AudioStreamPlayer.new()
	_sfx_reload.stream = load("res://assets/audio/rifle_reload.wav")
	_sfx_reload.volume_db = -4.0
	add_child(_sfx_reload)

	_sfx_whoosh = AudioStreamPlayer.new()
	_sfx_whoosh.stream = load("res://assets/audio/punch_whoosh.wav")
	_sfx_whoosh.volume_db = -5.0
	add_child(_sfx_whoosh)

	_sfx_hit = AudioStreamPlayer.new()
	_sfx_hit.stream = load("res://assets/audio/punch_hit.wav")
	_sfx_hit.volume_db = -3.0
	add_child(_sfx_hit)

func set_outfit(idx: int) -> void:
	outfit_idx = clampi(idx, 0, OUTFITS.size() - 1)
	GameSettings.girl_outfit_idx = outfit_idx
	if model_inst and is_instance_valid(model_inst):
		model_inst.queue_free()
		model_inst = null
	skel = null
	bone_idx.clear()
	rest_rot.clear()

	var data: Dictionary = OUTFITS[outfit_idx]
	var sc_res: PackedScene = load(data["path"])
	if sc_res:
		model_inst = sc_res.instantiate()
		model_inst.scale = Vector3.ONE * float(data["scale"])
		model_inst.position = Vector3.ZERO
		model_inst.rotation_degrees.y = 180.0
		model_pivot.add_child(model_inst)

		skel = model_inst.find_child("Skeleton3D", true, false)
		if skel:
			_bind_meshes(model_inst, skel)
			for i in range(skel.get_bone_count()):
				var bn := skel.get_bone_name(i)
				bone_idx[bn] = i
				rest_rot[bn] = skel.get_bone_rest(i).basis.get_rotation_quaternion()
	emit_signal("outfit_changed", outfit_idx, String(data["name"]))

func _bind_meshes(root: Node, sk: Skeleton3D) -> void:
	for c in root.get_children():
		if c is MeshInstance3D:
			if c.skeleton.is_empty():
				c.skeleton = c.get_path_to(sk)
		_bind_meshes(c, sk)

func _clamp_quat_angle(q: Quaternion, max_rad: float) -> Quaternion:
	var qq := q.normalized()
	if qq.w < 0.0:
		qq = Quaternion(-qq.x, -qq.y, -qq.z, -qq.w)
	var ang := 2.0 * acos(clampf(qq.w, -1.0, 1.0))
	if ang <= max_rad or ang < 0.0001:
		return qq
	var s := sin(max_rad * 0.5) / sin(ang * 0.5)
	return Quaternion(qq.x * s, qq.y * s, qq.z * s, cos(max_rad * 0.5)).normalized()

func _set_bone_quat(bn: String, anim_q: Quaternion, weight: float, max_rad: float = 0.72) -> void:
	if skel == null or not bone_idx.has(bn):
		return
	var idx: int = bone_idx[bn]
	var cur := skel.get_bone_pose_rotation(idx)
	var base: Quaternion = rest_rot.get(bn, Quaternion.IDENTITY)
	var safe_q := _clamp_quat_angle(anim_q, max_rad)
	skel.set_bone_pose_rotation(idx, cur.slerp(base * safe_q, weight))

func _set_bone_euler(bn: String, euler: Vector3, weight: float, max_rad: float = 1.15) -> void:
	_set_bone_quat(bn, Quaternion.from_euler(euler), weight, max_rad)

func sit_on_sofa_instant() -> void:
	is_sitting = true
	global_position = _sofa_pos
	velocity = Vector3.ZERO
	yaw = _sofa_rot
	target_yaw = _sofa_rot
	if model_pivot:
		model_pivot.rotation.y = _sofa_rot
	_ai_state = "sit"
	_ai_timer = randf_range(7.0, 12.0)

func stand_up() -> void:
	if not is_sitting:
		return
	is_sitting = false
	global_position = _sofa_exit

func toggle_sit() -> void:
	if is_sitting:
		stand_up()
	elif get_nearby_seat_name() != "":
		sit_on_sofa_instant()

func get_nearby_seat_name() -> String:
	if is_sitting:
		return "КРЕСЛО"
	if companion_mode == "room" and global_position.distance_to(_sofa_pos) < 1.65:
		return "КРЕСЛО"
	return ""

func can_sleep_here() -> bool:
	return false

func set_door_portal(pos: Vector3, prompt: String, scene_path: String) -> void:
	_door_pos = pos
	_door_prompt = prompt
	_door_scene = scene_path
	_has_door = true

func get_door_prompt() -> String:
	if not _has_door:
		return ""
	if global_position.distance_to(_door_pos) < 1.85:
		return _door_prompt
	return ""

func enter_door() -> void:
	if get_door_prompt() != "":
		emit_signal("door_requested", _door_scene)

func equip_weapon(wid: int) -> void:
	weapon_id = clampi(wid, 0, 2)
	is_firing = false
	_reload_timer = 0.0
	if rifle_node:
		rifle_node.visible = (weapon_id == 1)
	if pistol_node:
		pistol_node.visible = (weapon_id == 2)
	if weapon_id == 0:
		is_aiming = false
	_emit_ammo()

func _emit_ammo() -> void:
	if weapon_id == 1:
		emit_signal("ammo_updated", ammo_mag, ammo_reserve, weapon_id)
	elif weapon_id == 2:
		emit_signal("ammo_updated", pistol_mag, pistol_reserve, weapon_id)
	else:
		emit_signal("ammo_updated", 0, 0, weapon_id)

func toggle_aim() -> void:
	if weapon_id == 0:
		return
	is_aiming = not is_aiming
	if is_aiming:
		is_sprinting = false

func toggle_crouch() -> void:
	is_crouching = not is_crouching
	if is_crouching:
		is_sprinting = false

func start_attack() -> void:
	if is_dead or cutscene_lock:
		return
	if is_sitting:
		stand_up()
	if weapon_id == 0:
		_do_melee_punch()
	else:
		is_firing = true
		if _fire_cd <= 0.0:
			_fire_shot()

func stop_attack() -> void:
	is_firing = false

func reload_weapon() -> void:
	if _reload_timer > 0.0:
		return
	if weapon_id == 1 and ammo_mag < RIFLE_MAG_MAX and ammo_reserve > 0:
		_reload_timer = 1.25
		if _sfx_reload: _sfx_reload.play()
	elif weapon_id == 2 and pistol_mag < PISTOL_MAG_MAX and pistol_reserve > 0:
		_reload_timer = 0.95
		if _sfx_reload: _sfx_reload.play()

func _finish_reload() -> void:
	if weapon_id == 1:
		var need := RIFLE_MAG_MAX - ammo_mag
		var take := mini(need, ammo_reserve)
		ammo_mag += take
		ammo_reserve -= take
	elif weapon_id == 2:
		var need := PISTOL_MAG_MAX - pistol_mag
		var take := mini(need, pistol_reserve)
		pistol_mag += take
		pistol_reserve -= take
	_emit_ammo()

func _do_melee_punch() -> void:
	if _punch_timer > 0.0:
		return
	_punch_timer = 0.36
	_punch_combo = (_punch_combo + 1) % 2
	if _sfx_whoosh:
		_sfx_whoosh.play()
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3(0.0, 1.15, 0.0)
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var q := PhysicsRayQueryParameters3D.create(origin, origin + fwd * 1.9)
	q.exclude = [self]
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var col: Object = hit["collider"]
		if col and col.has_method("take_damage"):
			col.take_damage(24.0)
			emit_signal("combat_hit")
			if _sfx_hit: _sfx_hit.play()

func _fire_shot() -> void:
	if _reload_timer > 0.0:
		return
	if weapon_id == 1:
		if ammo_mag <= 0:
			reload_weapon()
			return
		ammo_mag -= 1
		_fire_cd = 0.115
		_recoil_kick = minf(1.0, _recoil_kick + 0.36)
	elif weapon_id == 2:
		if pistol_mag <= 0:
			reload_weapon()
			return
		pistol_mag -= 1
		_fire_cd = 0.24
		_recoil_kick = minf(1.0, _recoil_kick + 0.45)
	else:
		return

	_muzzle_t = 0.055
	if muzzle_light:
		muzzle_light.light_energy = 3.6
	if _sfx_shot:
		_sfx_shot.pitch_scale = randf_range(0.95, 1.07) if weapon_id == 1 else randf_range(1.12, 1.24)
		_sfx_shot.play()
	_emit_ammo()

	# Raycast straight from camera crosshair
	var from := camera.global_position if (is_active_player and camera) else (global_position + Vector3(0.0, 1.35, 0.0))
	var dir := (-camera.global_transform.basis.z) if (is_active_player and camera) else (-model_pivot.global_transform.basis.z)
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 95.0)
	q.exclude = [self]
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var col: Object = hit["collider"]
		if col and col.has_method("take_damage"):
			var dmg := 34.0 if weapon_id == 1 else 28.0
			col.take_damage(dmg)
			emit_signal("combat_hit")
		elif col and col.has_method("hit_by_bullet"):
			col.hit_by_bullet(hit["position"], dir)
			emit_signal("combat_hit")

func take_damage(amount: float) -> void:
	if is_dead:
		return
	hp = maxf(0.0, hp - amount)
	if hp <= 0.0:
		die()

func die() -> void:
	if is_dead:
		return
	is_dead = true
	is_firing = false
	_death_timer = 0.0
	emit_signal("player_wasted")

func add_look_delta(dx: float, dy: float) -> void:
	var old_t := target_yaw
	target_yaw -= dx * 0.0046 * GameSettings.cam_sensitivity
	_turn_rate = clampf((target_yaw - old_t) * 18.0, -1.0, 1.0)
	_pitch = clampf(_pitch - dy * 0.0040 * GameSettings.cam_sensitivity, -0.52, 0.42)

func set_active(active: bool) -> void:
	is_active_player = active
	move_input = Vector2.ZERO
	is_firing = false
	if active:
		if camera:
			camera.current = true
		_emit_ammo()
	else:
		is_aiming = false
		is_sprinting = false
		_ai_timer = randf_range(3.5, 7.0)

func play_open_anim() -> void:
	_open_anim_timer = 1.6

func jump() -> void:
	if is_dead or cutscene_lock:
		return
	if is_sitting:
		stand_up()
		return
	if is_on_floor():
		velocity.y = JUMP_VEL
		_jump_timer = 0.0

func _physics_process(delta: float) -> void:
	_anim_t += delta
	_turn_rate = lerpf(_turn_rate, 0.0, delta * 8.0)
	yaw = lerp_angle(yaw, target_yaw, delta * 12.0)

	if _recoil_kick > 0.0:
		_recoil_kick = maxf(0.0, _recoil_kick - delta * 4.5)
	if _fire_cd > 0.0:
		_fire_cd -= delta
	if _punch_timer > 0.0:
		_punch_timer -= delta
	if _open_anim_timer > 0.0:
		_open_anim_timer -= delta
	if _muzzle_t > 0.0:
		_muzzle_t -= delta
		if _muzzle_t <= 0.0 and muzzle_light:
			muzzle_light.light_energy = 0.0
	if _reload_timer > 0.0:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_finish_reload()

	if is_dead:
		_death_timer += delta
		_animate_girl(delta)
		return

	if is_active_player and is_firing and _fire_cd <= 0.0 and _reload_timer <= 0.0:
		if weapon_id == 1:
			_fire_shot()
		elif weapon_id == 2:
			_fire_shot()

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
		_jump_timer += delta
	else:
		velocity.y = maxf(velocity.y, 0.0)
		_jump_timer = 0.0

	var move_dir := Vector3.ZERO
	var spd_target := 0.0
	var inp := Vector2.ZERO

	if is_active_player and not cutscene_lock:
		inp = move_input
		if Input.is_action_pressed("ui_up"): inp.y -= 1.0
		if Input.is_action_pressed("ui_down"): inp.y += 1.0
		if Input.is_action_pressed("ui_left"): inp.x -= 1.0
		if Input.is_action_pressed("ui_right"): inp.x += 1.0
		if inp.length() > 1.0:
			inp = inp.normalized()

		if inp.length() > 0.14:
			if is_sitting:
				stand_up()
			var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
			var right := Vector3(cos(yaw), 0.0, -sin(yaw))
			# Joystick Y is negative up, positive down
			move_dir = (fwd * (-inp.y) + right * inp.x).normalized()
			if is_crouching:
				spd_target = CROUCH_SPEED * inp.length()
			else:
				spd_target = (RUN_SPEED if is_sprinting else WALK_SPEED) * inp.length() * GameSettings.get_speed_mult(1)
	elif not cutscene_lock:
		if companion_mode == "partner":
			move_dir = _update_partner_ai(delta)
			spd_target = 3.45 if move_dir.length() > 0.1 else 0.0
		else:
			move_dir = _update_room_ai(delta)
			spd_target = 1.65 if move_dir.length() > 0.1 else 0.0

	_last_inp = inp

	if is_sitting:
		velocity.x = 0.0
		velocity.z = 0.0
	else:
		velocity.x = lerpf(velocity.x, move_dir.x * spd_target, delta * 10.0)
		velocity.z = lerpf(velocity.z, move_dir.z * spd_target, delta * 10.0)
		move_and_slide()
		if global_position.y < -3.0:
			global_position.y = 0.25
			velocity.y = 0.0

	_cur_speed = Vector2(velocity.x, velocity.z).length()
	if model_pivot:
		if is_aiming and is_active_player:
			model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, yaw, delta * 14.0)
		elif _cur_speed > 0.18:
			var ang := atan2(-velocity.x, -velocity.z)
			model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, ang, delta * 10.0)

	_animate_girl(delta)

	if weapon_mount:
		var show_w := (weapon_id == 1 or weapon_id == 2) and not is_sitting
		weapon_mount.visible = show_w
		if show_w:
			var wy := 1.06 if is_crouching else 1.24 if is_aiming else 1.08
			weapon_mount.position = Vector3(0.20, wy, -0.26 + _recoil_kick * 0.08)

	if is_active_player and cam_pivot:
		cam_pivot.position.y = lerpf(cam_pivot.position.y, 1.15 if is_crouching else 1.48, delta * 10.0)
		cam_pivot.rotation = Vector3(_pitch, yaw, 0.0)
		if spring_arm:
			var want_len := 1.85 if is_aiming else 2.65
			spring_arm.spring_length = lerpf(spring_arm.spring_length, want_len, delta * 8.0)

func _update_room_ai(delta: float) -> Vector3:
	_ai_timer -= delta
	if _ai_state == "sit":
		global_position = _sofa_pos
		if model_pivot:
			model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, _sofa_rot, delta * 6.0)
		if _ai_timer <= 0.0:
			stand_up()
			if partner_target and randf() < 0.45:
				_ai_state = "approach_jason"
			else:
				_ai_state = "walk"
				_ai_target = _wander_points[randi() % _wander_points.size()]
			_ai_timer = randf_range(5.0, 9.0)
		return Vector3.ZERO
	elif _ai_state == "approach_jason" and partner_target:
		var to_j := (partner_target.global_position + Vector3(-0.75, 0.0, 0.65)) - global_position
		to_j.y = 0.0
		if to_j.length() < 0.65 or _ai_timer <= 0.0:
			_ai_state = "idle"
			_ai_timer = randf_range(2.8, 5.2)
			return Vector3.ZERO
		return to_j.normalized()
	elif _ai_state == "walk":
		var to_t := _ai_target - global_position
		to_t.y = 0.0
		if to_t.length() < 0.35 or _ai_timer <= 0.0:
			if randf() < 0.40:
				sit_on_sofa_instant()
			else:
				_ai_state = "idle"
				_ai_timer = randf_range(2.2, 4.8)
			return Vector3.ZERO
		return to_t.normalized()
	else:
		if partner_target and model_pivot:
			var look_v := partner_target.global_position - global_position
			look_v.y = 0.0
			if look_v.length() > 0.3:
				model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, atan2(-look_v.x, -look_v.z), delta * 4.0)
		if _ai_timer <= 0.0:
			if randf() < 0.36:
				sit_on_sofa_instant()
			elif partner_target and randf() < 0.42:
				_ai_state = "approach_jason"
				_ai_timer = randf_range(4.5, 8.0)
			else:
				_ai_state = "walk"
				_ai_target = _wander_points[randi() % _wander_points.size()]
				_ai_timer = randf_range(5.0, 9.0)
		return Vector3.ZERO

func _update_partner_ai(delta: float) -> Vector3:
	is_sitting = false
	if weapon_id != 1:
		equip_weapon(1)
	_ai_shoot_cd -= delta

	# Shoot nearest police officer within 24m
	var best_enemy: Node3D = null
	var best_d := 24.0
	for n in get_tree().get_nodes_in_group(partner_enemies_group):
		if n is Node3D and not n.get("is_dead"):
			var d := global_position.distance_to(n.global_position)
			if d < best_d:
				best_d = d
				best_enemy = n

	if best_enemy:
		is_aiming = true
		var to_e := best_enemy.global_position - global_position
		to_e.y = 0.0
		if model_pivot and to_e.length() > 0.2:
			model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, atan2(-to_e.x, -to_e.z), delta * 10.0)
		if _ai_shoot_cd <= 0.0:
			_ai_shoot_cd = randf_range(0.45, 0.85)
			_muzzle_t = 0.05
			if muzzle_light: muzzle_light.light_energy = 2.8
			if _sfx_shot:
				_sfx_shot.pitch_scale = randf_range(0.96, 1.08)
				_sfx_shot.play()
			if best_enemy.has_method("take_damage") and randf() < 0.72:
				best_enemy.take_damage(22.0)
	else:
		is_aiming = false

	# Follow Jason at tactical flank offset
	if partner_target:
		var flank := partner_target.global_position + Vector3(-1.85, 0.0, 1.35)
		var to_f := flank - global_position
		to_f.y = 0.0
		if to_f.length() > 1.4:
			return to_f.normalized()
	return Vector3.ZERO

func _apply_safe_track(track: Dictionary, u: float, w: float) -> void:
	for bn in track.keys():
		var q := FemaleAnimLibrary.sample_quat(track, bn, u)
		# Convert T-pose Mixamo arm rotations into safe deltas relative to IDLE standing pose
		if _base_arm_q.has(bn):
			var dq: Quaternion = _base_arm_q[bn] * q
			_set_bone_quat(bn, dq, w, 0.42)
		elif bn == "Hips":
			_set_bone_quat(bn, q, w, 0.22)
		elif bn == "LeftUpLeg" or bn == "RightUpLeg":
			_set_bone_quat(bn, q, w, 0.52)
		elif bn == "LeftLeg" or bn == "RightLeg":
			_set_bone_quat(bn, q, w, 0.62)
		else:
			_set_bone_quat(bn, q, w, 0.36)

func _animate_girl(delta: float) -> void:
	if model_pivot == null:
		return
	var w := clampf(delta * 12.0, 0.0, 1.0)

	# 0. Death pose
	if is_dead:
		var p := clampf(_death_timer / 0.85, 0.0, 1.0)
		model_pivot.rotation.x = lerpf(model_pivot.rotation.x, -1.52, p)
		model_pivot.position.y = lerpf(model_pivot.position.y, 0.14, p)
		return

	# 1. Sitting on sofa watching TV (gentle, natural, zero hip spikes!)
	if is_sitting:
		model_pivot.position.y = lerpf(model_pivot.position.y, -0.32, delta * 10.0)
		model_pivot.rotation.x = lerpf(model_pivot.rotation.x, 0.0, delta * 8.0)
		if skel:
			var iu := fmod(_anim_t / maxf(0.1, FemaleAnimLibrary.IDLE_DURATION), 1.0)
			var breathe := sin(_anim_t * 2.1) * 0.025
			_set_bone_euler("Spine", Vector3(breathe, 0.0, 0.0), w)
			_set_bone_euler("Spine1", Vector3(breathe * 0.6, sin(_anim_t * 0.6) * 0.03, 0.0), w)
			_set_bone_euler("Head", Vector3(-0.04, sin(_anim_t * 0.5) * 0.07, 0.0), w)
			_set_bone_euler("LeftUpLeg", Vector3(-0.92, 0.0, 0.04), w, 1.0)
			_set_bone_euler("RightUpLeg", Vector3(-0.92, 0.0, -0.04), w, 1.0)
			_set_bone_euler("LeftLeg", Vector3(0.95, 0.0, 0.0), w, 1.05)
			_set_bone_euler("RightLeg", Vector3(0.95, 0.0, 0.0), w, 1.05)
			_set_bone_euler("LeftArm", Vector3(-0.18, 0.0, -0.06), w, 0.35)
			_set_bone_euler("RightArm", Vector3(-0.18, 0.0, 0.06), w, 0.35)
			_set_bone_euler("LeftForeArm", Vector3(-0.22, 0.0, 0.0), w, 0.35)
			_set_bone_euler("RightForeArm", Vector3(-0.22, 0.0, 0.0), w, 0.35)
			var _unused := iu
		return

	# Reset upright posture
	model_pivot.rotation.x = lerpf(model_pivot.rotation.x, 0.0, delta * 10.0)

	# 2. Crouch stance
	if is_crouching:
		model_pivot.position.y = lerpf(model_pivot.position.y, -0.26, delta * 10.0)
		if skel:
			_set_bone_euler("LeftUpLeg", Vector3(-0.55, 0.0, 0.0), w, 0.65)
			_set_bone_euler("RightUpLeg", Vector3(-0.55, 0.0, 0.0), w, 0.65)
			_set_bone_euler("LeftLeg", Vector3(0.75, 0.0, 0.0), w, 0.85)
			_set_bone_euler("RightLeg", Vector3(0.75, 0.0, 0.0), w, 0.85)
			_set_bone_euler("Spine", Vector3(0.18, 0.0, 0.0), w, 0.35)
		return

	# 3. Jumping
	if not is_on_floor():
		model_pivot.position.y = lerpf(model_pivot.position.y, 0.0, delta * 10.0)
		var ju := clampf(_jump_timer / maxf(0.1, FemaleAnimLibrary.JUMP_DURATION * 0.72), 0.0, 1.0)
		if skel:
			_apply_safe_track(FemaleAnimLibrary.JUMP, ju, clampf(delta * 14.0, 0.0, 1.0))
		return

	# 3b. Opening fridge door (Opening 2.fbx)
	if _open_anim_timer > 0.0 and skel:
		var ou: float = clampf(1.0 - (_open_anim_timer / 1.6), 0.0, 1.0)
		_apply_safe_track(OpenAnimLibrary.OPENING_DOOR, ou, w)
		return

	# 4. Melee punch swing
	if _punch_timer > 0.0 and skel:
		var sw := sin((1.0 - _punch_timer / 0.36) * PI)
		var arm := "RightArm" if _punch_combo == 0 else "LeftArm"
		_set_bone_euler(arm, Vector3(-0.85 * sw, 0.0, 0.0), w, 0.95)
		_set_bone_euler("Spine1", Vector3(0.0, (-0.25 if _punch_combo == 0 else 0.25) * sw, 0.0), w, 0.4)
		return

	# 5. Aiming (safe forward weapon stance)
	if is_aiming:
		model_pivot.position.y = lerpf(model_pivot.position.y, 0.0, delta * 10.0)
		if skel:
			var kick := _recoil_kick * 0.14
			_set_bone_euler("Spine", Vector3(-0.04 + kick * 0.3, 0.0, 0.0), w, 0.30)
			_set_bone_euler("Spine1", Vector3(-0.05 + kick * 0.4, 0.0, 0.0), w, 0.30)
			_set_bone_euler("RightArm", Vector3(-0.62 - kick, 0.0, 0.06), w, 0.75)
			_set_bone_euler("RightForeArm", Vector3(-0.35, 0.0, 0.0), w, 0.55)
			_set_bone_euler("LeftArm", Vector3(-0.54 - kick * 0.6, 0.0, -0.14), w, 0.75)
			_set_bone_euler("LeftForeArm", Vector3(-0.42, 0.0, 0.0), w, 0.55)
			_set_bone_euler("LeftUpLeg", Vector3(0.0, 0.0, 0.0), w, 0.3)
			_set_bone_euler("RightUpLeg", Vector3(0.0, 0.0, 0.0), w, 0.3)
			_set_bone_euler("LeftLeg", Vector3(0.0, 0.0, 0.0), w, 0.3)
			_set_bone_euler("RightLeg", Vector3(0.0, 0.0, 0.0), w, 0.3)
		return

	# 6. Moving: Run / Tough Walk / Strafe
	if _cur_speed > 0.22:
		var run_ratio := clampf((_cur_speed - WALK_SPEED) / maxf(0.1, RUN_SPEED - WALK_SPEED), 0.0, 1.0)
		var track: Dictionary = FemaleAnimLibrary.TOUGH_WALK
		var dur: float = FemaleAnimLibrary.TOUGH_WALK_DURATION
		var dy_arr: Array = FemaleAnimLibrary.TOUGH_WALK_HIPS_DY

		if run_ratio > 0.45:
			if absf(_last_inp.x) > absf(_last_inp.y) * 1.25:
				track = FemaleAnimLibrary.STRAFE_L if _last_inp.x < 0.0 else FemaleAnimLibrary.STRAFE_R
				dur = FemaleAnimLibrary.STRAFE_L_DURATION
				dy_arr = FemaleAnimLibrary.STRAFE_L_HIPS_DY
			else:
				track = FemaleAnimLibrary.RUN
				dur = FemaleAnimLibrary.RUN_DURATION
				dy_arr = FemaleAnimLibrary.RUN_HIPS_DY
		elif absf(_last_inp.x) > absf(_last_inp.y) * 1.25:
			track = FemaleAnimLibrary.STRAFE_WALK_L if _last_inp.x < 0.0 else FemaleAnimLibrary.STRAFE_WALK_R
			dur = FemaleAnimLibrary.STRAFE_WALK_L_DURATION
			dy_arr = FemaleAnimLibrary.STRAFE_WALK_L_HIPS_DY

		_clip_u = fmod(_clip_u + delta / maxf(0.15, dur), 1.0)
		var dy := FemaleAnimLibrary.sample_float(dy_arr, _clip_u) * 0.35
		model_pivot.position.y = lerpf(model_pivot.position.y, dy, delta * 12.0)
		if skel:
			_apply_safe_track(track, _clip_u, w)
		return

	# 7. Turning in place
	if absf(_turn_rate) > 0.28 and skel:
		var t_track: Dictionary = FemaleAnimLibrary.TURN_L if _turn_rate > 0.0 else FemaleAnimLibrary.TURN_R
		var tu := fmod(_anim_t / maxf(0.1, FemaleAnimLibrary.TURN_L_DURATION), 1.0)
		_apply_safe_track(t_track, tu, w)
		return

	# 8. Relaxed standing idle (safe delta + subtle breathing — ZERO arm twist!)
	model_pivot.position.y = lerpf(model_pivot.position.y, 0.0, delta * 10.0)
	if skel:
		var iu := fmod(_anim_t / maxf(0.1, FemaleAnimLibrary.IDLE_DURATION), 1.0)
		_apply_safe_track(FemaleAnimLibrary.IDLE, iu, w * 0.75)
