extends Node3D

const CUSTOM_CITY_MODEL_PATH: String = "res://assets/models/city.glb"
const MILITARY_BASE_MODEL_PATH: String = "res://assets/models/military_base.glb"
const MILITARY_BASE_POS: Vector3 = Vector3(53.06, 0.18, 56.15) # центр базы на (48.0, 0.0, 54.0)
const BASE_ROAD_X: float = 48.0
const CITY_SCALE: float = 0.01
const CITY_OFFSET: Vector3 = Vector3(143.0, 0.0, 71.5)

const SPAWN_POS: Vector3 = Vector3(0.0, 0.05, 5.5)
const RAPTOR_SPAWN_POS: Vector3 = Vector3(8.5, 0.25, 2.5)
const HOUSE_DOOR_POS: Vector3 = Vector3(0.0, 0.02, -4.5)
const MAX_CORPSES: int = 6

@onready var player: Player = $Player
@onready var touch_controls: TouchControls = $TouchControls

var _reinforce_timer: float = 0.0
var _omon_dispatched: bool = false
var _omon_squad_manager: OMONSquadManager = null
var _unseen_timer: float = 0.0
var _evasion_check_cd: float = 0.0

# Дальние точки спавна подкреплений вдоль открытого бульвара (чтобы копы не появлялись перед глазами)
var _city_spawn_points: Array[Vector3] = [
	Vector3(-88.0, 0.05, 2.0),
	Vector3(-76.0, 0.05, 14.0),
	Vector3(-62.0, 0.05, 19.0),
	Vector3(62.0, 0.05, 19.0),
	Vector3(76.0, 0.05, 14.0),
	Vector3(88.0, 0.05, 2.0),
	Vector3(-48.0, 0.05, 22.0),
	Vector3(48.0, 0.05, 22.0),
]

var _sun: DirectionalLight3D

func _ready() -> void:
	_build_gta6_environment()
	_build_gta6_lighting()
	var world: Node3D = preload("res://scripts/TokyoWorld.gd").new()
	world.player = player
	add_child(world)
	world.build()
	# ждём, пока физика увидит новые коллизии
	player.set_physics_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var spawn: Vector3 = world.ground(3.0, 3.0)
	player.spawn_position = spawn
	player.global_position = spawn
	touch_controls.setup(player, player.camera_rig)
	_setup_omon_ai_manager()
	_spawn_player_raptor()
	_spawn_initial_police()
	_add_heli(_open_pad(world), false)
	var cycle: Node3D = preload("res://scripts/WorldCycle.gd").new()
	cycle.sun = _sun
	cycle.player = player
	for n in get_children():
		if n is WorldEnvironment:
			cycle.env = n.environment
	add_child(cycle)
	var map: CanvasLayer = preload("res://scripts/CityMap.gd").new()
	map.player = player
	map.touch = touch_controls
	map.car = get_node_or_null("FordRaptor")
	add_child(map)
	await _prewarm()
	player.set_physics_process(true)

func _prewarm() -> void:
	for p in ["ford_f150_raptor_police", "dodge_police", "ford_f150_raptor"]:
		RaptorVehicle.hit_data("res://assets/models/%s.glb" % p)
	await Prewarm.run(self, ["res://assets/models/ford_f150_raptor_police.glb", "res://assets/models/dodge_police.glb",
		"res://assets/models/ford_f150_raptor.glb", "res://assets/models/police_officer.glb",
		"res://assets/models/omon.glb", "res://assets/models/ak74.glb",
		"res://assets/audio/combat/door_open_1.wav", "res://assets/audio/combat/door_close_1.wav"])

func _process(delta: float) -> void:
	if player != null and not has_node("Arrest"):
		var ar := preload("res://scripts/police/PoliceArrest.gd").new()
		ar.name = "Arrest"
		ar.player = player
		add_child(ar)
	_update_heli(delta)
	if player == null or player.is_dead:
		return

	if player.wanted_stars == 0 and _omon_dispatched:
		_omon_dispatched = false
		_cleanup_omon()

	if player.wanted_stars == 0:
		_patrol_sent = false
	elif player.wanted_stars >= 2 and player.wanted_stars < 5 and not _patrol_sent:
		_patrol_sent = true
		_dispatch_patrol()

	if player.wanted_stars >= 5 and not _omon_dispatched:
		_omon_dispatched = true
		_dispatch_omon_squad()

	if player.wanted_stars >= 1:
		_evasion_check_cd -= delta
		if _evasion_check_cd <= 0.0:
			_evasion_check_cd = 0.45
			_update_wanted_evasion(0.45)
		_reinforce_timer += delta
		if _reinforce_timer >= 10.0:
			_reinforce_timer = 0.0
			_check_police_reinforcements()
			_cleanup_corpses()
	else:
		_unseen_timer = 0.0
		player.set_meta("wanted_evading", false)



# тела не копятся бесконечно: дальние лишние трупы убираются
func _cleanup_corpses() -> void:
	var dead: Array = []
	for c in get_tree().get_nodes_in_group("police"):
		if c.get("hp") != null and float(c.get("hp")) <= 0.0:
			dead.append(c)
	var extra: int = dead.size() - 6
	for c in dead:
		if extra <= 0:
			break
		if c.global_position.distance_to(player.global_position) > 25.0:
			c.queue_free()
			extra -= 1

func _spawn_player_raptor() -> void:
	if not ResourceLoader.exists("res://scripts/raptor/RaptorVehicle.gd"):
		return
	var raptor := RaptorVehicle.new()
	raptor.name = "FordRaptor"
	raptor.position = Vector3(8.5, 0.6, 2.5)
	raptor.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	add_child(raptor)

func _setup_omon_ai_manager() -> void:
	_omon_squad_manager = OMONSquadManager.new()
	_omon_squad_manager.name = "OMONSquadManager"
	add_child(_omon_squad_manager)
	var covers: Array[Vector3] = []
	for x in [-60.0, -36.0, -18.0, 0.0, 18.0, 36.0, 56.0, 74.0]:
		covers.append(Vector3(x, 0.05, -2.5))
		covers.append(Vector3(x, 0.05, 13.8))
	covers.append(Vector3(44.0, 0.05, 28.0))
	covers.append(Vector3(52.0, 0.05, 34.0))
	_omon_squad_manager.register_cover_points(covers)
	_omon_squad_manager.radio_event.connect(func(_sender: String, phrase: String):
		if touch_controls != null and touch_controls.has_method("_show_toast"):
			touch_controls.call("_show_toast", "ОМОН: " + phrase)
	)

# убираем прошлый отряд и грузовик, чтобы они не копились и не тормозили iPhone
var _squad_gen: int = 0

func _cleanup_omon() -> void:
	_squad_gen += 1
	if _omon_squad_manager != null:
		for sq in _omon_squad_manager.active_squads:
			if is_instance_valid(sq):
				sq.queue_free()
		_omon_squad_manager.active_squads.clear()
	for n in get_tree().get_nodes_in_group("omon"):
		n.queue_free()
	for n in get_children():
		if n is OMONRaptorVehicle and player.vehicle != n and not n.has_meta("keep"):
			n.queue_free()

var _patrol_sent: bool = false
var _patrol_car: DodgeVehicle = null

func _dispatch_patrol() -> void:
	if is_instance_valid(_patrol_car) and player.vehicle != _patrol_car:
		for u in _patrol_car.get_meta("crew"):
			if is_instance_valid(u):
				u.queue_free()
		_patrol_car.queue_free()
	var spawn_pos := Vector3(-1.0, 0.8, 55.0)
	for road in [Vector3(-55.0, 0.8, -4.0), Vector3(55.0, 0.8, -4.0), Vector3(-1.0, 0.8, -55.0)]:
		if absf(road.distance_to(player.global_position) - 50.0) < absf(spawn_pos.distance_to(player.global_position) - 50.0):
			spawn_pos = road
	var to_player: Vector3 = player.global_position - spawn_pos
	var car := DodgeVehicle.new()
	car.position = spawn_pos
	car.rotation.y = atan2(to_player.x, to_player.z)
	car.set_meta("keep", true)
	add_child(car)
	_patrol_car = car
	var crew: Array[Node3D] = []
	for i in randi_range(1, 2):
		var cop: Node3D = _spawn_cop(spawn_pos, [])
		cop.call("set_in_vehicle")
		crew.append(cop)
	car.set_meta("crew", crew)
	var ai := OMONRaptorAI.new()
	ai.vehicle = car
	ai.target = player
	ai.squad_units = crew
	car.add_child(ai)
	car.start_pursuit(player)
	preload("res://scripts/police/CopSeat.gd").fill(car, crew)

func _dispatch_omon_squad() -> void:
	_cleanup_omon()
	var gen: int = _squad_gen
	var omon_script := load("res://scripts/omon_officer.gd") as GDScript
	if omon_script == null:
		return
	# Спавним новый полицейский Ford F-150 Raptor ОМОН далеко по бульвару
	# точки на дорогах Токио: берём ту, что примерно в 55 м от игрока
	var spawn_pos := Vector3(-1.0, 0.8, 55.0)
	for road in [Vector3(-55.0, 0.8, -4.0), Vector3(55.0, 0.8, -4.0), Vector3(-1.0, 0.8, -55.0), Vector3(-90.0, 0.8, -4.0), Vector3(115.0, 0.8, -4.0)]:
		if absf(road.distance_to(player.global_position) - 55.0) < absf(spawn_pos.distance_to(player.global_position) - 55.0):
			spawn_pos = road
	var to_player: Vector3 = player.global_position - spawn_pos

	var omon_car := OMONRaptorVehicle.new()
	omon_car.name = "OmonRaptorTruck"
	omon_car.position = spawn_pos
	omon_car.rotation.y = atan2(to_player.x, to_player.z)
	add_child(omon_car)

	var squad: Array[Node3D] = []
	for i in 4:
		# по одному бойцу за кадр — без рывка при спавне отряда
		await get_tree().process_frame
		if gen != _squad_gen or not is_instance_valid(omon_car):
			return
		var trooper: Node3D = omon_script.new() as Node3D
		trooper.position = spawn_pos
		add_child(trooper)
		if trooper.has_method("setup"):
			trooper.call("setup", player)
		if trooper.has_method("set_in_vehicle"):
			trooper.call("set_in_vehicle")
		squad.append(trooper)

	if _omon_squad_manager != null:
		_omon_squad_manager.create_squad(self, squad)
		_omon_squad_manager.on_wanted_level_changed(player.wanted_stars)

	var ai := OMONRaptorAI.new()
	ai.vehicle = omon_car
	ai.target = player
	ai.squad_units = squad
	omon_car.add_child(ai)

	omon_car.start_pursuit(player)
	preload("res://scripts/police/CopSeat.gd").fill(omon_car, squad)
	if touch_controls != null and touch_controls.has_method("_show_toast"):
		touch_controls.call("_show_toast", "5★ ВЫЕХАЛ FORD RAPTOR ОМОНА")

func _update_wanted_evasion(delta: float) -> void:
	var seen: bool = false
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var p_eye: Vector3 = player.global_position + Vector3(0.0, 1.35, 0.0)
	for c in get_tree().get_nodes_in_group("police"):
		if c == null or not (c is Node3D):
			continue
		var st = c.get("state")
		var is_dead_or_hidden: bool = (st != null and ((c.get("hp") != null and float(c.get("hp")) <= 0.0) or (c.is_in_group("omon") and int(st) == 0)))
		if is_dead_or_hidden:
			continue
		var dist: float = (c as Node3D).global_position.distance_to(player.global_position)
		if dist <= 38.0:
			if space != null:
				var q := PhysicsRayQueryParameters3D.create((c as Node3D).global_position + Vector3(0.0, 1.4, 0.0), p_eye, 1)
				var hit: Dictionary = space.intersect_ray(q)
				if hit.is_empty():
					seen = true
					break
			else:
				seen = true
				break
	if seen:
		_unseen_timer = 0.0
		player.set_meta("wanted_evading", false)
	else:
		_unseen_timer += delta
		player.set_meta("wanted_evading", _unseen_timer >= 5.0)
		if _unseen_timer >= 14.0:
			_unseen_timer = 0.0
			_omon_dispatched = false
			player.wanted_stars = 0
			player.set_meta("wanted_evading", false)
			for c in get_tree().get_nodes_in_group("police"):
				if c != null and c.has_method("reset_peaceful"):
					c.call("reset_peaceful")
			if touch_controls != null and touch_controls.has_method("_show_toast"):
				touch_controls.call("_show_toast", "РОЗЫСК СНЯТ")

func _check_police_reinforcements() -> void:
	var alive_cops: int = 0
	var dead_cops: Array[Node3D] = []
	var all_cops: Array = get_tree().get_nodes_in_group("police")

	for c in all_cops:
		if c == null or not (c is Node3D):
			continue
		if c.get("hp") != null and float(c.get("hp")) <= 0.0:
			dead_cops.append(c as Node3D)
		else:
			alive_cops += 1

	# Поддерживаем чистоту сцены на iPhone (удаляем самые старые обысканные трупы)
	while dead_cops.size() > MAX_CORPSES:
		var old_idx: int = 0
		for i in range(dead_cops.size()):
			if bool(dead_cops[i].get("is_looted")):
				old_idx = i
				break
		var victim: Node3D = dead_cops.pop_at(old_idx)
		if is_instance_valid(victim):
			victim.queue_free()

	# Плавное масштабирование копов по звёздам розыска (как в GTA 6)
	var target_cops: int = 2
	if player.wanted_stars == 2:
		target_cops = 3
	elif player.wanted_stars == 3:
		target_cops = 4
	elif player.wanted_stars >= 4:
		target_cops = 5

	if alive_cops < target_cops:
		var sp: Vector3 = _pick_realistic_spawn_point(all_cops)
		if sp != Vector3.INF:
			var cop := _spawn_cop(sp, [
				sp,
				player.global_position + Vector3(randf_range(-10.0, 10.0), 0.0, randf_range(-8.0, 8.0)),
			])
			if cop != null and cop.has_method("trigger_aggro"):
				cop.call("trigger_aggro", player.wanted_stars)

func _pick_realistic_spawn_point(existing_cops: Array) -> Vector3:
	if player == null:
		return Vector3.INF

	var cam := get_viewport().get_camera_3d()
	var cam_fwd: Vector3 = Vector3.FORWARD
	if cam != null:
		cam_fwd = -cam.global_basis.z
		cam_fwd.y = 0.0
		if cam_fwd.length_squared() > 0.001:
			cam_fwd = cam_fwd.normalized()

	var best_out_of_view: Array[Vector3] = []
	var fallback_far: Array[Vector3] = []

	for sp in _city_spawn_points:
		var to_sp: Vector3 = sp - player.global_position
		to_sp.y = 0.0
		var dist: float = to_sp.length()
		if dist < 42.0 or dist > 98.0:
			continue

		# Не спавнить вплотную к другим живым копам (чтобы не стояли кучей)
		var too_close: bool = false
		for c in existing_cops:
			if c != null and c is Node3D and int(c.get("state")) != 4:
				if (c as Node3D).global_position.distance_to(sp) < 10.0:
					too_close = true
					break
		if too_close:
			continue

		var dir_to_sp: Vector3 = to_sp / maxf(dist, 0.01)
		var view_dot: float = cam_fwd.dot(dir_to_sp)
		if view_dot < 0.25:
			best_out_of_view.append(sp)
		else:
			fallback_far.append(sp)

	if best_out_of_view.size() > 0:
		return best_out_of_view[randi() % best_out_of_view.size()]
	if fallback_far.size() > 0:
		return fallback_far[randi() % fallback_far.size()]
	return Vector3.INF

func _spawn_initial_police() -> void:
	# Спокойный патруль из 3 копов на безопасном расстоянии друг от друга
	var routes: Array = [
		[Vector3(-1.0, 0.1, 30.0), Vector3(-1.0, 0.1, 55.0)],
		[Vector3(-60.0, 0.1, -4.0), Vector3(-25.0, 0.1, -4.0)],
		[Vector3(-86.0, 0.2, -4.0), Vector3(-72.0, 0.2, -4.0)],
	]
	for r in routes:
		_spawn_cop(r[0], r)

func _spawn_cop(pos: Vector3, route: Array) -> Node3D:
	var cop_script := load("res://scripts/police_officer.gd") as GDScript
	if cop_script == null:
		return null
	var cop: Node3D = cop_script.new() as Node3D
	cop.position = pos
	add_child(cop)
	if cop.has_method("setup"):
		cop.call("setup", player)
	if cop.has_method("set_patrol_route"):
		var pts: Array[Vector3] = []
		for p in route:
			pts.append(p)
		cop.call("set_patrol_route", pts)
	return cop


func _build_moscow_city_backdrop() -> void:
	var tex := load("res://assets/textures/moscow_city_sky.jpg") as Texture2D
	if tex == null:
		return
	var cyl := CylinderMesh.new()
	cyl.top_radius = 190.0
	cyl.bottom_radius = 190.0
	cyl.height = 108.0
	cyl.radial_segments = 48
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_FRONT
	mat.albedo_texture = tex
	mat.uv1_scale = Vector3(3.0, 1.0, 1.0)
	mat.disable_fog = true
	mat.albedo_color = Color(1.0, 0.94, 0.98, 1.0)

	var sky_ring := MeshInstance3D.new()
	sky_ring.name = "MoscowCityBackdrop"
	sky_ring.mesh = cyl
	sky_ring.material_override = mat
	sky_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sky_ring.position = Vector3(12.0, 34.0, 16.0)
	add_child(sky_ring)

func _build_gta6_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()

	var pano_tex := load("res://assets/textures/moscow_city_panorama.jpg") as Texture2D
	var sky_mat: Material
	if pano_tex != null:
		var pm := PanoramaSkyMaterial.new()
		pm.panorama = pano_tex
		pm.energy_multiplier = 1.05
		sky_mat = pm
	else:
		var proc := ProceduralSkyMaterial.new()
		proc.sky_top_color = Color(0.22, 0.42, 0.72, 1.0)
		proc.sky_horizon_color = Color(0.72, 0.80, 0.88, 1.0)
		sky_mat = proc

	var sky := Sky.new()
	sky.sky_material = sky_mat

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.55
	env.ambient_light_color = Color(0.62, 0.68, 0.78, 1.0)
	env.ambient_light_energy = 0.85

	env.fog_enabled = true
	env.fog_light_color = Color(0.68, 0.74, 0.82, 1.0)
	env.fog_light_energy = 0.65
	env.fog_density = 0.0012
	env.fog_sky_affect = 0.32

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.02
	env.glow_enabled = true
	env.glow_intensity = 0.22
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.05

	we.environment = env
	add_child(we)

func _build_ground_and_road() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.name = "CityFloor"
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	add_child(floor_body)

	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(680.0, 1.0, 420.0)
	cs.shape = box
	cs.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(cs)

	var asphalt_mesh := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(680.0, 420.0)
	asphalt_mesh.mesh = pm
	var asphalt_mat := StandardMaterial3D.new()
	asphalt_mat.albedo_color = Color(0.11, 0.10, 0.14, 1.0)
	asphalt_mat.roughness = 0.42
	asphalt_mat.metallic = 0.12
	asphalt_mesh.material_override = asphalt_mat
	asphalt_mesh.position = Vector3(0.0, -0.02, 0.0)
	add_child(asphalt_mesh)

	# Двойная жёлтая осевая и полосы главного бульвара
	var yellow_mat := StandardMaterial3D.new()
	yellow_mat.albedo_color = Color(0.98, 0.78, 0.24, 1.0)
	yellow_mat.roughness = 0.65
	for offset_z in [5.25, 5.75]:
		var line := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(260.0, 0.02, 0.18)
		line.mesh = lm
		line.material_override = yellow_mat
		line.position = Vector3(0.0, 0.005, offset_z)
		add_child(line)

	var white_mat := StandardMaterial3D.new()
	white_mat.albedo_color = Color(0.90, 0.88, 0.94, 0.85)
	for i in range(-14, 15):
		for lane_z in [0.5, 10.5]:
			var dash := MeshInstance3D.new()
			var dm := BoxMesh.new()
			dm.size = Vector3(3.8, 0.02, 0.16)
			dash.mesh = dm
			dash.material_override = white_mat
			dash.position = Vector3(float(i) * 8.5, 0.005, lane_z)
			add_child(dash)

	# Тротуарная полоса перед зданиями (зона возврата домой)
	var sidewalk := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(280.0, 0.10, 4.5)
	sidewalk.mesh = sm
	var sw_mat := StandardMaterial3D.new()
	sw_mat.albedo_color = Color(0.28, 0.25, 0.32, 1.0)
	sw_mat.roughness = 0.80
	sidewalk.material_override = sw_mat
	sidewalk.position = Vector3(0.0, 0.02, -5.2)
	add_child(sidewalk)

func _build_city_geometry() -> void:
	if ResourceLoader.exists(CUSTOM_CITY_MODEL_PATH):
		var packed: PackedScene = load(CUSTOM_CITY_MODEL_PATH) as PackedScene
		if packed != null:
			var city_node: Node3D = packed.instantiate() as Node3D
			city_node.name = "CustomCity"
			city_node.scale = Vector3(CITY_SCALE, CITY_SCALE, CITY_SCALE)
			city_node.position = CITY_OFFSET
			add_child(city_node)
			_add_building_colliders(city_node)
			return

func _build_military_base_and_road() -> void:
	# Подъездная двухполосная дорога от главного бульвара (Z=14) прямо к КПП военной базы (Z=38)
	var road_mat := StandardMaterial3D.new()
	road_mat.albedo_color = Color(0.12, 0.12, 0.15, 1.0)
	road_mat.roughness = 0.48
	road_mat.metallic = 0.08

	var access_road := MeshInstance3D.new()
	var arm := BoxMesh.new()
	arm.size = Vector3(12.0, 0.03, 25.5)
	access_road.mesh = arm
	access_road.material_override = road_mat
	access_road.position = Vector3(BASE_ROAD_X, 0.002, 26.2)
	add_child(access_road)

	# Бетонная площадка-плац под самой военной базой (чтобы забор и вышки стояли на ровном бетоне)
	var pad := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(56.0, 0.04, 40.0)
	pad.mesh = pm
	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(0.24, 0.24, 0.22, 1.0)
	pad_mat.roughness = 0.88
	pad.material_override = pad_mat
	pad.position = Vector3(BASE_ROAD_X, 0.001, 54.0)
	add_child(pad)

	# Жёлтая осевая и белые боковые линии подъезда
	var y_mat := StandardMaterial3D.new()
	y_mat.albedo_color = Color(0.98, 0.78, 0.24, 1.0)
	var w_mat := StandardMaterial3D.new()
	w_mat.albedo_color = Color(0.92, 0.92, 0.96, 0.90)

	for i in range(4):
		var dash := MeshInstance3D.new()
		var dm := BoxMesh.new()
		dm.size = Vector3(0.20, 0.02, 3.6)
		dash.mesh = dm
		dash.material_override = y_mat
		dash.position = Vector3(BASE_ROAD_X, 0.012, 19.0 + float(i) * 5.2)
		add_child(dash)

	for sx in [-5.4, 5.4]:
		var edge := MeshInstance3D.new()
		var em := BoxMesh.new()
		em.size = Vector3(0.18, 0.02, 23.5)
		edge.mesh = em
		edge.material_override = w_mat
		edge.position = Vector3(BASE_ROAD_X + sx, 0.012, 26.2)
		add_child(edge)

	# Пешеходный переход (зебра) на съезде с главного бульвара
	for s in range(-4, 5):
		var stripe := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.55, 0.02, 2.2)
		stripe.mesh = sm
		stripe.material_override = w_mat
		stripe.position = Vector3(BASE_ROAD_X + float(s) * 1.15, 0.014, 15.2)
		add_child(stripe)

	# Фонари-прожекторы вдоль подъезда и у ворот базы
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.20, 0.22, 0.20, 1.0)
	var amber_col := Color(1.0, 0.72, 0.30, 1.0)
	for lp in [
		Vector3(BASE_ROAD_X - 7.0, 0.0, 20.0),
		Vector3(BASE_ROAD_X + 7.0, 0.0, 20.0),
		Vector3(BASE_ROAD_X - 7.5, 0.0, 34.5),
		Vector3(BASE_ROAD_X + 7.5, 0.0, 34.5),
	]:
		var pole := MeshInstance3D.new()
		var bp := BoxMesh.new()
		bp.size = Vector3(0.20, 6.2, 0.20)
		pole.mesh = bp
		pole.material_override = pole_mat
		pole.position = lp + Vector3(0.0, 3.1, 0.0)
		add_child(pole)

		var lamp := OmniLight3D.new()
		lamp.position = lp + Vector3(0.0, 6.2, 0.0)
		lamp.light_color = amber_col
		lamp.light_energy = 3.2
		lamp.omni_range = 20.0
		add_child(lamp)

	# Сама модель военной базы с коллизиями стен, заборов и вышек
	if ResourceLoader.exists(MILITARY_BASE_MODEL_PATH):
		var packed: PackedScene = load(MILITARY_BASE_MODEL_PATH) as PackedScene
		if packed != null:
			var base_node: Node3D = packed.instantiate() as Node3D
			base_node.name = "MilitaryBase"
			base_node.position = MILITARY_BASE_POS
			add_child(base_node)
			_add_military_colliders(base_node)

func _add_military_colliders(node: Node) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mi := node as MeshInstance3D
		var aabb: AABB = mi.mesh.get_aabb()
		if aabb.size.length() >= 0.9:
			mi.create_trimesh_collision()
			for ch in mi.get_children():
				if ch is StaticBody3D:
					(ch as StaticBody3D).collision_layer = 1
					(ch as StaticBody3D).collision_mask = 0
	for ch in node.get_children():
		_add_military_colliders(ch)

func _build_gta6_lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -58.0, 0.0)
	sun.light_color = Color(1.0, 0.95, 0.86, 1.0)
	sun.light_energy = 1.65
	sun.shadow_enabled = SettingsManager.shadows_reflections
	sun.shadow_bias = 0.05
	sun.directional_shadow_max_distance = 40.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)
	_sun = sun

	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-28.0, 128.0, 0.0)
	rim.light_color = Color(0.32, 0.72, 1.0, 1.0)
	rim.light_energy = 0.12
	add_child(rim)

func _build_neon_boulevard_lamps() -> void:
	var lamp_positions: Array[Vector3] = [
		Vector3(-42.0, 0.0, -3.2),
		Vector3(-18.0, 0.0, -3.2),
		Vector3(18.0, 0.0, -3.2),
		Vector3(42.0, 0.0, -3.2),
		Vector3(-30.0, 0.0, 14.2),
		Vector3(0.0, 0.0, 14.2),
		Vector3(30.0, 0.0, 14.2),
	]
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.16, 0.15, 0.22, 1.0)
	pole_mat.metallic = 0.6
	pole_mat.roughness = 0.35

	var pink_col := Color(1.0, 0.30, 0.72, 1.0)
	var cyan_col := Color(0.18, 0.88, 1.0, 1.0)

	for i in range(lamp_positions.size()):
		var lp: Vector3 = lamp_positions[i]
		var col: Color = pink_col if (i % 2 == 0) else cyan_col

		var pole := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.18, 5.6, 0.18)
		pole.mesh = pm
		pole.material_override = pole_mat
		pole.position = lp + Vector3(0.0, 2.8, 0.0)
		add_child(pole)

		var bulb := MeshInstance3D.new()
		var bm := SphereMesh.new()
		bm.radius = 0.26
		bm.height = 0.52
		bulb.mesh = bm
		var bmat := StandardMaterial3D.new()
		bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bmat.albedo_color = col
		bmat.emission_enabled = true
		bmat.emission = col
		bmat.emission_energy_multiplier = 2.8
		bulb.material_override = bmat
		bulb.position = lp + Vector3(0.0, 5.75, 0.0)
		add_child(bulb)

		var light := OmniLight3D.new()
		light.position = lp + Vector3(0.0, 5.4, 0.0)
		light.light_color = col
		light.light_energy = 3.2
		light.omni_range = 19.0
		light.omni_attenuation = 1.2
		light.distance_fade_enabled = true
		light.distance_fade_begin = 35.0
		light.distance_fade_length = 10.0
		add_child(light)

func _build_house_door_marker() -> void:
	var ring := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.1
	cyl.bottom_radius = 1.1
	cyl.height = 0.05
	ring.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.22, 0.90, 1.0, 0.65)
	ring.material_override = mat
	ring.position = HOUSE_DOOR_POS
	add_child(ring)

	var beacon := MeshInstance3D.new()
	var bc := CylinderMesh.new()
	bc.top_radius = 0.14
	bc.bottom_radius = 0.85
	bc.height = 2.6
	beacon.mesh = bc
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.albedo_color = Color(0.22, 0.90, 1.0, 0.18)
	beacon.material_override = bmat
	beacon.position = HOUSE_DOOR_POS + Vector3(0.0, 1.3, 0.0)
	add_child(beacon)

func _add_building_colliders(node: Node) -> void:
	var nname: String = node.name.to_lower()
	if "stoplight" in nname:
		return
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mi := node as MeshInstance3D
		var aabb: AABB = mi.mesh.get_aabb()
		# Пропускаем слишком мелкие детали для высокого FPS на iPhone
		if aabb.size.y >= 150.0 and aabb.size.length() >= 180.0:
			mi.create_trimesh_collision()
			for ch in mi.get_children():
				if ch is StaticBody3D:
					(ch as StaticBody3D).collision_layer = 1
					(ch as StaticBody3D).collision_mask = 0
	for ch in node.get_children():
		_add_building_colliders(ch)

var _air: PoliceHeli = null
var _air_cd: float = 0.0

func _add_heli(at: Vector3, hunting: bool) -> PoliceHeli:
	var h := PoliceHeli.new()
	h.ai = hunting
	h.target = player
	h.position = at
	add_child(h)
	return h

func _update_heli(delta: float) -> void:
	if player == null:
		return
	_air_cd -= delta
	var alive := is_instance_valid(_air) and not _air.is_wrecked()
	if player.wanted_stars >= 5 and not player.is_dead:
		if (not alive or _air.leaving) and _air_cd <= 0.0:
			_air = _add_heli(player.global_position + Vector3(90, 45, 60), true)
			_air_cd = 45.0
			if touch_controls != null:
				touch_controls.call("_show_toast", "5★ ПОДНЯТ ПОЛИЦЕЙСКИЙ ВЕРТОЛЁТ")
	elif alive and (player.wanted_stars == 0 or player.is_dead):
		_air.leaving = true
		_air_cd = 0.0

# ближайшая к старту открытая площадка: ничего нет над землёй в объёме вертолёта
func _open_pad(world: Node3D) -> Vector3:
	var shape := BoxShape3D.new()
	shape.size = Vector3(11.0, 30.0, 11.0)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = 1
	for r in range(9, 90, 4):
		for i in 16:
			var a := TAU * i / 16.0
			var g: Vector3 = world.ground(3.0 + cos(a) * r, 3.0 + sin(a) * r)
			if absf(g.y - player.spawn_position.y) > 1.0:
				continue
			q.transform = Transform3D(Basis(), g + Vector3.UP * 15.6)
			if get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
				return g + Vector3.UP * 0.2
	return world.ground(-9.0, 9.0)
