extends Node3D
class_name TestPolygon

signal wanted_changed(stars: int, evading: bool)

@onready var jason: JasonController = $Jason
@onready var hud: CanvasLayer = get_node_or_null("HUD")

var director: CutsceneDirector = null
var wanted_level := 0
var is_evading := false
var _evade_timer := 0.0
var _spawn_cd := 0.0
var _kills_count := 0
var _t := 0.0
var _played_police_intro := false

var _cops: Array[PoliceOfficer] = []
var _cars: Array[PoliceCar] = []
var _peds: Array[PedestrianNPC] = []
var _pickups: Array[Dictionary] = []
var _cash_audio: AudioStreamPlayer = null

const DOOR_POS := Vector3(0.0, 0.0, -24.5)
const EVADE_TIME := 16.0

func _ready() -> void:
	GameSettings.set_stage("TestPolygon:_ready_start")
	_setup_gta_atmosphere()
	_build_environment_geometry()
	_spawn_player_vehicle()
	_setup_audio()
	_setup_cutscenes()
	if jason:
		jason.set_door_portal(DOOR_POS, "В АПАРТАМЕНТЫ", "res://scenes/LivingRoom.tscn")
		jason.weapon_fired.connect(_on_player_weapon_fired)
		jason.player_wasted.connect(_on_player_wasted)
		if jason.has_signal("door_requested"):
			jason.door_requested.connect(_on_door_cutscene)
	_spawn_pedestrians(10)
	GameSettings.set_stage("TestPolygon:_ready_done")

func _setup_gta_atmosphere() -> void:
	var we: WorldEnvironment = get_node_or_null("WorldEnvironment")
	if we and we.environment:
		var env: Environment = we.environment
		var sky_mat := ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color(0.025, 0.042, 0.115)
		sky_mat.sky_horizon_color = Color(0.145, 0.165, 0.285)
		sky_mat.ground_bottom_color = Color(0.02, 0.022, 0.035)
		sky_mat.ground_horizon_color = Color(0.10, 0.11, 0.18)
		sky_mat.sky_curve = 0.14
		var sky := Sky.new()
		sky.sky_material = sky_mat
		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_energy = 0.85
		env.fog_enabled = true
		env.fog_light_color = Color(0.11, 0.13, 0.22)
		env.fog_density = 0.0055
		env.fog_sky_affect = 0.42
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_exposure = 1.18
		env.glow_enabled = true
		env.glow_intensity = 0.62
		env.glow_bloom = 0.24

func _spawn_player_vehicle() -> void:
	var car := GTAVehicle.new()
	car.is_police = false
	car.position = Vector3(4.2, 0.05, -16.0)
	car.rotation.y = 0.0
	add_child(car)

func _setup_cutscenes() -> void:
	director = CutsceneDirector.new()
	add_child(director)
	if hud and hud.has_signal("wasted_sequence_done"):
		hud.wasted_sequence_done.connect(_on_wasted_exit_cutscene)

func _setup_audio() -> void:
	var city_stream: AudioStream = load("res://assets/audio/night_city_ambient.wav")
	if city_stream:
		var ca := AudioStreamPlayer.new()
		ca.stream = city_stream
		ca.volume_db = -10.5
		ca.autoplay = true
		ca.finished.connect(func():
			if is_inside_tree(): ca.play()
		)
		add_child(ca)

	_cash_audio = AudioStreamPlayer.new()
	_cash_audio.stream = load("res://assets/audio/cash_pickup.wav")
	_cash_audio.volume_db = -2.0
	add_child(_cash_audio)

func _make_mat(col: Color, rough: float = 0.85, emit: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	return m

func _add_box_static(pos: Vector3, sz: Vector3, mat: StandardMaterial3D) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.position = pos
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	sb.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = sz
	cs.shape = bs
	sb.add_child(cs)
	add_child(sb)

func _build_environment_geometry() -> void:
	var m_asphalt := _make_mat(Color(0.08, 0.085, 0.105), 0.42)
	m_asphalt.metallic = 0.12
	m_asphalt.clearcoat_enabled = true
	m_asphalt.clearcoat = 0.35
	m_asphalt.clearcoat_roughness = 0.25

	var m_sidewalk := _make_mat(Color(0.22, 0.23, 0.26), 0.84)
	var m_stripe := _make_mat(Color(0.85, 0.85, 0.82), 0.65)
	var m_yellow := _make_mat(Color(0.88, 0.68, 0.16), 0.65)
	var m_wall := _make_mat(Color(0.14, 0.15, 0.18), 0.88)
	var m_cover := _make_mat(Color(0.26, 0.28, 0.32), 0.80)

	_add_box_static(Vector3(0, -0.25, 0), Vector3(64, 0.5, 64), m_asphalt)

	for sx in [-15.5, 15.5]:
		for sz in [-15.5, 15.5]:
			_add_box_static(Vector3(sx, 0.04, sz), Vector3(17.0, 0.08, 17.0), m_sidewalk)

	for z in range(-24, 26, 4):
		if abs(z) > 6:
			_add_box_static(Vector3(0, 0.005, float(z)), Vector3(0.18, 0.01, 2.0), m_yellow)
	for x in range(-24, 26, 4):
		if abs(x) > 6:
			_add_box_static(Vector3(float(x), 0.005, 0), Vector3(2.0, 0.01, 0.18), m_yellow)

	for i in range(-5, 6, 2):
		_add_box_static(Vector3(float(i) * 1.1, 0.006, -6.5), Vector3(0.65, 0.01, 2.2), m_stripe)
		_add_box_static(Vector3(float(i) * 1.1, 0.006, 6.5), Vector3(0.65, 0.01, 2.2), m_stripe)

	_add_box_static(Vector3(0, 2.0, -29), Vector3(60, 4.0, 1.0), m_wall)
	_add_box_static(Vector3(0, 2.0, 29), Vector3(60, 4.0, 1.0), m_wall)
	_add_box_static(Vector3(-29, 2.0, 0), Vector3(1.0, 4.0, 60), m_wall)
	_add_box_static(Vector3(29, 2.0, 0), Vector3(1.0, 4.0, 60), m_wall)

	for cpos in [Vector3(-6.2, 0.55, -8.5), Vector3(6.2, 0.55, -8.5), Vector3(-8.5, 0.55, 8.5), Vector3(8.5, 0.55, 8.5)]:
		_add_box_static(cpos, Vector3(2.4, 1.1, 0.75), m_cover)

	var m_bulb := _make_mat(Color(1.0, 0.90, 0.70), 0.2, Color(1.0, 0.85, 0.58), 3.0)
	for lp in [Vector3(-7.4, 0, -7.4), Vector3(7.4, 0, -7.4), Vector3(-7.4, 0, 7.4), Vector3(7.4, 0, 7.4)]:
		_add_box_static(lp + Vector3(0, 2.6, 0), Vector3(0.18, 5.2, 0.18), m_wall)
		var b_mi := MeshInstance3D.new()
		var b_bm := BoxMesh.new()
		b_bm.size = Vector3(0.42, 0.16, 0.42)
		b_bm.material = m_bulb
		b_mi.mesh = b_bm
		b_mi.position = lp + Vector3(0, 5.2, 0)
		add_child(b_mi)

		var lamp := OmniLight3D.new()
		lamp.position = lp + Vector3(0, 5.0, 0)
		lamp.light_color = Color(1.0, 0.84, 0.62)
		lamp.light_energy = 2.8
		lamp.omni_range = 17.0
		lamp.shadow_enabled = false
		add_child(lamp)

	_add_box_static(DOOR_POS + Vector3(0, 1.25, -3.5), Vector3(2.2, 2.6, 0.4), _make_mat(Color(0.12, 0.14, 0.18), 0.7))
	var ring := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.85
	cyl.bottom_radius = 0.85
	cyl.height = 0.05
	cyl.material = _make_mat(Color(0.294, 0.639, 0.890, 0.85), 0.4, Color(0.294, 0.639, 0.890), 2.2)
	ring.mesh = cyl
	ring.position = DOOR_POS + Vector3(0, 0.04, 0)
	add_child(ring)

func _spawn_pedestrians(count: int) -> void:
	var spots := [
		Vector3(-9.5, 0, -9.5), Vector3(9.5, 0, -9.5),
		Vector3(-9.5, 0, 9.5), Vector3(9.5, 0, 9.5),
		Vector3(-12.0, 0, 2.0), Vector3(12.0, 0, -2.0),
		Vector3(3.0, 0, 11.5), Vector3(-3.0, 0, -11.5),
		Vector3(15.0, 0, 14.0), Vector3(-15.0, 0, -14.0)
	]
	for i in range(count):
		var ped := PedestrianNPC.new()
		add_child(ped)
		ped.global_position = spots[i % spots.size()] + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
		ped.died.connect(_on_ped_died)
		_peds.append(ped)

func _on_player_weapon_fired() -> void:
	if jason == null:
		return
	for p in _peds:
		if is_instance_valid(p) and not p.is_dead:
			if p.global_position.distance_to(jason.global_position) < 18.0:
				p.alert_panic(jason.global_position)
	if wanted_level == 0:
		_set_wanted(1)

func _on_ped_died(npc: PedestrianNPC, by_player: bool) -> void:
	if by_player:
		_kills_count += 1
		_spawn_cash_drop(npc.global_position + Vector3(0, 0.12, 0), randi_range(120, 340))
		var target_stars := 1 if _kills_count < 2 else (2 if _kills_count < 4 else 3)
		_set_wanted(maxi(wanted_level, target_stars))

func _on_cop_died(cop: PoliceOfficer, by_player: bool) -> void:
	if by_player:
		_kills_count += 1
		_spawn_cash_drop(cop.global_position + Vector3(0, 0.12, 0), randi_range(180, 420))
		var next_s := mini(5, maxi(3, wanted_level + 1))
		_set_wanted(next_s)

func _set_wanted(stars: int) -> void:
	var prev := wanted_level
	wanted_level = clampi(stars, 0, 5)
	if wanted_level > 0:
		is_evading = false
		_evade_timer = EVADE_TIME
		if prev == 0:
			_spawn_cd = 0.05
	emit_signal("wanted_changed", wanted_level, is_evading)

func _spawn_cash_drop(pos: Vector3, amount: int) -> void:
	var holder := Node3D.new()
	holder.position = pos
	add_child(holder)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.28, 0.08, 0.15)
	bm.material = _make_mat(Color(0.22, 0.78, 0.34), 0.5, Color(0.25, 0.90, 0.38), 1.4)
	mi.mesh = bm
	holder.add_child(mi)
	_pickups.append({"node": holder, "base_y": pos.y, "amount": amount})

func _spawn_police_unit() -> void:
	if jason == null:
		return
	var spawn_edges := [
		Vector3(-19.5, 0, 2.5),
		Vector3(19.5, 0, -2.5),
		Vector3(2.5, 0, 19.5),
		Vector3(-2.5, 0, -15.5)
	]
	var sp: Vector3 = spawn_edges[randi() % spawn_edges.size()]
	var dir_to_p := (jason.global_position - sp)
	dir_to_p.y = 0.0
	if dir_to_p.length() < 1.0:
		dir_to_p = Vector3(1, 0, 0)
	var stop_pos := jason.global_position - dir_to_p.normalized() * randf_range(9.5, 13.5)
	stop_pos.x = clampf(stop_pos.x, -22.0, 22.0)
	stop_pos.z = clampf(stop_pos.z, -22.0, 22.0)
	stop_pos.y = 0.0

	var car := PoliceCar.new()
	car.target_pos = stop_pos
	car.target_player = jason
	add_child(car)
	car.global_position = sp
	car.arrived_and_deployed.connect(func(_c: PoliceCar, cops: Array):
		for cp in cops:
			cp.died.connect(_on_cop_died)
			_cops.append(cp)
	)
	_cars.append(car)
	if not _played_police_intro and director and not director.is_playing:
		_played_police_intro = true
		_play_police_arrival_cutscene(car)

func _play_police_arrival_cutscene(car: PoliceCar) -> void:
	if director == null or jason == null or not is_instance_valid(car):
		return
	jason.cutscene_lock = true
	jason.stop_attack()
	director.begin_cinema(hud, self, true)
	var cam := director.cam
	var mid := car.global_position.lerp(jason.global_position, 0.35)
	cam.global_position = mid + Vector3(2.6, 0.95, 2.6)
	cam.look_at(car.global_position + Vector3(0, 0.7, 0), Vector3.UP)

	var elapsed := 0.0
	while elapsed < 1.55:
		if director == null or director.is_skipped() or not is_inside_tree() or not is_instance_valid(car):
			break
		cam.look_at(car.global_position + Vector3(0, 0.7, 0), Vector3.UP)
		await get_tree().process_frame
		elapsed += get_process_delta_time()

	director.end_cinema(hud, jason.camera)
	jason.cutscene_lock = false

func _on_player_wasted() -> void:
	wanted_level = 0
	is_evading = false
	_kills_count = 0
	emit_signal("wanted_changed", 0, false)
	for c in _cops:
		if is_instance_valid(c) and not c.is_dead:
			c.stand_down = true
	for car in _cars:
		if is_instance_valid(car):
			car.turn_off_siren()
	GameSettings.spend_money(mini(250, GameSettings.money))
	if hud == null or not hud.has_signal("wasted_sequence_done"):
		if jason:
			jason.respawn_player(Vector3(0.0, 0.0, -21.0))

func _on_wasted_exit_cutscene() -> void:
	if jason == null:
		return
	jason.respawn_player(Vector3(0.0, 0.0, -21.0))
	if director == null:
		return
	jason.cutscene_lock = true
	director.begin_cinema(hud, self, true)
	director.fade_rect.color.a = 1.0
	director.caption_lbl.text = "ГОСПИТАЛЬ  •  -$250"
	director.caption_lbl.modulate.a = 1.0

	var cam := director.cam
	cam.global_position = Vector3(1.5, 0.55, -18.2)
	cam.look_at(jason.global_position + Vector3(0, 1.15, 0), Vector3.UP)

	var tw := create_tween().set_parallel(true)
	tw.tween_property(director.fade_rect, "color:a", 0.0, 0.65)
	tw.tween_property(director.caption_lbl, "modulate:a", 0.0, 0.55)
	tw.tween_property(cam, "global_position", Vector3(1.1, 1.65, -17.8), 1.45)
	await _wait_cutscene(1.45)

	director.end_cinema(hud, jason.camera)
	jason.cutscene_lock = false
	if hud and hud.has_method("show_area_banner"):
		hud.show_area_banner("ВЫПИСКА ИЗ ГОСПИТАЛЯ", "ТЕСТОВЫЙ ПОЛИГОН • NYC")

func _on_door_cutscene(target_scene: String) -> void:
	if director == null or director.is_playing or jason == null:
		return
	jason.cutscene_lock = true
	jason.stop_attack()
	director.begin_cinema(hud, self, true)
	var cam := director.cam
	cam.global_position = Vector3(1.85, 1.35, -22.1)
	cam.look_at(DOOR_POS + Vector3(0, 1.0, 0), Vector3.UP)

	var tw := create_tween().set_parallel(true)
	tw.tween_property(jason, "global_position", DOOR_POS, 0.85)
	tw.tween_property(cam, "global_position", Vector3(1.35, 1.25, -22.6), 0.85)
	await _wait_cutscene(0.75)

	var tw_fade := create_tween()
	tw_fade.tween_property(director.fade_rect, "color:a", 1.0, 0.45)
	await tw_fade.finished

	GameSettings.next_scene_path = target_scene
	get_tree().change_scene_to_file("res://scenes/LoadingScreen.tscn")

func _wait_cutscene(sec: float) -> void:
	var elapsed := 0.0
	while elapsed < sec:
		if director == null or director.is_skipped() or not is_inside_tree():
			return
		await get_tree().process_frame
		elapsed += get_process_delta_time()

func _process(delta: float) -> void:
	_t += delta

	for i in range(_cops.size() - 1, -1, -1):
		if not is_instance_valid(_cops[i]):
			_cops.remove_at(i)

	if wanted_level > 0 and jason and jason.hp > 0.0:
		var live_cops := 0
		var any_los := false
		for c in _cops:
			if is_instance_valid(c) and not c.is_dead:
				live_cops += 1
				if c.has_los:
					any_los = true

		var desired_cops := mini(6, wanted_level * 2)
		_spawn_cd -= delta
		if live_cops < desired_cops and _cars.size() < 3 and _spawn_cd <= 0.0:
			_spawn_police_unit()
			_spawn_cd = 4.5

		if any_los:
			is_evading = false
			_evade_timer = EVADE_TIME
		else:
			is_evading = true
			_evade_timer -= delta
			if _evade_timer <= 0.0:
				_set_wanted(0)
				for car in _cars:
					if is_instance_valid(car):
						car.turn_off_siren()
				for c in _cops:
					if is_instance_valid(c) and not c.is_dead:
						c.stand_down = true
		emit_signal("wanted_changed", wanted_level, is_evading)

	if jason:
		var j_xz := Vector2(jason.global_position.x, jason.global_position.z)
		for i in range(_pickups.size() - 1, -1, -1):
			var pk: Dictionary = _pickups[i]
			var n: Node3D = pk["node"]
			n.rotation.y += delta * 2.4
			n.position.y = pk["base_y"] + sin(_t * 3.2 + float(i)) * 0.05
			if j_xz.distance_to(Vector2(n.position.x, n.position.z)) < 1.25:
				GameSettings.add_money(pk["amount"])
				if _cash_audio: _cash_audio.play()
				n.queue_free()
				_pickups.remove_at(i)
