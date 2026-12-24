class_name PoliceOfficer
extends CharacterBody3D

const MODEL_PATH: String = "res://assets/models/police_officer.glb"
const AK74_MODEL_PATH: String = "res://assets/models/ak74.glb"
const CombatVFX = preload("res://scripts/CombatVFX.gd")

enum State { PATROL, CHASE_SHOOT, MELEE, HIT_STUN, DEFEATED }

@export var max_hp: float = 100.0
@export var patrol_speed: float = 1.15
@export var chase_speed: float = 2.65
@export var turn_speed: float = 7.5
@export var melee_range: float = 1.75
@export var shoot_preferred_dist: float = 3.8
@export var shoot_cooldown: float = 0.48
@export var melee_cooldown: float = 1.15
@export var gravity: float = 18.0

var hp: float = 100.0
var state: State = State.PATROL
var is_aggro: bool = false
var is_looted: bool = false
var target_player: Player = null

# Точки патрулирования в гостиной (обходят журнальный столик и камин)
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

var _attack_timer: float = 0.0
var _action_lock_timer: float = 0.0
var _melee_idx: int = 0
var _footstep_timer: float = 0.0
var _hit_count: int = 0

func _ready() -> void:
	add_to_group("police")
	collision_layer = 4
	collision_mask = 1 | 2
	hp = max_hp

	# Коллайдер-капсула полицейского
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.30
	cap.height = 1.80
	cs.shape = cap
	cs.position = Vector3(0.0, 0.90, 0.0)
	add_child(cs)

	_model_pivot = Node3D.new()
	_model_pivot.name = "ModelPivot"
	add_child(_model_pivot)

	_load_model()
	_setup_animations()
	_attach_ak74()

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
		p.ammo_reserve += bullets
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
		sc = 1.80 / aabb.size.y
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
			_strip_root_motion(anim, hip_rest)

	_play_anim("idle", 0.0, 1.0)

func _strip_root_motion(anim: Animation, rest_pos: Vector3) -> void:
	for t in anim.get_track_count():
		if anim.track_get_type(t) != Animation.TYPE_POSITION_3D:
			continue
		var ps: String = String(anim.track_get_path(t))
		if ps.ends_with(":Hip") or ps.ends_with(":Hips"):
			for k in anim.track_get_key_count(t):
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
	_ak74_pivot.scale = Vector3.ONE * 0.92
	_ak74_pivot.visible = false
	add_child(_ak74_pivot)

	var packed: PackedScene = load(AK74_MODEL_PATH) as PackedScene
	if packed != null:
		var mesh: Node3D = packed.instantiate() as Node3D
		mesh.name = "CopAK74Mesh"
		mesh.position = Vector3(0.0, -0.195, 0.0)
		mesh.rotation_degrees = Vector3(0.0, -90.0, 0.0)
		_ak74_pivot.add_child(mesh)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.name = "CopMuzzleFlash"
	_muzzle_light.position = Vector3(0.0, 0.022, 0.451)
	_muzzle_light.light_color = Color(1.0, 0.72, 0.30, 1.0)
	_muzzle_light.light_energy = 5.0
	_muzzle_light.omni_range = 5.5
	_muzzle_light.visible = false
	_ak74_pivot.add_child(_muzzle_light)

func trigger_aggro(stars: int = 3) -> void:
	if state == State.DEFEATED:
		return
	var newly_aggro: bool = not is_aggro
	is_aggro = true
	if target_player != null:
		target_player.wanted_stars = maxi(target_player.wanted_stars, stars)
	if newly_aggro:
		AudioManager.play_notification(-1.5, 1.25)
		state = State.CHASE_SHOOT
		_attack_timer = 0.55

func take_damage(amount: float, from_head: bool = false) -> void:
	if state == State.DEFEATED:
		return
	trigger_aggro(4)
	hp = maxf(0.0, hp - amount)
	_hit_count += 1
	if hp <= 0.0:
		state = State.DEFEATED
		_weapon_visible = false
		if _ak74_pivot != null:
			_ak74_pivot.visible = false
		if _skel != null:
			_skel.clear_bones_global_pose_override()
		collision_layer = 0
		collision_mask = 1
		_play_anim("fall", 0.14, 1.0, true)
		AudioManager.play_crouch()
		if target_player != null:
			target_player.money += 15000
		return
	if _hit_count % 3 == 0:
		state = State.HIT_STUN
		_action_lock_timer = 0.45
		_play_anim("hit_head" if from_head else "hit_body", 0.08, 1.3, true)

func _process(_delta: float) -> void:
	_update_weapon_ik()

func _update_weapon_ik() -> void:
	if _skel == null:
		return
	_skel.clear_bones_global_pose_override()
	if _ak74_pivot == null:
		return
	_ak74_pivot.visible = _weapon_visible and state != State.DEFEATED
	if not _ak74_pivot.visible:
		return
	if _r_upper_idx == -1 or _r_fore_idx == -1 or _r_hand_idx == -1:
		return

	var p_r_shoulder: Vector3 = _skel.to_global(_skel.get_bone_global_pose(_r_upper_idx).origin)
	var fwd: Vector3 = _model_pivot.global_basis.z.normalized()
	var char_right: Vector3 = fwd.cross(Vector3.UP).normalized()
	var z_axis: Vector3 = fwd
	var y_axis: Vector3 = Vector3.UP
	var x_axis: Vector3 = y_axis.cross(z_axis).normalized()
	var basis := Basis(x_axis, y_axis, z_axis)
	if _ak74_kick > 0.0005:
		basis = basis * Basis(Vector3.RIGHT, -_ak74_kick * 0.95)

	var sc: float = 0.92
	var butt_world: Vector3 = (
		p_r_shoulder
		+ Vector3.UP * (-0.068 + _ak74_kick * 0.08)
		+ char_right * (-0.012)
		+ fwd * (0.045 - _ak74_kick * 0.55)
	)
	var local_butt := Vector3(0.0, -0.037, -0.451) * sc
	var pivot_origin: Vector3 = butt_world - (basis * local_butt)
	var gun_xform := Transform3D(basis.scaled(Vector3.ONE * sc), pivot_origin)
	_ak74_pivot.global_transform = gun_xform

	var right_grip: Vector3 = gun_xform * Vector3(0.0, -0.060, -0.175)
	var left_handguard: Vector3 = gun_xform * Vector3(0.0, -0.018, 0.145)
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

	if state == State.DEFEATED:
		velocity.x = lerpf(velocity.x, 0.0, 1.0 - exp(-10.0 * delta))
		velocity.z = lerpf(velocity.z, 0.0, 1.0 - exp(-10.0 * delta))
		_apply_gravity_and_move(delta)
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
		state = State.CHASE_SHOOT

	# Проверка: если игрок достал AK-74M — включаем звёзды розыска и агримся!
	if target_player != null and not is_aggro:
		if target_player.equipped_weapon == "ak74":
			trigger_aggro(3)

	if not is_aggro:
		_update_patrol(delta)
	else:
		_update_combat(delta)

	_apply_gravity_and_move(delta)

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
		if _wait_timer >= 1.6:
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
		AudioManager.play_footstep("wood", 0)
		_footstep_timer = 0.62

func _update_combat(delta: float) -> void:
	if target_player == null:
		return
	var to_p: Vector3 = target_player.global_position - global_position
	to_p.y = 0.0
	var dist: float = to_p.length()
	var dir: Vector3 = (to_p / dist) if dist > 0.01 else Vector3.FORWARD
	_face_direction(dir, delta)

	# Ближний бой: кулаки и пинок ногой
	if dist <= melee_range:
		state = State.MELEE
		_weapon_visible = false
		velocity.x = lerpf(velocity.x, 0.0, 1.0 - exp(-12.0 * delta))
		velocity.z = lerpf(velocity.z, 0.0, 1.0 - exp(-12.0 * delta))
		if _attack_timer <= 0.0:
			var moves: Array[String] = ["box_2", "kick", "box_3"]
			var mv: String = moves[_melee_idx % moves.size()]
			_melee_idx += 1
			_play_anim(mv, 0.10, 1.25, true)
			_action_lock_timer = 0.65
			_attack_timer = melee_cooldown
			AudioManager.play_crouch()
			target_player.take_damage(12.0)
		else:
			_play_anim("idle", 0.16, 1.0)
		return

	# Средняя и дальняя дистанция: AK-74M в обеих руках + стрельба со звуком и вспышкой
	state = State.CHASE_SHOOT
	_weapon_visible = true
	if dist > shoot_preferred_dist:
		velocity.x = dir.x * chase_speed
		velocity.z = dir.z * chase_speed
		_play_anim("run", 0.16, 1.05)
	else:
		velocity.x = lerpf(velocity.x, 0.0, 1.0 - exp(-10.0 * delta))
		velocity.z = lerpf(velocity.z, 0.0, 1.0 - exp(-10.0 * delta))
		_play_anim("idle", 0.16, 1.0)

	if _attack_timer <= 0.0:
		_fire_ak74()
		_attack_timer = shoot_cooldown + randf_range(-0.08, 0.16)

func reset_peaceful() -> void:
	if state == State.DEFEATED:
		return
	is_aggro = false
	_weapon_visible = false
	state = State.PATROL

func _fire_ak74() -> void:
	_ak74_kick = 0.055
	if _muzzle_light != null:
		_muzzle_light.visible = true
		_muzzle_timer = 0.06
	AudioManager.play_ak74_shot()
	if target_player == null or target_player.is_dead:
		return
	var vfx_root: Node = get_parent()
	var muzzle_pos: Vector3 = _muzzle_light.global_position if _muzzle_light != null else (global_position + Vector3(0.0, 1.35, 0.0))
	var aim_target: Vector3 = target_player.global_position + Vector3(randf_range(-0.14, 0.14), randf_range(0.95, 1.35), randf_range(-0.14, 0.14))
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var hit_end: Vector3 = aim_target
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(muzzle_pos, aim_target + (aim_target - muzzle_pos).normalized() * 1.5, 1 | 2)
		q.exclude = [get_rid()]
		var res: Dictionary = space.intersect_ray(q)
		if not res.is_empty():
			hit_end = res["position"]
			var col: Object = res["collider"]
			var n: Vector3 = res["normal"]
			if col == target_player:
				target_player.take_damage(10.0)
				CombatVFX.spawn_blood_burst(vfx_root, hit_end, n)
			else:
				CombatVFX.spawn_bullet_hole(vfx_root, hit_end, n)
				CombatVFX.spawn_impact_sparks(vfx_root, hit_end, n)
	CombatVFX.spawn_tracer(vfx_root, muzzle_pos, hit_end)

func _face_direction(dir: Vector3, delta: float) -> void:
	var target_yaw: float = atan2(dir.x, dir.z)
	_model_pivot.rotation.y = lerp_angle(_model_pivot.rotation.y, target_yaw, 1.0 - exp(-turn_speed * delta))

func _apply_gravity_and_move(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	elif velocity.y < 0.0:
		velocity.y = -0.1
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
