extends CharacterBody3D
class_name PoliceOfficer

signal died(cop: PoliceOfficer, by_player: bool)

var is_female := false
var hp := 110.0
var is_dead := false
var target_player: JasonController = null
var has_los := false

var model_root: Node3D = null
var skel: Skeleton3D = null
var bone_idx: Dictionary = {}
var rest_rot: Dictionary = {}

var muzzle_light: OmniLight3D = null
var muzzle_mesh: MeshInstance3D = null
var sfx_shot: AudioStreamPlayer3D = null

var _walk_phase := 0.0
var _fire_cd := 0.9
var _muzzle_timer := 0.0
var _death_t := 0.0
var _stagger_t := 0.0
var _strafe_dir := 1.0
var _strafe_timer := 2.0

const CHASE_SPEED := 4.35
const GRAVITY := 18.0

func _ready() -> void:
	collision_layer = 8
	collision_mask = 1
	add_to_group("police_cops")

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.30
	cap.height = 1.80
	col.shape = cap
	col.position.y = 0.90
	add_child(col)

	sfx_shot = AudioStreamPlayer3D.new()
	sfx_shot.stream = load("res://assets/audio/cop_shot.wav")
	sfx_shot.volume_db = -2.0
	sfx_shot.max_distance = 38.0
	add_child(sfx_shot)

	_load_cop_model()

func _load_cop_model() -> void:
	var path := "res://assets/models/police_female.glb" if is_female else "res://assets/models/police_male.glb"
	var scene: PackedScene = load(path)
	if scene == null:
		return
	model_root = scene.instantiate()
	add_child(model_root)

	skel = model_root.find_child("Skeleton3D", true, false)
	if skel:
		_bind_meshes(model_root, skel)
		var bnames := [
			"Pelvis", "Spine", "Chest", "Head",
			"L_UpperArm", "L_Forearm", "R_UpperArm", "R_Forearm",
			"L_Thigh", "L_Calf", "L_Foot", "R_Thigh", "R_Calf", "R_Foot"
		]
		for bn in bnames:
			var idx := skel.find_bone(bn)
			bone_idx[bn] = idx
			if idx != -1:
				rest_rot[bn] = skel.get_bone_rest(idx).basis.get_rotation_quaternion()
		_attach_pistol()

func _bind_meshes(root: Node, sk: Skeleton3D) -> void:
	for c in root.get_children():
		if c is MeshInstance3D:
			c.skeleton = c.get_path_to(sk)
		_bind_meshes(c, sk)

func _attach_pistol() -> void:
	if skel == null:
		return
	var att := BoneAttachment3D.new()
	att.bone_name = "R_Forearm"
	skel.add_child(att)

	var gun := Node3D.new()
	gun.position = Vector3(-0.02, -0.25, 0.08)
	att.add_child(gun)

	var slide := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.04, 0.05, 0.20)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.10, 0.11, 0.13)
	gm.metallic = 0.7
	bm.material = gm
	slide.mesh = bm
	slide.position = Vector3(0, 0.03, 0.08)
	gun.add_child(slide)

	var grip := MeshInstance3D.new()
	var gm_b := BoxMesh.new()
	gm_b.size = Vector3(0.035, 0.10, 0.045)
	gm_b.material = gm
	grip.mesh = gm_b
	grip.position = Vector3(0, -0.03, 0.0)
	gun.add_child(grip)

	muzzle_light = OmniLight3D.new()
	muzzle_light.position = Vector3(0, 0.04, 0.22)
	muzzle_light.light_color = Color(1.0, 0.75, 0.28)
	muzzle_light.light_energy = 3.5
	muzzle_light.omni_range = 4.0
	muzzle_light.visible = false
	gun.add_child(muzzle_light)

	muzzle_mesh = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.06
	sm.height = 0.12
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.albedo_color = Color(1.0, 0.88, 0.42)
	sm.material = mm
	muzzle_mesh.mesh = sm
	muzzle_mesh.position = Vector3(0, 0.04, 0.22)
	muzzle_mesh.visible = false
	gun.add_child(muzzle_mesh)

func take_damage(amount: float, _hit_pos: Vector3, from_player: bool = true) -> void:
	if is_dead:
		return
	hp -= amount
	_stagger_t = 0.22
	if hp <= 0.0:
		is_dead = true
		has_los = false
		velocity = Vector3.ZERO
		for c in get_children():
			if c is CollisionShape3D:
				c.disabled = true
		emit_signal("died", self, from_player)

func _check_los() -> bool:
	if target_player == null or is_dead:
		return false
	var dist := global_position.distance_to(target_player.global_position)
	if dist > 26.0:
		return false
	var space := get_world_3d().direct_space_state
	var p0 := global_position + Vector3(0, 1.50, 0)
	var p1 := target_player.global_position + Vector3(0, 1.30, 0)
	var q := PhysicsRayQueryParameters3D.create(p0, p1)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return true
	return hit.get("collider") == target_player

func _fire_at_player() -> void:
	if target_player == null or target_player.hp <= 0.0:
		return
	_fire_cd = randf_range(0.65, 1.05)
	_muzzle_timer = 0.06
	if muzzle_light: muzzle_light.visible = true
	if muzzle_mesh: muzzle_mesh.visible = true
	if sfx_shot:
		sfx_shot.pitch_scale = randf_range(0.92, 1.08)
		sfx_shot.play()

	var start := global_position + Vector3(0, 1.38, 0)
	var target := target_player.global_position + Vector3(0, 1.15, 0)
	var spread := Vector3(randf_range(-0.35, 0.35), randf_range(-0.22, 0.22), randf_range(-0.35, 0.35))
	_spawn_tracer(start, target + spread)

	# GTA 5 accuracy: harder to hit if Jason is sprinting or crouching
	var hit_chance := 0.56
	if target_player.is_sprinting:
		hit_chance = 0.32
	elif target_player.is_crouching:
		hit_chance = 0.44
	if randf() < hit_chance:
		target_player.take_damage(8.5)

func _spawn_tracer(p0: Vector3, p1: Vector3) -> void:
	var dir := p1 - p0
	var dist := dir.length()
	if dist < 0.2:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.025, 0.025, dist)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.84, 0.32, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.material = mat
	mi.mesh = bm
	get_tree().current_scene.add_child(mi)
	mi.global_position = (p0 + p1) * 0.5
	mi.look_at(p1, Vector3.UP)
	var tw := mi.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.09)
	tw.tween_callback(func():
		if is_instance_valid(mi): mi.queue_free()
	)

func _set_bone(bn: String, euler: Vector3, w: float) -> void:
	var idx: int = bone_idx.get(bn, -1)
	if idx == -1 or skel == null:
		return
	var rq: Quaternion = rest_rot.get(bn, Quaternion.IDENTITY)
	var tq := rq * Quaternion.from_euler(euler)
	skel.set_bone_pose_rotation(idx, skel.get_bone_pose_rotation(idx).slerp(tq, w))

func _physics_process(delta: float) -> void:
	if _muzzle_timer > 0.0:
		_muzzle_timer -= delta
		if _muzzle_timer <= 0.0:
			if muzzle_light: muzzle_light.visible = false
			if muzzle_mesh: muzzle_mesh.visible = false

	if is_dead:
		_death_t = minf(1.0, _death_t + delta * 4.0)
		if model_root:
			model_root.rotation.x = lerpf(0.0, -PI * 0.48, _death_t)
			model_root.position.y = lerpf(0.0, 0.14, _death_t)
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	if _stagger_t > 0.0:
		_stagger_t -= delta

	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_timer = randf_range(1.6, 3.0)
		_strafe_dir = -_strafe_dir

	has_los = _check_los()
	var moving := false
	var aim_mode := false

	if target_player and target_player.hp > 0.0:
		var to_p := target_player.global_position - global_position
		to_p.y = 0.0
		var dist := to_p.length()
		var dir := to_p.normalized() if dist > 0.05 else Vector3.FORWARD

		# Police model faces +Z
		var target_ang := atan2(dir.x, dir.z)
		rotation.y = lerp_angle(rotation.y, target_ang, delta * 9.0)

		if dist > 8.0 or not has_los:
			velocity.x = dir.x * CHASE_SPEED
			velocity.z = dir.z * CHASE_SPEED
			moving = true
			aim_mode = has_los and dist < 14.0
		elif dist < 5.0:
			var side := Vector3(-dir.z, 0, dir.x) * _strafe_dir
			velocity.x = side.x * 1.8
			velocity.z = side.z * 1.8
			moving = true
			aim_mode = true
		else:
			var adv := dir * 1.45 + Vector3(-dir.z, 0, dir.x) * (_strafe_dir * 0.9)
			velocity.x = adv.x
			velocity.z = adv.z
			moving = true
			aim_mode = true

		if has_los and dist <= 22.0:
			_fire_cd -= delta
			if _fire_cd <= 0.0:
				_fire_at_player()
	else:
		velocity.x = 0.0
		velocity.z = 0.0

	move_and_slide()
	_animate_cop(delta, moving, aim_mode)

func _animate_cop(delta: float, moving: bool, aim_mode: bool) -> void:
	if skel == null:
		return
	var w := clampf(delta * 12.0, 0.0, 1.0)
	if moving:
		_walk_phase += delta * (9.0 if not aim_mode else 6.0)
	else:
		_walk_phase = lerp(_walk_phase, round(_walk_phase / PI) * PI, delta * 8.0)

	var sw := sin(_walk_phase) if moving else 0.0
	var leg_amp := 0.48 if not aim_mode else 0.25

	# Model faces +Z: hip forward swing is -X rotation
	_set_bone("L_Thigh", Vector3(-sw * leg_amp, 0, 0), w)
	_set_bone("R_Thigh", Vector3(sw * leg_amp, 0, 0), w)
	_set_bone("L_Calf", Vector3(maxf(0.0, sw) * 0.65, 0, 0), w)
	_set_bone("R_Calf", Vector3(maxf(0.0, -sw) * 0.65, 0, 0), w)

	_set_bone("Spine", Vector3(-0.22 if _stagger_t > 0.0 else (0.06 if moving else 0.0), 0, 0), w)

	if aim_mode or has_los:
		# Two-handed GTA 5 police pistol aim toward +Z
		_set_bone("R_UpperArm", Vector3(-1.32, 0.12, 0.08), w)
		_set_bone("R_Forearm", Vector3(-0.22, 0.0, 0.0), w)
		_set_bone("L_UpperArm", Vector3(-1.24, -0.25, -0.15), w)
		_set_bone("L_Forearm", Vector3(-0.35, 0.0, 0.0), w)
	else:
		_set_bone("R_UpperArm", Vector3(sw * 0.42, 0, 0.10), w)
		_set_bone("L_UpperArm", Vector3(-sw * 0.42, 0, -0.10), w)
		_set_bone("R_Forearm", Vector3(-0.35, 0, 0), w)
		_set_bone("L_Forearm", Vector3(-0.35, 0, 0), w)
