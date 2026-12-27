class_name OmonOfficer
extends CharacterBody3D

const Ragdoll = preload("res://scripts/Ragdoll.gd")
var _ragdoll: Ragdoll = null

const MODEL_PATH: String = "res://assets/models/omon.glb"
const AK74_MODEL_PATH: String = "res://assets/models/ak74.glb"
const CombatVFX = preload("res://scripts/CombatVFX.gd")

enum State { IN_VEHICLE, EXIT_VEHICLE, TACTICAL_ADVANCE, COMBAT_HOLD, HIT_STUN, DEFEATED }

@export var max_hp: float = 135.0
@export var walk_speed: float = 2.05
@export var sprint_speed: float = 3.45
@export var turn_speed: float = 8.0
@export var melee_range: float = 1.85
@export var shoot_cooldown: float = 1.05
@export var gravity: float = 18.0

var hp: float = 135.0
var state: State = State.TACTICAL_ADVANCE
var is_aggro: bool = true
var is_looted: bool = false
var target_player: Player = null
var tactical_pos: Vector3 = Vector3.ZERO
var _exit_target: Vector3 = Vector3.ZERO

var _col_shape: CollisionShape3D = null
var _model_pivot: Node3D = null
var _anim_player: AnimationPlayer = null
var _anim_names: Dictionary = {}
var _current_anim: String = ""

var _skel: Skeleton3D = null
var _r_upper_idx: int = -1
var _r_fore_idx: int = -1
var _r_hand_idx: int = -1
var _l_upper_idx: int = -1
var _l_fore_idx: int = -1
var _l_hand_idx: int = -1

var _ak74_pivot: Node3D = null
var _muzzle_light: OmniLight3D = null
var _muzzle_timer: float = 0.0
var _ak74_kick: float = 0.0
var _weapon_visible: bool = true

var _attack_timer: float = 0.85
var _action_lock_timer: float = 0.0
var _state_timer: float = 0.0
var _is_crouched: bool = false
var _hit_count: int = 0
var _burst_left: int = 0
var _death_variant: int = 0

# Физика мёртвого тела (отталкивание ногами как в GTA 6)
var _corpse_vel: Vector3 = Vector3.ZERO
var _corpse_spin: float = 0.0
var _corpse_kick_sfx_cd: float = 0.0
var _corpse_settle_timer: float = 0.0

# Тактические модули ИИ (scripts/omon_ai/)
var tactical_loadout: OMONLoadout = null
var _damage_sys: OMONDamage = null
var _perception: OMONPerception = null
var _comms: OMONComms = null
var _squad: OMONSquad = null

func _ready() -> void:
	add_to_group("police")
	add_to_group("omon")
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	hp = max_hp
	_death_variant = randi() % 2

	_col_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.31
	cap.height = 1.86
	_col_shape.shape = cap
	_col_shape.position = Vector3(0.0, 0.93, 0.0)
	add_child(_col_shape)

	_model_pivot = Node3D.new()
	_model_pivot.name = "ModelPivot"
	add_child(_model_pivot)

	_load_model()
	_setup_animations()
	_attach_ak74()

	if state == State.IN_VEHICLE:
		_enter_vehicle_hidden()

func setup(p: Player) -> void:
	target_player = p

func apply_tactical_loadout(loadout: OMONLoadout, comms: OMONComms, squad: OMONSquad) -> void:
	tactical_loadout = loadout
	_comms = comms
	_squad = squad
	walk_speed = loadout.move_speed_walk
	sprint_speed = loadout.move_speed_tactical
	max_hp = 120.0 + (40.0 if loadout.has_ballistic_shield else 0.0)
	hp = max_hp
	shoot_cooldown = maxf(0.85, loadout.fire_interval * 6.5)
	if _damage_sys == null:
		_damage_sys = OMONDamage.new()
		add_child(_damage_sys)
	_damage_sys.setup(self, loadout)
	_damage_sys.has_shield = false # невидимый щит делал бойца бессмертным
	if _perception == null:
		_perception = OMONPerception.new()
		add_child(_perception)
	_perception.setup(self, loadout)

func set_in_vehicle() -> void:
	state = State.IN_VEHICLE
	_weapon_visible = false
	visible = false
	collision_layer = 0
	collision_mask = 0
	if _ak74_pivot != null:
		_ak74_pivot.visible = false
	_play_anim("driving", 0.0, 1.0)

func _enter_vehicle_hidden() -> void:
	visible = false
	_weapon_visible = false
	collision_layer = 0
	collision_mask = 0
	if _ak74_pivot != null:
		_ak74_pivot.visible = false
	_play_anim("driving", 0.0, 1.0)

func deploy_from_vehicle(exit_start: Vector3, exit_out: Vector3, assigned_tactical: Vector3) -> void:
	global_position = exit_start
	_exit_target = exit_out
	tactical_pos = assigned_tactical
	visible = true
	state = State.EXIT_VEHICLE
	_state_timer = 0.85
	_weapon_visible = true
	is_aggro = true
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	var out_dir: Vector3 = exit_out - exit_start
	out_dir.y = 0.0
	if out_dir.length_squared() > 0.01:
		_model_pivot.rotation.y = atan2(out_dir.x, out_dir.z)
	_play_anim("crouch_enter", 0.12, 1.35, true)
	_attack_timer = randf_range(0.9, 1.55)

func trigger_aggro(stars: int = 5) -> void:
	if state == State.DEFEATED:
		return
	is_aggro = true
	if target_player != null:
		target_player.wanted_stars = maxi(target_player.wanted_stars, stars)

func reset_peaceful() -> void:
	if state == State.DEFEATED or state == State.IN_VEHICLE:
		return
	is_aggro = false
	_weapon_visible = false
	state = State.COMBAT_HOLD
	_play_anim("pistol_idle", 0.25, 1.0)

func loot_body(p: Player) -> String:
	if state != State.DEFEATED or is_looted or p == null:
		return ""
	is_looted = true
	var parts: Array[String] = []
	var cash: int = randi_range(7500, 28000)
	p.money += cash
	parts.append("+%d ₽" % cash)
	if randf() < 0.92:
		var bullets: int = randi_range(25, 60)
		p.ammo_reserve += bullets
		parts.append("+%d ПАТР." % bullets)
	if randf() < 0.65:
		p.armor = minf(p.max_armor, p.armor + 40.0)
		parts.append("+40 БРОНЯ")
	return "ТРОФЕИ ОМОН: " + ", ".join(parts)

func take_damage(amount: float, from_head: bool = false) -> void:
	if state == State.DEFEATED or state == State.IN_VEHICLE:
		return
	is_aggro = true
	var eff_dmg: float = amount
	if _damage_sys != null:
		var zone: OMONDamage.HitZone = OMONDamage.HitZone.HEAD if from_head else OMONDamage.HitZone.TORSO
		var shooter_pos: Vector3 = target_player.global_position if target_player != null else global_position + global_transform.basis.z
		eff_dmg = _damage_sys.apply_damage(amount, zone, target_player, shooter_pos)
	hp = maxf(0.0, hp - eff_dmg)
	_hit_count += 1
	if hp <= 0.0:
		state = State.DEFEATED
		if target_player != null:
			var to_shooter: Vector3 = target_player.global_position - global_position
			_model_pivot.rotation.y = atan2(to_shooter.x, to_shooter.z)
		_weapon_visible = false
		if _ak74_pivot != null:
			_ak74_pivot.visible = false
		if _skel != null:
			_skel.clear_bones_global_pose_override()

		collision_layer = 4
		collision_mask = 1
		if _col_shape != null:
			var lie_box := BoxShape3D.new()
			lie_box.size = Vector3(0.70, 0.34, 1.28)
			_col_shape.shape = lie_box
			_col_shape.position = Vector3(0.0, 0.17, 0.0)
			_col_shape.rotation.y = _model_pivot.rotation.y

		if target_player != null:
			var away: Vector3 = global_position - target_player.global_position
			away.y = 0.0
			if away.length_squared() > 0.01:
				_corpse_vel = away.normalized() * 1.45
				_corpse_spin = randf_range(-0.45, 0.45)

		var rd: Ragdoll = Ragdoll.new()
		if _skel != null and rd.setup(_skel, get_world_3d(), global_position.y, _corpse_vel * 2.0, from_head):
			_ragdoll = rd
			if _anim_player != null:
				_anim_player.stop(true)
		else:
			_play_anim("death_1" if (_death_variant == 0 or from_head) else "death_2", 0.14, 1.0, true)
		AudioManager.play_crouch()
		if _comms != null:
			_comms.broadcast(self, OMONComms.MsgType.DOWNED, OMONComms.Priority.HIGH, global_position)
		if target_player != null:
			target_player.money += 25000
		return

	if _hit_count % 3 == 0 and state != State.EXIT_VEHICLE:
		state = State.HIT_STUN
		_action_lock_timer = 0.42
		_play_anim("hit_chest", 0.08, 1.3, true)

func _load_model() -> void:
	var packed: PackedScene = load(MODEL_PATH) as PackedScene
	if packed == null:
		push_error("Не удалось загрузить ОМОН: " + MODEL_PATH)
		return
	var inst: Node3D = packed.instantiate() as Node3D
	inst.name = "OmonMesh"
	_model_pivot.add_child(inst)

	# Точный рост Omon 3.glb: высота в мировых единицах при scale=1.0 равна 0.980 м -> 1.86 / 0.980 = 1.898
	var sc: float = 1.898
	inst.scale = Vector3.ONE * sc
	inst.position = Vector3.ZERO

	_anim_player = _find_animation_player(inst)
	_skel = _find_skeleton(inst)

func _setup_animations() -> void:
	if _anim_player == null:
		return
	var avail: PackedStringArray = _anim_player.get_animation_list()
	_anim_names = {
		"walk": _pick(avail, ["Walk Forward"]),
		"sprint": _pick(avail, ["Sprint"]),
		"crouch_enter": _pick(avail, ["Crouch Enter"]),
		"crouch_fwd": _pick(avail, ["Crouch Forward"]),
		"crouch_left": _pick(avail, ["Crouch Left"]),
		"pistol_idle": _pick(avail, ["Pistol Idle"]),
		"pistol_shoot": _pick(avail, ["Pistol Shoot"]),
		"pistol_reload": _pick(avail, ["Pistol Reload"]),
		"hit_chest": _pick(avail, ["Hit Chest"]),
		"kick": _pick(avail, ["Kick"]),
		"driving": _pick(avail, ["Driving"]),
		"death_1": _pick(avail, ["Death 01"]),
		"death_2": _pick(avail, ["Death 02"]),
	}

	var hip_rest: Vector3 = Vector3.ZERO
	if _skel != null:
		var hi: int = _skel.find_bone("mixamorigHips")
		if hi == -1:
			hi = _skel.find_bone("Hips")
		if hi != -1:
			hip_rest = _skel.get_bone_rest(hi).origin

	for key in ["walk", "sprint", "crouch_fwd", "crouch_left", "pistol_idle", "driving"]:
		var an: String = String(_anim_names.get(key, ""))
		if an != "" and _anim_player.has_animation(an):
			var anim: Animation = _anim_player.get_animation(an)
			anim.loop_mode = Animation.LOOP_LINEAR
			_strip_root_motion(anim, hip_rest, false)

	for key in ["crouch_enter", "pistol_shoot", "pistol_reload", "hit_chest", "kick", "death_1", "death_2"]:
		var an: String = String(_anim_names.get(key, ""))
		if an != "" and _anim_player.has_animation(an):
			var anim: Animation = _anim_player.get_animation(an)
			anim.loop_mode = Animation.LOOP_NONE
			_strip_root_motion(anim, hip_rest, key.begins_with("death"))

	_play_anim("pistol_idle", 0.0, 1.0)

func _strip_root_motion(anim: Animation, rest_pos: Vector3, keep_y: bool = false) -> void:
	for t in anim.get_track_count():
		if anim.track_get_type(t) != Animation.TYPE_POSITION_3D:
			continue
		var ps: String = String(anim.track_get_path(t)).to_lower()
		if ps.ends_with("hips") or ps.ends_with(":hip"):
			for k in anim.track_get_key_count(t):
				if keep_y:
					var kv: Vector3 = anim.track_get_key_value(t, k)
					anim.track_set_key_value(t, k, Vector3(rest_pos.x, kv.y, rest_pos.z))
				else:
					anim.track_set_key_value(t, k, rest_pos)

func _attach_ak74() -> void:
	if _skel == null:
		return
	_r_upper_idx = _find_bone_fuzzy(["mixamorigRightArm", "RightArm", "R_Upperarm", "UpperArm_R"])
	_r_fore_idx = _find_bone_fuzzy(["mixamorigRightForeArm", "RightForeArm", "R_Forearm", "ForeArm_R"])
	_r_hand_idx = _find_bone_fuzzy(["mixamorigRightHand", "RightHand", "R_Hand", "Hand_R"])
	_l_upper_idx = _find_bone_fuzzy(["mixamorigLeftArm", "LeftArm", "L_Upperarm", "UpperArm_L"])
	_l_fore_idx = _find_bone_fuzzy(["mixamorigLeftForeArm", "LeftForeArm", "L_Forearm", "ForeArm_L"])
	_l_hand_idx = _find_bone_fuzzy(["mixamorigLeftHand", "LeftHand", "L_Hand", "Hand_L"])

	_ak74_pivot = Node3D.new()
	_ak74_pivot.name = "OmonAK74Pivot"
	_ak74_pivot.top_level = true
	_ak74_pivot.scale = Vector3.ONE * 1.02
	_ak74_pivot.visible = false
	add_child(_ak74_pivot)

	var packed: PackedScene = load(AK74_MODEL_PATH) as PackedScene
	if packed != null:
		var mesh: Node3D = packed.instantiate() as Node3D
		mesh.name = "OmonAK74Mesh"
		mesh.position = Vector3(0.0, -0.195, 0.0)
		mesh.rotation_degrees = Vector3(0.0, -90.0, 0.0)
		_ak74_pivot.add_child(mesh)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.name = "OmonMuzzleFlash"
	_muzzle_light.position = Vector3(0.0, 0.022, 0.451)
	_muzzle_light.light_color = Color(1.0, 0.72, 0.30, 1.0)
	_muzzle_light.light_energy = 5.4
	_muzzle_light.omni_range = 6.0
	_muzzle_light.visible = false
	_ak74_pivot.add_child(_muzzle_light)

func _process(_delta: float) -> void:
	_update_weapon_ik()

func _update_weapon_ik() -> void:
	if _skel == null:
		return
	_skel.clear_bones_global_pose_override()
	if _ak74_pivot == null:
		return
	_ak74_pivot.visible = visible and _weapon_visible and state != State.DEFEATED and state != State.IN_VEHICLE
	if not _ak74_pivot.visible:
		return
	var fwd: Vector3 = _model_pivot.global_basis.z.normalized()
	var char_right: Vector3 = fwd.cross(Vector3.UP).normalized()
	var p_r_shoulder: Vector3 = global_position + Vector3.UP * 1.44 + char_right * 0.19
	if _r_upper_idx != -1:
		p_r_shoulder = _skel.to_global(_skel.get_bone_global_pose(_r_upper_idx).origin)
	var z_axis: Vector3 = fwd
	var y_axis: Vector3 = Vector3.UP
	var x_axis: Vector3 = y_axis.cross(z_axis).normalized()
	var basis := Basis(x_axis, y_axis, z_axis)
	if _ak74_kick > 0.0005:
		basis = basis * Basis(Vector3.RIGHT, -_ak74_kick * 0.95)

	var sc: float = 1.02
	var butt_world: Vector3 = (
		p_r_shoulder
		+ Vector3.UP * (-0.064 + _ak74_kick * 0.08)
		+ char_right * (-0.015)
		+ fwd * (0.048 - _ak74_kick * 0.55)
	)
	var local_butt := Vector3(0.0, -0.037, -0.451) * sc
	var pivot_origin: Vector3 = butt_world - (basis * local_butt)
	var gun_xform := Transform3D(basis.scaled(Vector3.ONE * sc), pivot_origin)
	_ak74_pivot.global_transform = gun_xform

	# Правая рука — на пистолетной рукояти, левая — на деревянном цевье (1-в-1 как в GTA 6)
	var right_grip: Vector3 = gun_xform * Vector3(0.0, -0.060, -0.175)
	var left_handguard: Vector3 = gun_xform * Vector3(0.0, -0.018, 0.145)
	if _r_upper_idx != -1 and _r_fore_idx != -1 and _r_hand_idx != -1:
		_solve_two_bone_ik(_r_upper_idx, _r_fore_idx, _r_hand_idx, right_grip, p_r_shoulder + Vector3.DOWN * 0.45 + char_right * 0.50 - fwd * 0.25)
	if _l_upper_idx != -1 and _l_fore_idx != -1 and _l_hand_idx != -1:
		var p_l_shoulder: Vector3 = _skel.to_global(_skel.get_bone_global_pose(_l_upper_idx).origin)
		_solve_two_bone_ik(_l_upper_idx, _l_fore_idx, _l_hand_idx, left_handguard, p_l_shoulder + Vector3.DOWN * 0.50 - char_right * 0.30 - fwd * 0.18)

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

	var cos_a: float = clampf((len1 * len1 + dist * dist - len2 * len2) / (2.0 * len1 * dist), -1.0, 1.0)
	var sin_a: float = sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var to_pole: Vector3 = pole_s - p_up
	var bend_axis: Vector3 = to_pole - dir_t * to_pole.dot(dir_t)
	bend_axis = bend_axis.normalized() if bend_axis.length_squared() >= 0.0001 else Vector3.DOWN

	var new_elbow: Vector3 = p_up + dir_t * (len1 * cos_a) + bend_axis * (len1 * sin_a)
	var new_hand: Vector3 = p_up + dir_t * dist

	var q_up := Quaternion((p_fo - p_up).normalized(), (new_elbow - p_up).normalized())
	_skel.set_bone_global_pose_override(upper_idx, Transform3D(Basis(q_up) * t_up.basis, p_up), 1.0, true)

	var q_fo := Quaternion((p_ha - p_fo).normalized(), (new_hand - new_elbow).normalized())
	_skel.set_bone_global_pose_override(fore_idx, Transform3D(Basis(q_fo) * t_fo.basis, new_elbow), 1.0, true)
	_skel.set_bone_global_pose_override(hand_idx, Transform3D(Basis(q_fo) * t_ha.basis, new_hand), 1.0, true)

func _physics_process(delta: float) -> void:
	if _ak74_kick > 0.001:
		_ak74_kick = lerpf(_ak74_kick, 0.0, 1.0 - exp(-22.0 * delta))
	if _muzzle_timer > 0.0:
		_muzzle_timer -= delta
		if _muzzle_timer <= 0.0 and _muzzle_light != null:
			_muzzle_light.visible = false

	if state == State.IN_VEHICLE:
		return
	if state == State.DEFEATED:
		_update_corpse_physics(delta)
		return

	if _attack_timer > 0.0:
		_attack_timer -= delta
	if _action_lock_timer > 0.0:
		_action_lock_timer -= delta
		velocity.x = lerpf(velocity.x, 0.0, 1.0 - exp(-10.0 * delta))
		velocity.z = lerpf(velocity.z, 0.0, 1.0 - exp(-10.0 * delta))
		_apply_gravity_and_move(delta)
		return
	elif state == State.HIT_STUN:
		state = State.COMBAT_HOLD

	if state == State.EXIT_VEHICLE:
		_state_timer -= delta
		var to_ex: Vector3 = _exit_target - global_position
		to_ex.y = 0.0
		if to_ex.length() > 0.2:
			var ed: Vector3 = to_ex.normalized()
			velocity.x = ed.x * 2.2
			velocity.z = ed.z * 2.2
			_face_direction(ed, delta)
		else:
			velocity.x = 0.0
			velocity.z = 0.0
		_apply_gravity_and_move(delta)
		if _state_timer <= 0.0:
			state = State.TACTICAL_ADVANCE
		return

	if not is_aggro or target_player == null or target_player.is_dead:
		velocity.x = lerpf(velocity.x, 0.0, 1.0 - exp(-10.0 * delta))
		velocity.z = lerpf(velocity.z, 0.0, 1.0 - exp(-10.0 * delta))
		_play_anim("pistol_idle", 0.2, 1.0)
		_apply_gravity_and_move(delta)
		return

	var to_p: Vector3 = target_player.global_position - global_position
	to_p.y = 0.0
	var p_dist: float = to_p.length()
	var p_dir: Vector3 = (to_p / p_dist) if p_dist > 0.01 else Vector3.FORWARD

	# Ближний бой: пинок ногой
	if p_dist <= melee_range and target_player.vehicle == null:
		_face_direction(p_dir, delta)
		velocity.x = lerpf(velocity.x, 0.0, 1.0 - exp(-12.0 * delta))
		velocity.z = lerpf(velocity.z, 0.0, 1.0 - exp(-12.0 * delta))
		if _attack_timer <= 0.0:
			_play_anim("kick", 0.10, 1.25, true)
			_action_lock_timer = 0.65
			_attack_timer = 1.65
			AudioManager.play_crouch()
			target_player.take_damage(8.0)
		_apply_gravity_and_move(delta)
		return

	# Тактическое продвижение к позиции укрытия / фланга
	if state == State.TACTICAL_ADVANCE:
		var to_tac: Vector3 = tactical_pos - global_position
		to_tac.y = 0.0
		var tac_dist: float = to_tac.length()
		if tac_dist > 0.85 and p_dist > 7.5:
			var tdir: Vector3 = _steer(to_tac / tac_dist)
			var spd: float = sprint_speed if tac_dist > 6.5 else walk_speed
			velocity.x = tdir.x * spd
			velocity.z = tdir.z * spd
			_face_direction(tdir, delta)
			_play_anim("sprint" if tac_dist > 6.5 else "crouch_fwd", 0.16, 1.05)
		else:
			state = State.COMBAT_HOLD
			_is_crouched = randf() < 0.55
			_play_anim("crouch_enter" if _is_crouched else "pistol_idle", 0.14, 1.0)
	else:
		_face_direction(p_dir, delta)
		var los: bool = _has_los()
		if p_dist > 18.0 or not los:
			var move: Vector3 = _steer(p_dir)
			velocity.x = move.x * walk_speed
			velocity.z = move.z * walk_speed
			_face_direction(move, delta)
			_play_anim("crouch_fwd" if _is_crouched else "walk", 0.16, 1.0)
		else:
			velocity.x = lerpf(velocity.x, 0.0, 1.0 - exp(-10.0 * delta))
			velocity.z = lerpf(velocity.z, 0.0, 1.0 - exp(-10.0 * delta))
			_play_anim("pistol_idle", 0.16, 1.0)

		if _attack_timer <= 0.0 and los:
			if _burst_left <= 0:
				_burst_left = randi_range(2, 3)
			_fire_ak74()
			_burst_left -= 1
			_attack_timer = 0.24 if _burst_left > 0 else (shoot_cooldown + randf_range(0.25, 0.75))

	_apply_gravity_and_move(delta)

func _has_los() -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.45, target_player.global_position + Vector3.UP * 1.2, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _steer(dir: Vector3) -> Vector3:
	var from: Vector3 = global_position + Vector3.UP * 0.7
	for ang in [0.0, 0.8, -0.8, 1.6, -1.6]:
		var d: Vector3 = dir.rotated(Vector3.UP, ang)
		var q := PhysicsRayQueryParameters3D.create(from, from + d * 1.6, 1)
		if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			return d
	return dir

func _fire_ak74() -> void:
	_ak74_kick = 0.058
	if _muzzle_light != null:
		_muzzle_light.visible = true
		_muzzle_timer = 0.06
	AudioManager.play_ak74_shot()
	if target_player == null or target_player.is_dead:
		return
	# Честная проверка прямой видимости (без стрельбы сквозь стены)
	if _perception != null and not _perception.has_line_of_sight(global_position + Vector3.UP * 1.55, target_player):
		return
	if _comms != null:
		var armed: bool = target_player.equipped_weapon != "fist"
		_comms.report_target(self, target_player, armed, false, false)
	var vfx_root: Node = get_parent()
	var muzzle_pos: Vector3 = _muzzle_light.global_position if _muzzle_light != null else (global_position + Vector3(0.0, 1.4, 0.0))

	var dist: float = global_position.distance_to(target_player.global_position)
	var base_acc: float = tactical_loadout.base_accuracy if tactical_loadout != null else 0.76
	var cool: float = tactical_loadout.coolness if tactical_loadout != null else 0.85
	var acc: float = OMONThreatEvaluator.compute_shot_accuracy(base_acc, dist, velocity.length() > 0.6, 0.15, 0.0, _is_crouched, cool)
	var spread: float = lerpf(0.58, 0.14, acc)
	var aim_target: Vector3 = target_player.global_position + Vector3(
		randf_range(-spread, spread),
		randf_range(0.88, 1.48),
		randf_range(-spread, spread)
	)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var hit_end: Vector3 = aim_target
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(muzzle_pos, aim_target + (aim_target - muzzle_pos).normalized() * 3.5, 1 | 2 | (4 if target_player.vehicle != null else 0))
		q.exclude = [get_rid()]
		var res: Dictionary = space.intersect_ray(q)
		if not res.is_empty():
			hit_end = res["position"]
			var col: Object = res["collider"]
			var n: Vector3 = res["normal"]
			if col == target_player.vehicle and col != null:
				target_player.take_damage(1.5)  # кузов гасит большую часть урона
				CombatVFX.spawn_impact_sparks(vfx_root, hit_end, n)
			elif col == target_player:
				target_player.take_damage(5.5)
				CombatVFX.spawn_blood_burst(vfx_root, hit_end, n)
			else:
				CombatVFX.spawn_bullet_hole(vfx_root, hit_end, n)
				CombatVFX.spawn_impact_sparks(vfx_root, hit_end, n)
	CombatVFX.spawn_tracer(vfx_root, muzzle_pos, hit_end)

func knockback(v: Vector3) -> void:
	if _ragdoll != null:
		_ragdoll.hit(v)
		return
	for i in 12:
		move_and_collide(v * 0.03 * (1.0 - i / 12.0))
		await get_tree().physics_frame

func _update_corpse_physics(delta: float) -> void:
	if _ragdoll != null:
		if target_player != null:
			_ragdoll.push(target_player.global_position, target_player.velocity)
		if not _ragdoll.sleeping:
			_ragdoll.step(delta)
			global_position = Vector3(_ragdoll.pos[0].x, global_position.y, _ragdoll.pos[0].z)
			_ragdoll.apply()
		return
	if _corpse_kick_sfx_cd > 0.0:
		_corpse_kick_sfx_cd -= delta
	if target_player != null and not target_player.is_dead:
		var delta_pos: Vector3 = global_position - target_player.global_position
		delta_pos.y = 0.0
		var dist: float = delta_pos.length()
		if dist < 0.94 and dist > 0.001:
			var p_speed: float = Vector3(target_player.velocity.x, 0.0, target_player.velocity.z).length()
			var push_dir: Vector3 = delta_pos / dist
			var push_strength: float = clampf(p_speed * 1.15 + (0.94 - dist) * 5.0, 0.8, 5.0)
			_corpse_vel += push_dir * push_strength * delta * 8.5
			_corpse_spin += push_dir.cross(Vector3.UP).dot(_model_pivot.global_basis.z) * 0.45 * delta * 6.0
			if p_speed > 0.6 and _corpse_kick_sfx_cd <= 0.0:
				AudioManager.play_footstep("wood", 0)
				_corpse_kick_sfx_cd = 0.42

	for other in get_tree().get_nodes_in_group("police"):
		if other == self or other == null or not (other is Node3D):
			continue
		if int(other.get("state")) == 4 or int(other.get("state")) == 5:
			var diff: Vector3 = global_position - (other as Node3D).global_position
			diff.y = 0.0
			var d: float = diff.length()
			if d < 1.05 and d > 0.01:
				_corpse_vel += (diff / d) * (1.05 - d) * 3.8 * delta * 6.0

	var drag: float = 1.0 - exp(-6.8 * delta)
	_corpse_vel = _corpse_vel.lerp(Vector3.ZERO, drag)
	_corpse_spin = lerpf(_corpse_spin, 0.0, drag)
	if absf(_corpse_spin) > 0.01:
		_model_pivot.rotation.y += _corpse_spin * delta
		if _col_shape != null:
			_col_shape.rotation.y = _model_pivot.rotation.y
	velocity.x = _corpse_vel.x
	velocity.z = _corpse_vel.z
	_apply_gravity_and_move(delta)

	if _corpse_vel.length_squared() > 0.015:
		_corpse_settle_timer = 0.0
	else:
		_corpse_settle_timer += delta
	if _corpse_settle_timer < 1.6 and _skel != null and _model_pivot != null:
		var min_bone_y: float = INF
		for bname in ["mixamorigHead", "mixamorigSpine", "mixamorigHips", "mixamorigLeftFoot", "mixamorigRightFoot", "mixamorigLeftHand", "mixamorigRightHand"]:
			var bi: int = _skel.find_bone(bname)
			if bi != -1:
				min_bone_y = minf(min_bone_y, _skel.to_global(_skel.get_bone_global_pose(bi).origin).y)
		if min_bone_y < INF:
			var desired_shift: float = (global_position.y + 0.06) - min_bone_y
			_model_pivot.position.y = lerpf(_model_pivot.position.y, clampf(_model_pivot.position.y + desired_shift, -1.25, 0.15), 1.0 - exp(-14.0 * delta))

func _face_direction(dir: Vector3, delta: float) -> void:
	var target_yaw: float = atan2(dir.x, dir.z)
	_model_pivot.rotation.y = lerp_angle(_model_pivot.rotation.y, target_yaw, 1.0 - exp(-turn_speed * delta))

func _apply_gravity_and_move(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	elif velocity.y < 0.0:
		velocity.y = -0.1
	if hp > 0.0 and visible:
		for n in get_tree().get_nodes_in_group("police"):
			var away: Vector3 = global_position - n.global_position
			away.y = 0.0
			var l := away.length()
			if n != self and l > 0.01 and l < 1.5 and float(n.get("hp")) > 0.0:
				velocity += away / l * (1.5 - l) * 3.0
	move_and_slide()

func _play_anim(key: String, blend: float = 0.16, speed: float = 1.0, force: bool = false) -> void:
	if _anim_player == null:
		return
	var an: String = String(_anim_names.get(key, ""))
	if an == "" or not _anim_player.has_animation(an):
		return
	_anim_player.speed_scale = speed
	if force or _current_anim != an or not _anim_player.is_playing():
		_anim_player.play(an, blend)
		_current_anim = an

func _pick(avail: PackedStringArray, candidates: Array[String]) -> String:
	for c in candidates:
		for a in avail:
			if a.to_lower() == c.to_lower():
				return a
	for c in candidates:
		for a in avail:
			if c.to_lower() in a.to_lower():
				return a
	return ""

func _find_bone_fuzzy(candidates: Array[String]) -> int:
	if _skel == null:
		return -1
	var count: int = _skel.get_bone_count()
	for c in candidates:
		var cl: String = c.to_lower().replace(":", "").replace("_", "")
		for i in count:
			var bn: String = _skel.get_bone_name(i).to_lower().replace(":", "").replace("_", "")
			if bn == cl:
				return i
	for c in candidates:
		var cl: String = c.to_lower().replace(":", "").replace("_", "")
		for i in count:
			var bn: String = _skel.get_bone_name(i).to_lower().replace(":", "").replace("_", "")
			if cl in bn:
				return i
	return -1

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for ch in node.get_children():
		var f: Skeleton3D = _find_skeleton(ch)
		if f != null:
			return f
	return null

func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for ch in node.get_children():
		var f: AnimationPlayer = _find_animation_player(ch)
		if f != null:
			return f
	return null

func _compute_transformed_aabb(node: Node, parent_xform: Transform3D) -> AABB:
	var cur_xform: Transform3D = parent_xform
	if node is Node3D:
		cur_xform = parent_xform * (node as Node3D).transform
	var result := AABB()
	var has_aabb := false
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mi := node as MeshInstance3D
		var local_b: AABB = mi.mesh.get_aabb()
		var x_b: AABB = cur_xform * local_b
		# Учитываем возможный scale родительского Armature/Skeleton для Mixamo-рига
		if mi.get_parent() is Node3D and not (mi.get_parent() == _model_pivot):
			pass
		result = x_b
		has_aabb = true
	for ch in node.get_children():
		var sub: AABB = _compute_transformed_aabb(ch, cur_xform)
		if sub.size.length_squared() > 0.0001:
			result = result.merge(sub) if has_aabb else sub
			has_aabb = true
	# Страховка для Guided_humanoid_BBW32 (scale = 0.4899)
	if node.name == "OmonMesh" and has_aabb:
		var sk := _find_skeleton(node)
		if sk != null and sk.get_parent() is Node3D:
			var arm_s: float = (sk.get_parent() as Node3D).scale.y
			if arm_s > 0.05 and arm_s < 0.90:
				result = AABB(result.position * arm_s, result.size * arm_s)
	return result
