extends CharacterBody3D
class_name PoliceAI

## Core police officer AI (Godot 4.3, fixed for TestPolygon / iPhone without baked NavMesh or @tool rig).
## Includes:
## - Direct steering fallback when no NavigationRegion3D is baked
## - Procedural animation fallback (walk bob, chase lean, shoot recoil, melee lunge, death fall)
## - Immediate collision disable + ragdoll-style fall + despawn after 6s on death
## - Instant combat aggro on hit or when spawned during active Wanted stars
## - Red hit-flash feedback when shot by the player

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
var _gravity: float = 18.0
var _cur_anim: String = ""
var _has_rig_anims: bool = false
var _visual: Node3D = null
var _col_shape: CollisionShape3D = null

# Procedural animation timers
var _walk_phase: float = 0.0
var _recoil_t: float = 0.0
var _melee_t: float = 0.0
var _hit_flash_t: float = 0.0
var _dead_timer: float = 0.0
var _fall_progress: float = 0.0
var _cached_meshes: Array[MeshInstance3D] = []
var _base_mat_overrides: Array = []

var weapon: PoliceWeapon = null
var melee: PoliceMelee = null

func _ready() -> void:
	if config == null:
		config = PoliceConfig.new()
	hp = config.swat_max_hp if is_swat else config.cop_max_hp
	collision_layer = 4 # Bit 3 (layer 3: Police)
	collision_mask = 1 | 2 | 4 # World/Vehicles | Player | Police
	home_pos = global_position
	_last_pos = global_position

	for c in get_children():
		if c is CollisionShape3D:
			_col_shape = c as CollisionShape3D
			break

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
			var rig := rig_sc.instantiate() as Node3D
			rig.name = "Visual"
			add_child(rig)
			_visual = rig
	elif get_node_or_null("Visual") == null and ResourceLoader.exists("res://assets/police/gta_cop.glb"):
		var glb_sc := load("res://assets/police/gta_cop.glb") as PackedScene
		if glb_sc != null:
			var v := glb_sc.instantiate() as Node3D
			v.name = "Visual"
			v.scale = Vector3.ONE * (1.8 / 234.8)
			add_child(v)
			_visual = v
	else:
		_visual = get_node_or_null("Visual") as Node3D

	if _visual != null:
		_collect_meshes(_visual)

	if ResourceLoader.exists("res://police/cop_animations.tres") and anim_player != null:
		var lib := load("res://police/cop_animations.tres") as AnimationLibrary
		if lib != null and not anim_player.has_animation_library(""):
			anim_player.add_animation_library("", lib)
		_has_rig_anims = anim_player.has_animation("walk")

	_build_vision_cone_debug()
	if vision_cone_mesh != null:
		vision_cone_mesh.visible = false

	_locate_player()

	weapon = PoliceWeapon.new()
	weapon.name = "PoliceWeapon"
	add_child(weapon)
	weapon.setup(self, config)
	weapon.shot_fired.connect(func(_hit: bool) -> void: _recoil_t = 0.22)

	melee = PoliceMelee.new()
	melee.name = "PoliceMelee"
	add_child(melee)
	melee.setup(self, config)

	# If spawned during an active Wanted level, immediately engage!
	var ws := get_node_or_null("/root/WantedSystem")
	if ws != null and int(ws.stars) >= 1 and player_ref != null:
		last_known_pos = player_ref.global_position
		if int(ws.stars) >= 2:
			set_state(State.COMBAT)
		else:
			set_state(State.CHASE)
	else:
		set_state(State.PATROL)

func _collect_meshes(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		_cached_meshes.append(mi)
		_base_mat_overrides.append(mi.material_override)
	for c in n.get_children():
		_collect_meshes(c)

func _build_vision_cone_debug() -> void:
	if vision_cone_mesh == null:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_rad := deg_to_rad(config.vision_cone_deg * 0.5)
	var r := minf(config.vision_range_m, 18.0)
	var segs := 14
	var origin := Vector3(0.0, 0.08, 0.0)
	for i in range(segs):
		var a0 := lerpf(-half_rad, half_rad, float(i) / float(segs))
		var a1 := lerpf(-half_rad, half_rad, float(i + 1) / float(segs))
		st.add_vertex(origin)
		st.add_vertex(Vector3(sin(a0) * r, 0.08, cos(a0) * r))
		st.add_vertex(Vector3(sin(a1) * r, 0.08, cos(a1) * r))
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.18, 0.09)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.surface_set_material(0, mat)
	vision_cone_mesh.mesh = mesh

func set_debug_vision_visible(v: bool) -> void:
	if vision_cone_mesh != null:
		vision_cone_mesh.visible = v

func trigger_melee_lunge() -> void:
	_melee_t = 0.28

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
			collision_layer = 0
			collision_mask = 0
			if _col_shape != null:
				_col_shape.disabled = true
			if vision_cone_mesh != null:
				vision_cone_mesh.visible = false
			if weapon != null and weapon.pistol_node != null:
				weapon.pistol_node.visible = false
			play_clip("dying")
			emit_signal("officer_died", self)

func _has_clip(clip_name: String) -> bool:
	return anim_player != null and anim_player.has_animation(clip_name)

func play_clip(clip_name: String, blend: float = 0.2) -> void:
	if anim_player != null and anim_player.has_animation(clip_name):
		if _cur_anim != clip_name:
			_cur_anim = clip_name
			anim_player.play(clip_name, blend)
		return
	# Procedural fallback trigger for debug panel previews
	_cur_anim = clip_name
	if clip_name in ["boxing_1", "boxing_2", "boxing_4"]:
		_melee_t = 0.30
	elif clip_name in ["shooting", "aim"]:
		_recoil_t = 0.24
	elif clip_name == "dying":
		_fall_progress = 0.01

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

func can_see_player() -> bool:
	_locate_player()
	if player_ref == null or not is_instance_valid(player_ref):
		return false
	var to_p := player_ref.global_position - global_position
	var dist := to_p.length()
	if dist > config.vision_range_m or dist < 0.05:
		return false

	# In active combat or chase, allow 360 awareness within 14m so player can't cheese from behind
	var skip_cone := (state in [State.COMBAT, State.CHASE] and dist <= 16.0)
	if not skip_cone:
		var fwd := global_transform.basis.z
		fwd.y = 0.0
		var flat_to_p := Vector3(to_p.x, 0.0, to_p.z)
		if fwd.length_squared() < 0.001 or flat_to_p.length_squared() < 0.001:
			return false
		var cos_ang := fwd.normalized().dot(flat_to_p.normalized())
		var half_cone_cos := cos(deg_to_rad(config.vision_cone_deg * 0.5))
		if cos_ang < half_cone_cos:
			return false

	# Occlusion raycast against walls/world/player (layers 1 | 2)
	var space := get_world_3d().direct_space_state
	var from_pt := global_position + Vector3(0.0, 1.48, 0.0)
	var to_pt := player_ref.global_position + Vector3(0.0, 1.15, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from_pt, to_pt, 1 | 2)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return true
	var collider = hit.get("collider")
	return collider == player_ref

func take_damage(amount: float, _hit_info = Vector3.ZERO, _is_gun: bool = false) -> void:
	if is_dead or state == State.DEAD:
		return
	hp -= amount
	_hit_flash_t = 0.11
	_apply_hit_flash(true)

	if hp <= 0.0:
		hp = 0.0
		set_state(State.DEAD)
		var ws := get_node_or_null("/root/WantedSystem")
		if ws != null and ws.has_method("report_crime"):
			ws.report_crime("kill_cop", global_position, true)
	else:
		_locate_player()
		if player_ref != null and is_instance_valid(player_ref):
			last_known_pos = player_ref.global_position
			var look_d := player_ref.global_position - global_position
			look_d.y = 0.0
			if look_d.length() > 0.05:
				rotation.y = atan2(look_d.x, look_d.z)
		if not _is_gun and melee != null:
			melee.register_player_hit()
		if state != State.STUNNED and state != State.COMBAT:
			set_state(State.COMBAT)

func _apply_hit_flash(active: bool) -> void:
	if _cached_meshes.is_empty():
		return
	var flash_mat: StandardMaterial3D = null
	if active:
		flash_mat = StandardMaterial3D.new()
		flash_mat.albedo_color = Color(1.0, 0.25, 0.22)
		flash_mat.emission_enabled = true
		flash_mat.emission = Color(1.0, 0.2, 0.15)
		flash_mat.emission_energy_multiplier = 1.6
	for i in range(_cached_meshes.size()):
		var mi := _cached_meshes[i]
		if mi != null and is_instance_valid(mi):
			mi.material_override = flash_mat if active else _base_mat_overrides[i]

func _physics_process(delta: float) -> void:
	if _hit_flash_t > 0.0:
		_hit_flash_t -= delta
		if _hit_flash_t <= 0.0:
			_apply_hit_flash(false)

	if is_dead:
		_dead_timer += delta
		_update_procedural_anim(delta)
		if _dead_timer >= 6.0:
			queue_free()
		return

	_state_timer += delta
	_tick_accum += delta
	var far := (player_ref != null and is_instance_valid(player_ref) and global_position.distance_to(player_ref.global_position) > config.ai_far_dist_m)
	var tick_step := 1.0 / (config.ai_tick_far_hz if far else config.ai_tick_near_hz)

	if _tick_accum >= tick_step:
		_tick_accum = 0.0
		_ai_tick()

	_move_step(delta)
	_update_procedural_anim(delta)

func _ai_tick() -> void:
	_locate_player()
	var sees := can_see_player()
	var ws := get_node_or_null("/root/WantedSystem")
	var stars: int = int(ws.stars) if ws != null else 0

	if sees and player_ref != null:
		last_known_pos = player_ref.global_position
		emit_signal("officer_spotted_player", self, last_known_pos)
		if ws != null and ws.has_method("notify_player_seen"):
			ws.notify_player_seen(last_known_pos)

		if stars >= 2 and state in [State.PATROL, State.SUSPICIOUS, State.WARN, State.INVESTIGATE, State.RETURN, State.SEARCH]:
			set_state(State.COMBAT)
		elif state in [State.PATROL, State.RETURN, State.SEARCH]:
			set_state(State.SUSPICIOUS)
		elif state == State.SUSPICIOUS and _state_timer > 0.45:
			set_state(State.WARN)
		elif state == State.WARN and _state_timer > config.warn_wait_s:
			if stars >= 1:
				set_state(State.COMBAT)
	else:
		if state == State.INVESTIGATE and global_position.distance_to(last_known_pos) < 2.2:
			set_state(State.SEARCH)
		elif state == State.SEARCH and _state_timer > 6.0:
			set_state(State.RETURN)
		elif state == State.RETURN and global_position.distance_to(home_pos) < 2.0:
			set_state(State.PATROL)

	# Combat / Chase active engagement (face target + shoot/melee reliably)
	if state == State.COMBAT and player_ref != null and is_instance_valid(player_ref):
		last_known_pos = player_ref.global_position
		var d := global_position.distance_to(player_ref.global_position)
		var look_dir := player_ref.global_position - global_position
		look_dir.y = 0.0
		if look_dir.length() > 0.1:
			rotation.y = lerp_angle(rotation.y, atan2(look_dir.x, look_dir.z), 0.5)
		if d <= config.melee_range_m + 0.35 and melee != null:
			if melee.try_attack(player_ref):
				trigger_melee_lunge()
		elif weapon != null and d <= 36.0:
			weapon.try_fire(player_ref)

	# Patrol point advancement
	if state == State.PATROL and not patrol_points.is_empty():
		var target_pt := patrol_points[_patrol_idx]
		if global_position.distance_to(target_pt) < 1.8:
			_patrol_idx = (_patrol_idx + 1) % patrol_points.size()

func _get_move_target() -> Vector3:
	if state == State.PATROL and not patrol_points.is_empty():
		return patrol_points[_patrol_idx]
	elif state == State.RETURN:
		return home_pos
	elif state in [State.INVESTIGATE, State.CHASE, State.SEARCH]:
		return last_known_pos
	elif state == State.COMBAT and player_ref != null and is_instance_valid(player_ref):
		return player_ref.global_position
	return global_position

func _move_step(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = 0.0

	var move_spd := 0.0
	var stop_dist := 1.0
	if state in [State.PATROL, State.RETURN]:
		move_spd = config.patrol_speed
		stop_dist = 1.2
	elif state in [State.INVESTIGATE, State.SEARCH]:
		move_spd = config.pistol_walk_speed
		stop_dist = 1.6
	elif state == State.CHASE:
		move_spd = config.pistol_walk_speed * config.chase_speed_mult
		stop_dist = 6.5
	elif state == State.COMBAT and player_ref != null and is_instance_valid(player_ref):
		var d_to_p := global_position.distance_to(player_ref.global_position)
		if d_to_p > 11.0:
			move_spd = config.pistol_walk_speed * 1.35
			stop_dist = 8.5
		elif d_to_p < 3.2 and player_ref.get("weapon_id") != 0:
			# Step slightly back to hold gunfight range
			move_spd = -config.strafe_speed * 0.65
			stop_dist = 0.0

	var target_pos := _get_move_target()
	var to_t := target_pos - global_position
	to_t.y = 0.0
	var dist_t := to_t.length()

	if absf(move_spd) > 0.01 and dist_t > stop_dist:
		var dir := to_t.normalized()
		# Use NavigationAgent3D only when a valid path exists; otherwise steer directly!
		if nav_agent != null and nav_agent.is_target_reachable() and not nav_agent.is_navigation_finished():
			nav_agent.target_position = target_pos
			var np := nav_agent.get_next_path_position()
			var nd := np - global_position
			nd.y = 0.0
			if nd.length() > 0.15:
				dir = nd.normalized()

		velocity.x = dir.x * move_spd
		velocity.z = dir.z * move_spd
		if move_spd > 0.0 and state != State.COMBAT:
			rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), delta * 7.5)

		if move_spd > 0.0:
			if global_position.distance_to(_last_pos) < 0.05:
				_stuck_timer += delta
				if _stuck_timer >= config.stuck_repath_s:
					_stuck_timer = 0.0
					if state == State.PATROL and not patrol_points.is_empty():
						_patrol_idx = (_patrol_idx + 1) % patrol_points.size()
			else:
				_stuck_timer = 0.0
				_last_pos = global_position
	else:
		velocity.x = move_toward(velocity.x, 0.0, 10.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 10.0 * delta)

	move_and_slide()

	# Hard-face player in combat every physics frame
	if state == State.COMBAT and player_ref != null and is_instance_valid(player_ref):
		var ld := player_ref.global_position - global_position
		ld.y = 0.0
		if ld.length() > 0.1:
			rotation.y = lerp_angle(rotation.y, atan2(ld.x, ld.z), delta * 10.0)

func _update_procedural_anim(delta: float) -> void:
	if _visual == null or _has_rig_anims:
		return

	if is_dead:
		_fall_progress = minf(1.0, _fall_progress + delta * 2.8)
		var ease_t := 1.0 - pow(1.0 - _fall_progress, 3.0)
		_visual.rotation.x = lerpf(0.0, -PI * 0.5, ease_t)
		_visual.position.y = lerpf(0.0, 0.18, ease_t)
		if _dead_timer > 4.5:
			var s := clampf(1.0 - (_dead_timer - 4.5) / 1.5, 0.01, 1.0)
			_visual.scale = Vector3.ONE * (1.8 / 234.8) * s
		return

	if state == State.STUNNED:
		_visual.rotation.x = lerpf(_visual.rotation.x, -PI * 0.45, delta * 6.0)
		_visual.position.y = lerpf(_visual.position.y, 0.16, delta * 6.0)
		return

	var horiz_spd := Vector2(velocity.x, velocity.z).length()
	var target_y := 0.0
	var target_pitch := 0.0
	var target_roll := 0.0

	if horiz_spd > 0.25:
		var freq := clampf(horiz_spd * 2.6, 5.0, 12.0)
		_walk_phase += delta * freq
		target_y = absf(sin(_walk_phase)) * clampf(horiz_spd * 0.018, 0.02, 0.09)
		target_roll = sin(_walk_phase) * clampf(horiz_spd * 0.016, 0.02, 0.07)
		target_pitch = clampf(horiz_spd * 0.028, 0.02, 0.14)
	else:
		_walk_phase += delta * 2.1
		target_y = sin(_walk_phase) * 0.012

	if _recoil_t > 0.0:
		_recoil_t = maxf(0.0, _recoil_t - delta)
		target_pitch -= (_recoil_t / 0.22) * 0.20

	if _melee_t > 0.0:
		_melee_t = maxf(0.0, _melee_t - delta)
		target_pitch += sin((_melee_t / 0.28) * PI) * 0.36

	_visual.position.y = lerpf(_visual.position.y, target_y, delta * 14.0)
	_visual.rotation.x = lerpf(_visual.rotation.x, target_pitch, delta * 12.0)
	_visual.rotation.z = lerpf(_visual.rotation.z, target_roll, delta * 12.0)
