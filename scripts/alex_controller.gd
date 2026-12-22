extends CharacterBody3D
class_name AlexController

## GTA 6-inspired on-foot character controller for New York Crimes (iPhone, Godot 4.3).
## - Uses Alex model (alex_nyc.glb, scale 2.05 -> ~2.0m heroic visibility on iPhone)
## - Uses Glock model (glock_nyc.glb) attached to R_Hand
## - Builds AnimationTree (AnimationNodeStateMachine) with smooth blend transitions
##   and blends built-in clips (box_01/box_02) + procedural bone motion so Alex never T-poses
## - Full on-foot actions: walk, run, sprint, jump, crouch, cover, punch, aim, fire, reload, scope, interact
## - Soft aim assist targeting nodes in group "targets"

signal state_changed(mode: String) # "normal", "aim", "cover"
signal stats_changed(hp: float, stamina: float, ammo: int, max_ammo: int, weapon_id: int)
signal hit_confirmed(is_kill: bool)
signal action_prompt_changed(text: String)

enum WeaponId {
	UNARMED = 0,
	GLOCK = 1,
	SCOPE_RIFLE = 2,
}

const WALK_SPEED := 2.4
const RUN_SPEED := 5.2
const SPRINT_SPEED := 7.6
const CROUCH_SPEED := 1.9
const AIM_SPEED := 2.6
const JUMP_VELOCITY := 6.4
const GRAVITY := 17.5
const MAG_SIZE := 15
const RELOAD_TIME := 1.45

var cam_rig: GTA6Camera = null
var settings: CameraSettings = null

# Movement & state
var move_input: Vector2 = Vector2.ZERO
var is_sprinting: bool = false
var is_crouching: bool = false
var is_in_cover: bool = false
var is_aiming: bool = false
var is_scoped: bool = false
var is_dead: bool = false

var cover_normal: Vector3 = Vector3.ZERO
var cover_pos: Vector3 = Vector3.ZERO

# Combat
var weapon_id: int = WeaponId.UNARMED
var hp: float = 100.0
var stamina: float = 100.0
var ammo: int = MAG_SIZE
var is_reloading: bool = false
var _reload_timer: float = 0.0
var _fire_cd: float = 0.0
var _punch_timer: float = 0.0
var _punch_combo: int = 0
var _recoil_kick: float = 0.0
var _anim_phase: float = 0.0

# Model & skeleton
var visual_root: Node3D = null
var skel: Skeleton3D = null
var anim_player: AnimationPlayer = null
var anim_tree: AnimationTree = null
var _state_machine: AnimationNodeStateMachinePlayback = null
var _bones: Dictionary = {}
var _rest_rot: Dictionary = {}

# Weapon visuals
var _hand_attach: BoneAttachment3D = null
var _glock_node: Node3D = null
var _muzzle_point: Node3D = null
var _muzzle_flash: MeshInstance3D = null
var _muzzle_light: OmniLight3D = null
var _flash_timer: float = 0.0
var _tracer: MeshInstance3D = null
var _tracer_timer: float = 0.0

var _col_shape: CollisionShape3D = null
var _standing_h: float = 1.98
var _crouch_h: float = 1.25

func setup(p_cam: GTA6Camera, p_settings: CameraSettings) -> void:
	cam_rig = p_cam
	settings = p_settings if p_settings != null else CameraSettings.new()

func _ready() -> void:
	name = "Alex"
	collision_layer = 2
	collision_mask = 1
	if settings == null:
		settings = CameraSettings.new()

	_col_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = _standing_h
	_col_shape.shape = cap
	_col_shape.position = Vector3(0.0, _standing_h * 0.5, 0.0)
	add_child(_col_shape)

	_load_alex_model()
	_setup_animation_tree()
	_build_tracer()
	_emit_stats()

var model_status: String = "loading"

func _build_fallback_body() -> void:
	visual_root = Node3D.new()
	visual_root.name = "AlexFallback"
	add_child(visual_root)
	var torso := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.34
	cm.height = 1.85
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.18, 0.45, 0.92)
	mat.roughness = 0.45
	cm.material = mat
	torso.mesh = cm
	torso.position = Vector3(0.0, 0.95, 0.0)
	visual_root.add_child(torso)
	model_status = "FALLBACK"

func _prepare_meshes(n: Node, target_skel: Skeleton3D) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		mi.visible = true
		mi.extra_cull_margin = 32.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if target_skel != null and mi.skin != null:
			mi.skeleton = mi.get_path_to(target_skel)
	for c in n.get_children():
		_prepare_meshes(c, target_skel)

func _load_alex_model() -> void:
	var path := "res://assets/models/alex_nyc.glb"
	var sc: PackedScene = null
	if ResourceLoader.exists(path):
		sc = load(path) as PackedScene
	if sc == null:
		_build_fallback_body()
		return
	visual_root = sc.instantiate() as Node3D
	if visual_root == null:
		_build_fallback_body()
		return
	visual_root.name = "AlexVisual"
	visual_root.visible = true
	# Height = 0.98 units, centered at [0,0,0], feet on y=0 -> 2.05 scale = ~2.0m heroic presence on iPhone
	visual_root.scale = Vector3.ONE * 2.05
	visual_root.rotation_degrees.y = 180.0
	visual_root.position = Vector3.ZERO
	add_child(visual_root)

	skel = visual_root.find_child("Skeleton3D", true, false) as Skeleton3D
	anim_player = visual_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_prepare_meshes(visual_root, skel)
	if skel != null:
		for bn in ["BoneRoot", "Hip", "Pelvis", "Waist", "Spine01", "Spine02", "Head",
				"L_Upperarm", "L_Forearm", "L_Hand", "R_Upperarm", "R_Forearm", "R_Hand",
				"L_Thigh", "L_Calf", "L_Foot", "R_Thigh", "R_Calf", "R_Foot"]:
			var idx := skel.find_bone(bn)
			if idx >= 0:
				_bones[bn] = idx
				_rest_rot[bn] = skel.get_bone_rest(idx).basis.get_rotation_quaternion()
		_attach_glock()
		model_status = "OK (%d костей)" % skel.get_bone_count()
	else:
		model_status = "NO_SKEL"

func _attach_glock() -> void:
	if skel == null or not _bones.has("R_Hand"):
		return
	_hand_attach = BoneAttachment3D.new()
	_hand_attach.bone_name = "R_Hand"
	skel.add_child(_hand_attach)

	var g_path := "res://assets/models/glock_nyc.glb"
	if ResourceLoader.exists(g_path):
		var sc := load(g_path) as PackedScene
		if sc != null:
			_glock_node = sc.instantiate() as Node3D
	if _glock_node == null:
		_glock_node = Node3D.new()
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.24, 0.14, 0.04)
		mi.mesh = bm
		_glock_node.add_child(mi)

	_glock_node.name = "GlockNYC"
	# Glock length along X ~1.0 -> 0.22 = 22cm real handgun scale inside Alex's meter-space skeleton
	_glock_node.scale = Vector3.ONE * 0.22
	_glock_node.position = Vector3(0.02, 0.06, 0.04)
	_glock_node.rotation_degrees = Vector3(0.0, -90.0, 0.0)
	_glock_node.visible = (weapon_id != WeaponId.UNARMED)
	_hand_attach.add_child(_glock_node)

	_muzzle_point = Node3D.new()
	_muzzle_point.position = Vector3(0.55, 0.45, 0.0)
	_glock_node.add_child(_muzzle_point)

	_muzzle_flash = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.28
	var mat := StandardMaterial3D.new()
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.80, 0.30)
	mat.emission_energy_multiplier = 5.5
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = mat
	_muzzle_flash.mesh = sm
	_muzzle_flash.visible = false
	_muzzle_point.add_child(_muzzle_flash)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.light_color = Color(1.0, 0.78, 0.35)
	_muzzle_light.light_energy = 5.0
	_muzzle_light.omni_range = 6.0
	_muzzle_light.visible = false
	_muzzle_point.add_child(_muzzle_light)

func _setup_animation_tree() -> void:
	if anim_player == null or visual_root == null:
		return
	anim_tree = AnimationTree.new()
	anim_tree.name = "AnimationTree"
	var sm := AnimationNodeStateMachine.new()
	if anim_player.has_animation("box_01"):
		var n1 := AnimationNodeAnimation.new()
		n1.animation = "box_01"
		sm.add_node("box_01", n1)
	if anim_player.has_animation("box_02"):
		var n2 := AnimationNodeAnimation.new()
		n2.animation = "box_02"
		sm.add_node("box_02", n2)
	anim_tree.tree_root = sm
	anim_tree.active = false
	visual_root.add_child(anim_tree)
	anim_tree.anim_player = anim_tree.get_path_to(anim_player)
	_state_machine = anim_tree.get("parameters/playback") as AnimationNodeStateMachinePlayback

func _build_tracer() -> void:
	_tracer = MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.90, 0.45)
	mat.emission_energy_multiplier = 4.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tracer.material_override = mat
	_tracer.visible = false
	var sc := get_tree().current_scene
	if sc != null:
		sc.add_child(_tracer)
	else:
		add_child(_tracer)

func set_weapon(id: int) -> void:
	weapon_id = clampi(id, 0, 2)
	if _glock_node != null:
		_glock_node.visible = (weapon_id != WeaponId.UNARMED)
	if weapon_id != WeaponId.SCOPE_RIFLE and is_scoped:
		is_scoped = false
		if cam_rig != null:
			cam_rig.is_scoped = false
	if weapon_id == WeaponId.UNARMED and is_aiming:
		set_aiming(false)
	_emit_stats()

func set_aiming(active: bool) -> void:
	if is_dead:
		return
	if active and weapon_id == WeaponId.UNARMED:
		set_weapon(WeaponId.GLOCK)
	is_aiming = active
	if not active:
		is_scoped = false
	if cam_rig != null:
		cam_rig.is_aiming = is_aiming
		cam_rig.is_scoped = is_scoped
	_emit_mode()

func toggle_scope() -> void:
	if weapon_id != WeaponId.SCOPE_RIFLE:
		set_weapon(WeaponId.SCOPE_RIFLE)
	if not is_aiming:
		set_aiming(true)
	is_scoped = not is_scoped
	if cam_rig != null:
		cam_rig.is_scoped = is_scoped

func set_crouch(active: bool) -> void:
	is_crouching = active
	if _col_shape != null and _col_shape.shape is CapsuleShape3D:
		var cap := _col_shape.shape as CapsuleShape3D
		cap.height = _crouch_h if active else _standing_h
		_col_shape.position.y = cap.height * 0.5

func try_jump() -> void:
	if is_dead or not is_on_floor():
		return
	if is_in_cover:
		exit_cover()
		return
	if is_crouching:
		set_crouch(false)
	velocity.y = JUMP_VELOCITY

func toggle_cover() -> void:
	if is_in_cover:
		exit_cover()
		return
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3(0.0, 0.9, 0.0)
	var fwd := cam_rig.get_forward_flat() if cam_rig != null else -global_transform.basis.z
	var q := PhysicsRayQueryParameters3D.create(origin, origin + fwd * 2.2, 1)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		cover_normal = hit.get("normal", Vector3.BACK)
		cover_normal.y = 0.0
		cover_normal = cover_normal.normalized()
		cover_pos = hit.get("position", global_position) + cover_normal * 0.55
		cover_pos.y = global_position.y
		is_in_cover = true
		set_crouch(true)
		_emit_mode()

func exit_cover() -> void:
	is_in_cover = false
	set_crouch(false)
	_emit_mode()

func try_punch() -> void:
	if is_dead or _punch_timer > 0.12:
		return
	_punch_timer = 0.52
	_punch_combo = (_punch_combo + 1) % 2
	if anim_player != null:
		var clip := "box_01" if _punch_combo == 0 else "box_02"
		if anim_player.has_animation(clip):
			if anim_tree != null:
				anim_tree.active = true
			if _state_machine != null:
				_state_machine.travel(clip)
			else:
				anim_player.play(clip, 0.08)

	# Melee hit check against targets in front
	var space := get_world_3d().direct_space_state
	var from_pt := global_position + Vector3(0.0, 1.25, 0.0)
	var fwd := cam_rig.get_forward_flat() if cam_rig != null else -global_transform.basis.z
	var q := PhysicsRayQueryParameters3D.create(from_pt, from_pt + fwd * 2.1, 1 | 4)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var col = hit.get("collider")
		if col != null and col.has_method("take_damage"):
			var killed: bool = bool(col.take_damage(35.0))
			hit_confirmed.emit(killed)
			if cam_rig != null:
				cam_rig.add_shake(0.08)
			Input.vibrate_handheld(45)

func try_fire() -> void:
	if is_dead or is_reloading or _fire_cd > 0.0:
		return
	if weapon_id == WeaponId.UNARMED:
		try_punch()
		return
	if ammo <= 0:
		start_reload()
		return

	ammo -= 1
	_fire_cd = 0.18 if weapon_id == WeaponId.GLOCK else 0.48
	_recoil_kick = 0.24
	if cam_rig != null:
		cam_rig.add_shake(0.07 if weapon_id == WeaponId.GLOCK else 0.14)
	Input.vibrate_handheld(35)

	var from_pt := cam_rig.camera.global_position if (cam_rig != null and cam_rig.camera != null) else (global_position + Vector3(0.0, 1.5, 0.0))
	var ray_dir := -cam_rig.camera.global_transform.basis.z if (cam_rig != null and cam_rig.camera != null) else -global_transform.basis.z

	# Soft aim assist toward nearest target inside reticle cone
	if settings.aim_assist:
		var best_dir := ray_dir
		var best_dot := 0.945 # ~19 deg cone
		for t in get_tree().get_nodes_in_group("targets"):
			if not (t is Node3D) or not is_instance_valid(t):
				continue
			var tp := (t as Node3D).global_position + Vector3(0.0, 1.15, 0.0)
			var td := tp - from_pt
			var dist := td.length()
			if dist > 45.0 or dist < 0.8:
				continue
			var d := td.normalized()
			var dot := ray_dir.dot(d)
			if dot > best_dot:
				best_dot = dot
				best_dir = d
		ray_dir = best_dir

	var to_pt := from_pt + ray_dir * 65.0
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from_pt, to_pt, 1 | 4)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	var end_pt := to_pt
	if not hit.is_empty():
		end_pt = hit.get("position", end_pt)
		var col = hit.get("collider")
		if col != null and col.has_method("take_damage"):
			var dmg := 34.0 if weapon_id == WeaponId.GLOCK else 68.0
			var killed: bool = bool(col.take_damage(dmg))
			hit_confirmed.emit(killed)

	if _muzzle_flash != null: _muzzle_flash.visible = true
	if _muzzle_light != null: _muzzle_light.visible = true
	_flash_timer = 0.055
	var m_start := _muzzle_point.global_position if _muzzle_point != null else (global_position + Vector3(0.0, 1.4, 0.0))
	_show_tracer(m_start, end_pt)
	_emit_stats()

func start_reload() -> void:
	if is_reloading or ammo >= MAG_SIZE or weapon_id == WeaponId.UNARMED:
		return
	is_reloading = true
	_reload_timer = RELOAD_TIME
	action_prompt_changed.emit("Перезарядка...")

func try_action() -> void:
	var best: Node = null
	var best_d := 3.2
	for n in get_tree().get_nodes_in_group("interactables"):
		if n is Node3D and is_instance_valid(n):
			var d := global_position.distance_to((n as Node3D).global_position)
			if d < best_d:
				best_d = d
				best = n
	if best != null and best.has_method("interact"):
		best.interact(self)
		action_prompt_changed.emit("Выполнено!")
	else:
		toggle_cover()

func _show_tracer(a: Vector3, b: Vector3) -> void:
	if _tracer == null or not is_instance_valid(_tracer):
		return
	var d := a.distance_to(b)
	if d < 0.2:
		return
	var bm := BoxMesh.new()
	bm.size = Vector3(0.025, 0.025, d)
	_tracer.mesh = bm
	_tracer.global_position = (a + b) * 0.5
	_tracer.look_at(b, Vector3.UP)
	_tracer.visible = true
	_tracer_timer = 0.07

func _physics_process(delta: float) -> void:
	var dt := clampf(delta, 0.0, 0.05)

	if _fire_cd > 0.0: _fire_cd -= dt
	if _recoil_kick > 0.0: _recoil_kick = maxf(0.0, _recoil_kick - dt * 1.4)
	if _flash_timer > 0.0:
		_flash_timer -= dt
		if _flash_timer <= 0.0:
			if _muzzle_flash != null: _muzzle_flash.visible = false
			if _muzzle_light != null: _muzzle_light.visible = false
	if _tracer_timer > 0.0:
		_tracer_timer -= dt
		if _tracer_timer <= 0.0 and _tracer != null:
			_tracer.visible = false
	if _punch_timer > 0.0:
		_punch_timer -= dt
		if _punch_timer <= 0.0 and anim_tree != null:
			anim_tree.active = false
	if is_reloading:
		_reload_timer -= dt
		if _reload_timer <= 0.0:
			is_reloading = false
			ammo = MAG_SIZE
			action_prompt_changed.emit("")
			_emit_stats()

	if not is_on_floor():
		velocity.y -= GRAVITY * dt
	elif velocity.y < 0.0:
		velocity.y = 0.0

	var input_len := move_input.length()
	var move_dir := Vector3.ZERO
	if input_len > 0.06 and cam_rig != null:
		var fwd := cam_rig.get_forward_flat()
		var right := cam_rig.get_right_flat()
		move_dir = (right * move_input.x - fwd * move_input.y)
		if move_dir.length_squared() > 0.001:
			move_dir = move_dir.normalized()

	var target_spd := 0.0
	if input_len > 0.06:
		if is_in_cover:
			# Slide along cover wall tangent only
			var tangent := cover_normal.cross(Vector3.UP).normalized()
			var slide := move_dir.dot(tangent)
			move_dir = tangent * signf(slide) if absf(slide) > 0.1 else Vector3.ZERO
			target_spd = 2.0 * absf(slide)
		elif is_aiming:
			target_spd = AIM_SPEED * clampf(input_len, 0.3, 1.0)
		elif is_crouching:
			target_spd = CROUCH_SPEED * clampf(input_len, 0.3, 1.0)
		elif is_sprinting and input_len > 0.45 and stamina > 4.0:
			target_spd = SPRINT_SPEED
			stamina = maxf(0.0, stamina - 18.0 * dt)
		elif input_len > 0.62:
			target_spd = RUN_SPEED * input_len
		else:
			target_spd = WALK_SPEED * (input_len / 0.62)

	if not is_sprinting or input_len <= 0.45:
		stamina = minf(100.0, stamina + 14.0 * dt)

	var accel := 12.0 if move_dir.length_squared() > 0.01 else 14.0
	velocity.x = move_toward(velocity.x, move_dir.x * target_spd, accel * dt)
	velocity.z = move_toward(velocity.z, move_dir.z * target_spd, accel * dt)

	# Facing direction
	if is_aiming and cam_rig != null:
		var aim_fwd := cam_rig.get_forward_flat()
		rotation.y = lerp_angle(rotation.y, atan2(aim_fwd.x, aim_fwd.z) + PI, dt * 14.0)
	elif is_in_cover and not is_aiming:
		rotation.y = lerp_angle(rotation.y, atan2(cover_normal.x, cover_normal.z) + PI, dt * 10.0)
	elif move_dir.length_squared() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(move_dir.x, move_dir.z) + PI, dt * 10.0)

	move_and_slide()
	_animate_alex(dt)

func _set_bone(bn: String, euler_delta: Vector3, weight: float) -> void:
	if not _bones.has(bn) or skel == null:
		return
	var idx: int = _bones[bn]
	var rq: Quaternion = _rest_rot[bn]
	var target_q := rq * Quaternion.from_euler(euler_delta)
	skel.set_bone_pose_rotation(idx, skel.get_bone_pose_rotation(idx).slerp(target_q, weight))

func _animate_alex(delta: float) -> void:
	if skel == null or _punch_timer > 0.0:
		return
	var w := clampf(delta * 14.0, 0.0, 1.0)
	var t := Time.get_ticks_msec() * 0.001
	var hspd := Vector2(velocity.x, velocity.z).length()
	var moving := hspd > 0.25
	var run_r := clampf((hspd - WALK_SPEED) / (SPRINT_SPEED - WALK_SPEED), 0.0, 1.0)

	var breath := sin(t * 2.1) * 0.024
	_set_bone("Waist", Vector3(breath + (0.14 * run_r if moving else 0.0) + (0.18 if is_crouching else 0.0), 0.0, 0.0), w)
	_set_bone("Spine01", Vector3(breath * 0.8 + (0.08 if is_crouching else 0.0), 0.0, 0.0), w)
	_set_bone("Head", Vector3(-breath * 0.5, 0.0, 0.0), w)

	if not is_on_floor():
		_set_bone("L_Thigh", Vector3(-0.55, 0.0, 0.0), w)
		_set_bone("R_Thigh", Vector3(0.35, 0.0, 0.0), w)
		_set_bone("L_Calf", Vector3(0.75, 0.0, 0.0), w)
		_set_bone("R_Calf", Vector3(0.55, 0.0, 0.0), w)
	elif moving:
		_anim_phase += delta * lerpf(6.5, 12.0, run_r)
		var la := lerpf(0.42, 0.88, run_r)
		var aa := lerpf(0.30, 0.72, run_r)
		_set_bone("L_Thigh", Vector3(sin(_anim_phase) * la, 0.0, 0.0), w)
		_set_bone("R_Thigh", Vector3(-sin(_anim_phase) * la, 0.0, 0.0), w)
		_set_bone("L_Calf", Vector3(maxf(0.0, -cos(_anim_phase)) * la * 0.9, 0.0, 0.0), w)
		_set_bone("R_Calf", Vector3(maxf(0.0, cos(_anim_phase)) * la * 0.9, 0.0, 0.0), w)
		if weapon_id == WeaponId.UNARMED and not is_aiming:
			_set_bone("L_Upperarm", Vector3(-sin(_anim_phase) * aa, 0.0, -0.14), w)
			_set_bone("R_Upperarm", Vector3(sin(_anim_phase) * aa, 0.0, 0.14), w)
			_set_bone("L_Forearm", Vector3(-0.32 - 0.25 * run_r, 0.0, 0.0), w)
			_set_bone("R_Forearm", Vector3(-0.32 - 0.25 * run_r, 0.0, 0.0), w)
	else:
		_set_bone("L_Thigh", Vector3(0.0, 0.0, 0.0), w)
		_set_bone("R_Thigh", Vector3(0.0, 0.0, 0.0), w)
		_set_bone("L_Calf", Vector3(0.0, 0.0, 0.0), w)
		_set_bone("R_Calf", Vector3(0.0, 0.0, 0.0), w)
		if weapon_id == WeaponId.UNARMED and not is_aiming:
			_set_bone("L_Upperarm", Vector3(0.0, 0.0, -0.12), w)
			_set_bone("R_Upperarm", Vector3(0.0, 0.0, 0.12), w)
			_set_bone("L_Forearm", Vector3(-0.16, 0.0, 0.0), w)
			_set_bone("R_Forearm", Vector3(-0.16, 0.0, 0.0), w)

	if weapon_id != WeaponId.UNARMED or is_aiming:
		_set_bone("R_Upperarm", Vector3(-1.35 - _recoil_kick, 0.0, 0.08), w)
		_set_bone("R_Forearm", Vector3(-0.15, 0.0, 0.0), w)
		_set_bone("L_Upperarm", Vector3(-1.12, 0.36, -0.18), w)
		_set_bone("L_Forearm", Vector3(-0.55, 0.0, 0.0), w)

func _emit_mode() -> void:
	if is_aiming:
		state_changed.emit("aim")
	elif is_in_cover:
		state_changed.emit("cover")
	else:
		state_changed.emit("normal")

func _emit_stats() -> void:
	stats_changed.emit(hp, stamina, ammo, MAG_SIZE, weapon_id)
