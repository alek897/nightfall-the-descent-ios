class_name BotAI
extends CharacterBody3D

signal bot_killed(killer_name: String, killer_team: String, victim_name: String, victim_team: String, is_headshot: bool)

var team: String = "T"
var bot_name: String = "Bot"
var hp: int = 100
var is_dead: bool = false
var waypoints: Array[Vector3] = []

var _wp_idx: int = 0
var _fire_cd: float = 0.0
var _fire_anim_t: float = 0.0
var _strafe_dir: float = 1.0
var _strafe_t: float = 0.0
var _mag: int = 30
var _reloading: bool = false
var _cur_anim: String = ""

var _stuck_t: float = 0.0
var _last_pos: Vector3 = Vector3.ZERO
var _unstuck_t: float = 0.0
var _unstuck_dir: Vector3 = Vector3.ZERO

var _model_root: Node3D
var _anim: AnimationPlayer
var _col_shape: CollisionShape3D
var _muzzle_flash: MeshInstance3D
var _death_tween: Tween
var _muzzle_pos: Vector3 = Vector3(0.12, 1.36, -0.72)

const BOT_SPEED: float = 4.2
const GRAVITY: float = 16.0

func _ready() -> void:
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	_last_pos = global_position
	_wp_idx = randi() % maxi(waypoints.size(), 1)

	_col_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.78
	_col_shape.shape = cap
	_col_shape.position = Vector3(0, 0.89, 0)
	add_child(_col_shape)

	var model_path: String = "res://assets/models/characters/ct_archie.glb" if team == "CT" else "res://assets/models/characters/t_zone9.glb"
	var res: PackedScene = load(model_path) as PackedScene
	if res:
		_model_root = res.instantiate()
		# Character GLBs face +Z; BotAI forward is -Z
		_model_root.rotation.y = PI
		add_child(_model_root)

		# Hide old tiny/misaligned embedded rifle mesh
		var old_gun: Node = _model_root.find_child("M4_Gucci_Equipped", true, false)
		if old_gun and old_gun is Node3D:
			(old_gun as Node3D).visible = false

		_attach_rifle_to_hand()

		_anim = _find_anim(_model_root)
		if _anim:
			for anim_name in ["Walk", "Idle", "CrouchWalk"]:
				if _anim.has_animation(anim_name):
					var a: Animation = _anim.get_animation(anim_name)
					if a:
						a.loop_mode = Animation.LOOP_LINEAR
			if _anim.has_animation("Death"):
				var death_anim: Animation = _anim.get_animation("Death")
				if death_anim:
					death_anim.loop_mode = Animation.LOOP_NONE
		_play_anim("Idle")

func _attach_rifle_to_hand() -> void:
	if _model_root == null:
		return
	var skel: Skeleton3D = _find_skeleton(_model_root)
	if skel == null:
		return
	var bone_name: String = "R_Hand" if team == "CT" else "BipBase R Hand_028"
	if skel.find_bone(bone_name) == -1:
		return

	var ba := BoneAttachment3D.new()
	ba.name = "RightHandWeapon"
	ba.bone_name = bone_name
	skel.add_child(ba)

	var gun_holder := Node3D.new()
	gun_holder.name = "GunHolder"
	if team == "CT":
		gun_holder.quaternion = Quaternion(0.1214, 0.0865, 0.9888, 0.0106).normalized()
	else:
		gun_holder.quaternion = Quaternion(0.5987, -0.2483, -0.4702, 0.5990).normalized()
	ba.add_child(gun_holder)

	var gun_res: PackedScene = load("res://assets/models/weapons/akm_world.glb") as PackedScene
	if gun_res:
		var gun: Node3D = gun_res.instantiate() as Node3D
		if gun:
			gun.position = Vector3.ZERO
			gun.scale = Vector3(0.95, 0.95, 0.95)
			gun_holder.add_child(gun)

			_muzzle_flash = MeshInstance3D.new()
			var mf_mesh := SphereMesh.new()
			mf_mesh.radius = 0.06
			mf_mesh.height = 0.12
			var mf_mat := StandardMaterial3D.new()
			mf_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mf_mat.albedo_color = Color(1.0, 0.82, 0.28)
			mf_mesh.material = mf_mat
			_muzzle_flash.mesh = mf_mesh
			_muzzle_flash.position = Vector3(0.0, 0.07, -0.74)
			_muzzle_flash.visible = false
			gun.add_child(_muzzle_flash)

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var found := _find_skeleton(c)
		if found:
			return found
	return null

func _find_anim(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var found := _find_anim(c)
		if found:
			return found
	return null

func _play_anim(anim_name: String, force: bool = false) -> void:
	if _anim == null or (not force and _cur_anim == anim_name):
		return
	if _anim.has_animation(anim_name):
		_cur_anim = anim_name
		_anim.play(anim_name, 0.12)

func _ray_clear(dir: Vector3, dist: float, height: float = 0.85) -> float:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var origin: Vector3 = global_position + Vector3(0, height, 0)
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir.normalized() * dist, 1, [get_rid()])
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return dist
	return origin.distance_to(hit["position"])

func _steer_dir(desired: Vector3) -> Vector3:
	var d := Vector3(desired.x, 0.0, desired.z)
	if d.length_squared() < 0.0001:
		return Vector3.ZERO
	d = d.normalized()

	# Check forward clearance at knee/waist and chest height
	var fwd_clear := minf(_ray_clear(d, 1.8, 0.65), _ray_clear(d, 1.8, 1.35))
	if fwd_clear > 1.45:
		return d

	# Low curb/step check -> hop over
	if is_on_floor() and _ray_clear(d, 1.1, 0.28) < 0.95 and _ray_clear(d, 1.2, 0.95) > 1.1:
		velocity.y = 5.2
		return d

	# Test angled whiskers left and right
	var angles: Array[float] = [0.55, -0.55, 1.05, -1.05, 1.65, -1.65, 2.4, -2.4]
	var best_dir := d
	var best_score: float = fwd_clear
	for ang in angles:
		var cand := d.rotated(Vector3.UP, ang)
		var c_dist := minf(_ray_clear(cand, 2.4, 0.65), _ray_clear(cand, 2.4, 1.35))
		if c_dist > best_score:
			best_score = c_dist
			best_dir = cand
	return best_dir.normalized()

func _pick_escape_dir() -> Vector3:
	var best_dir := -transform.basis.z
	var best_d: float = -1.0
	for i in range(8):
		var ang: float = float(i) * (TAU / 8.0)
		var cand := Vector3(sin(ang), 0.0, cos(ang))
		var d := minf(_ray_clear(cand, 3.0, 0.65), _ray_clear(cand, 3.0, 1.35))
		if d > best_d:
			best_d = d
			best_dir = cand
	return best_dir.normalized()

func _physics_process(delta: float) -> void:
	if is_dead:
		return
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	if _fire_cd > 0.0:
		_fire_cd -= delta
	if _fire_anim_t > 0.0:
		_fire_anim_t -= delta
	if _unstuck_t > 0.0:
		_unstuck_t -= delta
	_strafe_t -= delta
	if _strafe_t <= 0.0:
		_strafe_dir = -1.0 if randf() < 0.5 else 1.0
		_strafe_t = randf_range(0.8, 1.8)

	var move_dir := Vector3.ZERO
	var move_speed: float = BOT_SPEED
	var target: Node3D = _find_nearest_enemy()

	if _unstuck_t > 0.0:
		move_dir = _steer_dir(_unstuck_dir)
		if move_dir.length_squared() > 0.01:
			rotation.y = lerp_angle(rotation.y, atan2(-move_dir.x, -move_dir.z), delta * 8.0)
	elif target != null:
		var to_t: Vector3 = target.global_position - global_position
		to_t.y = 0.0
		var dist: float = to_t.length()
		if dist > 0.2:
			var target_yaw: float = atan2(-to_t.x, -to_t.z)
			rotation.y = lerp_angle(rotation.y, target_yaw, delta * 9.0)

		if dist > 10.0:
			move_dir = _steer_dir(to_t)
		else:
			var side: Vector3 = transform.basis.x * _strafe_dir
			if _ray_clear(side, 1.2, 0.85) < 0.95:
				_strafe_dir = -_strafe_dir
				side = transform.basis.x * _strafe_dir
			if _ray_clear(side, 1.2, 0.85) > 0.8:
				move_dir = side.normalized()
				move_speed = BOT_SPEED * 0.55

		if _fire_cd <= 0.0 and not _reloading:
			_shoot_at(target)
	else:
		# Patrol waypoints with obstacle steering
		if waypoints.size() > 0:
			var wp: Vector3 = waypoints[_wp_idx % waypoints.size()]
			var to_wp: Vector3 = wp - global_position
			to_wp.y = 0.0
			if to_wp.length() < 2.2:
				_wp_idx = (_wp_idx + 1) % waypoints.size()
			else:
				move_dir = _steer_dir(to_wp)
				if move_dir.length_squared() > 0.01:
					rotation.y = lerp_angle(rotation.y, atan2(-move_dir.x, -move_dir.z), delta * 7.0)

	velocity.x = move_dir.x * move_speed
	velocity.z = move_dir.z * move_speed
	move_and_slide()

	# Stuck detection
	if move_dir.length_squared() > 0.05:
		_stuck_t += delta
		if _stuck_t >= 0.45:
			var moved: float = Vector2(global_position.x - _last_pos.x, global_position.z - _last_pos.z).length()
			_last_pos = global_position
			_stuck_t = 0.0
			if moved < 0.35:
				_unstuck_dir = _pick_escape_dir()
				_unstuck_t = 0.65
				if waypoints.size() > 1:
					_wp_idx = (_wp_idx + 1 + randi() % (waypoints.size() - 1)) % waypoints.size()
	else:
		_stuck_t = 0.0
		_last_pos = global_position

	# Animation state
	if not _reloading and _fire_anim_t <= 0.0:
		var h_speed: float = Vector2(velocity.x, velocity.z).length()
		_play_anim("Walk" if h_speed > 0.45 else "Idle")

func _find_nearest_enemy() -> Node3D:
	var best: Node3D = null
	var best_d: float = 42.0
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var eye: Vector3 = global_position + Vector3(0, 1.48, 0)

	for node in get_tree().get_nodes_in_group("combatants"):
		if node == self or not (node is Node3D):
			continue
		var other_team: String = ""
		var other_dead: bool = false
		if node is BotAI:
			var b: BotAI = node as BotAI
			other_team = b.team
			other_dead = b.is_dead
		elif node is PlayerFPS:
			var p: PlayerFPS = node as PlayerFPS
			other_team = p.team
			other_dead = p.is_dead
		if other_dead or other_team == "" or other_team == team:
			continue

		var target_pos: Vector3 = (node as Node3D).global_position + Vector3(0, 1.38, 0)
		var d: float = eye.distance_to(target_pos)
		if d < best_d:
			var q := PhysicsRayQueryParameters3D.create(eye, target_pos, 1, [get_rid()])
			var hit: Dictionary = space.intersect_ray(q)
			if hit.is_empty():
				best_d = d
				best = node as Node3D
	return best

func _shoot_at(target: Node3D) -> void:
	if _mag <= 0:
		_start_reload()
		return
	_mag -= 1
	_fire_cd = randf_range(0.24, 0.42)
	_fire_anim_t = 0.28
	_play_anim("Fire", true)
	if _muzzle_flash:
		_muzzle_flash.visible = true
		get_tree().create_timer(0.045).timeout.connect(func():
			if is_instance_valid(_muzzle_flash):
				_muzzle_flash.visible = false
		)

	var origin: Vector3 = global_position + Vector3(0, 1.42, 0)
	var aim: Vector3 = target.global_position + Vector3(0, 1.32, 0)
	var dir: Vector3 = (aim - origin).normalized()
	dir = (dir + Vector3(randf_range(-0.045, 0.045), randf_range(-0.035, 0.035), randf_range(-0.045, 0.045))).normalized()

	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 70.0, 1 | 2 | 4, [get_rid()])
	var hit: Dictionary = space.intersect_ray(q)
	var end_pos: Vector3 = origin + dir * 55.0
	if not hit.is_empty():
		end_pos = hit["position"]
		var col: Object = hit["collider"]
		var is_hs: bool = randf() < 0.16
		var dmg: int = 42 if is_hs else 18
		if col is PlayerFPS:
			(col as PlayerFPS).take_damage(dmg, bot_name, team, is_hs)
		elif col is BotAI:
			var ob: BotAI = col as BotAI
			if ob.team != team and not ob.is_dead:
				ob.take_damage(dmg, bot_name, team, is_hs)
	var muzzle_origin: Vector3 = _muzzle_flash.global_position if is_instance_valid(_muzzle_flash) else to_global(_muzzle_pos)
	_spawn_tracer(muzzle_origin, end_pos)

func _start_reload() -> void:
	if _reloading:
		return
	_reloading = true
	_play_anim("Reload", true)
	get_tree().create_timer(1.7).timeout.connect(func():
		if is_instance_valid(self):
			_mag = 30
			_reloading = false
	)

func _spawn_tracer(a: Vector3, b: Vector3) -> void:
	var dist: float = a.distance_to(b)
	if dist < 0.3:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.015, 0.015, dist)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.72, 0.25, 0.8)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.material = mat
	mi.mesh = bm
	get_tree().current_scene.add_child(mi)
	mi.global_position = (a + b) * 0.5
	mi.look_at(b, Vector3.UP)
	get_tree().create_timer(0.06).timeout.connect(func():
		if is_instance_valid(mi): mi.queue_free()
	)

func take_damage(amount: int, killer_name: String, killer_team: String, is_headshot: bool) -> bool:
	if is_dead:
		return false
	hp -= amount
	if hp <= 0:
		is_dead = true
		velocity = Vector3.ZERO
		_reloading = false
		_fire_anim_t = 0.0
		_col_shape.set_deferred("disabled", true)
		if _muzzle_flash:
			_muzzle_flash.visible = false
		if _death_tween and _death_tween.is_valid():
			_death_tween.kill()
		if _anim and _anim.has_animation("Death"):
			_cur_anim = "Death"
			_anim.play("Death", 0.08)
			if _model_root:
				_death_tween = create_tween()
				_death_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
				_death_tween.tween_property(_model_root, "position:y", -0.72, 0.72)
		elif _model_root:
			_death_tween = create_tween()
			_death_tween.tween_property(_model_root, "rotation_degrees:x", -88.0, 0.28)
		bot_killed.emit(killer_name, killer_team, bot_name, team, is_headshot)
		return true
	return false

func respawn_at(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	_last_pos = pos
	_stuck_t = 0.0
	_unstuck_t = 0.0
	hp = 100
	_mag = 30
	_reloading = false
	_fire_anim_t = 0.0
	is_dead = false
	_col_shape.set_deferred("disabled", false)
	if _death_tween and _death_tween.is_valid():
		_death_tween.kill()
	if _muzzle_flash:
		_muzzle_flash.visible = false
	if _model_root:
		_model_root.rotation_degrees = Vector3(0, 180, 0)
		_model_root.position = Vector3.ZERO
	_cur_anim = ""
	_play_anim("Idle", true)
