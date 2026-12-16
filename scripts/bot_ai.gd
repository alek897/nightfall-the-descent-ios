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
var _strafe_dir: float = 1.0
var _strafe_t: float = 0.0
var _mag: int = 30
var _reloading: bool = false
var _cur_anim: String = ""

var _model_root: Node3D
var _anim: AnimationPlayer
var _col_shape: CollisionShape3D
var _muzzle_pos: Vector3 = Vector3(0, 1.38, -0.55)

const BOT_SPEED: float = 4.2
const GRAVITY: float = 16.0

func _ready() -> void:
	collision_layer = 4
	collision_mask = 1 | 2 | 4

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
		add_child(_model_root)
		_anim = _find_anim(_model_root)
		_play_anim("Idle")

func _find_anim(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var found := _find_anim(c)
		if found:
			return found
	return null

func _play_anim(anim_name: String) -> void:
	if _anim == null or _cur_anim == anim_name:
		return
	if _anim.has_animation(anim_name):
		_cur_anim = anim_name
		_anim.play(anim_name, 0.14)

func _physics_process(delta: float) -> void:
	if is_dead:
		return
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	if _fire_cd > 0.0:
		_fire_cd -= delta
	_strafe_t -= delta
	if _strafe_t <= 0.0:
		_strafe_dir = -1.0 if randf() < 0.5 else 1.0
		_strafe_t = randf_range(0.8, 1.8)

	var target: Node3D = _find_nearest_enemy()
	if target != null:
		var to_t: Vector3 = target.global_position - global_position
		to_t.y = 0.0
		var dist: float = to_t.length()
		if dist > 0.2:
			var target_yaw: float = atan2(-to_t.x, -to_t.z)
			rotation.y = lerp_angle(rotation.y, target_yaw, delta * 9.0)

		if dist > 10.0:
			var dir: Vector3 = to_t.normalized()
			velocity.x = dir.x * BOT_SPEED
			velocity.z = dir.z * BOT_SPEED
			_play_anim("Walk")
		else:
			var side: Vector3 = transform.basis.x * _strafe_dir * (BOT_SPEED * 0.55)
			velocity.x = side.x
			velocity.z = side.z
			if not _reloading:
				_play_anim("Walk" if side.length() > 0.5 else "Idle")

		if _fire_cd <= 0.0 and not _reloading:
			_shoot_at(target)
	else:
		# Patrol waypoints
		if waypoints.size() > 0:
			var wp: Vector3 = waypoints[_wp_idx % waypoints.size()]
			var to_wp: Vector3 = wp - global_position
			to_wp.y = 0.0
			if to_wp.length() < 1.6:
				_wp_idx = (_wp_idx + 1) % waypoints.size()
			else:
				var dir: Vector3 = to_wp.normalized()
				rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), delta * 6.0)
				velocity.x = dir.x * BOT_SPEED
				velocity.z = dir.z * BOT_SPEED
				_play_anim("Walk")
		else:
			velocity.x = 0.0
			velocity.z = 0.0
			_play_anim("Idle")

	move_and_slide()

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
	_play_anim("Fire")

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
	_spawn_tracer(to_global(_muzzle_pos), end_pos)

func _start_reload() -> void:
	if _reloading:
		return
	_reloading = true
	_play_anim("Reload")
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
		_col_shape.set_deferred("disabled", true)
		if _model_root:
			var tw := create_tween()
			tw.tween_property(_model_root, "rotation_degrees:x", -88.0, 0.28)
		bot_killed.emit(killer_name, killer_team, bot_name, team, is_headshot)
		return true
	return false

func respawn_at(pos: Vector3) -> void:
	global_position = pos
	hp = 100
	_mag = 30
	_reloading = false
	is_dead = false
	_col_shape.set_deferred("disabled", false)
	if _model_root:
		_model_root.rotation_degrees = Vector3.ZERO
	_play_anim("Idle")
