extends CharacterBody3D
class_name JasonController

signal combat_hit()
signal ammo_updated(mag: int, reserve: int, weapon_id: int)
signal weapon_fired()
signal health_changed(hp: float, max_hp: float)
signal player_wasted()
signal door_requested(scene_path: String)
signal vehicle_changed(veh: Node)

const WALK_SPEED := 1.50
const CROUCH_SPEED := 1.05
const AIM_SPEED := 1.65
const JOG_SPEED := 3.15
const SPRINT_SPEED := 4.75
const JUMP_VELOCITY := 5.3
const GRAVITY := 18.0

const SEATS := [
	{"name": "Кресло", "sit_pos": Vector3(1.80, -0.12, -3.55), "rot": 2.35, "exit": Vector3(1.15, -0.12, -2.95), "can_sleep": false},
	{"name": "Диван", "sit_pos": Vector3(-1.90, -0.12, -2.05), "rot": -1.57, "exit": Vector3(-1.15, -0.12, -2.05), "can_sleep": true},
	{"name": "Диван", "sit_pos": Vector3(0.0, -0.12, -0.18), "rot": 0.0, "exit": Vector3(0.0, -0.12, 0.78), "can_sleep": false}
]

@onready var col_shape: CollisionShape3D = $Col
@onready var model_pivot: Node3D = $ModelPivot
@onready var cam_pivot: Node3D = $CamPivot
@onready var spring_arm: SpringArm3D = $CamPivot/SpringArm3D
@onready var camera: Camera3D = $CamPivot/SpringArm3D/Camera3D
@onready var step_audio: AudioStreamPlayer = $StepAudio

var jason_root: Node3D = null
var skel: Skeleton3D = null
var bone_idx: Dictionary = {}
var rest_rot: Dictionary = {}
var rest_pos: Dictionary = {}
var _aligned := false

# Weapon attachment & combat FX
var rifle_attach: BoneAttachment3D = null
var rifle_node: Node3D = null
var hand_phone_node: Node3D = null
var is_using_phone := false
var is_on_call := false
var _phone_anim_timer := 0.0
var pistol_node: Node3D = null
var pistol_slide: Node3D = null
var pistol_mag_node: Node3D = null
var _pistol_slide_base_z := 0.0
var _pistol_mag_base_y := 0.0
var muzzle_light: OmniLight3D = null
var muzzle_mesh: MeshInstance3D = null
var pistol_muzzle_light: OmniLight3D = null
var pistol_muzzle_mesh: MeshInstance3D = null
var sfx_shot: AudioStreamPlayer = null
var sfx_reload: AudioStreamPlayer
var sfx_pistol_reload: AudioStreamPlayer = null
var sfx_whoosh: AudioStreamPlayer = null
var sfx_hit: AudioStreamPlayer = null
var sfx_pain: AudioStreamPlayer = null

var move_input := Vector2.ZERO
var yaw := 0.0
var pitch := -0.14
var target_yaw := 0.0
var target_pitch := -0.14
var is_sprinting := false
var is_crouching := false
var is_sitting := false
var is_lying := false
var cutscene_lock := false
var active_seat_idx := -1
var nearby_seat_idx := -1
var walk_phase := 0.0
var _walk_u := 0.0
var _prev_walk_u := 0.0
var _land_timer := 0.0
var _sit_timer := 0.0
var _lie_timer := 0.0
var _shoot_anim_timer := 0.0
var _action_state := "" # "", "walk_to_seat", "walk_to_car", "open_car_door", "climb_in_car", "enter_car_anim", "exit_car_anim"
var _car_exit_start := Vector3.ZERO
var _car_exit_end := Vector3.ZERO
var _car_door_closed_sent := false
var _car_tuck_y := 0.0
const ENTER_CAR_PLAY_TIME := 2.45
const EXIT_CAR_PLAY_TIME := 2.45
var _action_timer := 0.0
var _action_target_pos := Vector3.ZERO
var _action_target_yaw := 0.0
var _action_vehicle: Node = null
var _action_seat_idx := -1
var step_timer := 0.0
var cur_speed := 0.0
var stamina := 1.0
var _intro_timer := 1.05
var _was_on_floor := true
var _jump_queued := false

# GTA 5 Driving State
var driving_vehicle: Node = null
var nearby_vehicle: Node = null

# GTA 5 Combat State
var hp := 100.0
var max_hp := 100.0
var _wasted := false
var _death_timer := 0.0
var _has_door := false
var _door_pos := Vector3.ZERO
var _door_label := ""
var _door_scene := ""

var weapon_id := 0 # 0 = Unarmed, 1 = M4A4, 2 = Pistol
var ammo_mag := 30
var ammo_reserve := 150
var pistol_mag := 12
var pistol_reserve := 84
var is_aiming := false
var is_first_person := false
var is_firing := false
var is_reloading := false
var _fire_cd := 0.0
var _reload_timer := 0.0
var _muzzle_timer := 0.0
var _recoil_kick := 0.0
var _cam_shake := 0.0
var _draw_timer := 0.0
var _open_anim_timer := 0.0
var _punch_timer := 0.0
var _punch_duration := 0.62
var _punch_variant := 0
var _punch_combo := 0
var _combo_window := 0.0

func play_open_anim() -> void:
	_open_anim_timer = 1.6

func _ready() -> void:
	GameSettings.set_stage("Jason:_ready")
	collision_layer = 2
	if global_position.z < -10.0:
		yaw = PI
		target_yaw = PI
		if model_pivot:
			model_pivot.rotation.y = PI
	if spring_arm:
		spring_arm.collision_mask = 1
		spring_arm.add_excluded_object(get_rid())
		spring_arm.spring_length = 2.15
	if cam_pivot:
		cam_pivot.position.y = 1.62
	_setup_combat_audio()
	_load_jason()
	emit_signal("ammo_updated", ammo_mag, ammo_reserve, weapon_id)

func _setup_combat_audio() -> void:
	sfx_shot = _make_sfx("res://assets/audio/rifle_shot.wav", -2.0)
	sfx_reload = _make_sfx("res://assets/audio/rifle_reload.wav", -3.0)
	sfx_pistol_reload = _make_sfx("res://assets/audio/pistol_reload.wav", -1.5)
	sfx_whoosh = _make_sfx("res://assets/audio/punch_whoosh.wav", -4.0)
	sfx_hit = _make_sfx("res://assets/audio/punch_hit.wav", -2.0)
	sfx_pain = _make_sfx("res://assets/audio/pain_grunt.wav", -2.0)

func _make_sfx(path: String, vol: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	var st = load(path)
	if st != null:
		p.stream = st
	p.volume_db = vol
	add_child(p)
	return p

const ALEX_BONE_MAP := {
	"GLTF_created_0_rootJoint": "BoneRoot",
	"ValveBiped.Bip01_Pelvis_86": "Hip",
	"ValveBiped.Bip01_Spine_54": "Waist",
	"ValveBiped.Bip01_Spine1_53": "Spine01",
	"ValveBiped.Bip01_Spine2_52": "Spine02",
	"ValveBiped.Bip01_Head1_29": "Head",
	"ValveBiped.Bip01_L_Clavicle_27": "L_Clavicle",
	"ValveBiped.Bip01_L_UpperArm_26": "L_Upperarm",
	"ValveBiped.Bip01_L_Forearm_25": "L_Forearm",
	"ValveBiped.Bip01_R_Clavicle_50": "R_Clavicle",
	"ValveBiped.Bip01_R_UpperArm_49": "R_Upperarm",
	"ValveBiped.Bip01_R_Forearm_48": "R_Forearm",
	"ValveBiped.Bip01_R_Hand_47": "R_Hand",
	"ValveBiped.Bip01_L_Thigh_3": "L_Thigh",
	"ValveBiped.Bip01_L_Calf_2": "L_Calf",
	"ValveBiped.Bip01_L_Foot_1": "L_Foot",
	"ValveBiped.Bip01_R_Thigh_7": "R_Thigh",
	"ValveBiped.Bip01_R_Calf_6": "R_Calf",
	"ValveBiped.Bip01_R_Foot_5": "R_Foot"
}

var _is_alex_model: bool = false
var _alex_anim_player: AnimationPlayer = null

func _load_jason() -> void:
	var use_alex := ResourceLoader.exists("res://assets/models/alex_nyc.glb")
	var model_path := "res://assets/models/alex_nyc.glb" if use_alex else "res://assets/models/jason_duval.glb"
	var j_scene: PackedScene = load(model_path)
	if j_scene == null:
		_build_procedural_jason()
		return
	_is_alex_model = use_alex
	jason_root = j_scene.instantiate()
	if _is_alex_model:
		# Alex model height = 0.98 units, centered at [0,0,0], feet on y=0 -> scale 1.84 = 1.80m
		jason_root.scale = Vector3.ONE * 1.84
		jason_root.rotation_degrees.y = 180.0
		jason_root.position = Vector3.ZERO
		_alex_anim_player = jason_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	else:
		jason_root.scale = Vector3.ONE * 2.77
		jason_root.rotation_degrees.y = 180.0
		jason_root.position = Vector3(-0.526, 0.0, 0.914)
	model_pivot.add_child(jason_root)

	skel = jason_root.find_child("Skeleton3D", true, false)
	if skel:
		_bind_meshes(jason_root, skel)
		for legacy_bn in ALEX_BONE_MAP.keys():
			var real_bn: String = ALEX_BONE_MAP[legacy_bn] if _is_alex_model else legacy_bn
			var idx := skel.find_bone(real_bn)
			bone_idx[legacy_bn] = idx
			if idx != -1:
				rest_rot[legacy_bn] = skel.get_bone_rest(idx).basis.get_rotation_quaternion()
				rest_pos[legacy_bn] = skel.get_bone_rest(idx).origin
		_attach_sg553()

func _attach_sg553() -> void:
	if skel == null:
		return
	rifle_attach = BoneAttachment3D.new()
	# Attach to R_Hand on Alex (meter scale) or R_Forearm_48 on legacy Jason (cm scale)
	rifle_attach.bone_name = "R_Hand" if _is_alex_model else "ValveBiped.Bip01_R_Forearm_48"
	skel.add_child(rifle_attach)
	# 3D iPhone 14 Pro in right hand for Texting & Calling animations
	if hand_phone_node == null and ResourceLoader.exists("res://assets/models/iphone_14_pro.glb"):
		var ph_sc: PackedScene = load("res://assets/models/iphone_14_pro.glb")
		if ph_sc != null:
			hand_phone_node = ph_sc.instantiate()
			hand_phone_node.name = "HandPhone"
			if _is_alex_model:
				hand_phone_node.scale = Vector3.ONE * 0.42
				hand_phone_node.position = Vector3(0.01, 0.04, 0.03)
				hand_phone_node.rotation_degrees = Vector3(12.0, 90.0, -78.0)
			else:
				hand_phone_node.scale = Vector3.ONE * 0.11
				hand_phone_node.position = Vector3(0.05, 0.04, 0.02)
				hand_phone_node.rotation_degrees = Vector3(12.0, 90.0, -78.0)
			hand_phone_node.visible = false
			rifle_attach.add_child(hand_phone_node)

	var r_scene: PackedScene = load("res://assets/models/m4a4.glb")
	if r_scene:
		rifle_node = r_scene.instantiate()
		if _is_alex_model:
			rifle_node.scale = Vector3.ONE * 0.52
			rifle_node.position = Vector3(0.0, 0.05, 0.02)
			rifle_node.rotation_degrees = Vector3(0.0, 0.0, 0.0)
		else:
			rifle_node.scale = Vector3.ONE * 0.962
			rifle_node.position = Vector3(10.2, 0.0, 0.0)
			rifle_node.rotation_degrees = Vector3(0.0, -90.0, 90.0)
		rifle_node.visible = false
		rifle_attach.add_child(rifle_node)

		muzzle_light = OmniLight3D.new()
		muzzle_light.position = Vector3(0.0, 0.24, 0.92)
		muzzle_light.light_color = Color(1.0, 0.78, 0.32)
		muzzle_light.light_energy = 4.5
		muzzle_light.omni_range = 4.5
		muzzle_light.shadow_enabled = false
		muzzle_light.visible = false
		rifle_node.add_child(muzzle_light)

		muzzle_mesh = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.03
		sm.height = 0.06
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.88, 0.45)
		sm.material = mat
		muzzle_mesh.mesh = sm
		muzzle_mesh.position = Vector3(0.0, 0.24, 0.93)
		muzzle_mesh.visible = false
		rifle_node.add_child(muzzle_mesh)

	var p_scene: PackedScene = load("res://assets/models/pistol.glb")
	if p_scene:
		pistol_node = p_scene.instantiate()
		if _is_alex_model:
			pistol_node.scale = Vector3.ONE * 0.58
			pistol_node.position = Vector3(0.0, 0.04, 0.03)
			pistol_node.rotation_degrees = Vector3(0.0, 0.0, 0.0)
		else:
			pistol_node.scale = Vector3.ONE * 38.0
			pistol_node.position = Vector3(3.8, 1.2, 2.2)
			pistol_node.rotation_degrees = Vector3(0.0, -90.0, 0.0)
		pistol_node.visible = false
		rifle_attach.add_child(pistol_node)
		pistol_slide = pistol_node.find_child("PistolSlide", true, false)
		if pistol_slide:
			_pistol_slide_base_z = pistol_slide.position.z
		pistol_mag_node = pistol_node.find_child("PistolMag", true, false)
		if pistol_mag_node:
			_pistol_mag_base_y = pistol_mag_node.position.y

		pistol_muzzle_light = OmniLight3D.new()
		pistol_muzzle_light.position = Vector3(0.0, 0.068, 0.185)
		pistol_muzzle_light.light_color = Color(1.0, 0.80, 0.35)
		pistol_muzzle_light.light_energy = 4.5
		pistol_muzzle_light.omni_range = 4.2
		pistol_muzzle_light.shadow_enabled = false
		pistol_muzzle_light.visible = false
		pistol_node.add_child(pistol_muzzle_light)

		pistol_muzzle_mesh = MeshInstance3D.new()
		var psm := SphereMesh.new()
		psm.radius = 0.022
		psm.height = 0.044
		var pmat := StandardMaterial3D.new()
		pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pmat.albedo_color = Color(1.0, 0.90, 0.48)
		psm.material = pmat
		pistol_muzzle_mesh.mesh = psm
		pistol_muzzle_mesh.position = Vector3(0.0, 0.068, 0.185)
		pistol_muzzle_mesh.visible = false
		pistol_node.add_child(pistol_muzzle_mesh)

func _bind_meshes(root: Node, sk: Skeleton3D) -> void:
	for c in root.get_children():
		if c is MeshInstance3D:
			if c.skeleton.is_empty():
				c.skeleton = c.get_path_to(sk)
		_bind_meshes(c, sk)

func _build_procedural_jason() -> void:
	jason_root = Node3D.new()
	model_pivot.add_child(jason_root)
	var m_skin := StandardMaterial3D.new()
	m_skin.albedo_color = Color(0.84, 0.65, 0.52)
	var m_shirt := StandardMaterial3D.new()
	m_shirt.albedo_color = Color(0.16, 0.32, 0.28)
	var m_pants := StandardMaterial3D.new()
	m_pants.albedo_color = Color(0.14, 0.16, 0.24)
	var m_hair := StandardMaterial3D.new()
	m_hair.albedo_color = Color(0.10, 0.08, 0.07)
	for part in [
		[Vector3(0.38, 0.52, 0.22), Vector3(0, 1.15, 0), m_shirt],
		[Vector3(0.20, 0.24, 0.21), Vector3(0, 1.56, 0), m_skin],
		[Vector3(0.21, 0.10, 0.22), Vector3(0, 1.66, 0), m_hair],
		[Vector3(0.14, 0.78, 0.14), Vector3(-0.11, 0.45, 0), m_pants],
		[Vector3(0.14, 0.78, 0.14), Vector3(0.11, 0.45, 0), m_pants],
		[Vector3(0.11, 0.56, 0.11), Vector3(-0.26, 1.12, 0), m_skin],
		[Vector3(0.11, 0.56, 0.11), Vector3(0.26, 1.12, 0), m_skin]
	]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = part[0]
		bm.material = part[2]
		mi.mesh = bm
		mi.position = part[1]
		jason_root.add_child(mi)

func _align_feet() -> void:
	if _aligned or skel == null or jason_root == null:
		return
	var lf: int = bone_idx.get("ValveBiped.Bip01_L_Foot_1", -1)
	if lf != -1:
		var fg := skel.global_transform * skel.get_bone_global_pose(lf)
		var dy := clampf((global_position.y + 0.08) - fg.origin.y, -2.5, 2.5)
		jason_root.global_position.y += dy
	_aligned = true

func add_look_delta(dx: float, dy: float) -> void:
	if driving_vehicle != null:
		driving_vehicle.add_look_delta(dx, dy)
		return
	var sens: float = GameSettings.cam_sensitivity if get_node_or_null("/root/GameSettings") != null else 1.0
	var mult := 0.65 if is_aiming else 1.0
	target_yaw -= dx * 0.0046 * sens * mult
	target_pitch = clamp(target_pitch - dy * 0.0042 * sens * mult, -0.55, 0.45)

func _sync_weapon_visibility() -> void:
	var can_show := (not is_sitting and not is_lying and driving_vehicle == null)
	if rifle_node:
		rifle_node.visible = (weapon_id == 1 and can_show)
	if pistol_node:
		pistol_node.visible = (weapon_id == 2 and can_show)

func _emit_current_ammo() -> void:
	if weapon_id == 2:
		emit_signal("ammo_updated", pistol_mag, pistol_reserve, weapon_id)
	else:
		emit_signal("ammo_updated", ammo_mag, ammo_reserve, weapon_id)

func equip_weapon(id: int) -> void:
	if id == weapon_id:
		return
	weapon_id = id
	is_reloading = false
	_reload_timer = 0.0
	is_firing = false
	_draw_timer = 0.35
	if weapon_id == 0:
		is_aiming = false
	_sync_weapon_visibility()
	_emit_current_ammo()

func toggle_aim() -> void:
	if driving_vehicle != null:
		return
	if is_sitting:
		stand_up()
	is_aiming = not is_aiming
	if is_aiming:
		is_sprinting = false
		_snap_aim_assist()

func _snap_aim_assist() -> void:
	var best_target: Node3D = null
	var best_score := 999.0
	var cam_fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	for grp in ["shootable_targets"]:
		for n in get_tree().get_nodes_in_group(grp):
			if not is_instance_valid(n) or n.get("is_dead") == true or n.get("in_vehicle") == true:
				continue
			var to_n: Vector3 = n.global_position - global_position
			var dist := to_n.length()
			if dist > 26.0 or dist < 0.8:
				continue
			var dir_xz := Vector3(to_n.x, 0.0, to_n.z).normalized()
			var ang := cam_fwd.angle_to(dir_xz)
			if ang < 0.85:
				var score := dist * (0.4 + ang)
				if false:
					score *= 0.65
				if score < best_score:
					best_score = score
					best_target = n
		if false:
			break
	if best_target:
		var d := (best_target.global_position + Vector3(0, 1.25, 0)) - (global_position + Vector3(0, 1.55, 0))
		target_yaw = atan2(-d.x, -d.z)
		var flat_d := maxf(0.5, Vector2(d.x, d.z).length())
		target_pitch = clampf(atan2(d.y, flat_d), -0.45, 0.35)

func start_attack() -> void:
	if driving_vehicle != null:
		return
	if is_sitting:
		stand_up()
	if weapon_id == 0:
		_trigger_punch()
	else:
		is_firing = true
		is_sprinting = false

func stop_attack() -> void:
	is_firing = false

func reload_weapon() -> void:
	if driving_vehicle != null or is_reloading or (weapon_id != 1 and weapon_id != 2):
		return
	if weapon_id == 1 and (ammo_mag >= 30 or ammo_reserve <= 0):
		return
	if weapon_id == 2 and (pistol_mag >= 12 or pistol_reserve <= 0):
		return
	is_reloading = true
	is_firing = false
	_reload_timer = 2.00 if weapon_id == 1 else 1.05
	if weapon_id == 2 and sfx_pistol_reload:
		sfx_pistol_reload.play()
	elif sfx_reload:
		sfx_reload.play()

func _trigger_punch() -> void:
	if _punch_timer > 0.14:
		return
	if _combo_window <= 0.0:
		_punch_combo = 0
	else:
		_punch_combo = (_punch_combo + 1) % 3
	_punch_variant = randi() % 2
	_punch_duration = AnimLibrary.BOXING_1_DURATION if _punch_variant == 0 else AnimLibrary.BOXING_2_DURATION
	_punch_timer = _punch_duration
	_combo_window = 0.85
	is_sprinting = false
	model_pivot.rotation.y = yaw
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	velocity.x += fwd.x * 2.2
	velocity.z += fwd.z * 2.2
	if sfx_whoosh:
		sfx_whoosh.pitch_scale = randf_range(0.92, 1.12)
		sfx_whoosh.play()

	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3(0, 1.15, 0)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + fwd * 1.75, 1 | 4 | 8)
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		if sfx_hit:
			sfx_hit.play()
		var col_obj = hit.get("collider")
		var is_npc: bool = (col_obj != null) and col_obj.has_method("take_damage")
		if is_npc:
			var dmg := 60.0 if _punch_combo == 2 else 35.0
			col_obj.take_damage(dmg, hit["position"], true)
			_spawn_impact(hit["position"], Color(0.95, 0.14, 0.14))
			emit_signal("weapon_fired")
		else:
			_spawn_impact(hit["position"], Color(1.0, 0.85, 0.55))
		emit_signal("combat_hit")

func _fire_rifle() -> void:
	if is_reloading:
		return
	var is_pistol := (weapon_id == 2)
	if is_pistol:
		if pistol_mag <= 0:
			reload_weapon()
			return
		pistol_mag -= 1
		_fire_cd = 0.24
		_muzzle_timer = 0.055
		_recoil_kick = 0.85
		_cam_shake = 0.032
		if pistol_muzzle_light: pistol_muzzle_light.visible = true
		if pistol_muzzle_mesh: pistol_muzzle_mesh.visible = true
	else:
		if ammo_mag <= 0:
			reload_weapon()
			return
		ammo_mag -= 1
		_fire_cd = 0.105
		_muzzle_timer = 0.045
		_recoil_kick = 1.0
		_cam_shake = 0.038
		if muzzle_light: muzzle_light.visible = true
		if muzzle_mesh: muzzle_mesh.visible = true
	_shoot_anim_timer = AnimLibrary.SHOOTING_DURATION
	_emit_current_ammo()

	if sfx_shot:
		sfx_shot.pitch_scale = randf_range(1.12, 1.24) if is_pistol else randf_range(0.95, 1.05)
		sfx_shot.play()

	target_pitch = clamp(target_pitch + 0.015, -0.55, 0.45)
	target_yaw += randf_range(-0.006, 0.006)

	emit_signal("weapon_fired")
	if camera:
		var vp_center := get_viewport().get_visible_rect().size * 0.5
		var ray_from := camera.project_ray_origin(vp_center) + camera.project_ray_normal(vp_center) * 0.65
		var ray_dir := camera.project_ray_normal(vp_center)
		var space := get_world_3d().direct_space_state
		var query := PhysicsRayQueryParameters3D.create(ray_from, ray_from + ray_dir * 65.0, 1 | 4 | 8)
		query.exclude = [get_rid()]
		var hit := space.intersect_ray(query)
		var end_pt := ray_from + ray_dir * 42.0
		if not hit.is_empty():
			end_pt = hit["position"]
			var col_obj = hit.get("collider")
			var hit_nrm: Vector3 = hit.get("normal", Vector3.UP)
			if col_obj != null and col_obj.has_method("take_damage"):
				var is_head: bool = end_pt.y > (col_obj.global_position.y + 1.42)
				col_obj.take_damage(65.0 if is_head else 34.0, end_pt, true)
				CombatVFX.spawn_blood_impact(get_tree().current_scene, end_pt, ray_dir)
			elif col_obj != null and col_obj.is_in_group("vehicles"):
				col_obj.add_glass_bullet_hole(end_pt, hit_nrm)
				var rel_y: float = end_pt.y - col_obj.global_position.y
				if rel_y >= 0.72 and rel_y <= 1.42 and col_obj.damage_cabin_cop(end_pt, 52.0):
					CombatVFX.spawn_blood_impact(get_tree().current_scene, end_pt, ray_dir)
				else:
					CombatVFX.spawn_surface_impact(get_tree().current_scene, end_pt, hit_nrm)
			else:
				CombatVFX.spawn_surface_impact(get_tree().current_scene, end_pt, hit_nrm)
			emit_signal("combat_hit")
		var active_muz := pistol_muzzle_mesh if weapon_id == 2 else muzzle_mesh
		var muz_pos := active_muz.global_position if active_muz else (global_position + Vector3(0, 1.4, 0))
		CombatVFX.spawn_muzzle_flash(get_tree().current_scene, muz_pos, ray_dir)
		CombatVFX.spawn_tracer(get_tree().current_scene, muz_pos, end_pt)
		if weapon_id == 1 and rifle_node != null:
			var ej_pos := rifle_node.to_global(Vector3(0.04, 0.24, 0.34))
			CombatVFX.spawn_shell_casing(get_tree().current_scene, ej_pos, camera.global_transform.basis.x)

func _spawn_impact(pos: Vector3, col: Color) -> void:
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.048
	sm.height = 0.096
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	sm.material = mat
	m.mesh = sm
	get_tree().current_scene.add_child(m)
	m.global_position = pos
	var tw := m.create_tween()
	tw.tween_property(m, "scale", Vector3.ONE * 0.05, 0.22)
	tw.tween_callback(func():
		if is_instance_valid(m): m.queue_free()
	)

func _spawn_tracer(p0: Vector3, p1: Vector3) -> void:
	var dist := p0.distance_to(p1)
	if dist < 0.3:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.022, 0.022, dist)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.90, 0.45, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.material = mat
	mi.mesh = bm
	get_tree().current_scene.add_child(mi)
	mi.global_position = (p0 + p1) * 0.5
	mi.look_at(p1, Vector3.UP)
	var tw := mi.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.08)
	tw.tween_callback(func():
		if is_instance_valid(mi): mi.queue_free()
	)

func take_damage(amount: float) -> void:
	if _wasted:
		return
	hp = maxf(0.0, hp - amount)
	if sfx_pain and not sfx_pain.playing:
		sfx_pain.play()
	emit_signal("health_changed", hp, max_hp)
	if hp <= 0.0:
		if driving_vehicle != null:
			exit_vehicle()
		_wasted = true
		_death_timer = 0.0
		is_firing = false
		is_aiming = false
		emit_signal("player_wasted")

func respawn_player(pos: Vector3) -> void:
	if driving_vehicle != null:
		exit_vehicle()
	_wasted = false
	_death_timer = 0.0
	hp = max_hp
	global_position = pos
	velocity = Vector3.ZERO
	if model_pivot:
		model_pivot.rotation = Vector3.ZERO
		model_pivot.position = Vector3.ZERO
	emit_signal("health_changed", hp, max_hp)

func _finish_enter_vehicle(veh: Node) -> void:
	if veh == null or driving_vehicle != null or _wasted:
		return
	veh.set_door_open(false)
	_action_state = ""
	_action_vehicle = null
	driving_vehicle = veh
	visible = true
	if model_pivot:
		model_pivot.scale = Vector3.ONE * 0.76
		model_pivot.position = Vector3(0.0, -0.56, 0.0)
		model_pivot.rotation = Vector3(0.0, 0.0, 0.0)
	global_transform = veh.get_driver_seat_transform()
	if col_shape:
		col_shape.disabled = true
	_sync_weapon_visibility()
	veh.set_driver(self)
	emit_signal("vehicle_changed", veh)

func enter_vehicle(veh: Node) -> void:
	if veh == null or driving_vehicle != null or _wasted or _action_state != "":
		return
	if is_sitting:
		stand_up()
	is_crouching = false
	is_sprinting = false
	is_aiming = false
	is_firing = false
	_action_vehicle = veh
	_action_target_pos = veh.get_door_approach_position()
	_action_target_yaw = veh.rotation.y - PI * 0.5
	_action_state = "walk_to_car"
	_action_timer = 0.0
	if col_shape:
		col_shape.disabled = true

func exit_vehicle() -> void:
	if driving_vehicle == null:
		return
	var veh: Node = driving_vehicle
	veh.set_door_open(true)
	var seat_pos: Vector3 = veh.get_driver_seat_transform().origin
	var exit_pos: Vector3 = veh.get_door_approach_position()
	var old_yaw: float = veh.rotation.y + PI
	veh.set_driver(null)
	driving_vehicle = null
	_action_vehicle = veh
	_action_state = "exit_car_anim"
	_action_timer = 0.0
	_action_target_yaw = old_yaw
	_car_exit_start = seat_pos
	_car_exit_end = exit_pos
	_car_door_closed_sent = false
	global_position = seat_pos
	velocity = Vector3.ZERO
	yaw = old_yaw
	target_yaw = old_yaw
	_car_tuck_y = -0.56
	if model_pivot:
		model_pivot.scale = Vector3.ONE * 0.76
		model_pivot.position = Vector3(0.0, _car_tuck_y, 0.0)
		model_pivot.rotation = Vector3(0.0, veh.rotation.y, 0.0)
	visible = true
	if col_shape:
		col_shape.disabled = true
	_sit_timer = 0.0
	_lie_timer = 0.0
	_sync_weapon_visibility()
	if camera:
		camera.current = true
	emit_signal("vehicle_changed", null)

func set_phone_state(using_phone: bool, calling: bool = false) -> void:
	is_using_phone = using_phone
	is_on_call = using_phone and calling
	if using_phone:
		is_sprinting = false
		is_aiming = false
		is_firing = false
		velocity.x = 0.0
		velocity.z = 0.0
	else:
		_phone_anim_timer = 0.0
	if hand_phone_node != null:
		hand_phone_node.visible = using_phone
		if is_on_call:
			hand_phone_node.position = Vector3(0.04, 0.05, 0.03)
			hand_phone_node.rotation_degrees = Vector3(0.0, 95.0, -10.0)
		else:
			hand_phone_node.position = Vector3(0.05, 0.04, 0.02)
			hand_phone_node.rotation_degrees = Vector3(12.0, 90.0, -78.0)
	if rifle_node != null and using_phone:
		rifle_node.visible = false
	if pistol_node != null and using_phone:
		pistol_node.visible = false
	if not using_phone:
		_sync_weapon_visibility()

func toggle_vehicle() -> void:
	if _action_state != "":
		return
	if driving_vehicle != null:
		exit_vehicle()
	elif nearby_vehicle != null:
		enter_vehicle(nearby_vehicle)

func _update_nearby_vehicle() -> void:
	nearby_vehicle = null
	if driving_vehicle != null:
		return
	var best_d := 3.35
	var p_xz := Vector2(global_position.x, global_position.z)
	for n in get_tree().get_nodes_in_group("vehicles"):
		if not is_instance_valid(n):
			continue
		var v: Node3D = n as Node3D
		if v == null:
			continue
		var d := p_xz.distance_to(Vector2(v.global_position.x, v.global_position.z))
		if d < best_d:
			best_d = d
			nearby_vehicle = v

func set_door_portal(pos: Vector3, lbl: String, scene_path: String) -> void:
	_has_door = true
	_door_pos = pos
	_door_label = lbl
	_door_scene = scene_path

func get_door_prompt() -> String:
	if not _has_door or is_sitting or driving_vehicle != null:
		return ""
	if Vector2(global_position.x, global_position.z).distance_to(Vector2(_door_pos.x, _door_pos.z)) < 1.85:
		return _door_label
	return ""

func enter_door() -> void:
	if get_door_prompt() != "" and _door_scene != "":
		Engine.time_scale = 1.0
		if door_requested.get_connections().size() > 0:
			emit_signal("door_requested", _door_scene)
		else:
			GameSettings.set_stage("Door -> " + _door_scene)
			get_tree().call_deferred("change_scene_to_file", _door_scene)

func toggle_crouch() -> void:
	if driving_vehicle != null:
		return
	if is_sitting:
		stand_up()
	is_crouching = not is_crouching
	if is_crouching:
		is_sprinting = false

func jump() -> void:
	if driving_vehicle != null:
		return
	if is_sitting:
		stand_up()
		return
	if is_crouching:
		is_crouching = false
	_jump_queued = true

func toggle_sit() -> void:
	if driving_vehicle != null or _action_state != "":
		return
	if is_sitting:
		stand_up()
	elif nearby_seat_idx != -1:
		var seat: Dictionary = SEATS[nearby_seat_idx]
		_action_seat_idx = nearby_seat_idx
		_action_target_pos = seat.get("exit", seat["sit_pos"])
		_action_target_yaw = float(seat["rot"])
		_action_state = "walk_to_seat"
		_action_timer = 0.0
		is_crouching = false
		is_sprinting = false
		is_aiming = false
		is_firing = false
		if col_shape:
			col_shape.disabled = true

func stand_up() -> void:
	if not is_sitting:
		return
	var seat: Dictionary = SEATS[active_seat_idx] if active_seat_idx >= 0 else {}
	is_sitting = false
	active_seat_idx = -1
	if seat.has("exit"):
		global_position = seat["exit"]
	_sit_timer = 0.0
	_lie_timer = 0.0
	_sync_weapon_visibility()
	if col_shape:
		col_shape.disabled = false

func start_sleep_sequence() -> void:
	is_crouching = false
	is_sprinting = false
	is_aiming = false
	is_firing = false
	is_sitting = true
	is_lying = true
	_sit_timer = 0.0
	_lie_timer = 0.0
	velocity = Vector3.ZERO
	_sync_weapon_visibility()
	if col_shape:
		col_shape.disabled = true

func can_sleep_here() -> bool:
	if is_sitting and active_seat_idx >= 0:
		return bool(SEATS[active_seat_idx].get("can_sleep", false))
	if nearby_seat_idx >= 0:
		return bool(SEATS[nearby_seat_idx].get("can_sleep", false))
	return false

func get_nearby_seat_name() -> String:
	if is_sitting:
		return "ВСТАТЬ"
	if nearby_seat_idx >= 0 and nearby_seat_idx < SEATS.size():
		return "СЕСТЬ (" + str(SEATS[nearby_seat_idx]["name"]) + ")"
	return ""

func _update_nearby_seat() -> void:
	nearby_seat_idx = -1
	var best_d := 1.75
	var p_xz := Vector2(global_position.x, global_position.z)
	for i in range(SEATS.size()):
		var sp: Vector3 = SEATS[i]["sit_pos"]
		var d := p_xz.distance_to(Vector2(sp.x, sp.z))
		if d < best_d:
			best_d = d
			nearby_seat_idx = i

func _physics_process(delta: float) -> void:
	if not _aligned:
		_align_feet()

	if _intro_timer > 0.0:
		_intro_timer = maxf(0.0, _intro_timer - delta)
	if _land_timer > 0.0:
		_land_timer = maxf(0.0, _land_timer - delta)
	if _shoot_anim_timer > 0.0:
		_shoot_anim_timer = maxf(0.0, _shoot_anim_timer - delta)
	if _fire_cd > 0.0:
		_fire_cd = maxf(0.0, _fire_cd - delta)
	if _draw_timer > 0.0:
		_draw_timer = maxf(0.0, _draw_timer - delta)
	if _punch_timer > 0.0:
		_punch_timer = maxf(0.0, _punch_timer - delta)
	if _combo_window > 0.0:
		_combo_window = maxf(0.0, _combo_window - delta)
	if _recoil_kick > 0.0:
		_recoil_kick = maxf(0.0, _recoil_kick - delta * 8.0)
	if pistol_slide:
		pistol_slide.position.z = _pistol_slide_base_z - (_recoil_kick * 0.032 if weapon_id == 2 else 0.0)
	if pistol_mag_node:
		var mag_drop := sin(clampf(_reload_timer / 1.05, 0.0, 1.0) * PI) * 0.14 if (is_reloading and weapon_id == 2) else 0.0
		pistol_mag_node.position.y = _pistol_mag_base_y - mag_drop
	if _cam_shake > 0.0:
		_cam_shake = maxf(0.0, _cam_shake - delta * 0.35)

	if _muzzle_timer > 0.0:
		_muzzle_timer -= delta
		if _muzzle_timer <= 0.0:
			if muzzle_light: muzzle_light.visible = false
			if muzzle_mesh: muzzle_mesh.visible = false
			if pistol_muzzle_light: pistol_muzzle_light.visible = false
			if pistol_muzzle_mesh: pistol_muzzle_mesh.visible = false

	if driving_vehicle != null:
		if not is_instance_valid(driving_vehicle):
			driving_vehicle = null
			visible = true
			if col_shape: col_shape.disabled = false
			if camera: camera.current = true
			emit_signal("vehicle_changed", null)
		else:
			global_transform = driving_vehicle.get_driver_seat_transform()
			velocity = Vector3.ZERO
			if model_pivot:
				model_pivot.scale = Vector3.ONE * 0.76
				model_pivot.position = Vector3(0.0, -0.56, 0.0)
				model_pivot.rotation = Vector3(0.0, 0.0, 0.0)
			var dw := clampf(delta * 14.0, 0.0, 1.0)
			var st: float = float(driving_vehicle.get("_steer_angle")) if driving_vehicle.get("_steer_angle") != null else 0.0
			_set_bone_quat("GLTF_created_0_rootJoint", rest_rot.get("GLTF_created_0_rootJoint", Quaternion.IDENTITY), dw)
			_set_bone_quat("ValveBiped.Bip01_L_Clavicle_27", rest_rot.get("ValveBiped.Bip01_L_Clavicle_27", Quaternion.IDENTITY), dw)
			_set_bone_quat("ValveBiped.Bip01_R_Clavicle_50", rest_rot.get("ValveBiped.Bip01_R_Clavicle_50", Quaternion.IDENTITY), dw)
			_set_bone("ValveBiped.Bip01_Spine_54", Vector3(0.0, 0.0, -0.08), dw)
			_set_bone("ValveBiped.Bip01_Head1_29", Vector3(st * 0.14, 0.0, 0.02), dw)
			_set_bone("ValveBiped.Bip01_L_Thigh_3", Vector3(0.0, 0.0, -1.42), dw)
			_set_bone("ValveBiped.Bip01_R_Thigh_7", Vector3(0.0, 0.0, -1.42), dw)
			_set_bone("ValveBiped.Bip01_L_Calf_2", Vector3(0.0, 0.0, 1.32), dw)
			_set_bone("ValveBiped.Bip01_R_Calf_6", Vector3(0.0, 0.0, 1.32), dw)
			_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(0.0, 0.42, -0.82 + st * 0.18), dw)
			_set_bone("ValveBiped.Bip01_R_UpperArm_49", Vector3(0.0, -0.42, -0.82 - st * 0.18), dw)
			_set_bone("ValveBiped.Bip01_L_Forearm_25", Vector3(0.0, 0.0, -0.52), dw)
			_set_bone("ValveBiped.Bip01_R_Forearm_48", Vector3(0.0, 0.0, -0.52), dw)
			return

	if is_reloading:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			is_reloading = false
			if weapon_id == 2:
				var need := 12 - pistol_mag
				var take := mini(need, pistol_reserve)
				pistol_mag += take
				pistol_reserve -= take
			else:
				var need := 30 - ammo_mag
				var take := mini(need, ammo_reserve)
				ammo_mag += take
				ammo_reserve -= take
			_emit_current_ammo()

	if is_firing and (weapon_id == 1 or weapon_id == 2) and _fire_cd <= 0.0:
		_fire_rifle()

	_update_nearby_seat()
	_update_nearby_vehicle()

	var input_vec := move_input
	if input_vec.length() < 0.08:
		input_vec = Vector2(
			Input.get_action_strength("ui_right") - Input.get_action_strength("ui_left"),
			Input.get_action_strength("ui_down") - Input.get_action_strength("ui_up")
		)

	if _wasted:
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		else:
			velocity.y = 0.0
		velocity.x = move_toward(velocity.x, 0.0, 6.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 6.0 * delta)
		move_and_slide()
		_death_timer = minf(AnimLibrary.DEATH_DURATION, _death_timer + delta)
		var du := clampf(_death_timer / maxf(0.05, AnimLibrary.DEATH_DURATION), 0.0, 1.0)
		if model_pivot:
			model_pivot.rotation.x = lerp(model_pivot.rotation.x, 0.0, delta * 12.0)
			model_pivot.rotation.z = lerp(model_pivot.rotation.z, 0.0, delta * 12.0)
			var dy := AnimLibrary.sample_float(AnimLibrary.JASON_DEATH_HIPS_DY, du)
			if absf(dy) < 0.01:
				var fall_u := smoothstep(0.22, 0.78, du)
				dy = -0.72 * fall_u
			model_pivot.position.y = lerp(model_pivot.position.y, dy, delta * 14.0)
		var dw := clampf(delta * 16.0, 0.0, 1.0)
		for bn in AnimLibrary.JASON_DEATH.keys():
			_set_bone_quat(bn, AnimLibrary.sample_quat(AnimLibrary.JASON_DEATH, bn, du), dw)
		return

	if cutscene_lock:
		cur_speed = Vector2(velocity.x, velocity.z).length()
		_animate_jason(delta)
		return

	if is_using_phone and driving_vehicle == null and _action_state == "":
		velocity.x = 0.0
		velocity.z = 0.0
		cur_speed = 0.0
		_animate_jason(delta)
		return

	if _action_state != "":
		_action_timer += delta
		if _action_state == "walk_to_seat":
			var to_s := _action_target_pos - global_position
			to_s.y = 0.0
			if to_s.length() > 0.14 and _action_timer < 1.8:
				var dir := to_s.normalized()
				global_position += dir * minf(WALK_SPEED * 1.15 * delta, to_s.length())
				model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, atan2(-dir.x, -dir.z), delta * 12.0)
				cur_speed = WALK_SPEED
			else:
				_action_state = ""
				active_seat_idx = _action_seat_idx
				is_sitting = true
				_sit_timer = 0.0
				_lie_timer = 0.0
				cur_speed = 0.0
				_sync_weapon_visibility()
		elif _action_state == "walk_to_car":
			if not is_instance_valid(_action_vehicle):
				_action_state = ""
				if col_shape: col_shape.disabled = false
			else:
				# Compute safe steering target AROUND the pickup body so Jason never clips through it
				var goal: Vector3 = _action_target_pos
				var local_j: Vector3 = _action_vehicle.to_local(global_position)
				if local_j.x > -1.35 and local_j.z > -3.15 and local_j.z < 3.45:
					# On passenger side or inside footprint: route around the front (-Z) or rear (+Z) bumper
					var detour_z: float = -3.45 if local_j.z < 0.2 else 3.85
					var detour_x: float = -1.95 if absf(local_j.z - detour_z) < 1.2 else local_j.x
					goal = _action_vehicle.to_global(Vector3(detour_x, 0.0, detour_z))
				var to_c: Vector3 = goal - global_position
				to_c.y = 0.0
				var dist_door: float = Vector2(global_position.x - _action_target_pos.x, global_position.z - _action_target_pos.z).length()
				if dist_door > 0.26 and _action_timer < 4.5:
					var dir: Vector3 = to_c.normalized() if to_c.length() > 0.01 else Vector3.ZERO
					global_position += dir * minf(JOG_SPEED * 0.85 * delta, to_c.length())
					if dir.length() > 0.01:
						model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, atan2(-dir.x, -dir.z), delta * 12.0)
					cur_speed = WALK_SPEED * 1.35
				else:
					_action_state = "enter_car_anim"
					_action_timer = 0.0
					_car_door_closed_sent = false
					cur_speed = 0.0
					_action_vehicle.set_door_open(true)
					if _action_vehicle.has_method("begin_boarding_camera"):
						_action_vehicle.begin_boarding_camera()
		elif _action_state == "enter_car_anim":
			var u := clampf(_action_timer / ENTER_CAR_PLAY_TIME, 0.0, 1.0)
			cur_speed = 0.0
			if is_instance_valid(_action_vehicle):
				var seat_p: Vector3 = _action_vehicle.get_driver_seat_transform().origin
				var slide_u := clampf((u - 0.30) / 0.46, 0.0, 1.0)
				var ease_u := slide_u * slide_u * (3.0 - 2.0 * slide_u)
				var duck_u := clampf((u - 0.16) / 0.48, 0.0, 1.0)
				var duck_e := duck_u * duck_u * (3.0 - 2.0 * duck_u)
				global_position = _action_target_pos.lerp(seat_p, ease_u)
				_car_tuck_y = lerpf(0.0, -0.56, duck_e)
				if model_pivot:
					model_pivot.scale = Vector3.ONE * lerpf(1.0, 0.76, duck_e)
				var sit_yaw: float = _action_vehicle.rotation.y
				model_pivot.rotation.y = lerp_angle(_action_target_yaw, sit_yaw, ease_u)
				if u >= 0.80 and not _car_door_closed_sent:
					_car_door_closed_sent = true
					_action_vehicle.set_door_open(false)
			if u >= 1.0:
				_car_tuck_y = -0.56
				_finish_enter_vehicle(_action_vehicle)
		elif _action_state == "exit_car_anim":
			var u := clampf(_action_timer / EXIT_CAR_PLAY_TIME, 0.0, 1.0)
			cur_speed = 0.0
			var step_u := clampf((u - 0.12) / 0.56, 0.0, 1.0)
			var ease_u := step_u * step_u * (3.0 - 2.0 * step_u)
			var stand_u := clampf((u - 0.28) / 0.50, 0.0, 1.0)
			var stand_e := stand_u * stand_u * (3.0 - 2.0 * stand_u)
			global_position = _car_exit_start.lerp(_car_exit_end, ease_u)
			_car_tuck_y = lerpf(-0.56, 0.0, stand_e)
			if model_pivot:
				model_pivot.scale = Vector3.ONE * lerpf(0.76, 1.0, stand_e)
			if is_instance_valid(_action_vehicle):
				model_pivot.rotation.y = lerp_angle(_action_vehicle.rotation.y, _action_target_yaw, ease_u)
				if u >= 0.78 and not _car_door_closed_sent:
					_car_door_closed_sent = true
					_action_vehicle.set_door_open(false)
			if u >= 1.0:
				if is_instance_valid(_action_vehicle):
					_action_vehicle.set_door_open(false)
				_action_vehicle = null
				_action_state = ""
				_action_timer = 0.0
				_car_tuck_y = 0.0
				if model_pivot:
					model_pivot.scale = Vector3.ONE
					model_pivot.position = Vector3.ZERO
					model_pivot.rotation = Vector3(0.0, _action_target_yaw, 0.0)
				if col_shape:
					col_shape.disabled = false
				_sync_weapon_visibility()
		elif _action_state == "open_car_door":
			# Reference 00:19: left hand pulls handle open while torso leans back slightly
			model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, _action_target_yaw, delta * 12.0)
			cur_speed = 0.0
			var dw_o: float = clampf(delta * 12.0, 0.0, 1.0)
			var pull_p: float = clampf(_action_timer / 0.68, 0.0, 1.0)
			_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(0.0, 0.25 - pull_p * 0.45, -1.08), dw_o)
			_set_bone("ValveBiped.Bip01_L_Forearm_25", Vector3(0.0, 0.0, -0.22 - pull_p * 0.52), dw_o)
			_set_bone("ValveBiped.Bip01_Spine_54", Vector3(0.0, -0.12 * pull_p, -0.06 * pull_p), dw_o)
			_set_bone("ValveBiped.Bip01_Head1_29", Vector3(-0.14, 0.0, 0.08), dw_o)
			if _action_timer >= 0.68:
				_action_state = "climb_in_car"
				_action_timer = 0.0
		elif _action_state == "climb_in_car":
			# Reference 00:20-00:21: duck head under roof, step right leg in, slide onto seat, pull door shut
			var p_t: float = clampf(_action_timer / 0.62, 0.0, 1.0)
			var ease_t: float = p_t * p_t * (3.0 - 2.0 * p_t)
			if is_instance_valid(_action_vehicle):
				var seat_p: Vector3 = _action_vehicle.get_driver_seat_transform().origin
				var hop_y: float = sin(p_t * PI) * 0.14
				var lerp_p: Vector3 = _action_target_pos.lerp(seat_p, ease_t)
				global_position = Vector3(lerp_p.x, lerp_p.y + hop_y, lerp_p.z)
				# Rotate smoothly from facing door -> facing windshield (-Z)
				var sit_yaw: float = _action_vehicle.rotation.y
				model_pivot.rotation.y = lerp_angle(_action_target_yaw, sit_yaw, ease_t)
			var dw_c: float = clampf(delta * 13.0, 0.0, 1.0)
			var duck: float = sin(p_t * PI) * 0.48
			_set_bone("ValveBiped.Bip01_Spine_54", Vector3(0.0, 0.0, duck), dw_c)
			_set_bone("ValveBiped.Bip01_Head1_29", Vector3(0.0, 0.0, duck * 0.45), dw_c)
			_set_bone("ValveBiped.Bip01_R_Thigh_7", Vector3(0.0, 0.0, -1.42), dw_c)
			_set_bone("ValveBiped.Bip01_L_Thigh_3", Vector3(0.0, 0.0, -0.55 - ease_t * 0.85), dw_c)
			_set_bone("ValveBiped.Bip01_R_Calf_6", Vector3(0.0, 0.0, 1.32), dw_c)
			_set_bone("ValveBiped.Bip01_L_Calf_2", Vector3(0.0, 0.0, 0.65 + ease_t * 0.65), dw_c)
			# Reach left arm back to close door near end of slide-in
			if p_t > 0.55:
				_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(0.0, 0.55, -0.82), dw_c)
				_set_bone("ValveBiped.Bip01_L_Forearm_25", Vector3(0.0, 0.0, -0.45), dw_c)
			if _action_timer >= 0.62:
				_finish_enter_vehicle(_action_vehicle)
				return
		_update_gta_camera(delta)
		_animate_jason(delta)
		return

	if is_sitting:
		if input_vec.length() > 0.45:
			stand_up()
		else:
			var seat: Dictionary = SEATS[active_seat_idx]
			global_position = global_position.lerp(seat["sit_pos"], delta * 10.0)
			model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, seat["rot"], delta * 10.0)
			cur_speed = 0.0
			_update_gta_camera(delta)
			_animate_jason(delta)
			return

	if _jump_queued:
		_jump_queued = false
		if is_on_floor():
			velocity.y = JUMP_VELOCITY

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		if not _was_on_floor:
			_land_timer = 0.26
			if step_audio:
				step_audio.volume_db = -8.0
				step_audio.pitch_scale = 0.85
				step_audio.play()
		if velocity.y < 0.0:
			velocity.y = 0.0
	_was_on_floor = is_on_floor()

	var mag := clampf(input_vec.length(), 0.0, 1.0)
	var cam_basis := Basis(Vector3.UP, yaw)
	var move_dir := cam_basis * Vector3(input_vec.x, 0.0, input_vec.y)
	move_dir.y = 0.0

	var combat_aim := is_aiming or is_firing
	var target_spd := 0.0
	if mag > 0.10 and move_dir.length() > 0.05:
		move_dir = move_dir.normalized()
		if is_crouching:
			target_spd = CROUCH_SPEED
			stamina = minf(1.0, stamina + delta * 0.25)
		elif combat_aim:
			target_spd = AIM_SPEED
			stamina = minf(1.0, stamina + delta * 0.2)
		elif is_sprinting and stamina > 0.05:
			target_spd = SPRINT_SPEED
			stamina = maxf(0.0, stamina - delta * 0.22)
		elif mag > 0.62:
			target_spd = JOG_SPEED
			stamina = minf(1.0, stamina + delta * 0.15)
		else:
			target_spd = WALK_SPEED
			stamina = minf(1.0, stamina + delta * 0.22)

		var target_ang := yaw if combat_aim else atan2(-move_dir.x, -move_dir.z)
		model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, target_ang, delta * 12.0)
		var _spd_mult: float = GameSettings.get_speed_mult(0)
		velocity.x = move_dir.x * target_spd * _spd_mult
		velocity.z = move_dir.z * target_spd * _spd_mult
	else:
		if combat_aim:
			model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, yaw, delta * 18.0)
		stamina = minf(1.0, stamina + delta * 0.30)
		velocity.x = move_toward(velocity.x, 0.0, 10.5 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 10.5 * delta)

	cur_speed = Vector2(velocity.x, velocity.z).length()
	if is_using_phone and is_sprinting and cur_speed > 3.6 and driving_vehicle == null:
		set_phone_state(false, false)
	move_and_slide()
	_update_gta_camera(delta)
	_animate_jason(delta)

func _update_gta_camera(delta: float) -> void:
	yaw = lerp_angle(yaw, target_yaw, delta * 15.0)
	pitch = lerp(pitch, target_pitch, delta * 15.0)
	cam_pivot.rotation = Vector3(pitch, yaw, 0.0)

	var aim_cam := is_aiming or is_firing
	var target_y := 0.98 if is_sitting else (1.16 if is_crouching else (1.64 if aim_cam else 1.62))
	var desired_len := 0.0 if is_first_person else ((1.40 if weapon_id == 1 else 1.56) if aim_cam else (1.82 if is_sitting else (1.90 if cur_speed < 0.2 else (2.02 if cur_speed < 2.2 else 2.22))))
	var desired_pivot_x := 0.62 if aim_cam else 0.30
	var desired_x := 0.52 if aim_cam else 0.36
	var desired_fov := (54.0 if aim_cam else 68.0) if is_first_person else ((41.0 if weapon_id == 1 else 44.0) if aim_cam else (53.0 if is_sprinting and cur_speed > 3.5 else 48.0))

	if _intro_timer > 0.0:
		cam_pivot.position.y = lerp(cam_pivot.position.y, target_y, delta * 3.2)
		spring_arm.spring_length = lerp(spring_arm.spring_length, desired_len, delta * 3.2)
	else:
		cam_pivot.position.y = lerp(cam_pivot.position.y, target_y, delta * 9.0)
		spring_arm.spring_length = lerp(spring_arm.spring_length, desired_len, delta * 7.0)
	cam_pivot.position.x = lerp(cam_pivot.position.x, desired_pivot_x, delta * 10.0)
	var shake_x := randf_range(-_cam_shake, _cam_shake) if _cam_shake > 0.0 else 0.0
	var shake_y := randf_range(-_cam_shake, _cam_shake) if _cam_shake > 0.0 else 0.0
	camera.position.x = lerp(camera.position.x, 0.0 if is_first_person else desired_x, delta * 10.0) + shake_x
	camera.position.y = shake_y
	camera.fov = lerp(camera.fov, desired_fov, delta * 8.0)

func _set_bone(bn: String, euler_delta: Vector3, weight: float = 0.25) -> void:
	var idx: int = bone_idx.get(bn, -1)
	if idx == -1 or skel == null:
		return
	var rq: Quaternion = rest_rot.get(bn, Quaternion.IDENTITY)
	var target_q := rq * Quaternion.from_euler(euler_delta)
	var cur_q := skel.get_bone_pose_rotation(idx)
	skel.set_bone_pose_rotation(idx, cur_q.slerp(target_q, weight))

func _slerp_short(a: Quaternion, b: Quaternion, t: float) -> Quaternion:
	var qa := a.normalized()
	var qb := b.normalized()
	if qa.dot(qb) < 0.0:
		qb = -qb
	return qa.slerp(qb, t)

func _set_bone_quat(bn: String, target_q: Quaternion, weight: float = 0.25) -> void:
	if _is_alex_model:
		return
	var idx: int = bone_idx.get(bn, -1)
	if idx == -1 or skel == null:
		return
	var cur_q := skel.get_bone_pose_rotation(idx)
	skel.set_bone_pose_rotation(idx, _slerp_short(cur_q, target_q, weight))

func _animate_alex(delta: float) -> void:
	var w := clampf(delta * 14.0, 0.0, 1.0)
	var t := Time.get_ticks_msec() * 0.001
	var moving := cur_speed > 0.20
	var run_ratio := clampf((cur_speed - WALK_SPEED) / maxf(0.1, SPRINT_SPEED - WALK_SPEED), 0.0, 1.0) if (moving and not is_crouching) else 0.0

	# Use built-in Alex boxing animation during unarmed punches if available
	if _alex_anim_player != null and _punch_timer > 0.0 and weapon_id == 0:
		var clip := "box_01" if (_punch_combo % 2 == 0) else "box_02"
		if _alex_anim_player.has_animation(clip) and _alex_anim_player.current_animation != clip:
			_alex_anim_player.play(clip, 0.08)
		return
	elif _alex_anim_player != null and _alex_anim_player.is_playing():
		_alex_anim_player.stop()

	var breath := sin(t * 2.1) * 0.025
	_set_bone("ValveBiped.Bip01_Spine_54", Vector3(breath + (0.12 * run_ratio if moving else 0.0), 0.0, 0.0), w)
	_set_bone("ValveBiped.Bip01_Spine1_53", Vector3(breath * 0.8 + (0.08 if is_crouching else 0.0), 0.0, 0.0), w)
	_set_bone("ValveBiped.Bip01_Head1_29", Vector3(-breath * 0.5, 0.0, 0.0), w)

	if _wasted:
		_set_bone("ValveBiped.Bip01_Pelvis_86", Vector3(-1.35, 0.0, 0.0), w)
		return

	if driving_vehicle != null:
		_set_bone("ValveBiped.Bip01_L_Thigh_3", Vector3(-1.25, 0.0, 0.0), w)
		_set_bone("ValveBiped.Bip01_R_Thigh_7", Vector3(-1.25, 0.0, 0.0), w)
		_set_bone("ValveBiped.Bip01_L_Calf_2", Vector3(1.15, 0.0, 0.0), w)
		_set_bone("ValveBiped.Bip01_R_Calf_6", Vector3(1.15, 0.0, 0.0), w)
		_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(-0.75, 0.0, -0.25), w)
		_set_bone("ValveBiped.Bip01_R_UpperArm_49", Vector3(-0.75, 0.0, 0.25), w)
		return

	if moving:
		var freq := lerpf(6.5, 11.5, run_ratio)
		var ph := t * freq
		var leg_amp := lerpf(0.45, 0.88, run_ratio)
		var arm_amp := lerpf(0.35, 0.78, run_ratio)
		_set_bone("ValveBiped.Bip01_L_Thigh_3", Vector3(sin(ph) * leg_amp, 0.0, 0.0), w)
		_set_bone("ValveBiped.Bip01_R_Thigh_7", Vector3(-sin(ph) * leg_amp, 0.0, 0.0), w)
		_set_bone("ValveBiped.Bip01_L_Calf_2", Vector3(maxf(0.0, -cos(ph)) * leg_amp * 0.9, 0.0, 0.0), w)
		_set_bone("ValveBiped.Bip01_R_Calf_6", Vector3(maxf(0.0, cos(ph)) * leg_amp * 0.9, 0.0, 0.0), w)
		if weapon_id == 0 and not is_aiming and not is_firing:
			_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(-sin(ph) * arm_amp, 0.0, -0.15), w)
			_set_bone("ValveBiped.Bip01_R_UpperArm_49", Vector3(sin(ph) * arm_amp, 0.0, 0.15), w)
			_set_bone("ValveBiped.Bip01_L_Forearm_25", Vector3(-0.35 - 0.25 * run_ratio, 0.0, 0.0), w)
			_set_bone("ValveBiped.Bip01_R_Forearm_48", Vector3(-0.35 - 0.25 * run_ratio, 0.0, 0.0), w)
	else:
		_set_bone("ValveBiped.Bip01_L_Thigh_3", Vector3(0.0, 0.0, 0.0), w)
		_set_bone("ValveBiped.Bip01_R_Thigh_7", Vector3(0.0, 0.0, 0.0), w)
		_set_bone("ValveBiped.Bip01_L_Calf_2", Vector3(0.0, 0.0, 0.0), w)
		_set_bone("ValveBiped.Bip01_R_Calf_6", Vector3(0.0, 0.0, 0.0), w)
		if weapon_id == 0 and not is_aiming and not is_firing:
			_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(0.0, 0.0, -0.12), w)
			_set_bone("ValveBiped.Bip01_R_UpperArm_49", Vector3(0.0, 0.0, 0.12), w)
			_set_bone("ValveBiped.Bip01_L_Forearm_25", Vector3(-0.18, 0.0, 0.0), w)
			_set_bone("ValveBiped.Bip01_R_Forearm_48", Vector3(-0.18, 0.0, 0.0), w)

	if weapon_id != 0 or is_aiming or is_firing or _shoot_anim_timer > 0.0:
		var kick := -0.14 if (_shoot_anim_timer > 0.0) else 0.0
		_set_bone("ValveBiped.Bip01_R_UpperArm_49", Vector3(-1.35 + kick, 0.0, 0.08), w)
		_set_bone("ValveBiped.Bip01_R_Forearm_48", Vector3(-0.18, 0.0, 0.0), w)
		_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(-1.15, 0.35, -0.18), w)
		_set_bone("ValveBiped.Bip01_L_Forearm_25", Vector3(-0.55, 0.0, 0.0), w)

func _animate_jason(delta: float) -> void:
	if skel == null:
		return
	if _is_alex_model:
		_animate_alex(delta)
		return

	var w := clampf(delta * 16.0, 0.0, 1.0)
	var t := Time.get_ticks_msec() * 0.001
	var breath := sin(t * 2.1) * 0.025
	var idle_sway := sin(t * 1.15) * 0.032

	var moving := cur_speed > 0.20
	var airborne := not is_on_floor() and not is_sitting and not is_lying
	var run_ratio := clampf((cur_speed - WALK_SPEED) / (SPRINT_SPEED - WALK_SPEED), 0.0, 1.0) if (moving and not is_crouching) else 0.0

	var hips_bob := 0.0
	if moving and is_on_floor() and not is_crouching and not is_sitting and not is_lying:
		var cycle_dur := lerpf(AnimLibrary.WALK_DURATION, AnimLibrary.RUN_DURATION, run_ratio)
		var rate := lerpf(1.0, 1.15, run_ratio) / cycle_dur
		_prev_walk_u = _walk_u
		_walk_u = fmod(_walk_u + delta * rate, 1.0)
		var walk_bob := AnimLibrary.sample_float(AnimLibrary.JASON_WALK_HIPS_DY, _walk_u) * 0.65
		var run_bob := AnimLibrary.sample_float(AnimLibrary.JASON_RUN_HIPS_DY, _walk_u) * 0.75
		hips_bob = lerpf(walk_bob, run_bob, run_ratio)
		if (_prev_walk_u < 0.08 and _walk_u >= 0.08) or (_prev_walk_u < 0.58 and _walk_u >= 0.58):
			if step_audio:
				step_audio.volume_db = -10.0
				step_audio.pitch_scale = randf_range(0.92, 1.08)
				step_audio.play()
	elif not airborne and _land_timer > 0.0 and not moving and not is_crouching:
		var land_u := clampf(1.0 - (_land_timer / 0.26), 0.0, 1.0)
		hips_bob = AnimLibrary.sample_float(AnimLibrary.JASON_JUMP_LAND_HIPS_DY, land_u) * 0.55

	# 0. CAR ENTER / EXIT ANIMATION (Mixamo baked)
	if _action_state == "enter_car_anim":
		var u_en := clampf(_action_timer / ENTER_CAR_PLAY_TIME, 0.0, 1.0)
		var dy_en := AnimLibrary.sample_float(AnimLibrary.JASON_ENTER_CAR_HIPS_DY, u_en)
		model_pivot.position.y = lerp(model_pivot.position.y, _car_tuck_y + dy_en * 0.25, delta * 14.0)
		model_pivot.rotation.x = lerp(model_pivot.rotation.x, 0.0, delta * 12.0)
		var bw_en := clampf(delta * 18.0, 0.0, 1.0)
		for bn in AnimLibrary.JASON_ENTER_CAR.keys():
			_set_bone_quat(bn, AnimLibrary.sample_quat(AnimLibrary.JASON_ENTER_CAR, bn, u_en), bw_en)
		return
	elif _action_state == "exit_car_anim":
		var u_ex := clampf(_action_timer / EXIT_CAR_PLAY_TIME, 0.0, 1.0)
		var dy_ex := AnimLibrary.sample_float(AnimLibrary.JASON_EXIT_CAR_HIPS_DY, u_ex)
		model_pivot.position.y = lerp(model_pivot.position.y, _car_tuck_y + dy_ex * 0.25, delta * 14.0)
		model_pivot.rotation.x = lerp(model_pivot.rotation.x, 0.0, delta * 12.0)
		var bw_ex := clampf(delta * 18.0, 0.0, 1.0)
		for bn in AnimLibrary.JASON_EXIT_CAR.keys():
			_set_bone_quat(bn, AnimLibrary.sample_quat(AnimLibrary.JASON_EXIT_CAR, bn, u_ex), bw_ex)
		return
	elif _action_state == "open_car_door":
		model_pivot.position.y = lerp(model_pivot.position.y, 0.0, delta * 10.0)
		model_pivot.rotation.x = lerp(model_pivot.rotation.x, 0.0, delta * 10.0)
		var reach := sin(clampf(_action_timer / 0.42, 0.0, 1.0) * PI)
		_set_bone_quat("GLTF_created_0_rootJoint", rest_rot.get("GLTF_created_0_rootJoint", Quaternion.IDENTITY), w)
		_set_bone("ValveBiped.Bip01_Spine_54", Vector3(0.0, 0.0, -0.14 * reach), w)
		_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(0.0, 0.35, -0.95 * reach - 0.15), w * 1.4)
		_set_bone("ValveBiped.Bip01_L_Forearm_25", Vector3(0.0, 0.0, -0.45 * reach), w * 1.4)
		_set_bone("ValveBiped.Bip01_R_UpperArm_49", Vector3(0.0, -0.52, -0.05), w)
		_set_bone("ValveBiped.Bip01_R_Forearm_48", Vector3(0.0, 0.0, -0.20), w)
		return
	elif _action_state == "climb_in_car":
		var cu := clampf(_action_timer / 0.48, 0.0, 1.0)
		model_pivot.position.y = lerp(model_pivot.position.y, -0.46 * cu, delta * 12.0)
		_set_bone("ValveBiped.Bip01_Spine_54", Vector3(0.0, 0.0, -0.22), w)
		_set_bone("ValveBiped.Bip01_L_Thigh_3", Vector3(0.0, 0.0, -1.25 * cu), w)
		_set_bone("ValveBiped.Bip01_R_Thigh_7", Vector3(0.0, 0.0, -1.05 * cu), w)
		_set_bone("ValveBiped.Bip01_L_Calf_2", Vector3(0.0, 0.0, 1.22 * cu), w)
		_set_bone("ValveBiped.Bip01_R_Calf_6", Vector3(0.0, 0.0, 1.15 * cu), w)
		_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(0.0, 0.48, -0.52), w)
		_set_bone("ValveBiped.Bip01_R_UpperArm_49", Vector3(0.0, -0.48, -0.52), w)
		return

	# 0.5. PHONE TEXTING / CALLING ANIMATION (Mixamo baked)
	if is_using_phone and driving_vehicle == null and _action_state == "":
		_phone_anim_timer += delta
		var bw_ph := clampf(delta * 14.0, 0.0, 1.0)
		if is_on_call:
			var u_call := fposmod(_phone_anim_timer, AnimLibrary.TALK_PHONE_DURATION) / maxf(0.05, AnimLibrary.TALK_PHONE_DURATION)
			var dy_call := AnimLibrary.sample_float(AnimLibrary.JASON_TALK_PHONE_HIPS_DY, u_call)
			model_pivot.position.y = lerp(model_pivot.position.y, dy_call, delta * 10.0)
			for bn in AnimLibrary.JASON_TALK_PHONE.keys():
				_set_bone_quat(bn, AnimLibrary.sample_quat(AnimLibrary.JASON_TALK_PHONE, bn, u_call), bw_ph)
		else:
			var u_txt := fposmod(_phone_anim_timer, AnimLibrary.TEXTING_DURATION) / maxf(0.05, AnimLibrary.TEXTING_DURATION)
			var dy_txt := AnimLibrary.sample_float(AnimLibrary.JASON_TEXTING_HIPS_DY, u_txt)
			model_pivot.position.y = lerp(model_pivot.position.y, dy_txt, delta * 10.0)
			for bn in AnimLibrary.JASON_TEXTING.keys():
				_set_bone_quat(bn, AnimLibrary.sample_quat(AnimLibrary.JASON_TEXTING, bn, u_txt), bw_ph)
		if hand_phone_node != null and hand_phone_node.visible:
			if is_on_call:
				hand_phone_node.rotation_degrees = Vector3(sin(_phone_anim_timer * 2.1) * 1.4, 95.0, -10.0 + cos(_phone_anim_timer * 1.7) * 1.1)
			else:
				hand_phone_node.rotation_degrees = Vector3(12.0 + sin(_phone_anim_timer * 3.4) * 1.8, 90.0 + cos(_phone_anim_timer * 2.3) * 1.2, -78.0 + sin(_phone_anim_timer * 2.8) * 1.0)
		return

	# 1. LYING DOWN SEQUENCE (user Mixamo Stand To Sit -> Lying Down)
	if is_lying:
		var sw_w := clampf(delta * 16.0, 0.0, 1.0)
		if _sit_timer < AnimLibrary.SIT_DURATION:
			_sit_timer = minf(AnimLibrary.SIT_DURATION, _sit_timer + delta)
			var su := clampf(_sit_timer / maxf(0.05, AnimLibrary.SIT_DURATION), 0.0, 1.0)
			var s_dy := AnimLibrary.sample_float(AnimLibrary.JASON_SIT_HIPS_DY, su)
			model_pivot.position.y = lerp(model_pivot.position.y, s_dy, delta * 12.0)
			model_pivot.rotation.x = lerp(model_pivot.rotation.x, 0.0, delta * 12.0)
			for bn in AnimLibrary.JASON_SIT.keys():
				_set_bone_quat(bn, AnimLibrary.sample_quat(AnimLibrary.JASON_SIT, bn, su), sw_w)
		else:
			_lie_timer = minf(AnimLibrary.LIE_DURATION, _lie_timer + delta)
			var lu := clampf(_lie_timer / maxf(0.05, AnimLibrary.LIE_DURATION), 0.0, 1.0)
			var l_dy := AnimLibrary.sample_float(AnimLibrary.JASON_LIE_HIPS_DY, lu)
			model_pivot.position.y = lerp(model_pivot.position.y, l_dy, delta * 12.0)
			model_pivot.rotation.x = lerp(model_pivot.rotation.x, 0.0, delta * 12.0)
			for bn in AnimLibrary.JASON_LIE_DOWN.keys():
				_set_bone_quat(bn, AnimLibrary.sample_quat(AnimLibrary.JASON_LIE_DOWN, bn, lu), sw_w)
		return

	# 2. SITTING POSE (user Mixamo Stand To Sit.fbx)
	if is_sitting:
		_sit_timer = minf(AnimLibrary.SIT_DURATION, _sit_timer + delta)
		var su := clampf(_sit_timer / maxf(0.05, AnimLibrary.SIT_DURATION), 0.0, 1.0)
		var s_dy := AnimLibrary.sample_float(AnimLibrary.JASON_SIT_HIPS_DY, su)
		model_pivot.position.y = lerp(model_pivot.position.y, s_dy, delta * 12.0)
		model_pivot.rotation.x = lerp(model_pivot.rotation.x, 0.0, delta * 12.0)
		var sw_w := clampf(delta * 16.0, 0.0, 1.0)
		for bn in AnimLibrary.JASON_SIT.keys():
			_set_bone_quat(bn, AnimLibrary.sample_quat(AnimLibrary.JASON_SIT, bn, su), sw_w)
		return

	var target_pivot_y := -0.34 if is_crouching else hips_bob
	model_pivot.position.y = lerp(model_pivot.position.y, target_pivot_y, delta * 12.0)
	model_pivot.rotation.x = lerp(model_pivot.rotation.x, 0.0, delta * 6.0)

	# 2. MIXAMO JUMP / LAND / WALK / CROUCH / IDLE
	var upper_combat := weapon_id == 1 or weapon_id == 2 or is_aiming or _punch_timer > 0.0 or _draw_timer > 0.0
	var sw := sin(_walk_u * TAU) if (moving and is_on_floor()) else 0.0

	if airborne:
		var jump_u := clampf(0.5 - (velocity.y / JUMP_VELOCITY) * 0.5, 0.0, 1.0)
		var jw := clampf(delta * 18.0, 0.0, 1.0)
		for bn in ["GLTF_created_0_rootJoint", "ValveBiped.Bip01_Spine_54", "ValveBiped.Bip01_Spine1_53", "ValveBiped.Bip01_Spine2_52", "ValveBiped.Bip01_Head1_29", "ValveBiped.Bip01_L_Clavicle_27", "ValveBiped.Bip01_R_Clavicle_50", "ValveBiped.Bip01_L_Thigh_3", "ValveBiped.Bip01_L_Calf_2", "ValveBiped.Bip01_L_Foot_1", "ValveBiped.Bip01_R_Thigh_7", "ValveBiped.Bip01_R_Calf_6", "ValveBiped.Bip01_R_Foot_5"]:
			_set_bone_quat(bn, AnimLibrary.sample_quat(AnimLibrary.JASON_JUMP_AIR, bn, jump_u), jw)
		if not upper_combat:
			# Natural balanced airborne arm pose (avoids 109 deg backward twist in baked jump arms)
			_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(0.0, 0.42, -0.34), jw)
			_set_bone("ValveBiped.Bip01_R_UpperArm_49", Vector3(0.0, -0.42, -0.34), jw)
			_set_bone("ValveBiped.Bip01_L_Forearm_25", Vector3(0.0, 0.0, -0.58), jw)
			_set_bone("ValveBiped.Bip01_R_Forearm_48", Vector3(0.0, 0.0, -0.58), jw)
	elif is_crouching:
		if moving:
			walk_phase += delta * 5.6
			step_timer -= delta
			if step_timer <= 0.0:
				step_timer = 0.52
				if step_audio:
					step_audio.volume_db = -18.0
					step_audio.pitch_scale = randf_range(0.92, 1.08)
					step_audio.play()
		else:
			walk_phase = lerp(walk_phase, round(walk_phase / PI) * PI, delta * 7.0)
		var csw := sin(walk_phase) if moving else 0.0
		var ccw := cos(walk_phase) if moving else 0.0
		var l_hip := -0.76 - csw * 0.25
		var r_hip := -0.76 + csw * 0.25
		var l_knee := 1.24 + (maxf(0.0, csw + 0.18 * absf(ccw)) * 0.38 if moving else 0.0)
		var r_knee := 1.24 + (maxf(0.0, -csw + 0.18 * absf(ccw)) * 0.38 if moving else 0.0)
		_set_bone_quat("GLTF_created_0_rootJoint", rest_rot.get("GLTF_created_0_rootJoint", Quaternion.IDENTITY), w)
		_set_bone("ValveBiped.Bip01_L_Thigh_3", Vector3(0.0, 0.0, l_hip), w)
		_set_bone("ValveBiped.Bip01_R_Thigh_7", Vector3(0.0, 0.0, r_hip), w)
		_set_bone("ValveBiped.Bip01_L_Calf_2", Vector3(0.0, 0.0, l_knee), w)
		_set_bone("ValveBiped.Bip01_R_Calf_6", Vector3(0.0, 0.0, r_knee), w)
		_set_bone("ValveBiped.Bip01_L_Foot_1", Vector3(0.0, 0.0, -l_hip * 0.34 - l_knee * 0.26), w)
		_set_bone("ValveBiped.Bip01_R_Foot_5", Vector3(0.0, 0.0, -r_hip * 0.34 - r_knee * 0.26), w)
		_set_bone("ValveBiped.Bip01_Spine_54", Vector3(0.0, 0.0, -0.26), w)
		_set_bone("ValveBiped.Bip01_Spine1_53", Vector3(0.0, 0.0, breath - 0.08), w)
		_set_bone("ValveBiped.Bip01_Spine2_52", Vector3(0.0, 0.0, breath * 0.7), w)
		_set_bone("ValveBiped.Bip01_Head1_29", Vector3(0.0, 0.0, 0.20 - breath), w)
		if not upper_combat:
			_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(0.0, 0.55, csw * 0.18 - 0.26), w)
			_set_bone("ValveBiped.Bip01_R_UpperArm_49", Vector3(0.0, -0.55, -csw * 0.18 - 0.26), w)
			_set_bone("ValveBiped.Bip01_L_Forearm_25", Vector3(0.0, 0.0, -0.64), w)
			_set_bone("ValveBiped.Bip01_R_Forearm_48", Vector3(0.0, 0.0, -0.64), w)
	elif moving:
		var run_blend := clampf((run_ratio - 0.12) / 0.55, 0.0, 1.0)
		for bn in ["GLTF_created_0_rootJoint", "ValveBiped.Bip01_Spine_54", "ValveBiped.Bip01_Spine1_53", "ValveBiped.Bip01_Spine2_52", "ValveBiped.Bip01_Head1_29", "ValveBiped.Bip01_L_Clavicle_27", "ValveBiped.Bip01_R_Clavicle_50", "ValveBiped.Bip01_L_Thigh_3", "ValveBiped.Bip01_L_Calf_2", "ValveBiped.Bip01_L_Foot_1", "ValveBiped.Bip01_R_Thigh_7", "ValveBiped.Bip01_R_Calf_6", "ValveBiped.Bip01_R_Foot_5"]:
			var qw := AnimLibrary.sample_quat(AnimLibrary.JASON_WALK, bn, _walk_u)
			var qr := AnimLibrary.sample_quat(AnimLibrary.JASON_RUN, bn, _walk_u)
			_set_bone_quat(bn, _slerp_short(qw, qr, run_blend), w)
		if not upper_combat:
			for bn in ["ValveBiped.Bip01_L_UpperArm_26", "ValveBiped.Bip01_L_Forearm_25", "ValveBiped.Bip01_R_UpperArm_49", "ValveBiped.Bip01_R_Forearm_48"]:
				var qw := AnimLibrary.sample_quat(AnimLibrary.JASON_WALK, bn, _walk_u)
				var qr := AnimLibrary.sample_quat(AnimLibrary.JASON_RUN, bn, _walk_u)
				_set_bone_quat(bn, _slerp_short(qw, qr, run_blend), w)
	elif _land_timer > 0.0:
		var land_u := clampf(1.0 - (_land_timer / 0.26), 0.0, 1.0)
		var lw := clampf(delta * 20.0, 0.0, 1.0)
		for bn in ["GLTF_created_0_rootJoint", "ValveBiped.Bip01_Spine_54", "ValveBiped.Bip01_Spine1_53", "ValveBiped.Bip01_Spine2_52", "ValveBiped.Bip01_Head1_29", "ValveBiped.Bip01_L_Clavicle_27", "ValveBiped.Bip01_R_Clavicle_50", "ValveBiped.Bip01_L_Thigh_3", "ValveBiped.Bip01_L_Calf_2", "ValveBiped.Bip01_L_Foot_1", "ValveBiped.Bip01_R_Thigh_7", "ValveBiped.Bip01_R_Calf_6", "ValveBiped.Bip01_R_Foot_5"]:
			_set_bone_quat(bn, AnimLibrary.sample_quat(AnimLibrary.JASON_JUMP_LAND, bn, land_u), lw)
		if not upper_combat:
			for bn in ["ValveBiped.Bip01_L_UpperArm_26", "ValveBiped.Bip01_L_Forearm_25", "ValveBiped.Bip01_R_UpperArm_49", "ValveBiped.Bip01_R_Forearm_48"]:
				_set_bone_quat(bn, AnimLibrary.sample_quat(AnimLibrary.JASON_JUMP_LAND, bn, land_u), lw)
	else:
		# Relaxed standing idle
		_set_bone_quat("GLTF_created_0_rootJoint", rest_rot.get("GLTF_created_0_rootJoint", Quaternion.IDENTITY), w)
		_set_bone_quat("ValveBiped.Bip01_L_Clavicle_27", rest_rot.get("ValveBiped.Bip01_L_Clavicle_27", Quaternion.IDENTITY), w)
		_set_bone_quat("ValveBiped.Bip01_R_Clavicle_50", rest_rot.get("ValveBiped.Bip01_R_Clavicle_50", Quaternion.IDENTITY), w)
		_set_bone("ValveBiped.Bip01_L_Thigh_3", Vector3(0.0, 0.0, -0.05 + idle_sway * 0.4), w)
		_set_bone("ValveBiped.Bip01_R_Thigh_7", Vector3(0.0, 0.0, 0.04 - idle_sway * 0.4), w)
		_set_bone("ValveBiped.Bip01_L_Calf_2", Vector3(0.0, 0.0, 0.12), w)
		_set_bone("ValveBiped.Bip01_R_Calf_6", Vector3(0.0, 0.0, 0.04), w)
		_set_bone("ValveBiped.Bip01_L_Foot_1", Vector3(0.0, 0.0, -0.05), w)
		_set_bone("ValveBiped.Bip01_R_Foot_5", Vector3(0.0, 0.0, -0.02), w)
		_set_bone("ValveBiped.Bip01_Spine_54", Vector3(-idle_sway * 0.35, 0.0, -0.02 - _recoil_kick * 0.09), w)
		_set_bone("ValveBiped.Bip01_Spine1_53", Vector3(0.0, 0.0, breath), w)
		_set_bone("ValveBiped.Bip01_Spine2_52", Vector3(0.0, 0.0, breath * 0.7), w)
		_set_bone("ValveBiped.Bip01_Head1_29", Vector3(sin(t * 0.8) * 0.05, 0.0, 0.02 - breath), w)
		if not upper_combat:
			_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(0.0, 0.55, -0.03), w)
			_set_bone("ValveBiped.Bip01_R_UpperArm_49", Vector3(0.0, -0.55, -0.03), w)
			_set_bone("ValveBiped.Bip01_L_Forearm_25", Vector3(0.0, 0.0, -0.18), w)
			_set_bone("ValveBiped.Bip01_R_Forearm_48", Vector3(0.0, 0.0, -0.18), w)

	# 3. COMBAT / WEAPON UPPER-BODY OVERRIDES
	if _draw_timer > 0.0:
		_set_bone("ValveBiped.Bip01_R_UpperArm_49", Vector3(0.0, -0.35, -0.78), w * 1.4)
		_set_bone("ValveBiped.Bip01_R_Forearm_48", Vector3(0.0, 0.0, -0.95), w * 1.4)
		_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(0.0, 0.55, -0.25), w)
		_set_bone("ValveBiped.Bip01_L_Forearm_25", Vector3(0.0, 0.0, -0.45), w)
		return

	if weapon_id == 0:
		if _punch_timer > 0.0:
			var punch_u := clampf(1.0 - (_punch_timer / maxf(0.05, _punch_duration)), 0.0, 1.0)
			var punch_track := AnimLibrary.JASON_BOXING_1 if _punch_variant == 0 else AnimLibrary.JASON_BOXING_2
			var pw := clampf(delta * 24.0, 0.0, 1.0)
			for bn in ["ValveBiped.Bip01_Spine_54", "ValveBiped.Bip01_Spine1_53", "ValveBiped.Bip01_Spine2_52", "ValveBiped.Bip01_Head1_29", "ValveBiped.Bip01_L_Clavicle_27", "ValveBiped.Bip01_R_Clavicle_50", "ValveBiped.Bip01_L_UpperArm_26", "ValveBiped.Bip01_L_Forearm_25", "ValveBiped.Bip01_R_UpperArm_49", "ValveBiped.Bip01_R_Forearm_48"]:
				_set_bone_quat(bn, AnimLibrary.sample_quat(punch_track, bn, punch_u), pw)
			if not moving and is_on_floor() and not is_crouching:
				for bn in ["GLTF_created_0_rootJoint", "ValveBiped.Bip01_L_Thigh_3", "ValveBiped.Bip01_L_Calf_2", "ValveBiped.Bip01_L_Foot_1", "ValveBiped.Bip01_R_Thigh_7", "ValveBiped.Bip01_R_Calf_6", "ValveBiped.Bip01_R_Foot_5"]:
					_set_bone_quat(bn, AnimLibrary.sample_quat(punch_track, bn, punch_u), pw)
		elif is_aiming:
			_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(0.0, 0.42, -0.82), w)
			_set_bone("ValveBiped.Bip01_R_UpperArm_49", Vector3(0.0, -0.42, -0.72), w)
			_set_bone("ValveBiped.Bip01_L_Forearm_25", Vector3(0.0, 0.0, -1.30), w)
			_set_bone("ValveBiped.Bip01_R_Forearm_48", Vector3(0.0, 0.0, -1.36), w)
	else:
		if is_reloading:
			var rp: float = clampf(1.0 - (_reload_timer / (2.00 if weapon_id == 1 else 1.15)), 0.0, 1.0)
			if rp < 0.38:
				# Phase 1: mag out & tilt rifle slightly left-up to inspect magwell
				var p1 := rp / 0.38
				_set_bone("ValveBiped.Bip01_Spine2_52", Vector3(0.0, 0.08 * p1, 0.06 * p1), w)
				_set_bone("ValveBiped.Bip01_R_UpperArm_49", Vector3(0.0, -0.40, -0.72 - 0.10 * p1), w)
				_set_bone("ValveBiped.Bip01_R_Forearm_48", Vector3(0.0, 0.12 * p1, -1.02), w)
				_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(0.0, 0.44, -0.82 + 0.48 * p1), w)
				_set_bone("ValveBiped.Bip01_L_Forearm_25", Vector3(0.0, 0.0, -1.10 + 0.42 * p1), w)
			elif rp < 0.72:
				# Phase 2: slam new magazine up into receiver
				var p2 := (rp - 0.38) / 0.34
				var slam := sin(p2 * PI)
				_set_bone("ValveBiped.Bip01_Spine2_52", Vector3(0.0, 0.08, 0.06 - 0.04 * slam), w)
				_set_bone("ValveBiped.Bip01_R_UpperArm_49", Vector3(0.0, -0.38, -0.82 + 0.06 * slam), w)
				_set_bone("ValveBiped.Bip01_R_Forearm_48", Vector3(0.0, 0.08, -1.02), w)
				_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(0.0, 0.48, -0.34 - 0.62 * p2), w)
				_set_bone("ValveBiped.Bip01_L_Forearm_25", Vector3(0.0, 0.0, -0.68 - 0.56 * p2), w)
			else:
				# Phase 3: rack charging handle / bolt release & settle back to ready
				var p3 := (rp - 0.72) / 0.28
				var rack := sin(p3 * PI)
				_set_bone("ValveBiped.Bip01_Spine2_52", Vector3(0.0, 0.04 * (1.0 - p3), 0.02 * (1.0 - p3)), w)
				_set_bone("ValveBiped.Bip01_R_UpperArm_49", Vector3(0.0, -0.36, -0.84 - 0.10 * rack), w)
				_set_bone("ValveBiped.Bip01_R_Forearm_48", Vector3(0.0, 0.0, -0.88 + 0.16 * p3), w)
				_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(0.0, 0.52, -0.96 - 0.16 * rack), w)
				_set_bone("ValveBiped.Bip01_L_Forearm_25", Vector3(0.0, 0.0, -1.12 + 0.42 * p3), w)
		elif is_aiming or is_firing or _shoot_anim_timer > 0.0:
			var kick := _recoil_kick * (0.14 if weapon_id == 2 else 0.10)
			_set_bone_quat("ValveBiped.Bip01_L_Clavicle_27", rest_rot.get("ValveBiped.Bip01_L_Clavicle_27", Quaternion.IDENTITY), w)
			_set_bone_quat("ValveBiped.Bip01_R_Clavicle_50", rest_rot.get("ValveBiped.Bip01_R_Clavicle_50", Quaternion.IDENTITY), w)
			_set_bone("ValveBiped.Bip01_Spine2_52", Vector3(0.0, -0.10, -0.05 + kick * 0.3), w)
			_set_bone("ValveBiped.Bip01_Head1_29", Vector3(0.0, 0.08, 0.02), w)
			if weapon_id == 2:
				# Clean straight-forward two-handed pistol stance (zero twisted arms)
				_set_bone("ValveBiped.Bip01_R_UpperArm_49", Vector3(0.0, -0.22, -1.28 - kick), w * 1.4)
				_set_bone("ValveBiped.Bip01_R_Forearm_48", Vector3(0.0, 0.0, -0.12 - kick * 0.5), w * 1.4)
				_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(0.0, 0.42, -1.16 - kick * 0.8), w * 1.4)
				_set_bone("ValveBiped.Bip01_L_Forearm_25", Vector3(0.0, 0.0, -0.34), w * 1.4)
			else:
				# Clean straight-forward shouldered M4A4 rifle stance
				_set_bone("ValveBiped.Bip01_R_UpperArm_49", Vector3(0.0, -0.34, -0.96 - kick), w * 1.4)
				_set_bone("ValveBiped.Bip01_R_Forearm_48", Vector3(0.0, 0.0, -0.68 - kick * 0.4), w * 1.4)
				_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(0.0, 0.50, -0.98 - kick * 0.7), w * 1.4)
				_set_bone("ValveBiped.Bip01_L_Forearm_25", Vector3(0.0, 0.0, -0.48), w * 1.4)
		else:
			var bob := sw * 0.06 if moving else 0.0
			_set_bone_quat("ValveBiped.Bip01_L_Clavicle_27", rest_rot.get("ValveBiped.Bip01_L_Clavicle_27", Quaternion.IDENTITY), w)
			_set_bone_quat("ValveBiped.Bip01_R_Clavicle_50", rest_rot.get("ValveBiped.Bip01_R_Clavicle_50", Quaternion.IDENTITY), w)
			if weapon_id == 2:
				_set_bone("ValveBiped.Bip01_R_UpperArm_49", Vector3(0.18, -0.18, -0.78 + bob), w * 1.25)
				_set_bone("ValveBiped.Bip01_R_Forearm_48", Vector3(0.0, 0.12, -0.62), w * 1.25)
				_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(-0.22, 0.18, -0.18 - bob * 0.5), w * 1.15)
				_set_bone("ValveBiped.Bip01_L_Forearm_25", Vector3(0.0, 0.0, -0.26), w * 1.15)
			else:
				_set_bone("ValveBiped.Bip01_R_UpperArm_49", Vector3(0.0, -0.42, -0.50 + bob), w)
				_set_bone("ValveBiped.Bip01_R_Forearm_48", Vector3(0.0, 0.0, -0.78), w)
				_set_bone("ValveBiped.Bip01_L_UpperArm_26", Vector3(0.0, 0.44, -0.66 - bob), w)
				_set_bone("ValveBiped.Bip01_L_Forearm_25", Vector3(0.0, 0.0, -0.82), w)

func toggle_first_person() -> void:
	is_first_person = not is_first_person
	if model_pivot != null:
		model_pivot.visible = not is_first_person
	_update_fp_weapon_visibility()
var _fp_weapon_root: Node3D = null
var _fp_rifle: Node3D = null
var _fp_pistol: Node3D = null
var _fp_bob_t := 0.0

func _ensure_fp_weapons() -> void:
	if _fp_weapon_root != null or camera == null:
		return
	_fp_weapon_root = Node3D.new()
	_fp_weapon_root.name = "FPWeaponViewmodel"
	_fp_weapon_root.visible = false
	camera.add_child(_fp_weapon_root)

	if ResourceLoader.exists("res://assets/models/m4a4.glb"):
		var rs := load("res://assets/models/m4a4.glb") as PackedScene
		if rs != null:
			_fp_rifle = rs.instantiate()
			_fp_rifle.position = Vector3(0.24, -0.22, -0.46)
			_fp_rifle.rotation_degrees = Vector3(0.0, 180.0, 0.0)
			_fp_rifle.scale = Vector3.ONE * 0.62
			_fp_rifle.visible = false
			_fp_weapon_root.add_child(_fp_rifle)

	if ResourceLoader.exists("res://assets/models/pistol.glb"):
		var ps := load("res://assets/models/pistol.glb") as PackedScene
		if ps != null:
			_fp_pistol = ps.instantiate()
			_fp_pistol.position = Vector3(0.22, -0.18, -0.36)
			_fp_pistol.rotation_degrees = Vector3(0.0, 180.0, 0.0)
			_fp_pistol.scale = Vector3.ONE * 1.15
			_fp_pistol.visible = false
			_fp_weapon_root.add_child(_fp_pistol)

func _update_fp_weapon_visibility() -> void:
	_ensure_fp_weapons()
	if _fp_weapon_root == null:
		return
	_fp_weapon_root.visible = is_first_person and (weapon_id == 1 or weapon_id == 2)
	if _fp_rifle != null:
		_fp_rifle.visible = is_first_person and weapon_id == 1
	if _fp_pistol != null:
		_fp_pistol.visible = is_first_person and weapon_id == 2

func _process(delta: float) -> void:
	if is_first_person:
		_update_fp_weapon_visibility()
		if _fp_weapon_root != null and _fp_weapon_root.visible:
			var spd := Vector2(velocity.x, velocity.z).length()
			_fp_bob_t += delta * (1.8 + spd * 2.2)
			var sway := minf(1.0, spd / 3.0)
			_fp_weapon_root.position = Vector3(sin(_fp_bob_t * 0.5) * 0.012 * sway, cos(_fp_bob_t) * 0.010 * sway, 0.0)
	elif _fp_weapon_root != null and _fp_weapon_root.visible:
		_fp_weapon_root.visible = false

