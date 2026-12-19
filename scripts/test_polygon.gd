extends Node3D

@onready var jason: CharacterBody3D = $Jason
@onready var hud: CanvasLayer = $HUD

var raptor: GTAVehicle = null
var _ui_layer: CanvasLayer = null
var _btn_enter: Button = null
var _drive_panel: Control = null
var _lbl_speed: Label = null
var _btn_left: Button = null
var _btn_right: Button = null
var _btn_gas: Button = null
var _btn_brake: Button = null
var _btn_drift: Button = null

var _touch_l: bool = false
var _touch_r: bool = false
var _touch_gas: bool = false
var _touch_brake: bool = false
var _touch_drift: bool = false

const RAPTOR_SPAWN := Vector3(0.0, 0.05, -6.0)
const JASON_SPAWN := Vector3(-2.65, 0.05, -6.45)

func _ready() -> void:
	_build_environment()
	_build_ground_and_props()
	_spawn_raptor()
	_setup_jason()
	_build_polygon_ui()

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.16, 0.42, 0.84)
	sky_mat.sky_horizon_color = Color(0.58, 0.76, 0.96)
	sky_mat.ground_horizon_color = Color(0.55, 0.58, 0.62)
	sky_mat.ground_bottom_color = Color(0.22, 0.24, 0.26)
	sky.sky_material = sky_mat
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.78, 0.95)
	env.fog_density = 0.0016
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, 32.0, 0.0)
	sun.light_energy = 1.45
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.75
	add_child(sun)

func _make_mat(col: Color, rough: float = 0.82, metal: float = 0.05) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

func _add_static_box(pos: Vector3, sz: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> void:
	var sb := StaticBody3D.new()
	sb.position = pos
	sb.rotation_degrees = rot_deg
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = sz
	cs.shape = bx
	sb.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	sb.add_child(mi)
	add_child(sb)

func _build_ground_and_props() -> void:
	var mat_asphalt := _make_mat(Color(0.20, 0.21, 0.24), 0.92, 0.02)
	var mat_stripe := _make_mat(Color(0.92, 0.86, 0.35), 0.7, 0.0)
	var mat_white := _make_mat(Color(0.88, 0.90, 0.92), 0.7, 0.0)
	var mat_wall := _make_mat(Color(0.55, 0.56, 0.58), 0.88, 0.04)
	var mat_ramp := _make_mat(Color(0.32, 0.34, 0.38), 0.78, 0.08)
	var mat_accent := _make_mat(Color(0.95, 0.42, 0.12), 0.65, 0.05)
	var mat_blue := _make_mat(Color(0.16, 0.48, 0.88), 0.65, 0.05)

	# Main 140x140 m asphalt floor
	_add_static_box(Vector3(0.0, -0.5, 0.0), Vector3(140.0, 1.0, 140.0), mat_asphalt)

	# Perimeter concrete barriers
	_add_static_box(Vector3(0.0, 1.0, -70.0), Vector3(140.0, 2.0, 1.6), mat_wall)
	_add_static_box(Vector3(0.0, 1.0, 70.0), Vector3(140.0, 2.0, 1.6), mat_wall)
	_add_static_box(Vector3(-70.0, 1.0, 0.0), Vector3(1.6, 2.0, 140.0), mat_wall)
	_add_static_box(Vector3(70.0, 1.0, 0.0), Vector3(1.6, 2.0, 140.0), mat_wall)

	# Road lane stripes along main straight
	for i in range(-6, 7):
		var stripe := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.28, 0.02, 4.2)
		stripe.mesh = bm
		stripe.material_override = mat_stripe
		stripe.position = Vector3(0.0, 0.015, float(i) * 9.0)
		add_child(stripe)

	# Parking bay markings around Ford Raptor
	for sx in [-2.0, 2.0]:
		var line := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.18, 0.02, 7.2)
		line.mesh = bm
		line.material_override = mat_white
		line.position = Vector3(sx, 0.016, -6.0)
		add_child(line)

	# Stunt jump ramp #1 (north straight)
	_add_static_box(Vector3(0.0, 0.85, -34.0), Vector3(7.5, 0.6, 9.5), mat_ramp, Vector3(14.0, 0.0, 0.0))
	_add_static_box(Vector3(0.0, 1.85, -40.5), Vector3(7.5, 0.45, 5.0), mat_accent)

	# Stunt jump ramp #2 (east side)
	_add_static_box(Vector3(24.0, 0.9, -12.0), Vector3(7.5, 0.6, 10.5), mat_ramp, Vector3(-13.0, 0.0, 0.0))
	_add_static_box(Vector3(24.0, 1.95, -5.0), Vector3(7.5, 0.45, 4.8), mat_blue)

	# Drift / donut circle markers
	for k in range(16):
		var ang: float = float(k) * (TAU / 16.0)
		var r: float = 13.0
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.12
		cm.bottom_radius = 0.34
		cm.height = 0.85
		cone.mesh = cm
		cone.material_override = mat_accent
		cone.position = Vector3(-26.0 + cos(ang) * r, 0.425, 18.0 + sin(ang) * r)
		add_child(cone)

	# Slalom cones along west lane
	for s in range(6):
		var sb := StaticBody3D.new()
		sb.position = Vector3(-14.0 + (2.4 if s % 2 == 0 else -2.4), 0.45, -18.0 - float(s) * 7.5)
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.10
		cm.bottom_radius = 0.30
		cm.height = 0.9
		mi.mesh = cm
		mi.material_override = mat_accent
		sb.add_child(mi)
		add_child(sb)

	# Speed bumps strip
	for b in range(4):
		_add_static_box(Vector3(14.0, 0.08, 12.0 + float(b) * 3.8), Vector3(9.0, 0.18, 0.85), mat_stripe)

func _spawn_raptor() -> void:
	raptor = GTAVehicle.new()
	raptor.name = "FordF150Raptor"
	raptor.position = RAPTOR_SPAWN
	raptor.rotation_degrees = Vector3(0.0, 0.0, 0.0) # facing north (-Z) straight toward jump ramp
	raptor.driver_changed.connect(_on_driver_changed)
	add_child(raptor)

func _setup_jason() -> void:
	if jason == null:
		return
	jason.global_position = JASON_SPAWN
	if jason.has_method("clear_door_portal"):
		jason.clear_door_portal()
	if jason.has_method("set_spawn_yaw"):
		jason.set_spawn_yaw(deg_to_rad(-90.0))
	if hud != null and hud.has_method("setup"):
		hud.setup(jason)
	if hud != null and hud.has_signal("menu_requested"):
		hud.menu_requested.connect(func():
			get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
		)

func _on_driver_changed(driver: Node) -> void:
	var driving: bool = (driver != null)
	if _drive_panel != null:
		_drive_panel.visible = driving
	if hud != null:
		hud.visible = not driving
	if _btn_enter != null and driving:
		_btn_enter.visible = false

func _make_btn_sb(bg: Color, radius: int = 18, border: Color = Color(1, 1, 1, 0.28)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	return sb

func _build_polygon_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 12
	add_child(_ui_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(root)

	# Top-left label
	var title_lbl := Label.new()
	title_lbl.text = "ПОЛИГОН  •  FORD F-150 RAPTOR"
	title_lbl.position = Vector2(18, 12)
	title_lbl.add_theme_font_size_override("font_size", 14)
	title_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.90))
	title_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	title_lbl.add_theme_constant_override("shadow_offset_y", 2)
	root.add_child(title_lbl)

	# Top-right quick navigation buttons
	var nav_hb := HBoxContainer.new()
	nav_hb.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	nav_hb.position = Vector2(-216, 12)
	nav_hb.size = Vector2(202, 36)
	nav_hb.add_theme_constant_override("separation", 8)
	root.add_child(nav_hb)

	var btn_home := Button.new()
	btn_home.text = "ДОМ"
	btn_home.custom_minimum_size = Vector2(92, 36)
	btn_home.focus_mode = Control.FOCUS_NONE
	btn_home.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.08, 0.10, 0.14, 0.72), 10))
	btn_home.pressed.connect(func():
		GameSettings.next_scene_path = "res://scenes/LivingRoom.tscn"
		get_tree().change_scene_to_file("res://scenes/LivingRoom.tscn")
	)
	nav_hb.add_child(btn_home)

	var btn_menu := Button.new()
	btn_menu.text = "МЕНЮ"
	btn_menu.custom_minimum_size = Vector2(92, 36)
	btn_menu.focus_mode = Control.FOCUS_NONE
	btn_menu.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.08, 0.10, 0.14, 0.72), 10))
	btn_menu.pressed.connect(func():
		get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
	)
	nav_hb.add_child(btn_menu)

	# Nearby prompt button: Enter pickup
	_btn_enter = Button.new()
	_btn_enter.text = "СЕСТЬ В ПИКАП"
	_btn_enter.visible = false
	_btn_enter.focus_mode = Control.FOCUS_NONE
	_btn_enter.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_btn_enter.position = Vector2(-108, -118)
	_btn_enter.size = Vector2(216, 48)
	_btn_enter.add_theme_font_size_override("font_size", 15)
	_btn_enter.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.14, 0.56, 0.96, 0.88), 24, Color(1, 1, 1, 0.55)))
	_btn_enter.pressed.connect(func():
		if jason != null and jason.has_method("toggle_vehicle"):
			jason.toggle_vehicle()
	)
	root.add_child(_btn_enter)

	# Driving overlay (visible only while driving)
	_drive_panel = Control.new()
	_drive_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_drive_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drive_panel.visible = false
	root.add_child(_drive_panel)

	# Top test-feature bar (door / hood / tailgate / lights / reset)
	var feat_hb := HBoxContainer.new()
	feat_hb.set_anchors_preset(Control.PRESET_CENTER_TOP)
	feat_hb.position = Vector2(-248, 52)
	feat_hb.size = Vector2(496, 36)
	feat_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	feat_hb.add_theme_constant_override("separation", 6)
	_drive_panel.add_child(feat_hb)

	var feat_defs := [
		["ДВЕРЬ", func(): if raptor: raptor.toggle_door()],
		["КАПОТ", func(): if raptor: raptor.toggle_hood()],
		["КУЗОВ", func(): if raptor: raptor.toggle_tailgate()],
		["ФАРЫ", func(): if raptor: raptor.toggle_headlights()],
		["СБРОС", func(): _reset_raptor()],
	]
	for fd in feat_defs:
		var fb := Button.new()
		fb.text = String(fd[0])
		fb.custom_minimum_size = Vector2(82, 34)
		fb.focus_mode = Control.FOCUS_NONE
		fb.add_theme_font_size_override("font_size", 12)
		fb.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.08, 0.10, 0.14, 0.72), 10))
		fb.pressed.connect(fd[1])
		feat_hb.add_child(fb)

	# Speedometer (bottom-center)
	var sp_panel := PanelContainer.new()
	sp_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	sp_panel.position = Vector2(-72, -88)
	sp_panel.size = Vector2(144, 62)
	sp_panel.add_theme_stylebox_override("panel", _make_btn_sb(Color(0.05, 0.06, 0.09, 0.74), 14))
	_drive_panel.add_child(sp_panel)

	_lbl_speed = Label.new()
	_lbl_speed.text = "0 КМ/Ч"
	_lbl_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_speed.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl_speed.add_theme_font_size_override("font_size", 22)
	_lbl_speed.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
	sp_panel.add_child(_lbl_speed)

	# Left steering controls (◀ / ▶)
	_btn_left = _make_hold_button("<", Vector2(28, -118), Vector2(86, 86), Control.PRESET_BOTTOM_LEFT,
		func(): _touch_l = true, func(): _touch_l = false)
	_btn_right = _make_hold_button(">", Vector2(128, -118), Vector2(86, 86), Control.PRESET_BOTTOM_LEFT,
		func(): _touch_r = true, func(): _touch_r = false)

	# Right pedals: Gas, Brake, Drift, Exit
	_btn_gas = _make_hold_button("ГАЗ", Vector2(-116, -138), Vector2(88, 108), Control.PRESET_BOTTOM_RIGHT,
		func(): _touch_gas = true, func(): _touch_gas = false)
	_btn_gas.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.16, 0.68, 0.34, 0.72), 18))

	_btn_brake = _make_hold_button("ТОРМОЗ", Vector2(-216, -112), Vector2(86, 82), Control.PRESET_BOTTOM_RIGHT,
		func(): _touch_brake = true, func(): _touch_brake = false)
	_btn_brake.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.76, 0.20, 0.20, 0.72), 18))

	_btn_drift = _make_hold_button("ДРИФТ", Vector2(-216, -182), Vector2(86, 56), Control.PRESET_BOTTOM_RIGHT,
		func(): _touch_drift = true, func(): _touch_drift = false)

	var btn_exit := Button.new()
	btn_exit.text = "ВЫЙТИ"
	btn_exit.focus_mode = Control.FOCUS_NONE
	btn_exit.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_exit.position = Vector2(-116, -206)
	btn_exit.size = Vector2(88, 52)
	btn_exit.add_theme_font_size_override("font_size", 13)
	btn_exit.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.95, 0.56, 0.14, 0.85), 14))
	btn_exit.pressed.connect(func():
		if jason != null and jason.has_method("exit_vehicle"):
			jason.exit_vehicle()
	)
	_drive_panel.add_child(btn_exit)

func _make_hold_button(txt: String, pos: Vector2, sz: Vector2, preset: int, on_down: Callable, on_up: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.set_anchors_preset(preset)
	b.position = pos
	b.size = sz
	b.add_theme_font_size_override("font_size", 36 if txt in ["<", ">"] else 15)
	b.add_theme_color_override("font_color", Color(1, 1, 1, 0.96))
	b.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.08, 0.10, 0.14, 0.72), 20, Color(1, 1, 1, 0.42)))
	b.button_down.connect(on_down)
	b.button_up.connect(on_up)
	_drive_panel.add_child(b)
	return b

func _reset_raptor() -> void:
	if raptor == null:
		return
	raptor.global_position = RAPTOR_SPAWN
	raptor.rotation = Vector3.ZERO
	raptor.velocity = Vector3.ZERO
	raptor._speed = 0.0

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.keycode
		if k == KEY_F or k == KEY_E:
			if jason != null and jason.has_method("toggle_vehicle"):
				jason.toggle_vehicle()
		elif k == KEY_H and raptor != null:
			raptor.toggle_hood()
		elif k == KEY_T and raptor != null:
			raptor.toggle_tailgate()
		elif k == KEY_L and raptor != null:
			raptor.toggle_headlights()
	if raptor != null and raptor.get_driver() != null:
		if event is InputEventScreenDrag:
			raptor.add_look_delta(event.relative.x, event.relative.y)

func _process(_delta: float) -> void:
	if raptor == null or jason == null:
		return
	var driving: bool = (raptor.get_driver() != null)
	if driving:
		var steer_val: float = 0.0
		if _touch_l:
			steer_val -= 1.0
		if _touch_r:
			steer_val += 1.0
		raptor.set_touch_input(
			1.0 if _touch_gas else 0.0,
			1.0 if _touch_brake else 0.0,
			steer_val,
			_touch_drift
		)
		if _lbl_speed != null:
			_lbl_speed.text = "%d КМ/Ч" % int(roundf(raptor.get_speed_kmh()))
	else:
		var dist: float = jason.global_position.distance_to(raptor.global_position)
		if _btn_enter != null:
			_btn_enter.visible = (dist < 4.2)
