class_name OmonOfficer
extends CharacterBody3D

const MODEL_PATH: String = "res://assets/models/omon.glb"
const AK74_MODEL_PATH: String = "res://assets/models/ak74.glb"
const CombatVFX = preload("res://scripts/CombatVFX.gd")
const CopSpacing = preload("res://scripts/combat/CopSpacing.gd")
const CopBody = preload("res://scripts/combat/CopBody.gd")

enum State { IN_VEHICLE, EXIT_VEHICLE, TACTICAL_ADVANCE, COMBAT_HOLD, HIT_STUN, DEFEATED, DOOR_COVER }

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
var disarmed: bool = false
var cover_car: Node3D = null
var _cover_time: float = 0.0
var _cover_low: bool = false
var _exit_step: int = 0
var _shout_cd: float = 2.0
var _death_variant: int = 0

# Бой: падение тела, реакция на пули и удары
var _body = null
var _grabbed: bool = false
var _grab_t: float = 0.0
var _flinch: float = 0.0
var _flinch_dir := Vector3.BACK
var _bend: float = 0.0
var _melee_t: float = -1.0
var _pain_cd: float = 0.0
var _spine_idx: int = -1
var _head_idx: int = -1

# Тактические модули ИИ (scripts/omon_ai/)
var tactical_loadout: OMONLoadout = null
var _damage_sys: OMONDamage = null
var _perception: OMONPerception = null
var _comms: OMONComms = null
var _squad: OMONSquad = null

var _rounds := 30
var _service_time := 0.0
var _clip: Node3D
var _clip_rest := Transform3D.IDENTITY
var _lower := 1.0
var _kick_speed := 0.0
var _motion_clock := 0.0
var _pitch_visual := 0.0
var _shot_age := 5.0
var _arm_blend := 0.0

func _hand_cycle() -> float:
	var phase := 1.0 - _service_time / 2.35
	return smoothstep(0.08,0.43,phase)-smoothstep(0.56,0.86,phase)


func _ready() -> void:
	process_priority = 2
	AudioManager.assign_voice(self,1)
	add_to_group("police")
	add_to_group("omon")
	collision_layer = 4
	collision_mask = 1 | 2 | 4 | 8
	hp = max_hp
	_death_variant = randi() % 2

	_col_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.31
	cap.height = 2.0
	_col_shape.shape = cap
	_col_shape.position = Vector3(0.0, 0.93, 0.0)
	add_child(_col_shape)

	_model_pivot = Node3D.new()
	_model_pivot.name = "ModelPivot"
	add_child(_model_pivot)

	_load_model()
	_setup_animations()
	_attach_ak74()
	_spine_idx = _find_bone_fuzzy(["mixamorigSpine1", "Spine01"])
	_head_idx = _find_bone_fuzzy(["mixamorigHead", "Head"])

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
	preload("res://scripts/police/CopSeat.gd").leave(self,exit_out)
	_exit_target = exit_out
	tactical_pos = assigned_tactical
	visible = true
	state = State.EXIT_VEHICLE
	_state_timer = 2.2
	_exit_step = 0
	_weapon_visible = true
	is_aggro = true
	collision_layer = 4
	collision_mask = 1  # пока выходит из кабины, борт машины не мешает
	var out_dir: Vector3 = exit_out - exit_start
	out_dir.y = 0.0
	if not has_meta("egress") and out_dir.length_squared() > 0.01:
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
		p.add_ammo("ak74", bullets)
		if SettingsManager.owns_pm:
			p.add_ammo("pm", randi_range(6, 16))
		parts.append("+%d ПАТР." % bullets)
	if randf() < 0.65:
		p.armor = minf(p.max_armor, p.armor + 40.0)
		parts.append("+40 БРОНЯ")
	return "ТРОФЕИ ОМОН: " + ", ".join(parts)

func take_damage(amount: float, from_head: bool = false, hit_pos: Vector3 = Vector3.ZERO, hit_dir: Vector3 = Vector3.ZERO) -> void:
	if hit_pos != Vector3.ZERO and hp > 0.0:
		_add_wound(hit_pos, hit_dir)
	if state == State.DEFEATED or state == State.IN_VEHICLE:
		return
	is_aggro = true
	var dir: Vector3 = hit_dir
	if dir.length_squared() < 0.01:
		dir = global_position - target_player.global_position if target_player != null else -_model_pivot.global_basis.z
	dir.y = 0.0
	dir = dir.normalized()
	var eff_dmg: float = amount
	if _damage_sys != null:
		var zone: OMONDamage.HitZone = OMONDamage.HitZone.HEAD if from_head else OMONDamage.HitZone.TORSO
		var shooter_pos: Vector3 = target_player.global_position if target_player != null else global_position + global_transform.basis.z
		eff_dmg = _damage_sys.apply_damage(amount, zone, target_player, shooter_pos)
	hp = maxf(0.0, hp - eff_dmg)
	_hit_count += 1
	_flinch = 1.0
	_flinch_dir = dir
	if hp <= 0.0:
		var kind: String = "head"
		if not from_head:
			var low: bool = hit_pos != Vector3.ZERO and hit_pos.y < global_position.y + 1.1
			var kinds: Array = ["gut", "knees"] if low else ["chest", "spin", "chest", "knees"]
			kind = String(kinds.pick_random())
		_die(dir, kind)
		return
	if _pain_cd <= 0.0:
		_pain_cd = 0.4
		AudioManager.play_at("cop_pain", head_point(), 1.0, 0.9)
	velocity += dir * 1.2
	if _hit_count % 3 == 0 and state != State.EXIT_VEHICLE:
		state = State.HIT_STUN
		_action_lock_timer = 0.42
		_play_anim("hit_chest", 0.08, 1.5, true)

func _die(dir: Vector3, kind: String) -> void:
	var at: Vector3 = head_point()
	state = State.DEFEATED
	hp = 0.0
	_grabbed = false
	_weapon_visible = false
	if _muzzle_light != null:
		_muzzle_light.visible = false
	_body = CopBody.new()
	if not _body.die(self, _skel, _anim_player, _ak74_pivot, kind, dir):
		_body = null
		_play_anim("death_1", 0.14, 1.0, true)
	AudioManager.play_at("cop_death", at, 3.0, 0.9)
	if _comms != null:
		_comms.broadcast(self, OMONComms.MsgType.DOWNED, OMONComms.Priority.HIGH, global_position)
	if target_player != null:
		target_player.money += 25000

func melee_hit(dmg: float, heavy: bool, dir: Vector3, at: Vector3) -> void:
	if state == State.DEFEATED or state == State.IN_VEHICLE:
		return
	is_aggro = true
	if not heavy and state != State.HIT_STUN and randf() < 0.22:
		dmg *= 0.35
		AudioManager.play_at("impact_wood", at, -4.0, 0.7)
	if not disarmed and _weapon_visible and randf() < (0.6 if heavy else 0.25):
		disarmed = true
		_weapon_visible = false
		_burst_left = 0
		if _ak74_pivot != null:
			_ak74_pivot.visible = false
		AudioManager.play_at("weapon_knock", at, 4.0)
		preload("res://scripts/Pickup.gd").drop(get_parent(), "ak74", global_position + Vector3.UP * 1.25, dir * 2.2 + Vector3.UP * 1.8)
	hp = maxf(0.0, hp - dmg)
	_flinch = 1.25
	_flinch_dir = dir
	if hp <= 0.0:
		_die(dir, "throw" if heavy else "knees")
		return
	AudioManager.play_at("cop_pain", at, 1.0, 0.9)
	state = State.HIT_STUN
	_melee_t = -1.0
	_action_lock_timer = 0.9 if heavy else 0.5
	velocity.x = dir.x * (4.6 if heavy else 2.0)
	velocity.z = dir.z * (4.6 if heavy else 2.0)
	_play_anim("hit_chest", 0.08, 1.6, true)

func grab(by: Node3D) -> void:
	if state == State.DEFEATED:
		return
	_grabbed = true
	_grab_t = 0.0
	state = State.HIT_STUN
	velocity = Vector3.ZERO
	_melee_t = -1.0
	_weapon_visible = false
	var to: Vector3 = by.global_position - global_position
	_model_pivot.rotation.y = atan2(to.x, to.z)
	_play_anim("pistol_idle", 0.1, 1.0, true)

func set_bend(w: float) -> void:
	_bend = w

func execute(dir: Vector3) -> void:
	if state != State.DEFEATED:
		_die(dir.normalized(), "throw")

func head_point() -> Vector3:
	if _skel != null and _head_idx >= 0 and state != State.DEFEATED:
		return _skel.to_global(_skel.get_bone_global_pose(_head_idx).origin)
	return global_position + Vector3.UP * 1.66

func chest_point() -> Vector3:
	if _skel != null and _spine_idx >= 0 and state != State.DEFEATED:
		return _skel.to_global(_skel.get_bone_global_pose(_spine_idx).origin) + Vector3.UP * 0.12
	return global_position + Vector3.UP * 1.32

func is_head_hit(at: Vector3) -> bool:
	return at.y >= head_point().y - 0.14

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
		_clip = mesh.find_child("Magazine",true,false) as Node3D
		if _clip: _clip_rest = _clip.transform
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
	if _skel == null or state == State.DEFEATED:
		return
	_skel.clear_bones_global_pose_override()
	if has_meta("egress"):
		preload("res://scripts/police/CopSeat.gd").legs(self)
	var fwd_body: Vector3 = _model_pivot.global_basis.z.normalized()
	if _bend > 0.01:
		CopBody.twist_bone(_skel, _spine_idx, Vector3.UP.cross(fwd_body), _bend * 0.85)
	if _flinch > 0.01:
		var axis: Vector3 = Vector3.UP.cross(_flinch_dir)
		CopBody.twist_bone(_skel, _spine_idx, axis, _flinch * 0.36)
		CopBody.twist_bone(_skel, _head_idx, axis, _flinch * 0.3)
	if _ak74_pivot == null:
		return
	_ak74_pivot.visible = visible and _weapon_visible and not disarmed and state != State.DEFEATED and state != State.IN_VEHICLE
	if not _ak74_pivot.visible:
		return
	var fwd: Vector3 = _model_pivot.global_basis.z.normalized()
	var char_right: Vector3 = fwd.cross(Vector3.UP).normalized()
	var lean := (1.0-_lower)*0.085 + _ak74_kick*0.36
	CopBody.twist_bone(_skel,_head_idx,fwd,lean)
	var lift := _pitch_visual*(1.0-_lower) + sin(_motion_clock)*0.006
	var draw := 1.0-smoothstep(0.0,1.0,_arm_blend)
	var p_r_shoulder: Vector3 = global_position + Vector3.UP * 1.44 + char_right * 0.19
	if _r_upper_idx != -1:
		p_r_shoulder = _skel.to_global(_skel.get_bone_global_pose(_r_upper_idx).origin)
	var z_axis: Vector3 = (fwd + Vector3.UP*(lift-0.56*_lower-0.46*draw)).normalized()
	var y_axis: Vector3 = (Vector3.UP-z_axis*z_axis.y).normalized()
	var x_axis: Vector3 = y_axis.cross(z_axis).normalized()
	var basis := Basis(x_axis, y_axis, z_axis)
	if _ak74_kick > 0.0005:
		basis = basis * Basis(Vector3.RIGHT, -_ak74_kick * 0.95)

	var sc: float = 0.93
	var butt_world: Vector3 = (
		p_r_shoulder
		+ Vector3.UP * (0.012 - 0.11*_lower - 0.06*draw + _ak74_kick * 0.08)
		+ char_right * (-0.015)
		+ fwd * (0.048 - _ak74_kick * 0.55 + 0.04*draw)
	)
	var local_butt := Vector3(0.0, -0.037, -0.451) * sc
	var pivot_origin: Vector3 = butt_world - (basis * local_butt)
	var gun_xform := Transform3D(basis.scaled(Vector3.ONE * sc), pivot_origin)
	_ak74_pivot.global_transform = gun_xform

	# Правая рука — на пистолетной рукояти, левая — на деревянном цевье (1-в-1 как в GTA 6)
	var right_grip: Vector3 = gun_xform * Vector3(0.0, -0.060, -0.175)
	var left_handguard: Vector3 = gun_xform * Vector3(0.0, -0.018, 0.108)
	var cycle := _hand_cycle()
	var belt := p_r_shoulder - char_right*0.32 + Vector3.DOWN*0.5 + fwd*0.1
	var well := gun_xform * Vector3(0,-0.12,-0.055)
	left_handguard = left_handguard.lerp(well,smoothstep(0.0,0.18,1.0-_service_time/2.35)-smoothstep(0.80,1.0,1.0-_service_time/2.35)).lerp(belt,cycle)
	if is_instance_valid(_clip):
		_clip.transform = _clip_rest
		if _service_time>0.0:
			var progress := 1.0-_service_time/2.35
			if progress>0.18 and progress<0.8:
				_clip.global_position += left_handguard-well
			_clip.visible = progress<0.41 or progress>0.56
		else: _clip.visible = true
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
	if state != State.DEFEATED and has_meta("egress"):
		_weapon_visible = true
		if preload("res://scripts/police/CopSeat.gd").advance(self,delta):
			return
	_motion_clock += delta * (2.45 + 1.6*velocity.length())
	_shot_age += delta
	_arm_blend = move_toward(_arm_blend,1.0 if _weapon_visible else 0.0,delta*4.3)
	if is_instance_valid(target_player) and _weapon_visible:
		var dir_view := target_player.global_position + Vector3.UP*1.15 - head_point()
		var pitch := clampf(atan2(dir_view.y,maxf(0.4,Vector2(dir_view.x,dir_view.z).length())),-0.58,0.55)
		_pitch_visual = lerpf(_pitch_visual,pitch,1.0-exp(-delta*9.0))
	if _service_time > 0.0:
		_service_time = maxf(0.0,_service_time-delta)
		if _service_time <= 0.0 and state != State.DEFEATED:
			_rounds = 30
			AudioManager.play_at("insert",head_point(),-3.0)
	var resting := not _weapon_visible or _service_time > 0.12 or (velocity.length() > 2.65 and _attack_timer > 0.28 and _burst_left <= 0)
	_lower = lerpf(_lower,1.0 if resting else 0.0,1.0-exp(-delta*11.0))
	var decay := exp(-31.0*delta)
	var slope := _kick_speed+31.0*_ak74_kick
	_ak74_kick = (_ak74_kick+slope*delta)*decay
	_kick_speed = (_kick_speed-31.0*slope*delta)*decay
	if _muzzle_timer > 0.0:
		_muzzle_timer -= delta
		if _muzzle_timer <= 0.0 and _muzzle_light != null:
			_muzzle_light.visible = false

	if state == State.IN_VEHICLE:
		return
	if state == State.DEFEATED:
		if _body != null:
			_body.update(self, target_player, delta)
		return

	_flinch = maxf(0.0, _flinch - delta * 3.5)
	_pain_cd -= delta
	if _grabbed:
		_grab_t += delta
		velocity.x = 0.0
		velocity.z = 0.0
		_apply_gravity_and_move(delta)
		if _grab_t > 2.5:
			_grabbed = false
		return
	if _melee_t > 0.0:
		_melee_t -= delta
		if _melee_t <= 0.0 and target_player != null and not target_player.is_dead:
			if global_position.distance_to(target_player.global_position) <= 2.1:
				AudioManager.play_at("punch", target_player.global_position + Vector3.UP, 3.0)
				target_player.take_damage(8.0)
				target_player.melee_from_cop(global_position)

	if _attack_timer > 0.0:
		_attack_timer -= delta
	if _action_lock_timer > 0.0:
		_action_lock_timer -= delta
		velocity.x = lerpf(velocity.x, 0.0, 1.0 - exp(-10.0 * delta))
		velocity.z = lerpf(velocity.z, 0.0, 1.0 - exp(-10.0 * delta))
		_apply_gravity_and_move(delta)
		return
	elif state == State.HIT_STUN:
		collision_mask = 1 | 2 | 4 | 8
		var back_to_cover: bool = cover_car != null and is_instance_valid(cover_car) and global_position.distance_to(tactical_pos) < 0.6
		state = State.DOOR_COVER if back_to_cover else State.COMBAT_HOLD
		_cover_low = false

	if state == State.EXIT_VEHICLE:
		# из сиденья на подножку, затем за открытую дверь
		_state_timer -= delta
		var goal: Vector3 = _exit_target if _exit_step == 0 else tactical_pos
		var to_ex: Vector3 = goal - global_position
		to_ex.y = 0.0
		if to_ex.length() > 0.1:
			global_position += to_ex.normalized() * minf(2.6 * delta, to_ex.length())
			_face_direction(to_ex.normalized(), delta)
			_play_anim("crouch_fwd", 0.15, 1.3)
		elif _exit_step == 0:
			_exit_step = 1
		else:
			_state_timer = 0.0
		if _state_timer <= 0.0:
			collision_mask = 1 | 2 | 4 | 8
			velocity = Vector3.ZERO
			state = State.DOOR_COVER
			_cover_time = 0.0
			_cover_low = true
			_play_anim("crouch_enter", 0.15, 1.3, true)
			AudioManager.callout(self,head_point())
		return

	if state == State.DOOR_COVER:
		_update_door_cover(delta)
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
			AudioManager.play_at("whoosh", global_position + Vector3.UP, -4.0)
			_melee_t = 0.36
		_apply_gravity_and_move(delta)
		return

	if disarmed:  # без автомата идёт в рукопашную
		var rush: Vector3 = _steer(p_dir)
		velocity.x = rush.x * sprint_speed
		velocity.z = rush.z * sprint_speed
		_face_direction(rush, delta)
		_play_anim("sprint", 0.16, 1.0)
		_apply_gravity_and_move(delta)
		return

	# игрок снова рядом — назад за свою дверь
	if is_instance_valid(_door_car) and _door_car.drive_state == 0 and p_dist > 5.0 and p_dist < 20.0 and global_position.distance_to(_door_pos) < 9.0:
		var back: Vector3 = _door_pos - global_position
		back.y = 0.0
		if back.length() > 0.5:
			var bd: Vector3 = _steer(back.normalized())
			velocity.x = bd.x * walk_speed
			velocity.z = bd.z * walk_speed
			_face_direction(bd, delta)
			_play_anim("crouch_fwd", 0.16, 1.2)
			_apply_gravity_and_move(delta)
		else:
			state = State.DOOR_COVER
			cover_car = _door_car
			_cover_time = 0.0
			_cover_low = true
			_play_anim("crouch_enter", 0.15, 1.3, true)
		return

	# далеко: занять оборону, затем перебежка вперёд с уходом на фланг
	if state == State.COMBAT_HOLD and p_dist > 20.0:
		_hold_t -= delta
		if _hold_t <= 0.0:
			_hold_t = randf_range(1.5, 3.5)
			_flank = -_flank
			tactical_pos = global_position + p_dir * minf(8.0, p_dist - 16.0) + p_dir.cross(Vector3.UP) * _flank * randf_range(2.0, 4.5)
			state = State.TACTICAL_ADVANCE
			_is_crouched = false

	# Тактическое продвижение к позиции укрытия / фланга
	if state == State.TACTICAL_ADVANCE:
		var to_tac: Vector3 = tactical_pos - global_position
		to_tac.y = 0.0
		var tac_dist: float = to_tac.length()
		if tac_dist > 0.85 and p_dist > 7.5:
			var tdir: Vector3 = _steer(to_tac / tac_dist)
			var spd: float = sprint_speed if tac_dist > 6.5 else walk_speed
			velocity.x = lerpf(velocity.x,tdir.x*spd,1.0-exp(-10.0*delta))
			velocity.z = lerpf(velocity.z,tdir.z*spd,1.0-exp(-10.0*delta))
			_face_direction(tdir, delta)
			_play_anim("sprint" if tac_dist > 6.5 else "crouch_fwd", 0.16, 1.05)
		else:
			state = State.COMBAT_HOLD
			_is_crouched = randf() < 0.55
			_play_anim("crouch_enter" if _is_crouched else "pistol_idle", 0.14, 1.0)
	else:
		_face_direction(p_dir, delta)
		var los: bool = _has_los()
		if not los:
			var move: Vector3 = _steer(p_dir)
			velocity.x = lerpf(velocity.x,move.x*walk_speed,1.0-exp(-10.0*delta))
			velocity.z = lerpf(velocity.z,move.z*walk_speed,1.0-exp(-10.0*delta))
			_face_direction(move, delta)
			_play_anim("crouch_fwd" if _is_crouched else "walk", 0.16, 1.0)
		else:
			velocity.x = lerpf(velocity.x, 0.0, 1.0 - exp(-10.0 * delta))
			velocity.z = lerpf(velocity.z, 0.0, 1.0 - exp(-10.0 * delta))
			_play_anim("pistol_idle", 0.16, 1.0)

		if _attack_timer <= 0.0 and los and _service_time <= 0.0 and _lower<0.27 and _arm_blend>0.75:
			if _burst_left <= 0:
				_burst_left = randi_range(2, 3)
			_fire_ak74()
			_burst_left -= 1
			_attack_timer = 0.24 if _burst_left > 0 else (shoot_cooldown + randf_range(0.25, 0.75))

	_apply_gravity_and_move(delta)

var _door_pos: Vector3
var _door_car = null
var _hold_t: float = 1.0
var _flank: float = 1.0 if randf() < 0.5 else -1.0

## огонь из-за двери: присел — поднялся — очередь — присел
func _update_door_cover(delta: float) -> void:
	_cover_time += delta
	var leave: bool = target_player == null or cover_car == null or not is_instance_valid(cover_car)
	if not leave:
		var to_p: Vector3 = target_player.global_position - global_position
		to_p.y = 0.0
		leave = cover_car.drive_state != 0 or to_p.length() < 4.0 or to_p.length() > 24.0
		if not leave:
			_face_direction(to_p.normalized(), delta)
			_door_pos = global_position
			_door_car = cover_car
	if leave:
		state = State.COMBAT_HOLD
		_is_crouched = false
		tactical_pos = global_position
		cover_car = null
		_play_anim("pistol_idle", 0.2, 1.0, true)
		return
	velocity.x = 0.0
	velocity.z = 0.0
	_apply_gravity_and_move(delta)
	if not is_aggro or target_player.is_dead:
		return
	var los: bool = _has_los()
	if _attack_timer <= 0.0 and los and _service_time <= 0.0 and _lower<0.27 and _arm_blend>0.75:
		if _cover_low:
			_cover_low = false
			_play_anim("pistol_idle", 0.18, 1.0, true)
			_attack_timer = 0.3
			return
		if _burst_left <= 0:
			_burst_left = randi_range(2, 4)
		_fire_ak74()
		_burst_left -= 1
		_attack_timer = 0.16 if _burst_left > 0 else randf_range(1.0, 2.0)
	elif not _cover_low and _burst_left <= 0 and _attack_timer < 0.8:
		_cover_low = true
		_play_anim("crouch_enter", 0.18, 1.4, true)
	_shout_cd -= delta
	if _shout_cd <= 0.0:
		_shout_cd = randf_range(5.0, 10.0)
		AudioManager.callout(self,head_point())

func _has_los() -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.45, target_player.global_position + Vector3.UP * 1.2, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _steer(dir: Vector3) -> Vector3:
	if is_instance_valid(target_player):
		dir = CityNav.guide(self, target_player.global_position, dir)
	var from: Vector3 = global_position + Vector3.UP * 0.7
	for ang in [0.0, 0.8, -0.8, 1.6, -1.6]:
		var d: Vector3 = dir.rotated(Vector3.UP, ang)
		var q := PhysicsRayQueryParameters3D.create(from, from + d * 1.6, 1)
		if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			return d
	return dir

func _fire_ak74() -> void:
	if disarmed or not _weapon_visible or has_meta("egress") or _service_time > 0.0 or _rounds <= 0:
		return
	if target_player == null or target_player.is_dead:
		return
	# Честная проверка прямой видимости (без стрельбы сквозь стены)
	if _perception != null and not _perception.has_line_of_sight(global_position + Vector3.UP * 1.55, target_player):
		return
	if _comms != null:
		var armed: bool = target_player.equipped_weapon != "fist"
		_comms.report_target(self, target_player, armed, false, false)
	_shot_age = 0.0
	_kick_speed = 4.45
	if _muzzle_light != null:
		_muzzle_light.visible = true
		_muzzle_timer = 0.06
	_rounds -= 1
	if _rounds == 0:
		_service_time = 2.35
		_burst_left = 1
		AudioManager.play_at("detach",head_point(),-4.0)
	var vfx_root: Node = get_parent()
	var muzzle_pos: Vector3 = _muzzle_light.global_position if _muzzle_light != null else (global_position + Vector3(0.0, 1.4, 0.0))
	AudioManager.play_at("longgun", muzzle_pos, 2.0, 0.96)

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
		var res: Dictionary = CombatVFX.resolve_ray(space, muzzle_pos, aim_target + (aim_target - muzzle_pos).normalized() * 3.5, 1 | 2 | (4 if target_player.vehicle != null else 0), [get_rid()], cover_car)
		if not res.is_empty():
			hit_end = res["position"]
			var col: Object = res["collider"]
			var n: Vector3 = res["normal"]
			if target_player.vehicle != null and col.has_meta("car") and col.get_meta("car") == target_player.vehicle:
				target_player.take_damage(1.5)  # кузов гасит большую часть урона
				CombatVFX.bullet_impact(vfx_root, res, hit_end - muzzle_pos)
			elif col == target_player:
				target_player.bullet_wound(hit_end, (hit_end - muzzle_pos).normalized())
				if target_player.glasses != null:
					target_player.glasses.bullet(muzzle_pos, hit_end)
				target_player.take_damage(5.5)
				CombatVFX.spawn_blood_burst(vfx_root, hit_end, n, hit_end - muzzle_pos)
			else:
				CombatVFX.bullet_impact(vfx_root, res, hit_end - muzzle_pos)
	CombatVFX.muzzle(vfx_root, muzzle_pos, (hit_end - muzzle_pos).normalized(), 0.85)
	if target_player.cap != null:
		target_player.cap.bullet(muzzle_pos, hit_end)
	CombatVFX.spawn_tracer(vfx_root, muzzle_pos, hit_end)

func _face_direction(dir: Vector3, delta: float) -> void:
	var target_yaw: float = atan2(dir.x, dir.z)
	_model_pivot.rotation.y = lerp_angle(_model_pivot.rotation.y, target_yaw, 1.0 - exp(-turn_speed * delta))

func _apply_gravity_and_move(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	elif velocity.y < 0.0:
		velocity.y = -0.1
	var apart: Vector3 = CopSpacing.push(self)
	velocity += apart
	move_and_slide()
	velocity -= apart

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

var _wounds: Node = null

func _add_wound(at: Vector3, dir: Vector3) -> void:
	if _wounds == null:
		var sk := find_children("*", "Skeleton3D", true, false)
		if sk.is_empty():
			return
		_wounds = preload("res://scripts/Wounds.gd").new()
		add_child(_wounds)
		_wounds.setup(sk[0])
	_wounds.add_wound(at, dir)
