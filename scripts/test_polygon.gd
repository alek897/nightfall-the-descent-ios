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
	sky_mat.sky_top_color = Color(0.11, 0.36, 0.80)
	sky_mat.sky_horizon_color = Color(0.56, 0.78, 0.98)
	sky_mat.ground_horizon_color = Color(0.45, 0.56, 0.62)
	sky_mat.ground_bottom_color = Color(0.18, 0.22, 0.20)
	sky_mat.sun_angle_max = 28.0
	sky.sky_material = sky_mat
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.78
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.14
	env.fog_enabled = true
	env.fog_light_color = Color(0.60, 0.78, 0.96)
	env.fog_density = 0.0014
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-44.0, 36.0, 0.0)
	sun.light_energy = 1.65
	sun.light_color = Color(1.0, 0.94, 0.82)
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.65
	sun.directional_shadow_max_distance = 65.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun)

func _make_asphalt_material() -> StandardMaterial3D:
	# Lightweight procedural 128x128 tiled asphalt texture (sharp look, zero FPS cost!)
	var sz: int = 128
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	for y in range(sz):
		for x in range(sz):
			var n: float = rng.randf_range(-0.045, 0.045)
			var base: float = 0.19 + n
			# Subtle grid seam line for clear speed sensation
			if x == 0 or y == 0:
				base -= 0.03
			img.set_pixel(x, y, Color(clampf(base, 0.08, 0.4), clampf(base + 0.008, 0.08, 0.4), clampf(base + 0.022, 0.08, 0.45)))
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.uv1_scale = Vector3(28.0, 28.0, 28.0)
	mat.roughness = 0.88
	mat.metallic = 0.04
	return mat

func _make_mat(col: Color, rough: float = 0.80, metal: float = 0.05) -> StandardMaterial3D:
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

func _add_mesh_box(pos: Vector3, sz: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	add_child(mi)

func _build_ground_and_props() -> void:
	var mat_asphalt := _make_asphalt_material()
	var mat_stripe := _make_mat(Color(0.95, 0.80, 0.22), 0.65, 0.0)
	var mat_white := _make_mat(Color(0.92, 0.94, 0.96), 0.65, 0.0)
	var mat_wall := _make_mat(Color(0.62, 0.64, 0.68), 0.85, 0.04)
	var mat_ramp := _make_mat(Color(0.30, 0.33, 0.38), 0.76, 0.10)
	var mat_red := _make_mat(Color(0.88, 0.22, 0.18), 0.62, 0.05)
	var mat_accent := _make_mat(Color(0.98, 0.45, 0.10), 0.60, 0.05)
	var mat_blue := _make_mat(Color(0.14, 0.50, 0.92), 0.60, 0.05)
	var mat_metal := _make_mat(Color(0.24, 0.26, 0.30), 0.42, 0.65)
	var mat_hill := _make_mat(Color(0.28, 0.46, 0.24), 0.95, 0.0)
	var mat_grass := _make_mat(Color(0.24, 0.44, 0.20), 0.95, 0.0)

	# Outer grass skirt so the world extends far past the track
	_add_mesh_box(Vector3(0.0, -0.62, 0.0), Vector3(420.0, 0.2, 420.0), mat_grass)

	# Main 140x140 m asphalt proving ground
	_add_static_box(Vector3(0.0, -0.5, 0.0), Vector3(140.0, 1.0, 140.0), mat_asphalt)

	# Perimeter concrete barriers with painted red/white top trim
	_add_static_box(Vector3(0.0, 0.9, -70.0), Vector3(140.0, 1.8, 1.6), mat_wall)
	_add_static_box(Vector3(0.0, 0.9, 70.0), Vector3(140.0, 1.8, 1.6), mat_wall)
	_add_static_box(Vector3(-70.0, 0.9, 0.0), Vector3(1.6, 1.8, 140.0), mat_wall)
	_add_static_box(Vector3(70.0, 0.9, 0.0), Vector3(1.6, 1.8, 140.0), mat_wall)

	# Road lane stripes along main straight
	for i in range(-6, 7):
		_add_mesh_box(Vector3(0.0, 0.015, float(i) * 9.0), Vector3(0.30, 0.02, 4.4), mat_stripe)

	# Parking bay markings around Ford Raptor
	for sx in [-2.2, 2.2]:
		_add_mesh_box(Vector3(sx, 0.016, -6.0), Vector3(0.20, 0.02, 7.6), mat_white)

	# Start / Finish overhead arch directly ahead of Raptor (-Z)
	_add_static_box(Vector3(-5.8, 3.2, -16.5), Vector3(0.9, 6.4, 0.9), mat_metal)
	_add_static_box(Vector3(5.8, 3.2, -16.5), Vector3(0.9, 6.4, 0.9), mat_metal)
	_add_mesh_box(Vector3(0.0, 6.1, -16.5), Vector3(12.6, 1.1, 1.1), mat_blue)
	_add_mesh_box(Vector3(0.0, 6.1, -15.92), Vector3(9.6, 0.36, 0.08), mat_white)

	# Stunt jump ramp #1 (north straight — smooth gentle approach for Raptor)
	_add_static_box(Vector3(0.0, 0.95, -35.0), Vector3(8.4, 0.6, 11.5), mat_ramp, Vector3(12.5, 0.0, 0.0))
	_add_static_box(Vector3(0.0, 1.98, -42.5), Vector3(8.4, 0.5, 5.5), mat_accent)
	# Red/white racing curbs lining ramp #1
	for k in range(5):
		var cmat: Material = mat_red if k % 2 == 0 else mat_white
		_add_mesh_box(Vector3(-4.45, 0.06, -29.5 - float(k) * 2.2), Vector3(0.55, 0.12, 2.0), cmat)
		_add_mesh_box(Vector3(4.45, 0.06, -29.5 - float(k) * 2.2), Vector3(0.55, 0.12, 2.0), cmat)

	# Stunt jump ramp #2 (east side)
	_add_static_box(Vector3(24.0, 0.95, -14.0), Vector3(8.4, 0.6, 11.5), mat_ramp, Vector3(-12.5, 0.0, 0.0))
	_add_static_box(Vector3(24.0, 1.98, -6.5), Vector3(8.4, 0.5, 5.5), mat_blue)

	# Drift / donut circle markers (bright alternating cones)
	for k in range(16):
		var ang: float = float(k) * (TAU / 16.0)
		var r: float = 13.0
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.12
		cm.bottom_radius = 0.34
		cm.height = 0.85
		cone.mesh = cm
		cone.material_override = mat_accent if k % 2 == 0 else mat_white
		cone.position = Vector3(-26.0 + cos(ang) * r, 0.425, 18.0 + sin(ang) * r)
		add_child(cone)

	# Slalom cones along west lane
	for s in range(6):
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.10
		cm.bottom_radius = 0.30
		cm.height = 0.9
		mi.mesh = cm
		mi.material_override = mat_accent
		mi.position = Vector3(-14.0 + (2.4 if s % 2 == 0 else -2.4), 0.45, -18.0 - float(s) * 7.5)
		add_child(mi)

	# Speed bumps strip
	for b in range(4):
		_add_static_box(Vector3(14.0, 0.08, 12.0 + float(b) * 3.8), Vector3(9.0, 0.16, 0.95), mat_stripe)

	# Simple low-poly test garage bay (visual landmark, zero FPS cost)
	_add_static_box(Vector3(-42.0, 3.2, -38.0), Vector3(18.0, 6.4, 12.0), mat_wall)
	_add_mesh_box(Vector3(-42.0, 6.65, -38.0), Vector3(19.0, 0.55, 13.0), mat_metal)
	_add_mesh_box(Vector3(-42.0, 2.2, -31.95), Vector3(6.8, 4.4, 0.15), mat_metal)

	# Perimeter light poles
	for px in [-52.0, 0.0, 52.0]:
		for pz in [-62.0, 62.0]:
			_add_mesh_box(Vector3(px, 5.2, pz), Vector3(0.32, 10.4, 0.32), mat_metal)
			_add_mesh_box(Vector3(px, 10.3, pz + (1.2 if pz < 0 else -1.2)), Vector3(1.8, 0.25, 2.6), mat_white)

	# Low-poly green hills around horizon (makes the polygon feel huge and scenic!)
	var hill_positions := [
		Vector3(-95.0, -4.0, -110.0), Vector3(-10.0, -6.0, -128.0), Vector3(88.0, -5.0, -108.0),
		Vector3(118.0, -4.0, -25.0), Vector3(112.0, -6.0, 75.0), Vector3(20.0, -5.0, 128.0),
		Vector3(-85.0, -4.0, 112.0), Vector3(-118.0, -6.0, 12.0),
	]
	for hp in hill_positions:
		var hill := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 48.0
		sm.height = 36.0
		sm.radial_segments = 12
		sm.rings = 6
		hill.mesh = sm
		hill.material_override = mat_hill
		hill.position = hp
		hill.scale = Vector3(1.35, 0.65, 1.15)
		add_child(hill)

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

	var title_lbl := Label.new()
	title_lbl.text = "ПОЛИГОН  •  FORD F-150 RAPTOR"
	title_lbl.position = Vector2(18, 12)
	title_lbl.add_theme_font_size_override("font_size", 14)
	title_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.94))
	title_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	title_lbl.add_theme_constant_override("shadow_offset_y", 2)
	root.add_child(title_lbl)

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
	btn_home.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.08, 0.10, 0.14, 0.76), 10))
	btn_home.pressed.connect(func():
		GameSettings.next_scene_path = "res://scenes/LivingRoom.tscn"
		get_tree().change_scene_to_file("res://scenes/LivingRoom.tscn")
	)
	nav_hb.add_child(btn_home)

	var btn_menu := Button.new()
	btn_menu.text = "МЕНЮ"
	btn_menu.custom_minimum_size = Vector2(92, 36)
	btn_menu.focus_mode = Control.FOCUS_NONE
	btn_menu.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.08, 0.10, 0.14, 0.76), 10))
	btn_menu.pressed.connect(func():
		get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
	)
	nav_hb.add_child(btn_menu)

	_btn_enter = Button.new()
	_btn_enter.text = "СЕСТЬ В ПИКАП"
	_btn_enter.visible = false
	_btn_enter.focus_mode = Control.FOCUS_NONE
	_btn_enter.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_btn_enter.position = Vector2(-108, -118)
	_btn_enter.size = Vector2(216, 48)
	_btn_enter.add_theme_font_size_override("font_size", 15)
	_btn_enter.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.14, 0.56, 0.96, 0.90), 24, Color(1, 1, 1, 0.55)))
	_btn_enter.pressed.connect(func():
		if jason != null and jason.has_method("toggle_vehicle"):
			jason.toggle_vehicle()
	)
	root.add_child(_btn_enter)

	_drive_panel = Control.new()
	_drive_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_drive_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drive_panel.visible = false
	root.add_child(_drive_panel)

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
		fb.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.08, 0.10, 0.14, 0.74), 10))
		fb.pressed.connect(fd[1])
		feat_hb.add_child(fb)

	var sp_panel := PanelContainer.new()
	sp_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	sp_panel.position = Vector2(-72, -88)
	sp_panel.size = Vector2(144, 62)
	sp_panel.add_theme_stylebox_override("panel", _make_btn_sb(Color(0.05, 0.06, 0.09, 0.78), 14))
	_drive_panel.add_child(sp_panel)

	_lbl_speed = Label.new()
	_lbl_speed.text = "0 КМ/Ч"
	_lbl_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_speed.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl_speed.add_theme_font_size_override("font_size", 22)
	_lbl_speed.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
	sp_panel.add_child(_lbl_speed)

	_btn_left = _make_hold_button("<", Vector2(28, -118), Vector2(86, 86), Control.PRESET_BOTTOM_LEFT,
		func(): _touch_l = true, func(): _touch_l = false)
	_btn_right = _make_hold_button(">", Vector2(128, -118), Vector2(86, 86), Control.PRESET_BOTTOM_LEFT,
		func(): _touch_r = true, func(): _touch_r = false)

	_btn_gas = _make_hold_button("ГАЗ", Vector2(-116, -138), Vector2(88, 108), Control.PRESET_BOTTOM_RIGHT,
		func(): _touch_gas = true, func(): _touch_gas = false)
	_btn_gas.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.16, 0.68, 0.34, 0.76), 18))

	_btn_brake = _make_hold_button("ТОРМОЗ", Vector2(-216, -112), Vector2(86, 82), Control.PRESET_BOTTOM_RIGHT,
		func(): _touch_brake = true, func(): _touch_brake = false)
	_btn_brake.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.76, 0.20, 0.20, 0.76), 18))

	_btn_drift = _make_hold_button("ДРИФТ", Vector2(-216, -182), Vector2(86, 56), Control.PRESET_BOTTOM_RIGHT,
		func(): _touch_drift = true, func(): _touch_drift = false)

	var btn_exit := Button.new()
	btn_exit.text = "ВЫЙТИ"
	btn_exit.focus_mode = Control.FOCUS_NONE
	btn_exit.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_exit.position = Vector2(-116, -206)
	btn_exit.size = Vector2(88, 52)
	btn_exit.add_theme_font_size_override("font_size", 13)
	btn_exit.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.95, 0.56, 0.14, 0.88), 14))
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
	b.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.08, 0.10, 0.14, 0.74), 20, Color(1, 1, 1, 0.42)))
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
