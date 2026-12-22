extends CharacterBody3D
class_name PoliceAI

## Core police officer AI (Godot 4.3, Stage 3: Patrol, Vision Cone, Hearing, Navigation).
## Uses collision_layer = 3 (Police), collision_mask = 1 | 2 | 3 (World/Cars | Player | Police).

enum State {
	PATROL,
	SUSPICIOUS,
	INVESTIGATE,
	WARN,
	ARREST,
	CHASE,
	COMBAT,
	SEARCH,
	RETURN,
	STUNNED,
	DEAD,
}

signal state_changed(officer: PoliceAI, new_state: State)
signal officer_spotted_player(officer: PoliceAI, last_pos: Vector3)
signal officer_died(officer: PoliceAI)

@export var config: PoliceConfig = null

@onready var nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var anim_player: AnimationPlayer = $AnimationPlayer
@onready var voice_audio: AudioStreamPlayer3D = $AudioStreamPlayer3D
@onready var vision_cone_mesh: MeshInstance3D = $VisionConeDebug

var state: State = State.PATROL
var hp: float = 100.0
var is_dead: bool = false
var is_swat: bool = false
var player_ref: Node3D = null
var last_known_pos: Vector3 = Vector3.ZERO
var home_pos: Vector3 = Vector3.ZERO
var patrol_points: Array[Vector3] = []
var _patrol_idx: int = 0

var _tick_accum: float = 0.0
var _stuck_timer: float = 0.0
var _last_pos: Vector3 = Vector3.ZERO
var _state_timer: float = 0.0
var _gravity: float = 9.8
var _cur_anim: String = ""
var weapon: PoliceWeapon = null
var melee: PoliceMelee = null

func _ready() -> void:
	if config == null:
		config = PoliceConfig.new()
	hp = config.swat_max_hp if is_swat else config.cop_max_hp
	collision_layer = 4 # Bit 3 (layer 3: Police)
	collision_mask = 1 | 2 | 4 # World/Vehicles/NPC | Player | Police
	home_pos = global_position
	_last_pos = global_position

	if patrol_points.is_empty():
		patrol_points = [
			home_pos + Vector3(8.0, 0.0, 0.0),
			home_pos + Vector3(8.0, 0.0, 8.0),
			home_pos + Vector3(-8.0, 0.0, 8.0),
			home_pos + Vector3(-8.0, 0.0, 0.0),
		]

	if ResourceLoader.exists("res://police/cop_rigged.tscn") and get_node_or_null("Visual") == null:
		var rig_sc := load("res://police/cop_rigged.tscn") as PackedScene
		if rig_sc != null:
			var rig := rig_sc.instantiate()
			rig.name = "Visual"
			add_child(rig)
	elif get_node_or_null("Visual") == null and ResourceLoader.exists("res://assets/police/gta_cop.glb"):
		# Clean fallback until rig_cop.gd is executed once in Godot Editor
		var glb_sc := load("res://assets/police/gta_cop.glb") as PackedScene
		if glb_sc != null:
			var v := glb_sc.instantiate() as Node3D
			v.name = "Visual"
			v.scale = Vector3.ONE * (1.8 / 234.8)
			add_child(v)

	if ResourceLoader.exists("res://police/cop_animations.tres") and anim_player != null:
		var lib := load("res://police/cop_animations.tres") as AnimationLibrary
		if lib != null and not anim_player.has_animation_library(""):
			anim_player.add_animation_library("", lib)

	_build_vision_cone_debug()
	if vision_cone_mesh != null:
		vision_cone_mesh.visible = false
	_locate_player()
	weapon = PoliceWeapon.new()
	weapon.name = "PoliceWeapon"
	add_child(weapon)
	weapon.setup(self, config)
	melee = PoliceMelee.new()
	melee.name = "PoliceMelee"
	add_child(melee)
	melee.setup(self, config)
	set_state(State.PATROL)

func _build_vision_cone_debug() -> void:
	if vision_cone_mesh == null:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_rad := deg_to_rad(config.vision_cone_deg * 0.5)
	var r := config.vision_range_m
	var segs := 16
	var origin := Vector3(0.0, 0.15, 0.0)
	for i in range(segs):
		var a0 := lerpf(-half_rad, half_rad, float(i) / float(segs))
		var a1 := lerpf(-half_rad, half_rad, float(i + 1) / float(segs))
		st.add_vertex(origin)
		st.add_vertex(Vector3(sin(a0) * r, 0.15, cos(a0) * r))
		st.add_vertex(Vector3(sin(a1) * r, 0.15, cos(a1) * r))
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.18, 0.20)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.surface_set_material(0, mat)
	vision_cone_mesh.mesh = mesh

func set_debug_vision_visible(v: bool) -> void:
	if vision_cone_mesh != null:
		vision_cone_mesh.visible = v

func get_state_name() -> String:
	return State.keys()[state]

func set_state(new_state: State) -> void:
	if state == State.DEAD and new_state != State.DEAD:
		return
	state = new_state
	_state_timer = 0.0
	emit_signal("state_changed", self, state)
	match state:
		State.PATROL, State.RETURN:
			play_clip("walk")
		State.SUSPICIOUS, State.INVESTIGATE, State.SEARCH:
			play_clip("pistol_walk")
		State.CHASE:
			play_clip("run" if _has_clip("run") else "pistol_walk")
		State.WARN, State.ARREST, State.COMBAT:
			play_clip("pistol_idle")
			if weapon != null and new_state == State.COMBAT:
				weapon.reset_engagement()
		State.STUNNED:
			play_clip("fallen_idle")
		State.DEAD:
			is_dead = true
			play_clip("dying")
			emit_signal("officer_died", self)

func _has_clip(clip_name: String) -> bool:
	return anim_player != null and anim_player.has_animation(clip_name)

func play_clip(clip_name: String, blend: float = 0.2) -> void:
	if anim_player == null or not anim_player.has_animation(clip_name):
		return
	if _cur_anim == clip_name:
		return
	_cur_anim = clip_name
	anim_player.play(clip_name, blend)

func _locate_player() -> void:
	if player_ref != null and is_instance_valid(player_ref):
		return
	var sc := get_tree().current_scene
	if sc != null:
		var j := sc.find_child("Jason", true, false)
		if j is Node3D:
			player_ref = j as Node3D

func hear_sound(origin: Vector3, is_gunshot: bool) -> void:
	if is_dead or state == State.DEAD:
		return
	var max_r := config.hearing_gunshot_m if is_gunshot else config.hearing_fight_m
	if global_position.distance_to(origin) <= max_r:
		last_known_pos = origin
		if state in [State.PATROL, State.RETURN, State.SEARCH]:
			set_state(State.INVESTIGATE)
			if nav_agent != null:
				nav_agent.target_position = origin

func can_see_player() -> bool:
	_locate_player()
	if player_ref == null or not is_instance_valid(player_ref):
		return false
	var to_p := player_ref.global_position - global_position
	var dist := to_p.length()
	if dist > config.vision_range_m or dist < 0.1:
		return false

	# Forward vector (+Z matches gta_cop.glb facing direction)
	var fwd := global_transform.basis.z
	fwd.y = 0.0
	var flat_to_p := Vector3(to_p.x, 0.0, to_p.z)
	if fwd.length_squared() < 0.001 or flat_to_p.length_squared() < 0.001:
		return false
	var cos_ang := fwd.normalized().dot(flat_to_p.normalized())
	var half_cone_cos := cos(deg_to_rad(config.vision_cone_deg * 0.5))
	if cos_ang < half_cone_cos:
		return false

	# Occlusion raycast against walls/world (layer 1)
	var space := get_world_3d().direct_space_state
	var from_pt := global_position + Vector3(0.0, 1.55, 0.0)
	var to_pt := player_ref.global_position + Vector3(0.0, 1.15, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from_pt, to_pt, 1 | 2)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return true
	var collider = hit.get("collider")
	return collider == player_ref

func take_damage(amount: float, _hit_info = Vector3.ZERO, _is_gun: bool = false) -> void:
	if is_dead:
		return
	hp -= amount
	if hp <= 0.0:
		hp = 0.0
		set_state(State.DEAD)
	else:
		_locate_player()
		if player_ref != null:
			last_known_pos = player_ref.global_position
		if not _is_gun and melee != null:
			melee.register_player_hit()
		if state in [State.PATROL, State.SUSPICIOUS, State.INVESTIGATE, State.RETURN]:
			set_state(State.COMBAT)

func _physics_process(delta: float) -> void:
	if is_dead:
		velocity.x = move_toward(velocity.x, 0.0, 8.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 8.0 * delta)
		if not is_on_floor():
			velocity.y -= _gravity * delta
		move_and_slide()
		return

	_state_timer += delta
	_tick_accum += delta
	var far := (player_ref != null and is_instance_valid(player_ref) and global_position.distance_to(player_ref.global_position) > config.ai_far_dist_m)
	var tick_step := 1.0 / (config.ai_tick_far_hz if far else config.ai_tick_near_hz)

	if _tick_accum >= tick_step:
		_tick_accum = 0.0
		_ai_tick()

	_move_step(delta)

func _ai_tick() -> void:
	var sees := can_see_player()
	if sees and player_ref != null:
		last_known_pos = player_ref.global_position
		emit_signal("officer_spotted_player", self, last_known_pos)
		if state in [State.PATROL, State.RETURN, State.SEARCH]:
			set_state(State.SUSPICIOUS)
		elif state == State.SUSPICIOUS and _state_timer > 0.7:
			set_state(State.WARN)
		elif state == State.WARN and _state_timer > config.warn_wait_s:
			var ws := get_node_or_null("/root/WantedSystem")
			if ws != null and ws.stars >= 2:
				set_state(State.COMBAT)
		elif state == State.COMBAT and player_ref != null:
			var d := global_position.distance_to(player_ref.global_position)
			var look_dir := player_ref.global_position - global_position
			look_dir.y = 0.0
			if look_dir.length() > 0.1:
				rotation.y = lerp_angle(rotation.y, atan2(look_dir.x, look_dir.z), 0.35)
			if d <= config.melee_range_m and player_ref.get("weapon_id") == 0 and melee != null:
				melee.try_attack(player_ref)
			elif weapon != null:
				weapon.try_fire(player_ref)
	else:
		if state == State.INVESTIGATE and nav_agent != null and nav_agent.is_navigation_finished():
			set_state(State.SEARCH)
		elif state == State.SEARCH and _state_timer > 6.0:
			set_state(State.RETURN)
		elif state == State.RETURN and global_position.distance_to(home_pos) < 2.0:
			set_state(State.PATROL)

	if state == State.PATROL and nav_agent != null and not patrol_points.is_empty():
		var target_pt := patrol_points[_patrol_idx]
		if global_position.distance_to(target_pt) < 1.8:
			_patrol_idx = (_patrol_idx + 1) % patrol_points.size()
			target_pt = patrol_points[_patrol_idx]
		nav_agent.target_position = target_pt
	elif state == State.RETURN and nav_agent != null:
		nav_agent.target_position = home_pos
	elif state in [State.INVESTIGATE, State.CHASE, State.SEARCH] and nav_agent != null:
		nav_agent.target_position = last_known_pos

func _move_step(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = 0.0

	var move_spd := 0.0
	if state in [State.PATROL, State.RETURN]:
		move_spd = config.patrol_speed
	elif state in [State.INVESTIGATE, State.SEARCH]:
		move_spd = config.pistol_walk_speed
	elif state == State.CHASE:
		move_spd = config.pistol_walk_speed * config.chase_speed_mult

	if move_spd > 0.0 and nav_agent != null and not nav_agent.is_navigation_finished():
		var next_pt := nav_agent.get_next_path_position()
		var dir := next_pt - global_position
		dir.y = 0.0
		if dir.length() > 0.12:
			dir = dir.normalized()
			velocity.x = dir.x * move_spd
			velocity.z = dir.z * move_spd
			var target_yaw := atan2(dir.x, dir.z)
			rotation.y = lerp_angle(rotation.y, target_yaw, delta * 6.5)
		else:
			velocity.x = move_toward(velocity.x, 0.0, 8.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 8.0 * delta)

		# Anti-stuck repath after stuck_repath_s
		if global_position.distance_to(_last_pos) < 0.08:
			_stuck_timer += delta
			if _stuck_timer >= config.stuck_repath_s:
				_stuck_timer = 0.0
				_patrol_idx = (_patrol_idx + 1) % maxi(1, patrol_points.size())
		else:
			_stuck_timer = 0.0
			_last_pos = global_position
	else:
		velocity.x = move_toward(velocity.x, 0.0, 8.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 8.0 * delta)

	move_and_slide()
