extends Node3D
class_name PrologueMission

signal wanted_changed(stars: int, evading: bool)

@onready var jason: JasonController = $Jason
@onready var hud: CanvasLayer = get_node_or_null("HUD")

var director: CutsceneDirector = null
var _stage := 0
# Stages:
# 0 = Go to vault door
# 1 = Collect 4 cash stacks inside vault
# 2 = Fight through lobby to getaway SUV
# 3 = Drive getaway SUV through roadblock to farm
# 4 = Mission complete

var _t := 0.0
var _loot_collected := 0
var _loot_items: Array[Dictionary] = []
var _cops: Array[PoliceOfficer] = []
var _cars: Array[PoliceCar] = []

var vault_door: Node3D = null
var rear_shutter: Node3D = null
var getaway_car: GTAVehicle = null
var marker_ring: MeshInstance3D = null
var snow_fx: Node3D = null
var partner: Node3D = null
var alarm_light: OmniLight3D = null
var _alarm_on := false

# Mission UI
var obj_lbl: Label = null
var sub_lbl: Label = null
var btn_detonate: Button = null
var _cash_audio: AudioStreamPlayer = null
var _sfx_boom: AudioStreamPlayer = null
var _sfx_alarm: AudioStreamPlayer = null

const VAULT_DOOR_POS := Vector3(0.0, 0.0, -4.5)
const REAR_EXIT_POS := Vector3(0.0, 0.0, 12.2)
const GETAWAY_POS := Vector3(0.0, 0.05, 22.0)
const FARM_GOAL_POS := Vector3(0.0, 0.0, 114.0)

func _ready() -> void:
	GameSettings.set_stage("Prologue:_ready_start")
	_setup_winter_atmosphere()
	_build_ludendorff_bank_and_road()
	_setup_snowfall()
	_spawn_partner()
	_spawn_getaway_car()
	_spawn_loot()
	_setup_audio()
	_setup_mission_ui()
	_setup_cutscenes()

	if jason:
		jason.equip_weapon(1)
		jason.ammo_mag = 30
		jason.ammo_reserve = 180
		jason.emit_signal("ammo_updated", jason.ammo_mag, jason.ammo_reserve, jason.weapon_id)
		jason.player_wasted.connect(_on_player_wasted)

	if hud and hud.has_method("show_area_banner"):
		hud.show_area_banner("ЛЮДЕНДОРФ • СЕВЕРНЫЙ ЯНКТОН", "МИССИЯ 1: ПРОЛОГ")

	_set_stage(0)
	_show_subtitle("ТРЕВОР: Идём к двери хранилища, Джейсон! Ставь C4!", 4.2)
	GameSettings.set_stage("Prologue:_ready_done")

func _setup_winter_atmosphere() -> void:
	var we: WorldEnvironment = get_node_or_null("WorldEnvironment")
	if we and we.environment:
		var env: Environment = we.environment
		var sky_mat := ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color(0.05, 0.08, 0.16)
		sky_mat.sky_horizon_color = Color(0.24, 0.29, 0.40)
		sky_mat.ground_bottom_color = Color(0.14, 0.16, 0.20)
		sky_mat.ground_horizon_color = Color(0.22, 0.26, 0.34)
		var sky := Sky.new()
		sky.sky_material = sky_mat
		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_energy = 0.95
		env.fog_enabled = true
		env.fog_light_color = Color(0.28, 0.34, 0.45)
		env.fog_density = 0.0085
		env.fog_sky_affect = 0.55
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_exposure = 1.15

func _make_mat(col: Color, rough: float = 0.85, metal: float = 0.0, emit: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	return m

func _add_box(pos: Vector3, sz: Vector3, mat: StandardMaterial3D, has_col: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	if has_col:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.position = pos
		sb.add_child(mi)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = sz
		cs.shape = bs
		sb.add_child(cs)
		add_child(sb)
	else:
		mi.position = pos
		add_child(mi)
	return mi

func _build_ludendorff_bank_and_road() -> void:
	var m_snow := _make_mat(Color(0.84, 0.88, 0.94), 0.92)
	var m_road := _make_mat(Color(0.14, 0.16, 0.20), 0.55, 0.08)
	var m_floor := _make_mat(Color(0.28, 0.27, 0.26), 0.72)
	var m_wall := _make_mat(Color(0.32, 0.30, 0.28), 0.88)
	var m_vault := _make_mat(Color(0.22, 0.25, 0.30), 0.35, 0.85)
	var m_wood := _make_mat(Color(0.28, 0.18, 0.12), 0.78)
	var m_gold := _make_mat(Color(0.95, 0.78, 0.18), 0.25, 0.5, Color(0.95, 0.78, 0.18), 1.8)
	var m_pine := _make_mat(Color(0.09, 0.24, 0.12), 0.9)

	# 1. Snowy Ground & Highway (Z: -25 to +135)
	_add_box(Vector3(0, -0.25, 55.0), Vector3(76.0, 0.5, 166.0), m_snow)
	_add_box(Vector3(0, -0.22, 70.0), Vector3(16.0, 0.5, 130.0), m_road)

	# Road boundary snow banks / guardrails
	_add_box(Vector3(-37.0, 2.0, 55.0), Vector3(2.0, 4.0, 166.0), m_snow)
	_add_box(Vector3(37.0, 2.0, 55.0), Vector3(2.0, 4.0, 166.0), m_snow)
	_add_box(Vector3(0, 2.0, 136.0), Vector3(76.0, 4.0, 2.0), m_snow)
	_add_box(Vector3(0, 2.0, -24.0), Vector3(76.0, 4.0, 2.0), m_snow)

	# 2. Bobcat Security Bank (X: -11..11, Z: -17..12)
	_add_box(Vector3(0, -0.20, -2.5), Vector3(22.0, 0.5, 29.0), m_floor)
	_add_box(Vector3(0, 4.4, -2.5), Vector3(22.0, 0.4, 29.0), m_wall, false)
	# Side & Back Walls
	_add_box(Vector3(-11.0, 2.2, -2.5), Vector3(0.8, 4.4, 29.0), m_wall)
	_add_box(Vector3(11.0, 2.2, -2.5), Vector3(0.8, 4.4, 29.0), m_wall)
	_add_box(Vector3(0, 2.2, -17.0), Vector3(22.0, 4.4, 0.8), m_wall)
	# Rear exit wall with doorway gap (-3.5..3.5)
	_add_box(Vector3(-7.2, 2.2, 12.0), Vector3(7.6, 4.4, 0.8), m_wall)
	_add_box(Vector3(7.2, 2.2, 12.0), Vector3(7.6, 4.4, 0.8), m_wall)
	# Vault dividing wall at Z = -5.5 (gap -2.2..2.2 for Vault Door)
	_add_box(Vector3(-6.6, 2.2, -5.5), Vector3(8.8, 4.4, 0.8), m_vault)
	_add_box(Vector3(6.6, 2.2, -5.5), Vector3(8.8, 4.4, 0.8), m_vault)

	# Lobby Teller Counter & Tactical Pillars
	_add_box(Vector3(-6.0, 0.55, 2.0), Vector3(6.0, 1.1, 1.2), m_wood)
	_add_box(Vector3(6.0, 0.55, 2.0), Vector3(6.0, 1.1, 1.2), m_wood)
	_add_box(Vector3(-5.0, 2.2, 7.0), Vector3(1.2, 4.4, 1.2), m_wall)
	_add_box(Vector3(5.0, 2.2, 7.0), Vector3(1.2, 4.4, 1.2), m_wall)

	# Steel Vault Door (animates open on C4 detonation)
	var vd_body := StaticBody3D.new()
	vd_body.collision_layer = 1
	vd_body.position = Vector3(0, 1.8, -5.5)
	var vd_mi := MeshInstance3D.new()
	var vd_bm := BoxMesh.new()
	vd_bm.size = Vector3(4.2, 3.6, 0.5)
	vd_bm.material = m_vault
	vd_mi.mesh = vd_bm
	vd_body.add_child(vd_mi)
	var vd_cs := CollisionShape3D.new()
	var vd_bs := BoxShape3D.new()
	vd_bs.size = Vector3(4.2, 3.6, 0.5)
	vd_cs.shape = vd_bs
	vd_body.add_child(vd_cs)
	add_child(vd_body)
	vault_door = vd_body

	# Rear Shutter Door (closed until loot collected)
	var rs_body := StaticBody3D.new()
	rs_body.collision_layer = 1
	rs_body.position = Vector3(0, 1.8, 12.0)
	var rs_mi := MeshInstance3D.new()
	var rs_bm := BoxMesh.new()
	rs_bm.size = Vector3(6.8, 3.6, 0.4)
	rs_bm.material = m_vault
	rs_mi.mesh = rs_bm
	rs_body.add_child(rs_mi)
	var rs_cs := CollisionShape3D.new()
	var rs_bs := BoxShape3D.new()
	rs_bs.size = Vector3(6.8, 3.6, 0.4)
	rs_cs.shape = rs_bs
	rs_body.add_child(rs_cs)
	add_child(rs_body)
	rear_shutter = rs_body

	# Bank Interior Lights (shadow_enabled = false for 60 FPS)
	for lpos in [Vector3(0, 3.8, 4.0), Vector3(0, 3.8, -11.0), Vector3(0, 4.5, 22.0)]:
		var l := OmniLight3D.new()
		l.position = lpos
		l.light_color = Color(0.95, 0.96, 1.0)
		l.light_energy = 2.2
		l.omni_range = 18.0
		l.shadow_enabled = false
		add_child(l)

	alarm_light = OmniLight3D.new()
	alarm_light.position = Vector3(0, 3.9, 6.0)
	alarm_light.light_color = Color(1.0, 0.12, 0.10)
	alarm_light.light_energy = 0.0
	alarm_light.omni_range = 20.0
	alarm_light.shadow_enabled = false
	add_child(alarm_light)

	# Roadside Pine Trees & Streetlights along the Snowy Highway
	for z_i in range(32, 120, 16):
		for side in [-11.5, 11.5]:
			_add_box(Vector3(side, 1.6, float(z_i)), Vector3(0.5, 3.2, 0.5), m_wood)
			_add_box(Vector3(side, 3.8, float(z_i)), Vector3(2.8, 2.2, 2.8), m_pine, false)
			_add_box(Vector3(side, 5.2, float(z_i)), Vector3(1.8, 1.6, 1.8), m_pine, false)

	# Objective Yellow Marker Ring
	marker_ring = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 0.06
	cyl.material = m_gold
	marker_ring.mesh = cyl
	add_child(marker_ring)

func _setup_snowfall() -> void:
	snow_fx = Node3D.new()
	add_child(snow_fx)
	var cp := CPUParticles3D.new()
	cp.amount = 75
	cp.lifetime = 2.6
	cp.preprocess = 1.5
	cp.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	cp.emission_box_extents = Vector3(14.0, 1.0, 14.0)
	cp.direction = Vector3(0.15, -1.0, 0.1)
	cp.spread = 15.0
	cp.gravity = Vector3(0, -1.2, 0)
	cp.initial_velocity_min = 2.2
	cp.initial_velocity_max = 3.6
	var qm := QuadMesh.new()
	qm.size = Vector2(0.09, 0.09)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_color = Color(0.92, 0.96, 1.0, 0.78)
	qm.material = mat
	cp.mesh = qm
	snow_fx.add_child(cp)

func _spawn_partner() -> void:
	partner = Node3D.new()
	partner.position = Vector3(-1.8, 0.0, 4.0)
	add_child(partner)
	var m_coat := _make_mat(Color(0.24, 0.22, 0.20), 0.85)
	var m_mask := _make_mat(Color(0.10, 0.10, 0.12), 0.9)
	var m_pants := _make_mat(Color(0.14, 0.16, 0.22), 0.85)
	for part in [
		[Vector3(0.38, 0.54, 0.22), Vector3(0, 1.15, 0), m_coat],
		[Vector3(0.21, 0.24, 0.21), Vector3(0, 1.56, 0), m_mask],
		[Vector3(0.14, 0.78, 0.14), Vector3(-0.11, 0.45, 0), m_pants],
		[Vector3(0.14, 0.78, 0.14), Vector3(0.11, 0.45, 0), m_pants],
		[Vector3(0.11, 0.56, 0.11), Vector3(-0.26, 1.12, 0), m_coat],
		[Vector3(0.11, 0.56, 0.11), Vector3(0.26, 1.12, 0), m_coat]
	]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = part[0]
		bm.material = part[2]
		mi.mesh = bm
		mi.position = part[1]
		partner.add_child(mi)

func _spawn_getaway_car() -> void:
	getaway_car = GTAVehicle.new()
	getaway_car.is_police = false
	getaway_car.max_speed = 26.0
	getaway_car.position = GETAWAY_POS
	getaway_car.rotation.y = 0.0
	add_child(getaway_car)

func _spawn_loot() -> void:
	var spots := [
		Vector3(-2.5, 0.45, -10.5),
		Vector3(2.5, 0.45, -10.5),
		Vector3(-2.5, 0.45, -13.5),
		Vector3(2.5, 0.45, -13.5)
	]
	for sp in spots:
		var holder := Node3D.new()
		holder.position = sp
		add_child(holder)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.42, 0.16, 0.24)
		bm.material = _make_mat(Color(0.22, 0.78, 0.34), 0.4, 0.0, Color(0.25, 0.90, 0.38), 1.6)
		mi.mesh = bm
		holder.add_child(mi)
		_loot_items.append({"node": holder, "base_y": sp.y})

func _setup_audio() -> void:
	_cash_audio = AudioStreamPlayer.new()
	_cash_audio.stream = load("res://assets/audio/cash_pickup.wav")
	_cash_audio.volume_db = -2.0
	add_child(_cash_audio)

	_sfx_boom = AudioStreamPlayer.new()
	_sfx_boom.stream = load("res://assets/audio/rifle_shot.wav")
	_sfx_boom.pitch_scale = 0.38
	_sfx_boom.volume_db = 4.0
	add_child(_sfx_boom)

	_sfx_alarm = AudioStreamPlayer.new()
	_sfx_alarm.stream = load("res://assets/audio/police_siren.wav")
	_sfx_alarm.volume_db = -9.0
	_sfx_alarm.finished.connect(func():
		if is_inside_tree() and _alarm_on:
			_sfx_alarm.play()
	)
	add_child(_sfx_alarm)

func _setup_mission_ui() -> void:
	if hud == null:
		return
	obj_lbl = Label.new()
	obj_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	obj_lbl.offset_top = -54.0
	obj_lbl.offset_bottom = -20.0
	obj_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	obj_lbl.add_theme_font_size_override("font_size", 16)
	obj_lbl.add_theme_color_override("font_color", Color(0.98, 0.85, 0.28, 1.0))
	obj_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.92))
	hud.add_child(obj_lbl)

	sub_lbl = Label.new()
	sub_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	sub_lbl.offset_top = -86.0
	sub_lbl.offset_bottom = -56.0
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lbl.add_theme_font_size_override("font_size", 14)
	sub_lbl.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0, 1.0))
	sub_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	hud.add_child(sub_lbl)

	btn_detonate = Button.new()
	btn_detonate.text = "ДЕТОНАТОР (C4)"
	btn_detonate.visible = false
	btn_detonate.focus_mode = Control.FOCUS_NONE
	btn_detonate.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_detonate.offset_left = -410.0
	btn_detonate.offset_top = -152.0
	btn_detonate.offset_right = -270.0
	btn_detonate.offset_bottom = -96.0
	btn_detonate.add_theme_font_size_override("font_size", 12)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.90, 0.22, 0.18, 0.95)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(1.0, 0.85, 0.30, 1.0)
	sb.corner_radius_top_left = 24
	sb.corner_radius_top_right = 24
	sb.corner_radius_bottom_left = 24
	sb.corner_radius_bottom_right = 24
	btn_detonate.add_theme_stylebox_override("normal", sb)
	btn_detonate.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	btn_detonate.pressed.connect(_detonate_vault_door)
	hud.add_child(btn_detonate)

func _setup_cutscenes() -> void:
	director = CutsceneDirector.new()
	add_child(director)
	if hud and hud.has_signal("wasted_sequence_done"):
		hud.wasted_sequence_done.connect(func():
			Engine.time_scale = 1.0
			get_tree().call_deferred("change_scene_to_file", "res://scenes/PrologueMission.tscn")
		)

func _show_subtitle(txt: String, dur: float = 3.8) -> void:
	if sub_lbl == null:
		return
	sub_lbl.text = txt
	sub_lbl.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(dur)
	tw.tween_property(sub_lbl, "modulate:a", 0.0, 0.45)

func _set_stage(st: int) -> void:
	_stage = st
	if st == 0:
		if obj_lbl: obj_lbl.text = "ЦЕЛЬ: Подойдите к двери хранилища и взорвите её"
		if marker_ring:
			marker_ring.visible = true
			marker_ring.position = VAULT_DOOR_POS + Vector3(0, 0.04, 0)
	elif st == 1:
		if obj_lbl: obj_lbl.text = "ЦЕЛЬ: Соберите деньги в хранилище (0/4)"
		if marker_ring: marker_ring.visible = false
	elif st == 2:
		if obj_lbl: obj_lbl.text = "ЦЕЛЬ: Прорвитесь через полицию к машине побега"
		if marker_ring:
			marker_ring.visible = true
			marker_ring.position = GETAWAY_POS + Vector3(0, 0.04, 0)
	elif st == 3:
		if obj_lbl: obj_lbl.text = "ЦЕЛЬ: Оторвитесь от полиции и доберитесь до фермы"
		if marker_ring:
			marker_ring.visible = true
			marker_ring.position = FARM_GOAL_POS + Vector3(0, 0.04, 0)
	elif st == 4:
		if obj_lbl: obj_lbl.text = ""
		if marker_ring: marker_ring.visible = false

func _detonate_vault_door() -> void:
	if _stage != 0:
		return
	if btn_detonate:
		btn_detonate.visible = false
	if _sfx_boom:
		_sfx_boom.play()
	if jason:
		jason._cam_shake = 0.14
	if vault_door:
		for c in vault_door.get_children():
			if c is CollisionShape3D:
				c.disabled = true
		var tw := create_tween().set_parallel(true)
		tw.tween_property(vault_door, "position", Vector3(3.4, 1.8, -6.4), 0.45)
		tw.tween_property(vault_door, "rotation_degrees:y", 72.0, 0.45)
	_set_stage(1)
	_show_subtitle("ТРЕВОР: Отлично! Забирай наличку из хранилища!", 3.5)

func _trigger_bank_ambush() -> void:
	_alarm_on = true
	if _sfx_alarm:
		_sfx_alarm.play()
	emit_signal("wanted_changed", 3, false)
	if rear_shutter:
		for c in rear_shutter.get_children():
			if c is CollisionShape3D:
				c.disabled = true
		var tw := create_tween()
		tw.tween_property(rear_shutter, "position:y", 5.2, 0.6)

	# Spawn 4 cops rushing the rear exit + 2 police cars outside
	for i in range(4):
		var cop := PoliceOfficer.new()
		cop.is_female = (i % 2 == 1)
		cop.target_player = jason
		add_child(cop)
		cop.global_position = Vector3(-3.0 + float(i) * 2.0, 0.0, 15.5 + float(i % 2) * 2.5)
		_cops.append(cop)

	# Roadblock at Z = 72
	for x_rb in [-4.5, 4.5]:
		var rb_car := PoliceCar.new()
		rb_car.target_pos = Vector3(x_rb, 0.0, 72.0)
		rb_car.target_player = jason
		add_child(rb_car)
		rb_car.global_position = Vector3(x_rb, 0.0, 72.0)
		rb_car.rotation_degrees.y = 82.0 if x_rb < 0 else -82.0
		_cars.append(rb_car)

	_set_stage(2)
	_show_subtitle("ТРЕВОР: Сигнализация! Копы снаружи — бегом к машине!", 4.5)

func _complete_mission() -> void:
	_set_stage(4)
	_alarm_on = false
	if _sfx_alarm and _sfx_alarm.playing:
		_sfx_alarm.stop()
	emit_signal("wanted_changed", 0, false)
	for car in _cars:
		if is_instance_valid(car):
			car.turn_off_siren()
	if hud and hud.has_method("show_area_banner"):
		hud.show_area_banner("МИССИЯ ПРОЙДЕНА • ПРОЛОГ", "НАГРАДА +$2,500")
	GameSettings.add_money(2500)
	_show_subtitle("ДЖЕЙСОН: Мы оторвались. Пора залечь на дно...", 3.5)
	var tw := create_tween()
	tw.tween_interval(3.8)
	tw.tween_callback(func():
		if is_inside_tree():
			GameSettings.next_scene_path = "res://scenes/TestPolygon.tscn"
			get_tree().change_scene_to_file("res://scenes/LoadingScreen.tscn")
	)

func _on_player_wasted() -> void:
	_alarm_on = false
	if _sfx_alarm and _sfx_alarm.playing:
		_sfx_alarm.stop()

func _process(delta: float) -> void:
	_t += delta
	if snow_fx and jason:
		snow_fx.global_position = jason.global_position + Vector3(0, 7.5, 0)

	if _alarm_on and alarm_light:
		alarm_light.light_energy = 3.2 if sin(_t * 10.0) > 0.0 else 0.2

	# Partner follows Jason
	if partner and jason and jason.driving_vehicle == null:
		var target_p := jason.global_position + Vector3(-1.6, 0.0, -1.2)
		var d := partner.global_position.distance_to(target_p)
		if d > 1.8:
			partner.global_position = partner.global_position.lerp(target_p, delta * 2.4)
			var look_p := Vector3(jason.global_position.x, 0.0, jason.global_position.z)
			if partner.global_position.distance_to(look_p) > 0.3:
				partner.look_at(look_p, Vector3.UP)
	elif partner and jason and jason.driving_vehicle != null:
		partner.visible = false

	if _stage == 0 and jason and btn_detonate:
		var dist_v := jason.global_position.distance_to(VAULT_DOOR_POS)
		btn_detonate.visible = (dist_v < 2.8)

	if _stage == 1 and jason:
		var j_xz := Vector2(jason.global_position.x, jason.global_position.z)
		for i in range(_loot_items.size() - 1, -1, -1):
			var pk: Dictionary = _loot_items[i]
			var n: Node3D = pk["node"]
			n.rotation.y += delta * 2.4
			n.position.y = pk["base_y"] + sin(_t * 3.0 + float(i)) * 0.05
			if j_xz.distance_to(Vector2(n.position.x, n.position.z)) < 1.35:
				_loot_collected += 1
				GameSettings.add_money(1250)
				if _cash_audio: _cash_audio.play()
				n.queue_free()
				_loot_items.remove_at(i)
				if obj_lbl:
					obj_lbl.text = "ЦЕЛЬ: Соберите деньги в хранилище (%d/4)" % _loot_collected
				if _loot_collected >= 4:
					_trigger_bank_ambush()

	if _stage == 2 and jason and jason.driving_vehicle == getaway_car:
		_set_stage(3)
		_show_subtitle("ТРЕВОР: Гони по трассе на юг! Прорывайся через блокпост!", 4.2)

	if _stage == 3 and jason:
		if jason.global_position.z >= FARM_GOAL_POS.z - 4.0:
			_complete_mission()
