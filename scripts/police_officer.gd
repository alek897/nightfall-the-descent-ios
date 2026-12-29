class_name PoliceOfficer
extends CharacterBody3D

const MODEL_PATH: String = "res://assets/models/police_officer.glb"
const AK74_MODEL_PATH: String = "res://assets/models/makarov_pm.glb"
const CombatVFX = preload("res://scripts/CombatVFX.gd")
const CopSpacing = preload("res://scripts/combat/CopSpacing.gd")
const CopBody = preload("res://scripts/combat/CopBody.gd")

# удары копа: [анимация, с какой секунды, скорость] — попадание через 0.38 с
const COP_MOVES: Array = [["box_2", 0.42, 1.3], ["kick", 0.45, 1.35], ["box_3", 0.20, 1.3]]

enum State { PATROL, CHASE_SHOOT, MELEE, HIT_STUN, DEFEATED }

@export var max_hp: float = 100.0
@export var patrol_speed: float = 1.15
@export var chase_speed: float = 2.35
@export var turn_speed: float = 6.8
@export var melee_range: float = 1.75
@export var shoot_preferred_dist: float = 8.5
@export var shoot_cooldown: float = 1.25
@export var melee_cooldown: float = 1.85
@export var aggro_sight_dist: float = 22.0
@export var gravity: float = 18.0

var hp: float = 100.0
var state: State = State.PATROL
var is_aggro: bool = false
var is_looted: bool = false
var target_player: Player = null

# Точки патрулирования по умолчанию (для гостиной)
var _waypoints: Array[Vector3] = [
	Vector3(-1.35, 0.02, -3.70),
	Vector3(1.35, 0.02, -3.60),
	Vector3(1.35, 0.02, -0.35),
	Vector3(1.35, 0.02, 1.35),
	Vector3(-1.35, 0.02, 1.35),
	Vector3(-1.35, 0.02, -0.35),
]
var _wp_idx: int = 2
var _wait_timer: float = 0.0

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
var _weapon_visible: bool = false
var disarmed := false
var _armed_t := 0.0 # пистолет ещё в руке после сближения

var _attack_timer: float = 0.0
var _action_lock_timer: float = 0.0
var _melee_idx: int = 0
var _footstep_timer: float = 0.0
var _hit_count: int = 0

# Бой
var _body = null
var _tactic: String = "stand"
var _tactic_t: float = 0.0
var _strafe_sign: float = 1.0
var _cover_pos := Vector3.ZERO
var _peek_t: float = 0.0
var _peeking: bool = false
var _crouch: float = 0.0
var _crouch_target: float = 0.0
var _twist: float = 0.0
var _flinch: float = 0.0
var _flinch_dir := Vector3.BACK
var _bend: float = 0.0
var _grabbed: bool = false
var _grab_t: float = 0.0
var _burst_left: int = 0
var _burst_cd: float = 0.0
var _windup: float = 0.0
var _melee_t: float = -1.0
var _shout_cd: float = 1.0
var _pain_cd: float = 0.0
var _waist_idx: int = -1
var _spine_idx: int = -1
var _head_idx: int = -1

var _rounds := 8
var _service_time := 0.0
var _lower := 1.0
var _kick_speed := 0.0
var _motion_clock := 0.0
var _pitch_visual := 0.0
var _shot_age := 5.0
var _arm_blend := 0.0

func _hand_cycle() -> float:
	var phase := 1.0 - _service_time / 1.76
	return smoothstep(0.08,0.43,phase)-smoothstep(0.56,0.86,phase)


func _ready() -> void:
	process_priority = 2
	AudioManager.assign_voice(self,0)
	add_to_group("police")
	collision_layer = 4
	collision_mask = 1 | 2 | 4 | 8
	hp = max_hp

	# Коллайдер-капсула полицейского
	_col_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.30
	cap.height = 2.0
	_col_shape.shape = cap
	_col_shape.position = Vector3(0.0, 0.90, 0.0)
	add_child(_col_shape)

	_model_pivot = Node3D.new()
	_model_pivot.name = "ModelPivot"
	add_child(_model_pivot)

	_load_model()
	_setup_animations()
	_attach_ak74()
	if _skel != null:
		_waist_idx = _skel.find_bone("Waist")
		_spine_idx = _skel.find_bone("Spine01")
		_head_idx = _skel.find_bone("Head")

var cover_car = null

func set_in_vehicle() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED

func deploy_from_vehicle(_start: Vector3, out: Vector3, door: Vector3) -> void:
	global_position = out
	preload("res://scripts/police/CopSeat.gd").leave(self,out)
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	set_meta("door", door)
	trigger_aggro(2)
	_weapon_visible = true
	_play_anim("idle",0.16,1.0,true)
	_attack_timer = maxf(_attack_timer,0.4)

# рядом — стрельба из-за двери, далеко — бегом к игроку
func _car_tactics(dist: float, dir: Vector3, delta: float) -> bool:
	if disarmed or not is_instance_valid(cover_car) or cover_car.drive_state != 0:
		return false
	if dist > 24.0:
		var go: Vector3 = _steer(dir)
		velocity.x = lerpf(velocity.x,go.x*5.0,1.0-exp(-9.5*delta))
		velocity.z = lerpf(velocity.z,go.z*5.0,1.0-exp(-9.5*delta))
		_crouch_target = 0.0
		_face_direction(go, delta)
		_play_anim("run", 0.16, 1.1)
		return true
	var to_door: Vector3 = get_meta("door") - global_position
	to_door.y = 0.0
	if dist < 5.0 or to_door.length() > 9.0:
		return false
	_weapon_visible = not disarmed
	if to_door.length() > 0.4:
		var d: Vector3 = _steer(to_door.normalized())
		velocity.x = lerpf(velocity.x,d.x*3.0,1.0-exp(-12.0*delta))
		velocity.z = lerpf(velocity.z,d.z*3.0,1.0-exp(-12.0*delta))
		_crouch_target = 0.0
		_face_direction(d, delta)
		_play_anim("walk", 0.16, 1.4)
		return true
	velocity.x = 0.0
	velocity.z = 0.0
	_face_direction(dir, delta)
	_crouch_target = 1.0 if _attack_timer > 0.45 else 0.0
	_play_anim("idle", 0.2, 1.0)
	if _attack_timer <= 0.0 and not disarmed and _lower < 0.28 and _crouch < 0.35 and _has_los():
		_fire_ak74()
		_attack_timer = shoot_cooldown + randf_range(0.2, 0.7)
	return true

func setup(p: Player) -> void:
	target_player = p

func set_patrol_route(points: Array[Vector3]) -> void:
	if points.size() > 0:
		_waypoints = points
		_wp_idx = 0

func loot_body(p: Player) -> String:
	if state != State.DEFEATED or is_looted or p == null:
		return ""
	is_looted = true
	var parts: Array[String] = []
	var cash: int = randi_range(3500, 18500)
	p.money += cash
	parts.append("+%d ₽" % cash)
	if randf() < 0.85:
		var bullets: int = randi_range(15, 45)
		p.add_ammo("ak74", bullets)
		if SettingsManager.owns_pm:
			p.add_ammo("pm", randi_range(6, 16))
		parts.append("+%d ПАТР." % bullets)
	if randf() < 0.40:
		p.armor = minf(p.max_armor, p.armor + 25.0)
		parts.append("+25 БРОНЯ")
	return "ОБЫСК: " + ", ".join(parts)

func _load_model() -> void:
	var packed: PackedScene = load(MODEL_PATH) as PackedScene
	if packed == null:
		push_error("Не удалось загрузить полицейского: " + MODEL_PATH)
		return
	var inst: Node3D = packed.instantiate() as Node3D
	inst.name = "PoliceMesh"
	_model_pivot.add_child(inst)

	var aabb: AABB = _compute_mesh_aabb(inst)
	var sc: float = 1.0
	if aabb.size.y > 0.05:
		sc = 2.0 / aabb.size.y
	inst.scale = Vector3.ONE * sc
	inst.position = Vector3(0.0, -aabb.position.y * sc, 0.0)

	_anim_player = _find_animation_player(inst)
	_skel = _find_skeleton(inst)

func _setup_animations() -> void:
	if _anim_player == null:
		return
	var avail: PackedStringArray = _anim_player.get_animation_list()
	_anim_names = {
		"idle": _pick(avail, ["idle.001", "idle"]),
		"walk": _pick(avail, ["walk.001", "walk"]),
		"run": _pick(avail, ["run.001", "run"]),
		"fire": _pick(avail, ["fire.001", "fire"]),
		"box_2": _pick(avail, ["box_02.001", "box_02"]),
		"box_3": _pick(avail, ["box_03.001", "box_03"]),
		"kick": _pick(avail, ["front_kick_02.001", "front_kick_02", "kick"]),
		"hit_body": _pick(avail, ["hit_to_body_01.001", "hit_to_body"]),
		"hit_head": _pick(avail, ["hit_to_head.001", "hit_to_head"]),
		"fall": _pick(avail, ["fall.001", "fall"]),
	}

	var hip_rest: Vector3 = Vector3.ZERO
	if _skel != null:
		var hi: int = _skel.find_bone("Hip")
		if hi == -1:
			hi = _skel.find_bone("Hips")
		if hi != -1:
			hip_rest = _skel.get_bone_rest(hi).origin

	for key in ["idle", "walk", "run", "fire"]:
		var an: String = String(_anim_names.get(key, ""))
		if an != "" and _anim_player.has_animation(an):
			var anim: Animation = _anim_player.get_animation(an)
			anim.loop_mode = Animation.LOOP_LINEAR
			_strip_root_motion(anim, hip_rest)

	for key in ["box_2", "box_3", "kick", "hit_body", "hit_head", "fall"]:
		var an: String = String(_anim_names.get(key, ""))
		if an != "" and _anim_player.has_animation(an):
			var anim: Animation = _anim_player.get_animation(an)
			anim.loop_mode = Animation.LOOP_NONE
			_strip_root_motion(anim, hip_rest, key == "fall")

	_play_anim("idle", 0.0, 1.0)

func _strip_root_motion(anim: Animation, rest_pos: Vector3, keep_y: bool = false) -> void:
	for t in anim.get_track_count():
		if anim.track_get_type(t) != Animation.TYPE_POSITION_3D:
			continue
		var ps: String = String(anim.track_get_path(t))
		if ps.ends_with(":Hip") or ps.ends_with(":Hips"):
			for k in anim.track_get_key_count(t):
				if keep_y:
					var kv: Vector3 = anim.track_get_key_value(t, k)
					anim.track_set_key_value(t, k, Vector3(rest_pos.x, kv.y, rest_pos.z))
				else:
					anim.track_set_key_value(t, k, rest_pos)

func _attach_ak74() -> void:
	if _skel == null:
		return
	_r_upper_idx = _skel.find_bone("R_Upperarm")
	_r_fore_idx = _skel.find_bone("R_Forearm")
	_r_hand_idx = _skel.find_bone("R_Hand")
	_l_upper_idx = _skel.find_bone("L_Upperarm")
	_l_fore_idx = _skel.find_bone("L_Forearm")
	_l_hand_idx = _skel.find_bone("L_Hand")

	_ak74_pivot = Node3D.new()
	_ak74_pivot.name = "CopAK74Pivot"
	_ak74_pivot.top_level = true
	_ak74_pivot.scale = Vector3.ONE
	_ak74_pivot.visible = false
	add_child(_ak74_pivot)

	var packed: PackedScene = load(AK74_MODEL_PATH) as PackedScene
	if packed != null:
		var mesh: Node3D = packed.instantiate() as Node3D
		mesh.name = "CopAK74Mesh"
		var k := 0.18 / 2.485
		var turn := Basis(Vector3.UP, PI * 0.5)
		var grip_in_model := Vector3(0.65, -0.87, 0.0)
		mesh.transform = Transform3D(turn * Basis.from_scale(Vector3.ONE * k), -(turn * grip_in_model) * k) * mesh.transform
		_ak74_pivot.add_child(mesh)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.name = "CopMuzzleFlash"
	_muzzle_light.position = Vector3(0.0, 0.085, 0.146)
	_muzzle_light.light_color = Color(1.0, 0.72, 0.30, 1.0)
	_muzzle_light.light_energy = 5.0
	_muzzle_light.omni_range = 5.5
	_muzzle_light.visible = false
	_ak74_pivot.add_child(_muzzle_light)

func trigger_aggro(stars: int = 2) -> void:
	if state == State.DEFEATED:
		return
	var newly_aggro: bool = not is_aggro
	is_aggro = true
	if target_player != null:
		target_player.wanted_stars = maxi(target_player.wanted_stars, stars)
	if newly_aggro:
		AudioManager.play_notification(-2.0, 1.18)
		state = State.CHASE_SHOOT
		_attack_timer = randf_range(0.85, 1.45)

func take_damage(amount: float, from_head: bool = false, hit_pos: Vector3 = Vector3.ZERO, hit_dir: Vector3 = Vector3.ZERO) -> void:
	if hit_pos != Vector3.ZERO and hp > 0.0:
		_add_wound(hit_pos, hit_dir)
	if state == State.DEFEATED:
		return
	trigger_aggro(3)
	var dir: Vector3 = _hit_direction(hit_dir)
	if from_head:
		amount = maxf(amount, hp)
	hp = maxf(0.0, hp - amount)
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
		AudioManager.play_at("cop_pain", head_point(), 1.0)
	velocity += dir * 1.7
	_burst_left = 0
	_windup = 0.0
	_attack_timer = maxf(_attack_timer, 0.45)
	if _hit_count % 3 == 0:
		_stun(0.5, dir * 2.6, "hit_body")
	elif randf() < 0.55:
		_tactic = "strafe"
		_tactic_t = randf_range(0.7, 1.2)
		_strafe_sign = -_strafe_sign

func _hit_direction(hit_dir: Vector3) -> Vector3:
	var d: Vector3 = hit_dir
	if d.length_squared() < 0.01:
		d = global_position - target_player.global_position if target_player != null else -_model_pivot.global_basis.z
	d.y = 0.0
	return d.normalized()

func _stun(duration: float, knock: Vector3, anim: String) -> void:
	state = State.HIT_STUN
	_action_lock_timer = duration
	velocity.x = knock.x
	velocity.z = knock.z
	_melee_t = -1.0
	_play_anim(anim, 0.08, 1.7, true)

# удар дроби отбрасывает тело
func _blast(d: Vector3) -> void:
	var r = _body.rag
	if r != null:
		r._vel(r.HIP, d * 4.5 + Vector3.UP * 2.0)
		r._vel(r.CHEST, d * 7.0 + Vector3.UP * 2.8)
		r._vel(r.HEAD, d * 8.0 + Vector3.UP * 3.0)

# только для экипажа Ford Explorer
func give_shotgun() -> void:
	if _ak74_pivot == null:
		return
	for c in _ak74_pivot.get_children():
		if String(c.name).begins_with("CopAK74Mesh"):
			c.visible = false
	_ak74_pivot.add_child(preload("res://scripts/Shotgun.gd").mesh())
	set_meta("shotgun", true)
	_muzzle_light.position = Vector3(0,0.104,0.79)
	_pump_slide = _ak74_pivot.find_child("PumpSlide",true,false) as Node3D

var _pump_slide: Node3D

func _die(dir: Vector3, kind: String) -> void:
	var at: Vector3 = head_point()
	if has_meta("shotgun") and not disarmed:
		preload("res://scripts/Pickup.gd").drop(get_parent(), "shotgun", global_position + Vector3.UP * 1.2, dir + Vector3.UP * 1.5)
	if SettingsManager.owns_pm:
		preload("res://scripts/Pickup.gd").drop(get_parent(), "ammo", global_position + Vector3.UP, dir * 1.0 + Vector3.UP * 1.5)
	if disarmed:
		_ak74_pivot = null
	state = State.DEFEATED
	hp = 0.0
	_grabbed = false
	_weapon_visible = false
	if _muzzle_light != null:
		_muzzle_light.visible = false
	_body = CopBody.new()
	var pl := get_tree().current_scene.get_node_or_null("Player")
	var blast: bool = pl != null and pl.has_shotgun and pl.equipped_weapon == "ak74" and global_position.distance_to(pl.global_position) < 14.0
	if blast:
		get_tree().create_timer(0.0).timeout.connect(_blast.bind(Vector3(dir.x, 0.0, dir.z).normalized()))
	if not _body.die(self, _skel, _anim_player, _ak74_pivot, kind, dir):
		_body = null
		_play_anim("fall", 0.14, 1.1, true)
	AudioManager.play_at("cop_death", at, 3.0)
	if target_player != null:
		target_player.money += 15000
		target_player.wanted_stars = mini(5, maxi(target_player.wanted_stars + 1, 3))

# ---------- рукопашная против игрока ----------
func melee_hit(dmg: float, heavy: bool, dir: Vector3, at: Vector3) -> void:
	if state == State.DEFEATED:
		return
	trigger_aggro(2)
	if _weapon_visible and not disarmed and randf() < (0.85 if heavy else 0.6):
		disarmed = true
		AudioManager.play_at("weapon_knock", head_point() + Vector3.DOWN * 0.4, 4.0)
		_weapon_visible = false
		_burst_left = 0
		if _ak74_pivot != null:
			_ak74_pivot.visible = false
		preload("res://scripts/Pickup.gd").drop(get_parent(), "pm", global_position + Vector3.UP * 1.25, dir * 2.2 + Vector3.UP * 1.8)
	if not heavy and state != State.HIT_STUN and randf() < 0.14:
		dmg *= 0.35
		AudioManager.play_at("impact_wood", at, -4.0, 0.7)
	hp = maxf(0.0, hp - dmg)
	_flinch = 1.25
	_flinch_dir = dir
	if hp <= 0.0:
		_die(dir, "throw" if heavy else "knees")
		return
	if _pain_cd <= 0.0:
		_pain_cd = 0.3
		AudioManager.play_at("cop_pain", at, 1.0)
	var anim: String = "hit_head" if heavy or randf() < 0.5 else "hit_body"
	_stun(0.95 if heavy else 0.55, dir * (5.0 if heavy else 2.2), anim)

func grab(by: Node3D) -> void:
	if state == State.DEFEATED:
		return
	_grabbed = true
	_grab_t = 0.0
	state = State.HIT_STUN
	velocity = Vector3.ZERO
	_burst_left = 0
	_melee_t = -1.0
	_weapon_visible = false
	_crouch_target = 0.0
	_twist = 0.0
	var to: Vector3 = by.global_position - global_position
	_model_pivot.rotation.y = atan2(to.x, to.z)
	_play_anim("idle", 0.1, 1.0, true)

func set_bend(w: float) -> void:
	_bend = w

func execute(dir: Vector3) -> void:
	if state != State.DEFEATED:
		_die(dir.normalized(), "throw")

func head_point() -> Vector3:
	if _skel != null and _head_idx >= 0 and state != State.DEFEATED:
		return _skel.to_global(_skel.get_bone_global_pose(_head_idx).origin)
	return global_position + Vector3.UP * 1.62

func chest_point() -> Vector3:
	if _skel != null and _spine_idx >= 0 and state != State.DEFEATED:
		return _skel.to_global(_skel.get_bone_global_pose(_spine_idx).origin) + Vector3.UP * 0.12
	return global_position + Vector3.UP * 1.3

func is_head_hit(at: Vector3) -> bool:
	return at.y >= head_point().y - 0.14

func _process(delta: float) -> void:
	_update_pose(delta)

# Слой поз поверх анимации: стрейф, приседание за укрытием, вздрагивание от пуль, хват оружия
func _update_pose(delta: float) -> void:
	if _skel == null or state == State.DEFEATED:
		return
	_skel.clear_bones_global_pose_override()
	if has_meta("egress"):
		preload("res://scripts/police/CopSeat.gd").legs(self)
	_flinch = maxf(0.0, _flinch - delta * 3.5)
	_crouch = move_toward(_crouch, _crouch_target, delta * 4.5)
	if absf(_twist) > 0.01:
		CopBody.twist_bone(_skel, _waist_idx, Vector3.UP, _twist)
	var fwd: Vector3 = _model_pivot.global_basis.z.normalized()
	if _crouch > 0.01:
		_apply_crouch(fwd)
	CopBody.twist_bone(_skel, _spine_idx, Vector3.UP.cross(fwd), _crouch * 0.28 + _bend * 0.85)
	if _flinch > 0.01:
		var axis: Vector3 = Vector3.UP.cross(_flinch_dir)
		CopBody.twist_bone(_skel, _spine_idx, axis, _flinch * 0.4)
		CopBody.twist_bone(_skel, _head_idx, axis, _flinch * 0.35)
	_update_weapon_ik()

func _apply_crouch(fwd: Vector3) -> void:
	var hip: int = _skel.find_bone("Hip")
	if hip == -1:
		return
	var legs: Array = []
	for side in ["L", "R"]:
		var t: int = _skel.find_bone(side + "_Thigh")
		var c: int = _skel.find_bone(side + "_Calf")
		var f: int = _skel.find_bone(side + "_Foot")
		if t == -1 or c == -1 or f == -1:
			return
		legs.append([t, c, f, _skel.get_bone_global_pose(f)])
	var hip_pose: Transform3D = _skel.get_bone_global_pose(hip)
	var drop: Vector3 = _skel.global_basis.inverse() * (Vector3.DOWN * 0.40 * _crouch - fwd * 0.08 * _crouch)
	_skel.set_bone_global_pose_override(hip, Transform3D(hip_pose.basis, hip_pose.origin + drop), 1.0, true)
	var hip_world: Vector3 = _skel.to_global(hip_pose.origin + drop)
	for leg in legs:
		var foot_pose: Transform3D = leg[3]
		_solve_two_bone_ik(leg[0], leg[1], leg[2], _skel.to_global(foot_pose.origin), hip_world + fwd * 1.5)
		var solved: Transform3D = _skel.get_bone_global_pose(leg[2])
		_skel.set_bone_global_pose_override(leg[2], Transform3D(foot_pose.basis, solved.origin), 1.0, true)

func _update_weapon_ik() -> void:
	if _ak74_pivot == null:
		return
	_ak74_pivot.visible = _weapon_visible and state != State.DEFEATED
	if not _ak74_pivot.visible:
		return
	if _r_upper_idx == -1 or _r_fore_idx == -1 or _r_hand_idx == -1:
		return

	var p_r_shoulder: Vector3 = _skel.to_global(_skel.get_bone_global_pose(_r_upper_idx).origin)
	var fwd: Vector3 = _model_pivot.global_basis.z.normalized().rotated(Vector3.UP, _twist)
	var char_right: Vector3 = fwd.cross(Vector3.UP).normalized()
	var lean := (1.0-_lower)*0.085 + _ak74_kick*0.36
	CopBody.twist_bone(_skel,_head_idx,fwd,lean)
	var lift := _pitch_visual*(1.0-_lower) + sin(_motion_clock)*0.006
	var draw := 1.0-smoothstep(0.0,1.0,_arm_blend)
	# стоя стреляет — руки вперёд на уровне глаз; на бегу — пистолет вниз (низкая готовность)
	
	var z_axis: Vector3 = (fwd - Vector3.UP * (0.72*_lower + 0.04*_crouch + draw*0.45 - lift)).normalized()
	var x_axis: Vector3 = Vector3.UP.cross(z_axis).normalized()
	var y_axis: Vector3 = z_axis.cross(x_axis).normalized()
	var basis := Basis(x_axis, y_axis, z_axis) * Basis(Vector3.RIGHT, -_ak74_kick * 2.5)

	var chest: Vector3 = p_r_shoulder
	if _l_upper_idx != -1:
		chest = p_r_shoulder.lerp(_skel.to_global(_skel.get_bone_global_pose(_l_upper_idx).origin), 0.5)
	var grip: Vector3 = chest + fwd * (0.47 - 0.17*_lower - 0.09*draw) + Vector3.UP * (0.042-0.28*_lower-0.13*draw+lift*0.32) + char_right * 0.03
	grip += Vector3.UP * _ak74_kick * 0.25 - fwd * _ak74_kick * 0.3
	_ak74_pivot.global_transform = Transform3D(basis, grip - basis.y * 0.035)  # рукоять в ладони

	if has_meta("shotgun"):
		grip = p_r_shoulder + fwd*0.245 - Vector3.UP*(0.10+0.20*_lower)
		_ak74_pivot.global_transform = Transform3D(basis,grip)
	var right_wrist: Vector3 = grip - basis.z * 0.07 + char_right * 0.025
	var left_wrist: Vector3 = grip - basis.z * 0.06 - char_right * 0.040 - basis.y * 0.025
	if has_meta("shotgun"):
		var pump := smoothstep(0.16,0.36,_shot_age)-smoothstep(0.39,0.62,_shot_age)
		left_wrist = grip + basis.z*(0.375-0.096*pump) + basis.x*0.04
		if is_instance_valid(_pump_slide): _pump_slide.position.x = -0.096*pump
	left_wrist = left_wrist.lerp(chest-char_right*0.17-Vector3.UP*0.46+fwd*0.13,_hand_cycle())
	_solve_two_bone_ik(_r_upper_idx, _r_fore_idx, _r_hand_idx, right_wrist, p_r_shoulder + Vector3.DOWN * 0.6 + char_right * 0.25)
	_aim_hand(_r_fore_idx, _r_hand_idx, basis.z)
	if _l_upper_idx != -1 and _l_fore_idx != -1 and _l_hand_idx != -1:
		var p_l_shoulder: Vector3 = _skel.to_global(_skel.get_bone_global_pose(_l_upper_idx).origin)
		_solve_two_bone_ik(_l_upper_idx, _l_fore_idx, _l_hand_idx, left_wrist, p_l_shoulder + Vector3.DOWN * 0.6 - char_right * 0.25)
		_aim_hand(_l_fore_idx, _l_hand_idx, basis.z + basis.x * -0.35)

# доворачиваем кисть, чтобы пальцы шли вдоль ствола и обхватывали рукоять
func _aim_hand(fore_idx: int, hand_idx: int, dir_world: Vector3) -> void:
	var rest_h: Transform3D = _skel.get_bone_global_rest(hand_idx)
	var axis_local: Vector3 = rest_h.basis.inverse() * (rest_h.origin - _skel.get_bone_global_rest(fore_idx).origin)
	var t: Transform3D = _skel.get_bone_global_pose(hand_idx)
	var cur: Vector3 = (t.basis * axis_local).normalized()
	var want: Vector3 = (_skel.global_basis.inverse() * dir_world).normalized()
	_skel.set_bone_global_pose_override(hand_idx, Transform3D(Basis(Quaternion(cur, want)) * t.basis, t.origin), 1.0, true)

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
			_rounds = 8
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

	if state == State.DEFEATED:
		if _body != null:
			_body.update(self, target_player, delta)
		return

	_pain_cd -= delta
	if _attack_timer > 0.0:
		_attack_timer -= delta
	_update_capsule()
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
		if _melee_t <= 0.0:
			_land_melee()
	if _action_lock_timer > 0.0:
		_action_lock_timer -= delta
		velocity.x = lerpf(velocity.x, 0.0, 1.0 - exp(-7.0 * delta))
		velocity.z = lerpf(velocity.z, 0.0, 1.0 - exp(-7.0 * delta))
		_apply_gravity_and_move(delta)
		return
	elif state == State.HIT_STUN:
		state = State.CHASE_SHOOT

	# Агр только если игрок с оружием в зоне видимости (а не с другого конца города)
	if target_player != null and not is_aggro:
		var p_dist: float = global_position.distance_to(target_player.global_position)
		if target_player.equipped_weapon != "fist" and target_player.vehicle == null and p_dist <= aggro_sight_dist and _has_los():
			trigger_aggro(2)

	if not is_aggro:
		_crouch_target = 0.0
		_twist = 0.0
		_update_patrol(delta)
	else:
		_update_combat(delta)

	_apply_gravity_and_move(delta)

# капсула приседает вместе с копом, чтобы укрытие реально защищало
func _update_capsule() -> void:
	if _col_shape == null:
		return
	var cap := _col_shape.shape as CapsuleShape3D
	if cap == null:
		return
	var h: float = 2.0 - 0.62 * _crouch
	if absf(cap.height - h) > 0.02:
		cap.height = h
		_col_shape.position.y = h * 0.5

func _land_melee() -> void:
	if target_player == null or target_player.is_dead:
		return
	var to: Vector3 = target_player.global_position - global_position
	to.y = 0.0
	if to.length() <= 2.0:
		AudioManager.play_at("punch", target_player.global_position + Vector3.UP * 1.4, 3.0)
		target_player.take_damage(7.0)
		target_player.melee_from_cop(global_position)

func _update_patrol(delta: float) -> void:
	_weapon_visible = false
	var wp: Vector3 = _waypoints[_wp_idx]
	var to_wp: Vector3 = wp - global_position
	to_wp.y = 0.0
	var dist: float = to_wp.length()

	if dist < 0.25:
		velocity.x = lerpf(velocity.x, 0.0, 1.0 - exp(-10.0 * delta))
		velocity.z = lerpf(velocity.z, 0.0, 1.0 - exp(-10.0 * delta))
		_play_anim("idle", 0.2, 1.0)
		_wait_timer += delta
		if _wait_timer >= 1.8:
			_wait_timer = 0.0
			_wp_idx = (_wp_idx + 1) % _waypoints.size()
		return

	var dir: Vector3 = to_wp / dist
	velocity.x = dir.x * patrol_speed
	velocity.z = dir.z * patrol_speed
	_face_direction(dir, delta)
	_play_anim("walk", 0.18, 1.0)

	_footstep_timer -= delta
	if _footstep_timer <= 0.0:
		# шаги копов слышно только рядом, а не по всей карте
		if target_player != null and global_position.distance_to(target_player.global_position) < 12.0:
			AudioManager.play_footstep("wood", 0)
		_footstep_timer = 0.62

func _has_los() -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * (1.45 - 0.6 * _crouch), target_player.global_position + Vector3.UP * 1.2, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

# обход стен: пробуем прямо, затем всё сильнее вбок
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

func _ray_free(a: Vector3, b: Vector3) -> bool:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1)).is_empty()

# ищем точку, где сидя не видно, а стоя можно стрелять
func _find_cover() -> bool:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var threat: Vector3 = target_player.global_position + Vector3.UP * 1.3
	var best: float = INF
	var found: bool = false
	for i in 14:
		var ang: float = TAU * float(i) / 14.0
		for rad in [2.0, 3.8]:
			var c: Vector3 = global_position + Vector3(sin(ang), 0.0, cos(ang)) * float(rad)
			var down := PhysicsRayQueryParameters3D.create(c + Vector3.UP * 1.2, c + Vector3.DOWN * 1.2, 1)
			var ground: Dictionary = space.intersect_ray(down)
			if ground.is_empty():
				continue
			c.y = (ground["position"] as Vector3).y
			if not _ray_free(global_position + Vector3.UP * 0.6, c + Vector3.UP * 0.6):
				continue
			if _ray_free(c + Vector3.UP * 0.85, threat) or not _ray_free(c + Vector3.UP * 1.6, threat):
				continue
			var score: float = float(rad) + absf(c.distance_to(target_player.global_position) - 9.0) * 0.35
			if score < best:
				best = score
				_cover_pos = c
				found = true
	return found

func _choose_tactic(dist: float, los: bool) -> void:
	_strafe_sign = 1.0 if randf() < 0.5 else -1.0
	_peeking = false
	if not los:
		_tactic = "advance"
		_tactic_t = randf_range(1.0, 2.0)
		return
	var r: float = randf()
	if r < 0.4 and _find_cover():
		_tactic = "cover"
		_tactic_t = 3.0
	elif dist > 14.0:
		_tactic = "advance"
		_tactic_t = randf_range(1.0, 2.0)
	elif r < 0.78:
		_tactic = "strafe"
		_tactic_t = randf_range(0.8, 1.7)
	else:
		_tactic = "stand"
		_tactic_t = randf_range(0.6, 1.3)

func _update_combat(delta: float) -> void:
	if target_player == null:
		return
	if target_player.is_dead:
		velocity.x = 0.0
		velocity.z = 0.0
		_crouch_target = 0.0
		_twist = 0.0
		_play_anim("idle", 0.2, 1.0)
		return
	var to_p: Vector3 = target_player.global_position - global_position
	to_p.y = 0.0
	var dist: float = to_p.length()
	var dir: Vector3 = (to_p / dist) if dist > 0.01 else Vector3.FORWARD
	if _car_tactics(dist, dir, delta):
		return

	_shout_cd -= delta
	if _shout_cd <= 0.0:
		_shout_cd = randf_range(4.0, 9.0)
		AudioManager.callout(self,head_point())

	# Ближний бой: кулаки и ногой, с замахом — удар проходит не мгновенно
	if dist <= melee_range and target_player.vehicle == null:
		state = State.MELEE
		_armed_t -= delta
		_weapon_visible = _armed_t > 0.0 and not disarmed
		_crouch_target = 0.0
		_twist = 0.0
		_burst_left = 0
		_face_direction(dir, delta)
		var back: Vector3 = -dir * 1.0 if dist < 0.85 else Vector3.ZERO
		velocity.x = lerpf(velocity.x, back.x, 1.0 - exp(-12.0 * delta))
		velocity.z = lerpf(velocity.z, back.z, 1.0 - exp(-12.0 * delta))
		if _attack_timer <= 0.0:
			var mv: Array = COP_MOVES[_melee_idx % COP_MOVES.size()]
			_melee_idx += 1
			_play_anim(String(mv[0]), 0.1, float(mv[2]), true)
			if _anim_player != null:
				_anim_player.seek(float(mv[1]), true)
			_melee_t = 0.38
			_action_lock_timer = 0.72
			_attack_timer = melee_cooldown + randf_range(0.0, 0.5)
			AudioManager.play_at("whoosh", head_point(), -4.0)
		else:
			_play_anim("idle", 0.16, 1.0)
		return

	state = State.CHASE_SHOOT
	if disarmed: # без пистолета идёт в рукопашную
		_weapon_visible = false
		velocity.x = dir.x * 3.2
		velocity.z = dir.z * 3.2
		_face_direction(dir, delta)
		_play_anim("run", 0.16, 1.0)
		return
	_weapon_visible = true
	_armed_t = 2.5
	var los: bool = _has_los()
	_tactic_t -= delta
	if _tactic_t <= 0.0:
		_choose_tactic(dist, los)
	# игрок навёл прицел — уходим с линии огня
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null and _tactic == "stand" and target_player.is_aiming:
		if (-cam.global_basis.z).dot((chest_point() - cam.global_position).normalized()) > 0.995 and randf() < delta * 2.5:
			_tactic = "strafe"
			_tactic_t = 0.8

	var move: Vector3 = Vector3.ZERO
	var speed: float = 0.0
	match _tactic:
		"advance":
			if dist > 5.0 or not los:
				move = _steer(dir)
				speed = chase_speed
		"strafe":
			var side: Vector3 = dir.cross(Vector3.UP) * _strafe_sign
			if not _ray_free(global_position + Vector3.UP * 0.7, global_position + Vector3.UP * 0.7 + side * 1.0):
				_strafe_sign = -_strafe_sign
			else:
				move = side
				speed = 1.75
		"cover":
			var to_c: Vector3 = _cover_pos - global_position
			to_c.y = 0.0
			if to_c.length() < 0.35:
				_tactic = "hold"
				_tactic_t = randf_range(3.5, 6.0)
				_peek_t = 0.7
			else:
				move = to_c.normalized()
				speed = chase_speed * 1.35
		"hold":
			_peek_t -= delta
			if _peek_t <= 0.0:
				_peeking = not _peeking
				_peek_t = 1.1 if _peeking else randf_range(0.6, 1.3)
				if _peeking:
					_attack_timer = minf(_attack_timer, 0.1)
	_crouch_target = 1.0 if _tactic == "hold" and not _peeking else 0.0

	var k: float = 1.0 - exp(-10.0 * delta)
	velocity.x = lerpf(velocity.x, move.x * speed, k)
	velocity.z = lerpf(velocity.z, move.z * speed, k)

	# корпус на игрока, ноги — по ходу движения
	if _tactic == "cover" and move != Vector3.ZERO:
		_face_direction(move, delta)
		_twist = 0.0
	else:
		var aim_yaw: float = atan2(dir.x, dir.z)
		var body_yaw: float = aim_yaw
		if move != Vector3.ZERO:
			var rel: float = wrapf(atan2(move.x, move.z) - aim_yaw, -PI, PI)
			if absf(rel) > PI * 0.6:
				rel = wrapf(rel + PI, -PI, PI)
			body_yaw = aim_yaw + clampf(rel, -0.9, 0.9)
		_model_pivot.rotation.y = lerp_angle(_model_pivot.rotation.y, body_yaw, 1.0 - exp(-turn_speed * delta))
		_twist = clampf(wrapf(aim_yaw - _model_pivot.rotation.y, -PI, PI), -1.4, 1.4)

	var h_speed: float = Vector2(velocity.x, velocity.z).length()
	var backwards: float = -1.0 if Vector3(velocity.x, 0.0, velocity.z).dot(_model_pivot.global_basis.z) < -0.2 else 1.0
	if h_speed > 2.0:
		_play_anim("run", 0.16, backwards * 1.02)
	elif h_speed > 0.3:
		_play_anim("walk", 0.16, backwards * clampf(h_speed / patrol_speed, 0.8, 1.5))
	else:
		_play_anim("idle", 0.16, 1.0)

	# стрельба очередями с коротким замахом
	_burst_cd -= delta
	_windup -= delta
	if _service_time > 0.0 or not los or _tactic == "cover" or _crouch > 0.35:
		_burst_left = 0
		return
	if _burst_left > 0:
		if _windup <= 0.0 and _burst_cd <= 0.0 and _lower < 0.27 and _arm_blend>0.75:
			_fire_ak74()
			_burst_left -= 1
			_burst_cd = randf_range(0.13, 0.2)
	elif _attack_timer <= 0.0:
		_burst_left = randi_range(2, 4)
		_windup = 0.22
		_attack_timer = shoot_cooldown + randf_range(0.6, 1.3)

func reset_peaceful() -> void:
	if state == State.DEFEATED:
		return
	is_aggro = false
	_weapon_visible = false
	_burst_left = 0
	_crouch_target = 0.0
	_twist = 0.0
	_tactic = "stand"
	state = State.PATROL

func _fire_ak74() -> void:
	if disarmed or not _weapon_visible or (has_meta("shotgun") and _shot_age < 0.9) or has_meta("egress") or _service_time > 0.0 or _rounds <= 0:
		return
	if target_player == null or target_player.is_dead:
		return
	_shot_age = 0.0
	_kick_speed = 4.45
	if _muzzle_light != null:
		_muzzle_light.visible = true
		_muzzle_timer = 0.06
	_rounds -= 1
	if _rounds == 0:
		_service_time = 1.76
		_burst_left = 1
		AudioManager.play_at("detach",head_point(),-4.0)
	var vfx_root: Node = get_parent()
	var muzzle_pos: Vector3 = _muzzle_light.global_position if _muzzle_light != null else (global_position + Vector3(0.0, 1.35, 0.0))
	if has_meta("shotgun"):
		preload("res://scripts/Shotgun.gd").sound(self,"shot")
		_burst_left = 1
		_attack_timer = maxf(_attack_timer,1.0)
	else:
		AudioManager.play_at("sidearm", muzzle_pos, 2.0)

	# разброс растёт с дистанцией и скоростью игрока; часть пуль уходит мимо
	var p_speed: float = Vector2(target_player.velocity.x, target_player.velocity.z).length()
	var spread: float = 0.28 + global_position.distance_to(target_player.global_position) * 0.012 + p_speed * 0.05
	if randf() < 0.35:
		spread *= 1.9
	var aim_target: Vector3 = target_player.global_position + Vector3(
		randf_range(-spread, spread),
		randf_range(0.85, 1.48),
		randf_range(-spread, spread)
	)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var shot_dir: Vector3 = (aim_target - muzzle_pos).normalized()
	var hit_end: Vector3 = muzzle_pos + shot_dir * 35.0
	var col: Object = null
	var res: Dictionary = CombatVFX.resolve_ray(get_world_3d().direct_space_state, muzzle_pos, aim_target + shot_dir * 3.5, 1 | 2 | (4 if target_player.vehicle != null else 0), [get_rid()])
	if not res.is_empty():
		hit_end = res["position"]
		col = res["collider"]
		if target_player.vehicle != null and col.has_meta("car") and col.get_meta("car") == target_player.vehicle:
			target_player.take_damage(1.5)  # кузов гасит большую часть урона
			CombatVFX.bullet_impact(vfx_root, res, shot_dir)
		elif col == target_player:
			target_player.bullet_wound(hit_end, (hit_end - muzzle_pos).normalized())
			if target_player.glasses != null:
				target_player.glasses.bullet(muzzle_pos, hit_end)
			target_player.take_damage(3.5)
			CombatVFX.spawn_blood_burst(vfx_root, hit_end, res["normal"], shot_dir)
		else:
			CombatVFX.bullet_impact(vfx_root, res, shot_dir)
	# свист пули у головы
	if col != target_player:
		var head: Vector3 = target_player.global_position + Vector3.UP * 1.65
		var along: float = (head - muzzle_pos).dot(shot_dir)
		if along > 0.0 and (muzzle_pos + shot_dir * along).distance_to(head) < 1.0 and randf() < 0.6:
			AudioManager.play_at("whizz", muzzle_pos + shot_dir * along, -1.0)
	CombatVFX.muzzle(vfx_root, muzzle_pos, shot_dir, 0.75)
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

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for ch in node.get_children():
		var found: Skeleton3D = _find_skeleton(ch)
		if found != null:
			return found
	return null

func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for ch in node.get_children():
		var found: AnimationPlayer = _find_animation_player(ch)
		if found != null:
			return found
	return null

func _compute_mesh_aabb(node: Node) -> AABB:
	var result := AABB()
	var has_aabb := false
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			result = mi.mesh.get_aabb()
			has_aabb = true
	for ch in node.get_children():
		var sub: AABB = _compute_mesh_aabb(ch)
		if sub.size.length_squared() > 0.0001:
			result = result.merge(sub) if has_aabb else sub
			has_aabb = true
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
