extends CharacterBody3D
class_name NPCCharacter

enum Mood { NEUTRAL, FRIENDLY, ANNOYED, SCARED, KO }

var npc_name: String = "Житель"
var npc_role: String = "Прохожий"
var model_path: String = "res://assets/models/npc_casual.glb"
var tint_color: Color = Color(1, 1, 1, 1)
var use_tint: bool = false

var hp: float = 100.0
var max_hp: float = 100.0
var mood: int = Mood.NEUTRAL
var home_pos: Vector3 = Vector3.ZERO
var patrol_points: Array[Vector3] = []
var _patrol_idx: int = 0
var _wait_timer: float = 1.5
var _recoil_vel: Vector3 = Vector3.ZERO
var _knockdown_t: float = 0.0
var _talk_lock_t: float = 0.0
var _anim_t: float = 0.0
var _reward_given: bool = false
var _last_line: String = ""

var lines_greet: Array[String] = []
var lines_ask: Array[String] = []
var lines_insult: Array[String] = []
var lines_scare: Array[String] = []

var _model_root: Node3D = null
var _body_col: CollisionShape3D = null
var _base_model_y: float = 0.0
var _target_player: Node3D = null
var _gravity: float = 18.0

func setup(cfg: Dictionary) -> void:
	npc_name = String(cfg.get("name", "Житель"))
	npc_role = String(cfg.get("role", "Прохожий"))
	model_path = String(cfg.get("model", "res://assets/models/npc_casual.glb"))
	if cfg.has("tint"):
		tint_color = cfg["tint"]
		use_tint = true
	home_pos = cfg.get("pos", Vector3.ZERO)
	global_position = home_pos
	if cfg.has("patrol"):
		patrol_points.clear()
		for p in cfg["patrol"]:
			patrol_points.append(p)
	if cfg.has("greet"):
		lines_greet.assign(cfg["greet"])
	if cfg.has("ask"):
		lines_ask.assign(cfg["ask"])
	if cfg.has("insult"):
		lines_insult.assign(cfg["insult"])
	if cfg.has("scare"):
		lines_scare.assign(cfg["scare"])
	name = "NPC_" + npc_name

func _ready() -> void:
	add_to_group("npcs")
	add_to_group("damageable")
	collision_layer = 1
	collision_mask = 1

	_body_col = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.72
	_body_col.shape = cap
	_body_col.position = Vector3(0.0, 0.86, 0.0)
	add_child(_body_col)

	_load_model()

func _load_model() -> void:
	_model_root = Node3D.new()
	add_child(_model_root)

	var scene: PackedScene = null
	if ResourceLoader.exists(model_path):
		scene = load(model_path) as PackedScene
	if scene == null and ResourceLoader.exists("res://assets/models/jason_duval.glb"):
		scene = load("res://assets/models/jason_duval.glb") as PackedScene

	if scene != null:
		var inst := scene.instantiate()
		_model_root.add_child(inst)
		# Measure visual bounds so feet sit squarely on Y = 0.0 at ~1.72m tall
		var aabb := _compute_aabb(inst, Transform3D.IDENTITY)
		if aabb.size.y > 0.01:
			var sc: float = 1.72 / aabb.size.y
			inst.scale = Vector3(sc, sc, sc)
			inst.position.y = -aabb.position.y * sc
		if use_tint:
			_apply_tint(inst, tint_color)
	else:
		# Clean minimal fallback capsule mesh if GLB missing
		var mi := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = 0.26
		cm.height = 1.70
		mi.mesh = cm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = tint_color if use_tint else Color(0.35, 0.52, 0.72)
		mi.material_override = mat
		mi.position = Vector3(0.0, 0.85, 0.0)
		_model_root.add_child(mi)

	_base_model_y = _model_root.position.y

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

func _apply_tint(node: Node, col: Color) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var orig := mi.get_active_material(s)
				if orig is StandardMaterial3D:
					var dup := orig.duplicate() as StandardMaterial3D
					dup.albedo_color = dup.albedo_color * col
					mi.set_surface_override_material(s, dup)
	for ch in node.get_children():
		_apply_tint(ch, col)

func set_player_ref(p: Node3D) -> void:
	_target_player = p

func get_mood_label() -> String:
	match mood:
		Mood.FRIENDLY:
			return "ДРУЖЕЛЮБЕН"
		Mood.ANNOYED:
			return "ЗЛИТСЯ"
		Mood.SCARED:
			return "НАПУГАН"
		Mood.KO:
			return "БЕЗ СОЗНАНИЯ"
		_:
			return "СПОКОЕН"

func get_mood_color() -> Color:
	match mood:
		Mood.FRIENDLY:
			return Color(0.35, 0.92, 0.52)
		Mood.ANNOYED:
			return Color(1.0, 0.58, 0.22)
		Mood.SCARED:
			return Color(1.0, 0.85, 0.25)
		Mood.KO:
			return Color(0.95, 0.28, 0.28)
		_:
			return Color(0.86, 0.92, 1.0)

func face_point(pt: Vector3) -> void:
	var d := pt - global_position
	d.y = 0.0
	if d.length() > 0.05:
		rotation.y = atan2(d.x, d.z)

func interact_greet() -> String:
	if mood == Mood.KO:
		return "..."
	_talk_lock_t = 4.5
	if _target_player != null:
		face_point(_target_player.global_position)
	mood = Mood.FRIENDLY
	_last_line = _pick(lines_greet, "Привет! Что нового в городе?")
	return _last_line

func interact_ask() -> String:
	if mood == Mood.KO:
		return "..."
	_talk_lock_t = 5.0
	if _target_player != null:
		face_point(_target_player.global_position)
	_last_line = _pick(lines_ask, "Тут тихо, но вечером лучше не ходить за ворота.")
	return _last_line

func interact_insult() -> String:
	if mood == Mood.KO:
		return "..."
	_talk_lock_t = 5.0
	if _target_player != null:
		face_point(_target_player.global_position)
	mood = Mood.ANNOYED
	_last_line = _pick(lines_insult, "Эй, полегче! Ищи проблемы в другом месте!")
	return _last_line

func interact_scare(from_pos: Vector3) -> String:
	if mood == Mood.KO:
		return "..."
	_talk_lock_t = 5.0
	mood = Mood.SCARED
	var push := global_position - from_pos
	push.y = 0.0
	if push.length() < 0.05:
		push = Vector3(0.0, 0.0, 1.0)
	_recoil_vel = push.normalized() * 3.8
	_last_line = _pick(lines_scare, "Эй! Не подходи! Всё, я ухожу!")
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
	_recoil_vel = d.normalized() * 3.6
	_talk_lock_t = 4.0
	if hp <= 0.0:
		mood = Mood.KO
		_knockdown_t = 0.01
		_last_line = "Аргх..."
		if not _reward_given:
			_reward_given = true
			GameSettings.add_money(75)
	else:
		mood = Mood.ANNOYED
		_last_line = "Эй! За что?!"

func reset_npc() -> void:
	hp = max_hp
	mood = Mood.NEUTRAL
	_reward_given = false
	_knockdown_t = 0.0
	_talk_lock_t = 0.0
	_recoil_vel = Vector3.ZERO
	_last_line = ""
	_patrol_idx = 0
	global_position = home_pos
	velocity = Vector3.ZERO
	if _model_root != null:
		_model_root.rotation = Vector3.ZERO
		_model_root.position.y = _base_model_y
	if _body_col != null:
		_body_col.disabled = false

func _pick(arr: Array[String], fallback: String) -> String:
	if arr.is_empty():
		return fallback
	return arr[randi() % arr.size()]

func _physics_process(delta: float) -> void:
	_anim_t += delta
	if _talk_lock_t > 0.0:
		_talk_lock_t = maxf(0.0, _talk_lock_t - delta)

	# Gravity & floor safety
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = 0.0

	if mood == Mood.KO:
		_recoil_vel = _recoil_vel.move_toward(Vector3.ZERO, 9.0 * delta)
		velocity.x = _recoil_vel.x
		velocity.z = _recoil_vel.z
		move_and_slide()
		if _body_col != null and _knockdown_t > 0.45:
			_body_col.disabled = true
		_knockdown_t += delta
		if _model_root != null:
			_model_root.rotation.x = lerpf(_model_root.rotation.x, -1.48, minf(1.0, delta * 7.0))
			_model_root.position.y = lerpf(_model_root.position.y, 0.14, minf(1.0, delta * 7.0))
		_enforce_bounds()
		return

	# Recoil or idle / patrol movement
	if _recoil_vel.length() > 0.15:
		velocity.x = _recoil_vel.x
		velocity.z = _recoil_vel.z
		_recoil_vel = _recoil_vel.move_toward(Vector3.ZERO, 10.0 * delta)
	elif _talk_lock_t > 0.0:
		velocity.x = move_toward(velocity.x, 0.0, 8.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 8.0 * delta)
		if _target_player != null:
			var d_p := _target_player.global_position - global_position
			d_p.y = 0.0
			if d_p.length() < 5.0 and d_p.length() > 0.2:
				var want_y := atan2(d_p.x, d_p.z)
				rotation.y = lerp_angle(rotation.y, want_y, minf(1.0, delta * 5.0))
	elif mood == Mood.SCARED and _target_player != null:
		var away := global_position - _target_player.global_position
		away.y = 0.0
		if away.length() < 6.0 and away.length() > 0.05:
			var dir := away.normalized()
			velocity.x = dir.x * 2.2
			velocity.z = dir.z * 2.2
			rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), minf(1.0, delta * 6.0))
		else:
			velocity.x = move_toward(velocity.x, 0.0, 6.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 6.0 * delta)
	elif not patrol_points.is_empty():
		var tgt: Vector3 = patrol_points[_patrol_idx]
		var to_t := tgt - global_position
		to_t.y = 0.0
		if to_t.length() < 0.35:
			velocity.x = 0.0
			velocity.z = 0.0
			_wait_timer -= delta
			if _wait_timer <= 0.0:
				_wait_timer = randf_range(1.8, 3.8)
				_patrol_idx = (_patrol_idx + 1) % patrol_points.size()
		else:
			var dir := to_t.normalized()
			var spd: float = 1.15
			velocity.x = dir.x * spd
			velocity.z = dir.z * spd
			rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), minf(1.0, delta * 5.0))
	else:
		velocity.x = move_toward(velocity.x, 0.0, 8.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 8.0 * delta)

	move_and_slide()
	_enforce_bounds()

	# Subtle idle breathing / walking bob so static NPC meshes feel alive
	if _model_root != null:
		var spd_h: float = Vector2(velocity.x, velocity.z).length()
		if spd_h > 0.15:
			_model_root.position.y = _base_model_y + absf(sin(_anim_t * 7.5)) * 0.04
			_model_root.rotation.z = sin(_anim_t * 7.5) * 0.025
		else:
			_model_root.position.y = _base_model_y + sin(_anim_t * 2.2) * 0.012
			_model_root.rotation.z = lerpf(_model_root.rotation.z, 0.0, minf(1.0, delta * 6.0))

func _enforce_bounds() -> void:
	if global_position.y < -0.5:
		global_position.y = 0.08
		velocity.y = 0.0
	global_position.x = clampf(global_position.x, -16.0, 14.2)
	global_position.z = clampf(global_position.z, -8.8, 11.2)
