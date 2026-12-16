extends CharacterBody3D
class_name PedestrianNPC

signal died(npc: PedestrianNPC, by_player: bool)

var hp := 80.0
var is_dead := false
var is_panicking := false
var walk_dir := Vector3(0, 0, 1)
var _patrol_timer := 0.0
var _walk_phase := 0.0
var _hit_flash := 0.0
var _death_t := 0.0
var _speed := 1.45

var body_pivot: Node3D
var bones: Dictionary = {}
var _threat_pos := Vector3.ZERO
var _rag_roll := 0.0
var _rag_pitch := -1.50
var _rag_arm_l := 0.0
var _rag_arm_r := 0.0
var _rag_knee_l := 0.5
var _rag_knee_r := 0.9
var _rag_head := 0.0

const GRAVITY := 18.0

func _ready() -> void:
	collision_layer = 4
	collision_mask = 1
	add_to_group("pedestrians")

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.72
	col.shape = cap
	col.position.y = 0.86
	add_child(col)

	_build_procedural_ped()
	_pick_new_dir()

func _make_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.78
	return m

func _build_procedural_ped() -> void:
	body_pivot = Node3D.new()
	add_child(body_pivot)

	var skin_cols := [Color(0.84, 0.66, 0.54), Color(0.68, 0.48, 0.36), Color(0.90, 0.74, 0.62), Color(0.46, 0.31, 0.22)]
	var top_cols := [Color(0.18, 0.34, 0.58), Color(0.62, 0.18, 0.20), Color(0.20, 0.45, 0.30), Color(0.82, 0.78, 0.72), Color(0.24, 0.24, 0.28)]
	var pant_cols := [Color(0.14, 0.18, 0.28), Color(0.12, 0.12, 0.14), Color(0.32, 0.28, 0.22)]
	var hair_cols := [Color(0.10, 0.08, 0.07), Color(0.28, 0.18, 0.10), Color(0.55, 0.42, 0.24)]

	var m_skin := _make_mat(skin_cols[randi() % skin_cols.size()])
	var m_top := _make_mat(top_cols[randi() % top_cols.size()])
	var m_pant := _make_mat(pant_cols[randi() % pant_cols.size()])
	var m_hair := _make_mat(hair_cols[randi() % hair_cols.size()])
	var m_shoe := _make_mat(Color(0.08, 0.08, 0.10))

	var pelvis := Node3D.new()
	pelvis.position = Vector3(0, 0.92, 0)
	body_pivot.add_child(pelvis)
	bones["pelvis"] = pelvis

	var torso := _add_box(pelvis, Vector3(0.34, 0.48, 0.20), Vector3(0, 0.26, 0), m_top)
	bones["torso"] = torso

	var head_p := Node3D.new()
	head_p.position = Vector3(0, 0.54, 0)
	pelvis.add_child(head_p)
	_add_box(head_p, Vector3(0.19, 0.22, 0.20), Vector3(0, 0.12, 0), m_skin)
	_add_box(head_p, Vector3(0.20, 0.09, 0.21), Vector3(0, 0.20, -0.01), m_hair)
	bones["head"] = head_p

	# Arms
	for side in [-1.0, 1.0]:
		var key := "l_arm" if side > 0 else "r_arm"
		var sh := Node3D.new()
		sh.position = Vector3(side * 0.22, 0.48, 0)
		pelvis.add_child(sh)
		_add_box(sh, Vector3(0.10, 0.28, 0.10), Vector3(0, -0.14, 0), m_top)
		var fore := Node3D.new()
		fore.position = Vector3(0, -0.28, 0)
		sh.add_child(fore)
		_add_box(fore, Vector3(0.085, 0.25, 0.085), Vector3(0, -0.125, 0), m_skin)
		bones[key] = sh
		bones[key + "_fore"] = fore

	# Legs
	for side in [-1.0, 1.0]:
		var key := "l_leg" if side > 0 else "r_leg"
		var hip := Node3D.new()
		hip.position = Vector3(side * 0.10, 0.0, 0)
		pelvis.add_child(hip)
		_add_box(hip, Vector3(0.13, 0.44, 0.13), Vector3(0, -0.22, 0), m_pant)
		var calf := Node3D.new()
		calf.position = Vector3(0, -0.44, 0)
		hip.add_child(calf)
		_add_box(calf, Vector3(0.11, 0.42, 0.11), Vector3(0, -0.21, 0), m_pant)
		_add_box(calf, Vector3(0.12, 0.08, 0.20), Vector3(0, -0.44, 0.03), m_shoe)
		bones[key] = hip
		bones[key + "_calf"] = calf

func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: StandardMaterial3D) -> Node3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	parent.add_child(mi)
	return mi

func _pick_new_dir() -> void:
	var ang := randf_range(0.0, TAU)
	walk_dir = Vector3(sin(ang), 0.0, cos(ang)).normalized()
	_patrol_timer = randf_range(3.0, 6.5)

func alert_panic(threat: Vector3) -> void:
	if is_dead:
		return
	is_panicking = true
	_threat_pos = threat
	_speed = 3.85

func take_damage(amount: float, _hit_pos: Vector3, from_player: bool = true) -> void:
	if is_dead:
		return
	hp -= amount
	_hit_flash = 0.20
	var away := global_position - _hit_pos
	away.y = 0.0
	if away.length() < 0.05:
		away = Vector3(0, 0, 1)
	away = away.normalized()
	if hp <= 0.0:
		is_dead = true
		velocity = away * randf_range(3.2, 5.2) + Vector3(0, 1.8, 0)
		_rag_roll = randf_range(-0.45, 0.45)
		_rag_pitch = -PI * 0.47 if randf() < 0.7 else PI * 0.47
		_rag_arm_l = randf_range(-2.3, -0.8)
		_rag_arm_r = randf_range(-2.4, -0.6)
		_rag_knee_l = randf_range(0.35, 1.15)
		_rag_knee_r = randf_range(0.45, 1.30)
		_rag_head = randf_range(-0.55, 0.55)
		for c in get_children():
			if c is CollisionShape3D:
				c.disabled = true
		emit_signal("died", self, from_player)
	else:
		alert_panic(_hit_pos)

func _physics_process(delta: float) -> void:
	if is_dead:
		_death_t = minf(1.0, _death_t + delta * 5.2)
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		else:
			velocity.y = 0.0
		velocity.x = move_toward(velocity.x, 0.0, 9.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 9.0 * delta)
		move_and_slide()
		body_pivot.rotation.x = lerpf(0.0, _rag_pitch, _death_t)
		body_pivot.rotation.z = lerpf(0.0, _rag_roll, _death_t)
		body_pivot.position.y = lerpf(0.0, 0.15, _death_t)
		if bones.has("l_leg"):
			var w := clampf(delta * 14.0, 0.0, 1.0)
			bones["l_leg"].rotation.x = lerpf(bones["l_leg"].rotation.x, -0.25, w)
			bones["r_leg"].rotation.x = lerpf(bones["r_leg"].rotation.x, 0.30, w)
			bones["l_leg_calf"].rotation.x = lerpf(bones["l_leg_calf"].rotation.x, _rag_knee_l, w)
			bones["r_leg_calf"].rotation.x = lerpf(bones["r_leg_calf"].rotation.x, _rag_knee_r, w)
			bones["l_arm"].rotation.x = lerpf(bones["l_arm"].rotation.x, _rag_arm_l, w)
			bones["r_arm"].rotation.x = lerpf(bones["r_arm"].rotation.x, _rag_arm_r, w)
			bones["l_arm"].rotation.z = lerpf(bones["l_arm"].rotation.z, 0.55, w)
			bones["r_arm"].rotation.z = lerpf(bones["r_arm"].rotation.z, -0.55, w)
			bones["head"].rotation.y = lerpf(bones["head"].rotation.y, _rag_head, w)
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	if is_panicking:
		var away := global_position - _threat_pos
		away.y = 0.0
		if away.length() > 0.2:
			walk_dir = away.normalized()
	else:
		_patrol_timer -= delta
		if _patrol_timer <= 0.0 or absf(global_position.x) > 22.0 or absf(global_position.z) > 22.0:
			if absf(global_position.x) > 22.0 or absf(global_position.z) > 22.0:
				walk_dir = (-Vector3(global_position.x, 0, global_position.z)).normalized()
				_patrol_timer = 3.0
			else:
				_pick_new_dir()

	velocity.x = walk_dir.x * _speed
	velocity.z = walk_dir.z * _speed
	move_and_slide()

	if is_on_wall() and not is_panicking:
		walk_dir = -walk_dir

	var targ_ang := atan2(walk_dir.x, walk_dir.z)
	body_pivot.rotation.y = lerp_angle(body_pivot.rotation.y, targ_ang, delta * 8.0)

	# Mixamo Standard Walk / Panic Run Animation
	var rate := (2.15 if is_panicking else 1.0) / AnimLibrary.WALK_DURATION
	_walk_phase = fmod(_walk_phase + delta * rate, 1.0)
	var w := clampf(delta * 16.0, 0.0, 1.0)
	var sw := sin(_walk_phase * TAU)

	if bones.has("l_leg"):
		for bn in ["l_leg", "l_leg_calf", "r_leg", "r_leg_calf", "head"]:
			var nd: Node3D = bones[bn]
			nd.quaternion = nd.quaternion.slerp(AnimLibrary.sample_quat(AnimLibrary.PED_WALK, bn, _walk_phase), w)
		if is_panicking:
			bones["l_arm"].quaternion = bones["l_arm"].quaternion.slerp(Quaternion.from_euler(Vector3(-2.2 + sw * 0.35, 0.0, 0.15)), w)
			bones["r_arm"].quaternion = bones["r_arm"].quaternion.slerp(Quaternion.from_euler(Vector3(-2.2 - sw * 0.35, 0.0, -0.15)), w)
			bones["l_arm_fore"].quaternion = bones["l_arm_fore"].quaternion.slerp(Quaternion.from_euler(Vector3(-0.45, 0.0, 0.0)), w)
			bones["r_arm_fore"].quaternion = bones["r_arm_fore"].quaternion.slerp(Quaternion.from_euler(Vector3(-0.45, 0.0, 0.0)), w)
		else:
			for bn in ["l_arm", "l_arm_fore", "r_arm", "r_arm_fore"]:
				var nd: Node3D = bones[bn]
				nd.quaternion = nd.quaternion.slerp(AnimLibrary.sample_quat(AnimLibrary.PED_WALK, bn, _walk_phase), w)
		if _hit_flash > 0.0:
			_hit_flash -= delta
			bones["pelvis"].quaternion = bones["pelvis"].quaternion.slerp(Quaternion.from_euler(Vector3(-0.28, 0.0, 0.0)), w)
		else:
			bones["pelvis"].quaternion = bones["pelvis"].quaternion.slerp(AnimLibrary.sample_quat(AnimLibrary.PED_WALK, "pelvis", _walk_phase), w)
