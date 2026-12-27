class_name PoliceOfficer
extends CharacterBody3D

const Ragdoll = preload("res://scripts/Ragdoll.gd")
var _ragdoll: Ragdoll = null

var _strafe_t: float = 1.0
var _strafing: bool = false
var _strafe_dir: float = 1.0
var _cover_time: float = 0.0
var _cover_pos: Vector3 = Vector3.ZERO
var _used_cover: bool = false

const MODEL_PATH: String = "res://assets/models/police_officer.glb"
const AK74_MODEL_PATH: String = "res://assets/models/makarov_pm.glb"
const CombatVFX = preload("res://scripts/CombatVFX.gd")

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

var _attack_timer: float = 0.0
var _action_lock_timer: float = 0.0
var _melee_idx: int = 0
var _footstep_timer: float = 0.0
var _hit_count: int = 0

# Физика мёртвого тела (отталкивание ногами как в GTA 6)
var _corpse_vel: Vector3 = Vector3.ZERO
var _corpse_spin: float = 0.0
var _corpse_kick_sfx_cd: float = 0.0
var _corpse_settle_timer: float = 0.0

func _ready() -> void:
	add_to_group("police")
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	hp = max_hp

	# Коллайдер-капсула полицейского
	_col_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.30
	cap.height = 1.80
	_col_shape.shape = cap
	_col_shape.position = Vector3(0.0, 0.90, 0.0)
	add_child(_col_shape)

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

func take_damage(amount: float, from_head: bool = false) -> void:
	if state == State.DEFEATED:
		return
	trigger_aggro(3)
	if get_tree().get_nodes_in_group("siren").is_empty():
		var siren := AudioStreamPlayer.new()
		siren.stream = load("res://assets/audio/siren.wav")
		siren.volume_db = -14.0
		siren.add_to_group("siren")
		siren.finished.connect(siren.queue_free)
		get_parent().add_child(siren)
		siren.play()
		CombatVFX.shout(get_parent(), "shout", global_position + Vector3.UP * 1.6)
	hp = maxf(0.0, hp - amount)
	CombatVFX.shout(get_parent(), "pain" if hp > 0.0 else "death", global_position + Vector3.UP * 1.6)
	if hp > 0.0 and hp <= 60.0 and not _used_cover and target_player != null:
		var p: Vector3 = _find_cover()
		if p != Vector3.INF:
			_used_cover = true
			_cover_pos = p
			_cover_time = 2.5
	_hit_count += 1
	if hp <= 0.0:
		state = State.DEFEATED
		var last: bool = true
		for o in get_tree().get_nodes_in_group("police"):
			if o != self and float(o.get("hp")) > 0.0 and o.global_position.distance_to(global_position) < 25.0:
				last = false
		if last:
			CombatVFX.slowmo(get_tree(), 0.35, 0.6)
		if target_player != null:
			var to_shooter: Vector3 = target_player.global_position - global_position
			_model_pivot.rotation.y = atan2(to_shooter.x, to_shooter.z)
		_weapon_visible = false
		if _ak74_pivot != null:
			_ak74_pivot.visible = false
		if _skel != null:
			_skel.clear_bones_global_pose_override()

		# Низкий твёрдый коллайдер лежащего тела (не мешает пулям над трупом, но игрок не проходит сквозь)
		collision_layer = 4
		collision_mask = 1
		if _col_shape != null:
			var lie_box := BoxShape3D.new()
			lie_box.size = Vector3(0.68, 0.34, 1.25)
			_col_shape.shape = lie_box
			_col_shape.position = Vector3(0.0, 0.17, 0.0)
			_col_shape.rotation.y = _model_pivot.rotation.y

		# Небольшой импульс падения назад от попадания
		if target_player != null:
			var away: Vector3 = global_position - target_player.global_position
			away.y = 0.0
			if away.length_squared() > 0.01:
				_corpse_vel = away.normalized() * (1.2 if from_head else randf_range(2.6, 3.6))
				_corpse_spin = randf_range(-2.2, 2.2)

		load("res://scripts/CombatVFX.gd").spawn_blood_pool(get_parent(), global_position)
		var rd: Ragdoll = Ragdoll.new()
		if _skel != null and rd.setup(_skel, get_world_3d(), global_position.y, _corpse_vel, from_head):
			_ragdoll = rd
			if _anim_player != null:
				_anim_player.stop(true)
		else:
			_play_anim("fall", 0.14, 1.2, true)
		AudioManager.play_crouch()
		if target_player != null:
			target_player.money += 15000
			target_player.wanted_stars = mini(5, maxi(target_player.wanted_stars + 1, 3))
		return
	if _hit_count > 0:
		state = State.HIT_STUN
		_action_lock_timer = 0.28
		_play_anim("hit_head" if from_head else "hit_body", 0.08, 1.25, true)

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
	# стоя стреляет — руки вперёд на уровне глаз; на бегу — пистолет вниз (низкая готовность)
	var moving: bool = Vector2(velocity.x, velocity.z).length() > 0.3 and _ak74_kick < 0.002
	var z_axis: Vector3 = (fwd - Vector3.UP * 0.75).normalized() if moving else fwd
	var x_axis: Vector3 = Vector3.UP.cross(z_axis).normalized()
	var y_axis: Vector3 = z_axis.cross(x_axis).normalized()
	var basis := Basis(x_axis, y_axis, z_axis) * Basis(Vector3.RIGHT, -_ak74_kick * 2.5)

	var chest: Vector3 = p_r_shoulder
	if _l_upper_idx != -1:
		chest = p_r_shoulder.lerp(_skel.to_global(_skel.get_bone_global_pose(_l_upper_idx).origin), 0.5)
	var grip: Vector3 = chest + fwd * (0.30 if moving else 0.47) + Vector3.UP * (-0.30 if moving else 0.0) + char_right * 0.03
	grip += Vector3.UP * _ak74_kick * 0.25 - fwd * _ak74_kick * 0.3
	_ak74_pivot.global_transform = Transform3D(basis, grip - basis.y * 0.035)  # рукоять в ладони

	var right_wrist: Vector3 = grip - basis.z * 0.07 + char_right * 0.025
	var left_wrist: Vector3 = grip - basis.z * 0.06 - char_right * 0.040 - basis.y * 0.025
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
	if _ak74_kick > 0.001:
		_ak74_kick = lerpf(_ak74_kick, 0.0, 1.0 - exp(-22.0 * delta))
	if _muzzle_timer > 0.0:
		_muzzle_timer -= delta
		if _muzzle_timer <= 0.0 and _muzzle_light != null:
			_muzzle_light.visible = false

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
		state = State.CHASE_SHOOT

	# Агр только если игрок с оружием в зоне видимости (а не с другого конца города)
	if target_player != null and not is_aggro:
		var p_dist: float = global_position.distance_to(target_player.global_position)
		if target_player.equipped_weapon == "ak74" and target_player.vehicle == null and p_dist <= aggro_sight_dist and _has_los():
			trigger_aggro(2)

	if not is_aggro:
		_update_patrol(delta)
	else:
		_update_combat(delta)

	_apply_gravity_and_move(delta)

func knockback(v: Vector3) -> void:
	if _ragdoll != null:
		_ragdoll.hit(v)
		return
	for i in 12:
		move_and_collide(v * 0.03 * (1.0 - i / 12.0))
		await get_tree().physics_frame

func _land_melee() -> void:
	await get_tree().create_timer(0.3).timeout
	if hp <= 0.0 or state == State.HIT_STUN or target_player == null or target_player.is_dead:
		return
	if global_position.distance_to(target_player.global_position) > melee_range + 0.3:
		return
	target_player.take_damage(7.0)
	target_player.flinch()
	CombatVFX.play_sfx(get_parent(), "punch", target_player.global_position + Vector3.UP * 1.4)

func _find_cover() -> Vector3:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var eye: Vector3 = Vector3.UP
	for r in [2.5, 4.0]:
		for i in 12:
			var p: Vector3 = global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 12.0) * r
			var path := PhysicsRayQueryParameters3D.create(global_position + eye, p + eye, 1)
			var sight := PhysicsRayQueryParameters3D.create(target_player.global_position + eye * 1.4, p + eye, 1)
			if space.intersect_ray(path).is_empty() and not space.intersect_ray(sight).is_empty():
				return p
	return Vector3.INF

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

	# Отталкивание тела ногами игрока как в GTA 6
	if target_player != null and not target_player.is_dead:
		var delta_pos: Vector3 = global_position - target_player.global_position
		delta_pos.y = 0.0
		var dist: float = delta_pos.length()
		var push_radius: float = 0.92
		if dist < push_radius and dist > 0.001:
			var p_vel: Vector3 = Vector3(target_player.velocity.x, 0.0, target_player.velocity.z)
			var p_speed: float = p_vel.length()
			var push_dir: Vector3 = delta_pos / dist
			var overlap: float = push_radius - dist
			var push_strength: float = clampf(p_speed * 1.15 + overlap * 5.2, 0.8, 5.2)
			_corpse_vel += push_dir * push_strength * delta * 8.5
			# Лёгкий разворот тела при ударе ногой сбоку
			var side: float = push_dir.cross(Vector3.UP).dot(_model_pivot.global_basis.z)
			_corpse_spin += side * clampf(p_speed * 0.45, 0.1, 1.4) * delta * 6.0
			if p_speed > 0.6 and _corpse_kick_sfx_cd <= 0.0:
				AudioManager.play_footstep("wood", 0)
				_corpse_kick_sfx_cd = 0.42

	# Разделение между лежащими телами, чтобы трупы не складывались в одну кучу
	for other in get_tree().get_nodes_in_group("police"):
		if other == self or other == null or not (other is Node3D):
			continue
		if int(other.get("state")) != State.DEFEATED:
			continue
		var diff: Vector3 = global_position - (other as Node3D).global_position
		diff.y = 0.0
		var d: float = diff.length()
		if d < 1.05 and d > 0.01:
			_corpse_vel += (diff / d) * (1.05 - d) * 3.8 * delta * 6.0

	# Трение об асфальт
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
	# Прижимаем тело строго к асфальту/полу по реальным костям скелета (оптимизировано для iPhone 11)
	if _corpse_settle_timer < 1.6 and _skel != null and _model_pivot != null:
		var min_bone_y: float = INF
		for bname in ["Head", "Spine01", "Spine02", "Hip", "Hips", "L_Thigh", "R_Thigh", "L_Calf", "R_Calf", "L_Foot", "R_Foot", "L_Hand", "R_Hand"]:
			var bi: int = _skel.find_bone(bname)
			if bi != -1:
				var by: float = _skel.to_global(_skel.get_bone_global_pose(bi).origin).y
				if by < min_bone_y:
					min_bone_y = by
		if min_bone_y < INF:
			var ground_y: float = global_position.y
			var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
			if space != null:
				var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0.0, 0.8, 0.0), global_position + Vector3(0.0, -2.5, 0.0), 1)
				var hit: Dictionary = space.intersect_ray(q)
				if not hit.is_empty():
					ground_y = (hit["position"] as Vector3).y
			var desired_shift: float = (ground_y + 0.06) - min_bone_y
			var target_pivot_y: float = clampf(_model_pivot.position.y + desired_shift, -1.25, 0.15)
			_model_pivot.position.y = lerpf(_model_pivot.position.y, target_pivot_y, 1.0 - exp(-14.0 * delta))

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
		AudioManager.play_footstep("wood", 0)
		_footstep_timer = 0.62

func _has_los() -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.45, target_player.global_position + Vector3.UP * 1.2, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

# обход стен: пробуем прямо, затем всё сильнее вбок
func _steer(dir: Vector3) -> Vector3:
	var from: Vector3 = global_position + Vector3.UP * 0.7
	for ang in [0.0, 0.8, -0.8, 1.6, -1.6]:
		var d: Vector3 = dir.rotated(Vector3.UP, ang)
		var q := PhysicsRayQueryParameters3D.create(from, from + d * 1.6, 1)
		if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			return d
	return dir

func _update_combat(delta: float) -> void:
	if target_player == null:
		return
	if target_player.is_dead:
		velocity.x = 0.0
		velocity.z = 0.0
		_play_anim("idle", 0.2, 1.0)
		return
	var to_p: Vector3 = target_player.global_position - global_position
	to_p.y = 0.0
	var dist: float = to_p.length()
	var dir: Vector3 = (to_p / dist) if dist > 0.01 else Vector3.FORWARD
	_face_direction(dir, delta)

	# Ближний бой: кулаки и пинок ногой (сбалансированный урон)
	if dist <= melee_range and target_player.vehicle == null:
		state = State.MELEE
		_weapon_visible = false
		velocity.x = lerpf(velocity.x, 0.0, 1.0 - exp(-12.0 * delta))
		velocity.z = lerpf(velocity.z, 0.0, 1.0 - exp(-12.0 * delta))
		if _attack_timer <= 0.0:
			var moves: Array[String] = ["box_2", "kick", "box_3"]
			var mv: String = moves[_melee_idx % moves.size()]
			_melee_idx += 1
			_play_anim(mv, 0.10, 1.20, true)
			_action_lock_timer = 0.72
			_attack_timer = melee_cooldown
			_land_melee()
		else:
			_play_anim("idle", 0.16, 1.0)
		return

	# Средняя и дальняя дистанция: AK-74M в обеих руках, тактическая дистанция
	state = State.CHASE_SHOOT
	_weapon_visible = true
	if _cover_time > 0.0:
		_cover_time -= delta
		var d: Vector3 = _cover_pos - global_position
		d.y = 0.0
		var v: Vector3 = d.normalized() * chase_speed if d.length() > 0.3 else Vector3.ZERO
		velocity.x = v.x
		velocity.z = v.z
		if v != Vector3.ZERO:
			_face_direction(v.normalized(), delta)
			_play_anim("run", 0.15, 1.1)
		else:
			_play_anim("idle", 0.2, 1.0)
		return
	var los: bool = _has_los()
	if dist > shoot_preferred_dist or not los:
		var a := float(get_instance_id() % 8) * TAU / 8.0
		var flank: Vector3 = to_p + Vector3(cos(a), 0.0, sin(a)) * minf(dist * 0.5, 9.0)
		var move: Vector3 = _steer(flank.normalized())
		velocity.x = move.x * chase_speed
		velocity.z = move.z * chase_speed
		_face_direction(move, delta)
		_play_anim("run", 0.16, 1.02)
	else:
		_strafe_t -= delta
		if _strafe_t <= 0.0:
			_strafing = not _strafing
			_strafe_t = randf_range(0.4, 0.8) if _strafing else randf_range(1.0, 2.2)
			_strafe_dir = 1.0 if randf() < 0.5 else -1.0
		if _strafing:
			var side: Vector3 = _steer(dir.cross(Vector3.UP) * _strafe_dir)
			velocity.x = side.x * chase_speed * 0.8
			velocity.z = side.z * chase_speed * 0.8
			_play_anim("run", 0.15, 0.8)
			return
		velocity.x = lerpf(velocity.x, 0.0, 1.0 - exp(-10.0 * delta))
		velocity.z = lerpf(velocity.z, 0.0, 1.0 - exp(-10.0 * delta))
		_play_anim("idle", 0.16, 1.0)

	if _attack_timer <= 0.0 and los:
		_fire_ak74()
		_attack_timer = shoot_cooldown + randf_range(0.0, 0.55)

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
	AudioManager.play_pm_shot()
	if target_player == null or target_player.is_dead:
		return
	var vfx_root: Node = get_parent()
	var muzzle_pos: Vector3 = _muzzle_light.global_position if _muzzle_light != null else (global_position + Vector3(0.0, 1.35, 0.0))

	# Реалистичный разброс копа (часть пуль уходит мимо для атмосферной перестрелки как в GTA 6)
	var miss_mult: float = 1.9 if randf() < 0.35 else 1.0
	var spread: float = 0.42 * miss_mult
	var aim_target: Vector3 = target_player.global_position + Vector3(
		randf_range(-spread, spread),
		randf_range(0.85, 1.48),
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
				target_player.take_damage(4.5)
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
