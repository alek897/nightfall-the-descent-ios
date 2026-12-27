extends CharacterBody3D
## Охранник тюрьмы (Russian Enforcer). Анимации Mixamo переносятся на модель в реальном времени.
const Ragdoll = preload("res://scripts/Ragdoll.gd")
const DIR := "res://assets/guard/"
var hp := 100.0
var state := 0 # 4 = мёртв
var is_looted := false
var is_aggro := false
var rifle := true
var tower := false
var covers: Array = []
var slot := 0
var player: Player
var _skel: Skeleton3D
var _src: Skeleton3D
var _anim: AnimationPlayer
var _map := []
var _gun := Node3D.new()
var _model: Node3D
var _rag: Ragdoll
var _cd := 1.5
var _peek := 0.0
var _cuff := 0.0

func _ready() -> void:
	add_to_group("police")
	if rifle:
		add_to_group("guard_ak")
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	_model = (load(DIR + "russian_enforcer.glb") as PackedScene).instantiate()
	add_child(_model)
	_skel = _model.find_children("*", "Skeleton3D", true, false)[0]
	var source: Node3D = (load(DIR + "r_idle.fbx") as PackedScene).instantiate()
	source.visible = false
	add_child(source)
	for mi in source.find_children("*", "MeshInstance3D", true, false):
		mi.free() # манекен из анимации не нужен в памяти
	_src = source.find_children("*", "Skeleton3D", true, false)[0]
	_anim = source.find_children("*", "AnimationPlayer", true, false)[0]
	var lib := AnimationLibrary.new()
	for n in ["r_idle", "r_run", "r_crouch", "r_fire", "p_idle", "p_run", "p_crouch"]:
		var s: Node = (load(DIR + n + ".fbx") as PackedScene).instantiate()
		var p: AnimationPlayer = s.find_children("*", "AnimationPlayer", true, false)[0]
		var a: Animation = p.get_animation("mixamo_com").duplicate()
		a.loop_mode = Animation.LOOP_LINEAR
		lib.add_animation(n, a)
		s.free()
	_anim.add_animation_library("g", lib)
	for i in _skel.get_bone_count():
		var bn := _skel.get_bone_name(i)
		var j := _src.find_bone(bn.substr(0, bn.rfind("_")))
		if j >= 0:
			_map.append([i, j, _fix(i, j)])
	add_child(_gun)
	var w: Node3D = (load("res://assets/models/" + ("ak74.glb" if rifle else "makarov_pm.glb")) as PackedScene).instantiate()
	var b := Basis(Vector3.UP, -PI * 0.5 if rifle else PI * 0.5).scaled(Vector3.ONE * (0.92 if rifle else 0.068))
	w.transform = Transform3D(b, Vector3(0, -0.12, 0.12) if rifle else -(b * Vector3(0.45, -0.6, 0.0)))
	_gun.add_child(w)

# поправка между A-позой модели и T-позой анимаций
func _fix(i: int, j: int) -> Quaternion:
	var c := _skel.get_bone_children(i)
	var bn := _skel.get_bone_name(i)
	if c.is_empty() or not ("Arm" in bn or "Shoulder" in bn):
		return Quaternion.IDENTITY
	var k := _src.find_bone(_skel.get_bone_name(c[0]).substr(0, _skel.get_bone_name(c[0]).rfind("_")))
	var a := (_skel.get_bone_global_rest(c[0]).origin - _skel.get_bone_global_rest(i).origin).normalized()
	var d := (_src.get_bone_global_rest(k).origin - _src.get_bone_global_rest(j).origin)
	d = (_src.global_basis * d).normalized()
	return Quaternion(a, d)

func _retarget() -> void:
	var sb := _src.global_basis.orthonormalized()
	var mb := _model.global_basis.orthonormalized()
	var to_local := (global_basis.orthonormalized().inverse())
	for m in _map:
		var i: int = m[0]
		var j: int = m[1]
		var delta: Basis = to_local * sb * _src.get_bone_global_pose(j).basis.orthonormalized() * (sb * _src.get_bone_global_rest(j).basis.orthonormalized()).inverse() * global_basis.orthonormalized()
		var want: Basis = delta * Basis(m[2]) * _skel.get_bone_global_rest(i).basis.orthonormalized()
		var par := _skel.get_bone_parent(i)
		var pb := _skel.get_bone_global_pose(par).basis.orthonormalized()
		_skel.set_bone_pose_rotation(i, (pb.inverse() * want).get_rotation_quaternion())
		if _src.get_bone_name(j) == "mixamorig_Hips":
			var y := (_src.global_transform * _src.get_bone_global_pose(j).origin).y - global_position.y
			var r := _skel.get_bone_rest(i).origin
			var rest_y := _skel.get_bone_global_rest(i).origin.y
			var src_y := (_src.global_transform * _src.get_bone_global_rest(j).origin).y - global_position.y
			_skel.set_bone_pose_position(i, r + Vector3(0, (y / src_y - 1.0) * rest_y, 0))

func _hand(n: String) -> Vector3:
	for i in _skel.get_bone_count():
		if _skel.get_bone_name(i).begins_with("mixamorig_" + n + "Hand_"):
			return _skel.to_global(_skel.get_bone_global_pose(i).origin)
	return global_position

func _sees() -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.5, player.global_position + Vector3.UP * 1.2, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _physics_process(delta: float) -> void:
	if player == null:
		return
	if state == 4:
		if _rag != null and not _rag.sleeping:
			_rag.step(delta)
			_rag.apply()
		if global_position.distance_to(player.global_position) > 15.0:
			queue_free()
		return
	var to := player.global_position - global_position
	to.y = 0.0
	var alarm: bool = player.wanted_stars > 0 and not player.is_dead
	is_aggro = alarm
	var move := Vector3.ZERO
	var pose := "idle"
	if alarm:
		_peek = fmod(_peek + delta, 4.0)
		if not tower and not covers.is_empty():
			var c: Vector3 = covers[slot % covers.size()]
			var spot := c - (player.global_position - c).normalized() * 1.4
			var d := spot - global_position
			d.y = 0.0
			if d.length() > 0.6:
				move = d.normalized() * 3.6
				pose = "run"
			elif _peek < 2.0:
				pose = "crouch"
		_cd -= delta
		if pose != "run" and pose != "crouch" and _cd <= 0.0 and _sees():
			_cd = randf_range(0.5, 1.1) if rifle else randf_range(0.9, 1.6)
			if rifle:
				AudioManager.play_ak74_shot()
			else:
				AudioManager.play_pm_shot()
			if randf() < clampf(1.0 - to.length() / 40.0, 0.2, 0.7):
				player.take_damage(7.0 if rifle else 5.0)
		# задержание: безоружного берут вплотную
		_cuff = _cuff + delta if to.length() < 1.8 and player.equipped_weapon == "fist" else 0.0
		if _cuff > 2.5:
			player.wanted_stars = 0
	var face := move if move != Vector3.ZERO else to
	rotation.y = lerp_angle(rotation.y, atan2(face.x, face.z), 1.0 - exp(-10.0 * delta))
	if not tower:
		velocity = Vector3(move.x, velocity.y - 9.8 * delta, move.z)
		for n in get_tree().get_nodes_in_group("police"):
			var away: Vector3 = global_position - n.global_position
			away.y = 0.0
			if n != self and away.length() > 0.01 and away.length() < 1.3 and float(n.get("hp")) > 0.0:
				velocity += away.normalized() * (1.3 - away.length()) * 3.0
		move_and_slide()
	var clip := ("g/r_" if rifle else "g/p_") + pose
	if rifle and alarm and pose == "idle":
		clip = "g/r_fire"
	if _anim.current_animation != clip:
		_anim.play(clip, 0.2)
	_retarget()
	var rh := _hand("Right")
	var aim := (player.global_position + Vector3.UP * 1.1 - rh) if alarm else global_basis.z + Vector3.DOWN * 0.4
	if rifle and not alarm:
		aim = _hand("Left") - rh
	if aim.length() > 0.05:
		_gun.global_transform = Transform3D(Basis.looking_at(-aim.normalized(), Vector3.UP), rh)

func take_damage(amount: float, from_head: bool = false) -> void:
	if state == 4:
		return
	player.wanted_stars = maxi(player.wanted_stars, 3)
	hp = maxf(0.0, hp - amount * (2.0 if from_head else 1.0))
	if hp > 0.0:
		return
	state = 4
	_anim.stop()
	collision_layer = 4
	collision_mask = 1
	(get_child(0) as CollisionShape3D).position.y = -0.55 if not tower else 0.9
	var push := global_position - player.global_position
	_rag = Ragdoll.new()
	if not _rag.setup(_skel, get_world_3d(), global_position.y, push.normalized() * 2.0, from_head):
		_rag = null
		rotation.x = -PI * 0.5
	_gun.visible = false

func knockback(v: Vector3) -> void:
	if _rag != null:
		_rag.hit(v)

func reset_peaceful() -> void:
	_cuff = 0.0

func loot_body(_p: Player) -> String:
	return ""
