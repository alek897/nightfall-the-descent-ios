extends CharacterBody3D
class_name MilitaryNPC

enum Mood { PATROL, WARNING, COMBAT, FRIENDLY, KO }

var npc_name: String = "Сержант"
var npc_role: String = "Военный"
var hp: float = 140.0
var max_hp: float = 140.0
var mood: int = Mood.PATROL

var home_pos: Vector3 = Vector3(1.2, 0.05, -0.6)
var patrol_points: Array[Vector3] = []
var _patrol_idx: int = 0
var _wait_t: float = 1.6
var _warn_t: float = 0.0
var _burst_left: int = 0
var _fire_cd: float = 0.0
var _recoil: float = 0.0
var _recoil_vel: Vector3 = Vector3.ZERO
var _knock_t: float = 0.0
var _anim_t: float = 0.0
var _reward_given: bool = false
var _last_line: String = ""

var _target_player: Node3D = null
var _model_root: Node3D = null
var _skel: Skeleton3D = null
var _body_col: CollisionShape3D = null
var _rifle_attach: BoneAttachment3D = null
var _rifle_node: Node3D = null
var _muzzle_pt: Node3D = null
var _sfx_shot: AudioStreamPlayer3D = null
var _sfx_reload: AudioStreamPlayer3D = null
var _shot_count: int = 0
var _reload_t: float = 0.0

var _bone_idx: Dictionary = {}
var _rest_rot: Dictionary = {}
var _gravity: float = 18.0
var _base_model_y: float = 0.0

signal npc_spoken(npc: Node, line: String)

func setup(cfg: Dictionary) -> void:
	npc_name = String(cfg.get("name", "Сержант"))
	npc_role = String(cfg.get("role", "Военный"))
	home_pos = cfg.get("pos", Vector3(1.2, 0.05, -0.6))
	global_position = home_pos
	if cfg.has("patrol"):
		patrol_points.clear()
		for p in cfg["patrol"]:
			patrol_points.append(p)
	name = "NPC_" + npc_name

func _ready() -> void:
	add_to_group("npcs")
	add_to_group("damageable")
	collision_layer = 1
	collision_mask = 1

	_body_col = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.30
	cap.height = 1.78
	_body_col.shape = cap
	_body_col.position = Vector3(0.0, 0.89, 0.0)
	add_child(_body_col)

	_sfx_shot = AudioStreamPlayer3D.new()
	if ResourceLoader.exists("res://assets/audio/rifle_shot.wav"):
		_sfx_shot.stream = load("res://assets/audio/rifle_shot.wav")
	_sfx_shot.volume_db = -2.0
	_sfx_shot.max_distance = 38.0
	add_child(_sfx_shot)

	_sfx_reload = AudioStreamPlayer3D.new()
	if ResourceLoader.exists("res://assets/audio/rifle_reload.wav"):
		_sfx_reload.stream = load("res://assets/audio/rifle_reload.wav")
	_sfx_reload.volume_db = -5.0
	_sfx_reload.max_distance = 22.0
	add_child(_sfx_reload)

	_load_soldier_and_m4a4()

func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n as Skeleton3D
	for ch in n.get_children():
		var s := _find_skeleton(ch)
		if s != null:
			return s
	return null

func _map_bones() -> void:
	if _skel == null:
		return
	var targets: Array[String] = [
		"Hips", "Spine", "Spine1", "Spine2", "Neck", "Head",
		"LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand",
		"RightShoulder", "RightArm", "RightForeArm", "RightHand",
		"LeftUpLeg", "LeftLeg", "LeftFoot",
		"RightUpLeg", "RightLeg", "RightFoot"
	]
	for i in range(_skel.get_bone_count()):
		var bn := _skel.get_bone_name(i)
		var norm := bn.replace("mixamorig:", "")
		for t in targets:
			if norm == t or norm.begins_with(t + "_"):
				if not _bone_idx.has(t):
					_bone_idx[t] = i
					_rest_rot[t] = _skel.get_bone_rest(i).basis.get_rotation_quaternion()

func _load_soldier_and_m4a4() -> void:
	_model_root = Node3D.new()
	add_child(_model_root)

	var path := "res://assets/models/military_man.glb"
	var sc: PackedScene = load(path) as PackedScene if ResourceLoader.exists(path) else null
	if sc == null:
		sc = load("res://assets/models/jason_duval.glb") as PackedScene if ResourceLoader.exists("res://assets/models/jason_duval.glb") else null

	if sc != null:
		var inst := sc.instantiate()
		_model_root.add_child(inst)
		# Stop baked Mixamo idle loop so our procedural patrol/two-handed rifle stance drives the rig cleanly
		_stop_anim_players(inst)
		# Compute height from skeleton/mesh and normalize to 1.80m
		var aabb := _compute_aabb(inst, Transform3D.IDENTITY)
		if aabb.size.y > 0.01:
			var s_val: float = 1.80 / aabb.size.y
			inst.scale = Vector3(s_val, s_val, s_val)
			inst.position.y = -aabb.position.y * s_val
		_skel = _find_skeleton(inst)
		_map_bones()
		_attach_m4a4()
	_base_model_y = _model_root.position.y

func _stop_anim_players(n: Node) -> void:
	if n is AnimationPlayer:
		(n as AnimationPlayer).stop()
	for ch in n.get_children():
		_stop_anim_players(ch)

func _attach_m4a4() -> void:
	if _skel == null or not _bone_idx.has("RightHand"):
		return
	var r_idx: int = _bone_idx["RightHand"]
	_rifle_attach = BoneAttachment3D.new()
	_rifle_attach.bone_name = _skel.get_bone_name(r_idx)
	_skel.add_child(_rifle_attach)

	_rifle_node = Node3D.new()
	_rifle_attach.add_child(_rifle_node)

	var m4_path := "res://assets/models/m4a4.glb"
	if ResourceLoader.exists(m4_path):
		var m4_sc := load(m4_path) as PackedScene
		if m4_sc != null:
			var m4_inst := m4_sc.instantiate()
			_rifle_node.add_child(m4_inst)

	# Military_man skeleton is scaled ~0.01 inside Godot if raw is cm -> compensate cleanly so M4A4 is exact 0.90m!
	var parent_scale := _rifle_attach.global_transform.basis.get_scale().x
	var target_world_scale := 1.0
	if parent_scale > 0.0001:
		target_world_scale = 1.0 / parent_scale
	# Clamp safely if transform isn't in tree yet
	target_world_scale = clampf(target_world_scale, 0.5, 120.0)
	# Default local transform fitted for Mixamo right-hand grip holding M4A4 forward across chest
	_rifle_node.position = Vector3(0.03, 0.09, 0.04) * (1.0 if parent_scale > 0.2 else 85.0)
	_rifle_node.rotation_degrees = Vector3(-82.0, 92.0, 14.0)
	_rifle_node.scale = Vector3.ONE * target_world_scale

	_muzzle_pt = Node3D.new()
	# M4A4 barrel points along +Z to 0.93m in model space
	_muzzle_pt.position = Vector3(0.0, 0.24, 0.92)
	_rifle_node.add_child(_muzzle_pt)

func _compute_aabb(node: Node, xform: Transform3D) -> AABB:
	var result := AABB()
	var has_any := false
	var cur := xform
	if node is Node3D:
		cur = xform * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var b := mi.mesh.get_aabb()
			for cx in [0.0, 1.0]:
				for cy in [0.0, 1.0]:
					for cz in [0.0, 1.0]:
						var pt := cur * (b.position + b.size * Vector3(cx, cy, cz))
						if not has_any:
							result = AABB(pt, Vector3.ZERO)
							has_any = true
						else:
							result = result.expand(pt)
	for ch in node.get_children():
		var cb := _compute_aabb(ch, cur)
		if cb.size != Vector3.ZERO:
			if not has_any:
				result = cb
				has_any = true
			else:
				result = result.merge(cb)
	return result

func _set_bone(key: String, euler_rad: Vector3, weight: float) -> void:
	if _skel == null or not _bone_idx.has(key):
		return
	var idx: int = _bone_idx[key]
	var rest: Quaternion = _rest_rot[key]
	var target: Quaternion = rest * Quaternion.from_euler(euler_rad)
	var cur: Quaternion = _skel.get_bone_pose_rotation(idx)
	_skel.set_bone_pose_rotation(idx, cur.slerp(target, weight))

func set_player_ref(p: Node3D) -> void:
	_target_player = p

func get_mood_label() -> String:
	match mood:
		Mood.FRIENDLY:
			return "СПОКОЕН"
		Mood.WARNING:
			return "ПРЕДУПРЕЖДЕНИЕ"
		Mood.COMBAT:
			return "ОГОНЬ!"
		Mood.KO:
			return "УБИТ"
		_:
			return "ПАТРУЛЬ"

func get_mood_color() -> Color:
	match mood:
		Mood.FRIENDLY:
			return Color(0.35, 0.92, 0.52)
		Mood.WARNING:
			return Color(1.0, 0.78, 0.22)
		Mood.COMBAT:
			return Color(1.0, 0.24, 0.24)
		Mood.KO:
			return Color(0.75, 0.22, 0.22)
		_:
			return Color(0.55, 0.85, 1.0)

func interact_greet() -> String:
	if mood == Mood.KO:
		return "..."
	if mood == Mood.WARNING or mood == Mood.COMBAT:
		mood = Mood.PATROL
		_warn_t = 0.0
		_burst_left = 0
		_last_line = "Ладно, убирайся отсюда пока целый. Не мешай патрулю."
		return _last_line
	mood = Mood.FRIENDLY
	_last_line = "Свободен, гражданин. Не нарушай периметр и не доставай ствол."
	return _last_line

func interact_ask() -> String:
	if mood == Mood.KO:
		return "..."
	_last_line = "Я держу этот сектор с M4A4. Веди себя тихо — проблем не будет."
	return _last_line

func interact_insult() -> String:
	if mood == Mood.KO:
		return "..."
	if mood == Mood.WARNING:
		mood = Mood.COMBAT
		_burst_left = 3
		_fire_cd = 0.28
		_last_line = "Ты сам напросился! Огонь!"
	else:
		mood = Mood.WARNING
		_warn_t = 0.0
		_last_line = "Отойди сейчас же, иначе я открою огонь!"
	return _last_line

func interact_scare(from_pos: Vector3) -> String:
	if mood == Mood.KO:
		return "..."
	mood = Mood.COMBAT
	_burst_left = 3
	_fire_cd = 0.22
	var push := global_position - from_pos
	push.y = 0.0
	if push.length() > 0.05:
		_recoil_vel = push.normalized() * 1.6
	_last_line = "Контакт! Открываю огонь на поражение!"
	return _last_line

func take_damage(amount: float, hit_info = Vector3.ZERO, _is_gun: bool = false) -> void:
	if mood == Mood.KO:
		return
	hp = maxf(0.0, hp - amount)
	var d := Vector3.ZERO
	if hit_info is Vector3:
		d = (global_position - (hit_info as Vector3)) if _is_gun else (hit_info as Vector3)
	d.y = 0.0
	if d.length() < 0.05:
		d = Vector3(0.0, 0.0, 1.0)
	_recoil_vel = d.normalized() * 2.8
	_recoil = 1.0
	if hp <= 0.0:
		mood = Mood.KO
		_knock_t = 0.01
		_burst_left = 0
		_last_line = "Аргх..."
		if not _reward_given:
			_reward_given = true
			GameSettings.add_money(250)
	else:
		mood = Mood.COMBAT
		_burst_left = 3
		_fire_cd = 0.22
		_last_line = "Попал! В укрытие! Огонь!"

func reset_npc() -> void:
	hp = max_hp
	mood = Mood.PATROL
	_warn_t = 0.0
	_burst_left = 0
	_fire_cd = 0.0
	_shot_count = 0
	_reload_t = 0.0
	_reward_given = false
	_knock_t = 0.0
	_recoil = 0.0
	_recoil_vel = Vector3.ZERO
	_patrol_idx = 0
	global_position = home_pos
	velocity = Vector3.ZERO
	if _model_root != null:
		_model_root.rotation = Vector3.ZERO
		_model_root.position.y = _base_model_y
	if _body_col != null:
		_body_col.disabled = false

func _fire_m4a4_shot() -> void:
	if _target_player == null:
		return
	_recoil = 1.0
	_shot_count += 1
	if _sfx_shot != null:
		_sfx_shot.pitch_scale = randf_range(0.96, 1.05)
		_sfx_shot.play()

	var muz_pos: Vector3 = _muzzle_pt.global_position if _muzzle_pt != null else (global_position + Vector3(0.0, 1.44, 0.0))
	var aim_target: Vector3 = _target_player.global_position + Vector3(randf_range(-0.32, 0.32), randf_range(0.95, 1.48), randf_range(-0.32, 0.32))
	var dir: Vector3 = (aim_target - muz_pos).normalized()
	var end_pt: Vector3 = muz_pos + dir * 36.0

	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(muz_pos, end_pt, 1)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	var scene_root := get_tree().current_scene
	CombatVFX.spawn_muzzle_flash(scene_root, muz_pos, dir)
	if not hit.is_empty():
		end_pt = hit["position"]
		var col_obj = hit.get("collider")
		var nrm: Vector3 = hit.get("normal", Vector3.UP)
		if col_obj == _target_player and col_obj.has_method("take_damage"):
			col_obj.take_damage(7.5)
			CombatVFX.spawn_blood_impact(scene_root, end_pt, dir)
		elif col_obj != null and col_obj.has_method("take_damage"):
			col_obj.take_damage(12.0, end_pt, true)
			CombatVFX.spawn_blood_impact(scene_root, end_pt, dir)
		else:
			CombatVFX.spawn_surface_impact(scene_root, end_pt, nrm)
	CombatVFX.spawn_tracer(scene_root, muz_pos, end_pt)

	if _shot_count >= 24:
		_shot_count = 0
		_reload_t = 1.75
		_burst_left = 0
		if _sfx_reload != null:
			_sfx_reload.play()

func _physics_process(delta: float) -> void:
	_anim_t += delta
	_recoil = move_toward(_recoil, 0.0, delta * 9.0)
	if _reload_t > 0.0:
		_reload_t = maxf(0.0, _reload_t - delta)

	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = 0.0

	if mood == Mood.KO:
		_recoil_vel = _recoil_vel.move_toward(Vector3.ZERO, 9.0 * delta)
		velocity.x = _recoil_vel.x
		velocity.z = _recoil_vel.z
		move_and_slide()
		if _body_col != null and _knock_t > 0.45:
			_body_col.disabled = true
		_knock_t += delta
		if _model_root != null:
			_model_root.rotation.x = lerpf(_model_root.rotation.x, -1.48, minf(1.0, delta * 7.0))
			_model_root.position.y = lerpf(_model_root.position.y, 0.14, minf(1.0, delta * 7.0))
		_enforce_bounds()
		return

	# Check player proximity & weapon state for realistic soldier awareness
	var dist_p: float = 999.0
	var player_armed: bool = false
	var player_aiming: bool = false
	if _target_player != null:
		dist_p = global_position.distance_to(_target_player.global_position)
		var wid_v = _target_player.get("weapon_id")
		player_armed = (int(wid_v) == 1 or int(wid_v) == 2) if wid_v != null else false
		var aim_v = _target_player.get("is_aiming")
		player_aiming = bool(aim_v) if aim_v != null else false

	if mood == Mood.PATROL and dist_p < 6.5 and (player_armed or player_aiming):
		mood = Mood.WARNING
		_warn_t = 0.0
		_last_line = "Стой! Убери оружие немедленно!"
		emit_signal("npc_spoken", self, _last_line)

	# Recoil pushback
	if _recoil_vel.length() > 0.15:
		velocity.x = _recoil_vel.x
		velocity.z = _recoil_vel.z
		_recoil_vel = _recoil_vel.move_toward(Vector3.ZERO, 10.0 * delta)
	elif mood == Mood.WARNING:
		velocity.x = move_toward(velocity.x, 0.0, 8.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 8.0 * delta)
		_face_player(delta, 7.0)
		_warn_t += delta
		if not player_armed and dist_p > 7.5:
			mood = Mood.PATROL
			_warn_t = 0.0
		elif _warn_t > 5.5 and (player_armed or player_aiming):
			mood = Mood.COMBAT
			_burst_left = 3
			_fire_cd = 0.25
			_last_line = "Я предупреждал! Огонь!"
			emit_signal("npc_spoken", self, _last_line)
	elif mood == Mood.COMBAT:
		velocity.x = move_toward(velocity.x, 0.0, 8.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 8.0 * delta)
		_face_player(delta, 9.0)
		if dist_p > 22.0:
			mood = Mood.PATROL
		elif _reload_t <= 0.0:
			_fire_cd -= delta
			if _fire_cd <= 0.0:
				if _burst_left > 0:
					_burst_left -= 1
					_fire_m4a4_shot()
					_fire_cd = 0.115
				else:
					_burst_left = randi_range(2, 4)
					_fire_cd = randf_range(0.85, 1.35)
	elif not patrol_points.is_empty():
		var tgt: Vector3 = patrol_points[_patrol_idx]
		var to_t := tgt - global_position
		to_t.y = 0.0
		if to_t.length() < 0.35:
			velocity.x = 0.0
			velocity.z = 0.0
			_wait_t -= delta
			if _wait_t <= 0.0:
				_wait_t = randf_range(1.6, 3.2)
				_patrol_idx = (_patrol_idx + 1) % patrol_points.size()
		else:
			var dir := to_t.normalized()
			velocity.x = dir.x * 1.25
			velocity.z = dir.z * 1.25
			rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), minf(1.0, delta * 5.0))
	else:
		velocity.x = move_toward(velocity.x, 0.0, 8.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 8.0 * delta)

	move_and_slide()
	_enforce_bounds()
	_animate_soldier(delta)

func _face_player(delta: float, turn_spd: float) -> void:
	if _target_player == null:
		return
	var d := _target_player.global_position - global_position
	d.y = 0.0
	if d.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(d.x, d.z), minf(1.0, delta * turn_spd))

func _animate_soldier(delta: float) -> void:
	var w := clampf(delta * 11.0, 0.0, 1.0)
	var spd := Vector2(velocity.x, velocity.z).length()
	var is_aim := (mood == Mood.WARNING or mood == Mood.COMBAT)
	var stride := sin(_anim_t * 6.4) if spd > 0.15 else 0.0
	var breathe := sin(_anim_t * 2.1)

	# --- Legs (smooth Jason-style walk cycle) ---
	if spd > 0.15:
		_set_bone("LeftUpLeg", Vector3(stride * 0.48, 0.0, 0.0), w)
		_set_bone("RightUpLeg", Vector3(-stride * 0.48, 0.0, 0.0), w)
		_set_bone("LeftLeg", Vector3(maxf(0.0, -stride) * 0.55, 0.0, 0.0), w)
		_set_bone("RightLeg", Vector3(maxf(0.0, stride) * 0.55, 0.0, 0.0), w)
	else:
		_set_bone("LeftUpLeg", Vector3(0.0, 0.0, 0.0), w)
		_set_bone("RightUpLeg", Vector3(0.0, 0.0, 0.0), w)
		_set_bone("LeftLeg", Vector3(0.0, 0.0, 0.0), w)
		_set_bone("RightLeg", Vector3(0.0, 0.0, 0.0), w)

	# --- Spine / Torso (bladed tactical rifle stance) ---
	if is_aim:
		_set_bone("Spine", Vector3(0.08 - _recoil * 0.07, -0.26, 0.0), w)
		_set_bone("Spine1", Vector3(0.06, -0.14, 0.0), w)
		_set_bone("Head", Vector3(-0.08, 0.34, 0.0), w)
	else:
		_set_bone("Spine", Vector3(0.04 + breathe * 0.015, -0.08, 0.0), w)
		_set_bone("Spine1", Vector3(0.02, -0.04, 0.0), w)
		_set_bone("Head", Vector3(0.0, 0.10 + sin(_anim_t * 0.7) * 0.08, 0.0), w)

	# --- Two-Handed M4A4 Rifle Hold (Right on grip, Left across chest supporting handguard!) ---
	if is_aim:
		# Aimed shouldered firing stance
		_set_bone("RightArm", Vector3(-1.32 - _recoil * 0.12, -0.28, -0.14), w)
		_set_bone("RightForeArm", Vector3(-0.22, -0.35, -0.78), w)
		_set_bone("LeftArm", Vector3(-1.18 - _recoil * 0.08, 0.56, 0.22), w)
		_set_bone("LeftForeArm", Vector3(0.18, 0.42, 0.92), w)
	else:
		# Tactical low-ready patrol carry (two-handed!)
		_set_bone("RightArm", Vector3(-0.78 + breathe * 0.02, -0.24, -0.22), w)
		_set_bone("RightForeArm", Vector3(-0.18, -0.28, -1.02), w)
		_set_bone("LeftArm", Vector3(-0.82 + breathe * 0.02, 0.62, 0.18), w)
		_set_bone("LeftForeArm", Vector3(0.14, 0.38, 1.08), w)

	if _model_root != null:
		_model_root.position.y = _base_model_y + (absf(stride) * 0.035 if spd > 0.15 else breathe * 0.01)

func _enforce_bounds() -> void:
	if global_position.y < -0.5:
		global_position.y = 0.08
		velocity.y = 0.0
	global_position.x = clampf(global_position.x, -16.0, 14.2)
	global_position.z = clampf(global_position.z, -8.8, 11.2)
