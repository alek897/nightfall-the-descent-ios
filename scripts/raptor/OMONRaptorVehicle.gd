class_name OMONRaptorVehicle
extends RaptorVehicle

## Полицейский Ford F-150 Raptor для отряда ОМОН (наследует физику RaptorVehicle).
## Особенности:
## - Утяжелённая масса (~2900 кг с бронеобвесом ОМОН)
## - Встроенная мигалка (LED__roof_RED__triple_flash / LED__roof_BLUE__triple_flash / spotlight_emis.001)
## - Не более 2 OmniLight3D без теней (оптимизация под iPhone 11)
## - Единый интерфейс enterable_vehicle: игрок может сесть после высадки ОМОНа

enum AIState { PATROL, PURSUIT, ARRIVED, DEPLOYING, ON_FOOT, PLAYER_DRIVEN }

signal siren_toggled(is_on: bool)
signal doors_opened(door_group: String)
signal unit_deployed(unit: Node3D)
signal pursuit_started(target: Node3D)
signal player_entered_omon_car(player: Node3D)
signal player_exited_omon_car(player: Node3D)

@export_group("ОМОН и броня")
@export var omon_mass_kg: float = 2900.0
@export var allow_hijack_while_occupied: bool = false

@export_group("Сирена и встроенная мигалка")
@export var siren_audio_stream: AudioStream
@export var flash_hz: float = 3.2
@export var emission_peak: float = 6.5

var ai_state: AIState = AIState.PATROL
var siren_on: bool = false
var _red_mats: Array[StandardMaterial3D] = []
var _blue_mats: Array[StandardMaterial3D] = []
var _strobe_mats: Array[StandardMaterial3D] = []
var _red_light: OmniLight3D = null
var _blue_light: OmniLight3D = null
var _siren_player: AudioStreamPlayer3D = null
var _flash_accum: float = 0.0
var _deployed_count: int = 0

func _ready() -> void:
	model_path = "res://assets/models/ford_f150_raptor_police.glb"
	super._ready()
	add_to_group("enterable_vehicle")
	add_to_group("omon_vehicle")
	# Утяжелённый броне-обвес ОМОНа
	mass = omon_mass_kg
	max_engine_force = 3810
	max_speed_kmh = 152
	_wheelbase = 3.65
	max_steer_low_speed_deg = 33
	max_brake_force = 119

	_bind_builtin_lightbar()
	_setup_siren_lights_and_audio()
	_apply_lightbar_state(0.0, 0.0, 0.0)

	driver_entered.connect(func(d):
		ai_state = AIState.PLAYER_DRIVEN
		if siren_on and _siren_player.stream != null and not _siren_player.playing:
			_siren_player.play()
		player_entered_omon_car.emit(d)
	)
	driver_exited.connect(func(d):
		ai_state = AIState.ON_FOOT
		player_exited_omon_car.emit(d)
	)

func _bind_builtin_lightbar() -> void:
	if _model_root == null:
		return
	_scan_lightbar_materials(_model_root)

func _scan_lightbar_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(s)
				if mat == null:
					continue
				var mn: String = mat.resource_name.to_lower()
				if "led__roof_red" in mn or "roof_red" in mn:
					var dup := mat.duplicate() as StandardMaterial3D
					if dup != null:
						mi.set_surface_override_material(s, dup)
						dup.emission_enabled = true
						_red_mats.append(dup)
				elif "led__roof_blue" in mn or "roof_blue" in mn:
					var dup := mat.duplicate() as StandardMaterial3D
					if dup != null:
						mi.set_surface_override_material(s, dup)
						dup.emission_enabled = true
						_blue_mats.append(dup)
				elif "spotlight_emis" in mn or "cencom_emissive" in mn:
					var dup := mat.duplicate() as StandardMaterial3D
					if dup != null:
						mi.set_surface_override_material(s, dup)
						dup.emission_enabled = true
						_strobe_mats.append(dup)
	for c in node.get_children():
		_scan_lightbar_materials(c)

func _setup_siren_lights_and_audio() -> void:
	# Лимит для iPhone: ровно 2 OmniLight3D без теней
	_red_light = OmniLight3D.new()
	_red_light.light_color = Color(1.0, 0.12, 0.16, 1.0)
	_red_light.light_energy = 0.0
	_red_light.omni_range = 10.5
	_red_light.shadow_enabled = false
	_red_light.position = Vector3(-0.55, 2.25, 0.25)
	add_child(_red_light)

	_blue_light = OmniLight3D.new()
	_blue_light.light_color = Color(0.14, 0.42, 1.0, 1.0)
	_blue_light.light_energy = 0.0
	_blue_light.omni_range = 10.5
	_blue_light.shadow_enabled = false
	_blue_light.position = Vector3(0.55, 2.25, 0.25)
	add_child(_blue_light)

	_siren_player = AudioStreamPlayer3D.new()
	_siren_player.max_distance = 90.0
	_siren_player.unit_size = 9.0
	_siren_player.volume_db = -8.0
	_siren_player.bus = "World"
	# своего звука у сирены не было — берём петлю из игры
	_siren_player.stream = siren_audio_stream if siren_audio_stream != null else AudioManager.make_loop("siren_wail")
	_siren_player.position = Vector3(0.0, 2.2, 0.2)
	add_child(_siren_player)

func set_siren(enabled: bool) -> void:
	if siren_on == enabled:
		return
	siren_on = enabled
	if _siren_player != null and _siren_player.stream != null:
		if siren_on and not _siren_player.playing:
			_siren_player.play()
		elif not siren_on and _siren_player.playing:
			_siren_player.stop()
	if not siren_on:
		_apply_lightbar_state(0.0, 0.0, 0.0)
	siren_toggled.emit(siren_on)

func toggle_siren() -> void:
	set_siren(not siren_on)

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not siren_on:
		return
	_flash_accum += delta * flash_hz * TAU
	# Реалистичный паттерн «тройной стробоскоп»: красный слева / синий справа
	var wave: float = sin(_flash_accum)
	var triple: float = 1.0 if sin(_flash_accum * 3.0) > 0.1 else 0.0
	var red_e: float = triple * emission_peak if wave >= 0.0 else 0.0
	var blue_e: float = triple * emission_peak if wave < 0.0 else 0.0
	_apply_lightbar_state(red_e, blue_e, triple * 2.5)

func _apply_lightbar_state(red_e: float, blue_e: float, strobe_e: float) -> void:
	for m in _red_mats:
		m.emission = Color(1.0, 0.08, 0.12, 1.0)
		m.emission_energy_multiplier = red_e
	for m in _blue_mats:
		m.emission = Color(0.10, 0.38, 1.0, 1.0)
		m.emission_energy_multiplier = blue_e
	for m in _strobe_mats:
		m.emission = Color(1.0, 0.96, 0.90, 1.0)
		m.emission_energy_multiplier = strobe_e
	if _red_light != null:
		_red_light.light_energy = 3.2 if red_e > 0.01 else 0.0
	if _blue_light != null:
		_blue_light.light_energy = 3.2 if blue_e > 0.01 else 0.0

## Единый интерфейс enterable_vehicle для системы посадки игрока
func can_enter(player: Node3D) -> bool:
	if player == null:
		return false
	if global_position.distance_to(player.global_position) > interact_distance + 1.8:
		return false
	if allow_hijack_while_occupied:
		return true
	# По умолчанию: садиться можно только когда ОМОН уже высадился
	return ai_state != AIState.PURSUIT and ai_state != AIState.DEPLOYING and drive_state == DriveState.PARKED

func start_pursuit(target: Node3D) -> void:
	ai_state = AIState.PURSUIT
	drive_state = DriveState.DRIVING  # без этого грузовик ОМОНа стоял на тормозе
	set_siren(true)
	pursuit_started.emit(target)

func open_all_doors(open: bool) -> void:
	for k in ["fl", "fr", "rl", "rr"]:
		set_door(k, open)
	if open:
		doors_opened.emit("ALL")

## высадка четырёх бойцов: каждый выходит из своей двери и встаёт за ней
func deploy_squad(squad: Array[Node3D], target_player: Node3D) -> void:
	if ai_state == AIState.PLAYER_DRIVEN or ai_state == AIState.ON_FOOT:
		return
	ai_state = AIState.DEPLOYING
	drive_state = DriveState.PARKED
	engine_force = 0.0
	brake = max_handbrake_force
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_prev_vel = Vector3.ZERO
	if _siren_player != null:
		_siren_player.stop()  # мигалка горит, сирену глушим — слышно бойцов
	await get_tree().create_timer(0.35).timeout
	open_all_doors(true)
	await get_tree().create_timer(0.4).timeout
	# сиденье -> ступенька -> позиция за открытой дверью (+X — левый борт)
	var spots := [[Vector3(0.45, 0.0, 0.55), Vector3(1.75, 0.0, -0.05), Vector3(1.38, 0.0, 0.3)],
		[Vector3(-0.45, 0.0, 0.55), Vector3(-1.75, 0.0, -0.05), Vector3(-1.38, 0.0, 0.3)],
		[Vector3(0.45, 0.0, -0.45), Vector3(1.7, 0.0, -1.05), Vector3(1.36, 0.0, -0.75)],
		[Vector3(-0.45, 0.0, -0.45), Vector3(-1.7, 0.0, -1.05), Vector3(-1.36, 0.0, -0.75)]]
	for i in mini(squad.size(), 4):
		var u := squad[i]
		if not is_instance_valid(u):
			continue
		var sp: Array = spots[i]
		u.call("deploy_from_vehicle", to_global(sp[0]), to_global(sp[1]), to_global(sp[2]))
		u.set("cover_car", self)
		unit_deployed.emit(u)
		await get_tree().create_timer(0.18).timeout
	ai_state = AIState.ON_FOOT
