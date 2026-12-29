extends "res://scripts/City.gd"
## Тестовый полигон: та же полиция и ОМОН, что в городе, плюс админ-панель.
var _saved: Array = []
var _buttons: Array = []
var _box: VBoxContainer

func _ready() -> void:
	# всё, что получено на полигоне, не сохраняется
	_saved = [SettingsManager.player_money, SettingsManager.owns_pm, SettingsManager.pm_ammo]
	_city_spawn_points = [Vector3(-40, 0.05, -40), Vector3(40, 0.05, -40), Vector3(-40, 0.05, 40), Vector3(40, 0.05, 40)]
	_build_gta6_environment()
	_build_gta6_lighting()
	_slab(Vector3(0, -0.52, 0), Vector3(320, 1, 320), Color(0.3, 0.35, 0.2))
	get_child(-1).get_child(0).visible = false
	_range = preload("res://scripts/RangeLevel.gd").new()
	add_child(_range)
	_daylight()
	player.spawn_position = Vector3(0, 0.1, 6)
	player.global_position = player.spawn_position
	touch_controls.setup(player, player.camera_rig)
	_setup_omon_ai_manager()
	_spawn_player_raptor()
	# обычный Raptor — прямо перед игроком, чтобы его было видно со старта
	var raptor := get_node_or_null("FordRaptor") as Node3D
	if raptor != null:
		raptor.position = Vector3(4.5, 0.6, -2.0)
		raptor.rotation_degrees = Vector3(0.0, 160.0, 0.0)
	_start_ambient()
	_build_panel()
	player.set_physics_process(false)
	await _prewarm()
	player.set_physics_process(true)

var _range: Node3D

# ясный день вместо городского заката
func _daylight() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.3, 0.5, 0.82)
	sky_mat.sky_horizon_color = Color(0.8, 0.82, 0.82)
	sky_mat.ground_horizon_color = Color(0.7, 0.68, 0.6)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.78, 0.8, 0.82)
	env.fog_density = 0.004
	env.fog_sky_affect = 0.0
	for w in find_children("*", "WorldEnvironment", true, false):
		w.environment = env
	for l in find_children("*", "DirectionalLight3D", true, false):
		l.light_color = Color(1.0, 0.93, 0.8)
		l.light_energy = 1.2
		l.directional_shadow_max_distance = 45.0
		l.look_at_from_position(Vector3(5.5, 6.2, 4.5), Vector3.ZERO)

func _start_ambient() -> void:
	var src := load("res://assets/audio/polygon_ambient.ogg") as AudioStreamOggVorbis
	if src == null:
		return
	var loop := src.duplicate() as AudioStreamOggVorbis
	loop.loop = true
	var p := AudioStreamPlayer.new()
	p.stream = loop
	p.volume_db = -10.0
	add_child(p)
	p.play()

# поставить машину перед игроком (или создать, если её нет)
func _bring_car(police: bool) -> void:
	var car_name := "PolygonPoliceRaptor" if police else "FordRaptor"
	var car := get_node_or_null(car_name) as RaptorVehicle
	if player.vehicle != null:
		touch_controls._show_toast("СНАЧАЛА ВЫЙДИТЕ ИЗ МАШИНЫ", 1.6)
		return
	if car != null and car.is_wrecked():
		car.name = "OldWreck" + str(car.get_instance_id())
		car.queue_free()
		car = null
	if car == null:
		car = OMONRaptorVehicle.new() if police else RaptorVehicle.new()
		car.name = car_name
		car.position = Vector3(0.0, 0.8, -8.0)
		car.set_meta("keep", true)
		add_child(car)
		if police:
			var police_car := car as OMONRaptorVehicle
			police_car.ai_state = OMONRaptorVehicle.AIState.ON_FOOT
	var fwd: Vector3 = -player.camera_rig.camera.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.01 else Vector3.FORWARD
	var at: Vector3 = player.global_position + fwd * 6.5
	at = Vector3(clampf(at.x, -150.0, 150.0), 0.8, clampf(at.z, -150.0, 150.0))
	car.global_transform = Transform3D(Basis(Vector3.UP, atan2(fwd.x, fwd.z) + PI * 0.5), at)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car._prev_vel = Vector3.ZERO

func _sound_test() -> void:
	AudioServer.set_bus_mute(0, false)
	AudioManager.play_notification()
	AudioManager.play_ak74_shot()
	touch_controls._show_toast("ТЕСТ ЗВУКА: СИГНАЛ И ВЫСТРЕЛ", 2.0)

func _slab(at: Vector3, size: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.position = at
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	box.material = mat
	mi.mesh = box
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(mi)
	body.add_child(cs)
	add_child(body)

func _physics_process(_d: float) -> void:
	if player.global_position.y < -3.0:
		player.global_position = player.spawn_position
		player.velocity = Vector3.ZERO

func _exit_tree() -> void:
	Engine.time_scale = 1.0
	SettingsManager.player_money = _saved[0]
	SettingsManager.owns_pm = _saved[1]
	SettingsManager.pm_ammo = _saved[2]
	SettingsManager.save_settings()

func _spawn(n: int) -> void:
	for i in n:
		var at := player.global_position + Vector3(randf_range(-6, 6), 0.1, -10.0 - randf_range(0, 4))
		var cop := _spawn_cop(at, [at, at + Vector3(4, 0, 0)])
		if cop != null:
			cop.add_to_group("test_npc")

func _omon() -> void:
	player.wanted_stars = 5
	_omon_dispatched = true
	_dispatch_omon_squad()

func _clear() -> void:
	player.wanted_stars = 0
	_omon_dispatched = false
	_cleanup_omon()
	for n in get_tree().get_nodes_in_group("police"):
		n.queue_free()

func _arm(id: String) -> void:
	if id == "pm":
		SettingsManager.owns_pm = true
		player.add_ammo("pm", 48)
	else:
		if is_instance_valid(player._dropped_ak):
			player._dropped_ak.queue_free()
		player.has_ak = true
		player.add_ammo("ak74", 90)
	player.equip_weapon(id)

func _heal() -> void:
	if player.is_dead:
		player.respawn()
	player.hp = player.max_hp
	player.armor = player.max_armor

func _build_panel() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	_button(layer, "АДМИН", func(): _box.visible = not _box.visible).position = Vector2(470, 14)
	_box = VBoxContainer.new()
	_box.position = Vector2(470, 62)
	_box.visible = false
	layer.add_child(_box)
	var items := [["+ 1 КОП", func(): _spawn(1)], ["+ 3 КОПА", func(): _spawn(3)], ["ОМОН (5★)", _omon],
		["УБРАТЬ ВСЕХ", _clear], ["ДАТЬ АК-74", func(): _arm("ak74")], ["ДАТЬ ПМ", func(): _arm("pm")],
		["ЛЕЧИТЬ / ВОСКРЕСИТЬ", _heal], ["БЕССМЕРТИЕ ВКЛ/ВЫКЛ", func():
			player.god_mode = not player.god_mode
			touch_controls._show_toast("БЕССМЕРТИЕ: " + ("ВКЛ" if player.god_mode else "ВЫКЛ"), 1.4)],
		["РАПТОР СЮДА", func(): _bring_car(false)], ["ПОЛИЦ. РАПТОР", func(): _bring_car(true)],
		["ТЕСТ ЗВУКА", _sound_test], ["МИШЕНИ ЗАНОВО", func(): _range.reset()],
		["ДОМОЙ", func(): get_tree().change_scene_to_file.call_deferred("res://scenes/Game.tscn")]]
	var row: HBoxContainer = null
	for i in items.size():
		if i % 2 == 0:
			row = HBoxContainer.new()
			_box.add_child(row)
		_button(row, items[i][0], items[i][1])

func _button(parent: Node, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(190, 44)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(b)
	_buttons.append([b, action])
	return b

# касания панели перехватываются раньше игрового управления
func _input(e: InputEvent) -> void:
	var press: bool = (e is InputEventScreenTouch and e.pressed) or (e is InputEventMouseButton and e.pressed and e.device != InputEvent.DEVICE_ID_EMULATION)
	if not press:
		return
	for pair in _buttons:
		var b: Button = pair[0]
		if b.is_visible_in_tree() and b.get_global_rect().has_point(e.position):
			get_viewport().set_input_as_handled()
			pair[1].call()
			return

# На полигоне нет дорожной сети города. Отряд появляется пешком.
func _respond() -> void:
	pass

func _dispatch_omon_squad() -> void:
	_cleanup_omon()
	var gen := _squad_gen
	var team: Array[Node3D] = []
	for i in 4:
		await get_tree().process_frame
		if gen != _squad_gen:
			return
		var officer := OmonOfficer.new()
		var start := player.global_position + Vector3((i-1.5)*2.6,0.18,-14.0)
		add_child(officer)
		officer.setup(player)
		officer.deploy_from_vehicle(start,start+Vector3.BACK*1.4,start+Vector3.BACK*3.2)
		officer.add_to_group("test_npc")
		team.append(officer)
	_omon_squad_manager.create_squad(self,team)
	_omon_squad_manager.on_wanted_level_changed(player.wanted_stars)
