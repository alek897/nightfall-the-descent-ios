extends Node3D

@onready var jason: CharacterBody3D = $Jason
@onready var hud: CanvasLayer = $HUD

var raptor: GTAVehicle = null
var _env: Environment = null
var _sky_mat: ProceduralSkyMaterial = null
var _sun: DirectionalLight3D = null
var _is_night: bool = false

var _ui_layer: CanvasLayer = null
var _btn_enter: Button = null
var _btn_tailgate: Button = null
var _btn_daynight: Button = null
var _btn_edit_hud: Button = null
var _btn_cam_mode: Button = null
var _edit_bar: HBoxContainer = null
var _drive_panel: Control = null
var _lbl_speed: Label = null

var _btn_left: Button = null
var _btn_right: Button = null
var _btn_gas: Button = null
var _btn_brake: Button = null
var _btn_drift: Button = null
var _btn_exit: Button = null

var _editing_layout: bool = false
var _drag_btn_key: String = ""
var _drag_btn: Button = null
var _drag_offset: Vector2 = Vector2.ZERO
var _editable_buttons: Dictionary = {} # key -> Button

var _touch_l: bool = false
var _touch_r: bool = false
var _touch_gas: bool = false
var _touch_brake: bool = false
var _touch_drift: bool = false

const RAPTOR_SPAWN := Vector3(0.0, 0.05, -6.0)
const JASON_SPAWN := Vector3(-2.65, 0.05, -6.45)

func _ready() -> void:
	GameSettings.apply_all()
	_build_environment()
	_build_ground_and_props()
	_spawn_raptor()
	_setup_jason()
	_build_polygon_ui()
	PoliceBootstrap.install(self)

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	_env = Environment.new()
	var sky := Sky.new()
	_sky_mat = ProceduralSkyMaterial.new()
	sky.sky_material = _sky_mat
	_env.sky = sky
	_env.background_mode = Environment.BG_SKY
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.adjustment_enabled = true
	_env.adjustment_contrast = 1.08
	_env.adjustment_saturation = 1.14
	_env.fog_enabled = true
	we.environment = _env
	add_child(we)

	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = GameSettings.shadows_enabled
	_sun.shadow_opacity = 0.65
	_sun.directional_shadow_max_distance = 65.0
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(_sun)

	_apply_time_of_day(false)
	if get_node_or_null("/root/WeatherManager") != null:
		WeatherManager.bind_outdoor_scene(_env, _sky_mat, _sun)

func _apply_time_of_day(night: bool) -> void:
	_is_night = night
	if get_node_or_null("/root/WeatherManager") != null:
		WeatherManager.set_time_hours(22.5 if night else 13.5)
	if night:
		_sky_mat.sky_top_color = Color(0.02, 0.04, 0.12)
		_sky_mat.sky_horizon_color = Color(0.07, 0.11, 0.24)
		_sky_mat.ground_horizon_color = Color(0.05, 0.07, 0.12)
		_sky_mat.ground_bottom_color = Color(0.02, 0.03, 0.05)
		_env.ambient_light_energy = 0.32
		_env.tonemap_exposure = 0.92
		_env.fog_light_color = Color(0.05, 0.08, 0.18)
		_env.fog_density = 0.0022
		_sun.rotation_degrees = Vector3(-58.0, -140.0, 0.0)
		_sun.light_energy = 0.42
		_sun.light_color = Color(0.56, 0.70, 1.0)
	else:
		_sky_mat.sky_top_color = Color(0.11, 0.36, 0.80)
		_sky_mat.sky_horizon_color = Color(0.56, 0.78, 0.98)
		_sky_mat.ground_horizon_color = Color(0.45, 0.56, 0.62)
		_sky_mat.ground_bottom_color = Color(0.18, 0.22, 0.20)
		_env.ambient_light_energy = 0.78
		_env.tonemap_exposure = 1.05
		_env.fog_light_color = Color(0.60, 0.78, 0.96)
		_env.fog_density = 0.0014
		_sun.rotation_degrees = Vector3(-44.0, 36.0, 0.0)
		_sun.light_energy = 1.65
		_sun.light_color = Color(1.0, 0.94, 0.82)
	if _sun != null:
		_sun.shadow_enabled = GameSettings.shadows_enabled
	if raptor != null:
		raptor.set_night_mode(night)
	if _btn_daynight != null:
		_btn_daynight.text = "ДЕНЬ" if night else "НОЧЬ"

func _make_asphalt_material() -> StandardMaterial3D:
	var sz: int = 128
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	for y in range(sz):
		for x in range(sz):
			var n: float = rng.randf_range(-0.045, 0.045)
			var base: float = 0.19 + n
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

	_add_mesh_box(Vector3(0.0, -0.62, 0.0), Vector3(420.0, 0.2, 420.0), mat_grass)
	if get_node_or_null("/root/WeatherManager") != null:
		WeatherManager.register_wet_material(mat_asphalt)
	_add_static_box(Vector3(0.0, -0.5, 0.0), Vector3(140.0, 1.0, 140.0), mat_asphalt)
	# Off-road test zones with real surface metadata for Raptor grip & suspension
	var mat_sand := _make_mat(Color(0.76, 0.66, 0.44), 0.94, 0.0)
	var mat_mud := _make_mat(Color(0.26, 0.19, 0.13), 0.88, 0.02)
	if get_node_or_null("/root/WeatherManager") != null:
		WeatherManager.register_wet_material(mat_mud)
	_add_static_box(Vector3(-34.0, -0.42, -16.0), Vector3(26.0, 0.25, 36.0), mat_sand)
	get_child(get_child_count() - 1).name = "SandZone"
	_add_static_box(Vector3(-34.0, -0.41, 24.0), Vector3(26.0, 0.25, 28.0), mat_mud)
	get_child(get_child_count() - 1).name = "MudZone"
	# Streetlamps auto-controlled by WeatherManager night/storm factor
	for lz in [-32.0, -8.0, 16.0, 40.0]:
		_add_mesh_box(Vector3(8.5, 3.6, lz), Vector3(0.24, 7.2, 0.24), mat_metal)
		_add_mesh_box(Vector3(7.4, 7.1, lz), Vector3(2.4, 0.22, 0.36), mat_metal)
		var sl := OmniLight3D.new()
		sl.position = Vector3(6.6, 6.7, lz)
		sl.light_color = Color(1.0, 0.86, 0.64)
		sl.light_energy = 0.0
		sl.omni_range = 20.0
		sl.shadow_enabled = false
		add_child(sl)
		if get_node_or_null("/root/WeatherManager") != null:
			WeatherManager.register_street_light(sl)

	_add_static_box(Vector3(0.0, 0.9, -70.0), Vector3(140.0, 1.8, 1.6), mat_wall)
	_add_static_box(Vector3(0.0, 0.9, 70.0), Vector3(140.0, 1.8, 1.6), mat_wall)
	_add_static_box(Vector3(-70.0, 0.9, 0.0), Vector3(1.6, 1.8, 140.0), mat_wall)
	_add_static_box(Vector3(70.0, 0.9, 0.0), Vector3(1.6, 1.8, 140.0), mat_wall)

	for i in range(-6, 7):
		_add_mesh_box(Vector3(0.0, 0.015, float(i) * 9.0), Vector3(0.30, 0.02, 4.4), mat_stripe)

	for sx in [-2.2, 2.2]:
		_add_mesh_box(Vector3(sx, 0.016, -6.0), Vector3(0.20, 0.02, 7.6), mat_white)

	# Start/Finish arch
	_add_static_box(Vector3(-5.8, 3.2, -16.5), Vector3(0.9, 6.4, 0.9), mat_metal)
	_add_static_box(Vector3(5.8, 3.2, -16.5), Vector3(0.9, 6.4, 0.9), mat_metal)
	_add_mesh_box(Vector3(0.0, 6.1, -16.5), Vector3(12.6, 1.1, 1.1), mat_blue)
	_add_mesh_box(Vector3(0.0, 6.1, -15.92), Vector3(9.6, 0.36, 0.08), mat_white)

	# Stunt jump ramp #1 (north straight)
	_add_static_box(Vector3(0.0, 0.95, -35.0), Vector3(8.4, 0.6, 11.5), mat_ramp, Vector3(12.5, 0.0, 0.0))
	_add_static_box(Vector3(0.0, 1.98, -42.5), Vector3(8.4, 0.5, 5.5), mat_accent)
	for k in range(5):
		var cmat: Material = mat_red if k % 2 == 0 else mat_white
		_add_mesh_box(Vector3(-4.45, 0.06, -29.5 - float(k) * 2.2), Vector3(0.55, 0.12, 2.0), cmat)
		_add_mesh_box(Vector3(4.45, 0.06, -29.5 - float(k) * 2.2), Vector3(0.55, 0.12, 2.0), cmat)

	# Stunt jump ramp #2 (east side)
	_add_static_box(Vector3(24.0, 0.95, -14.0), Vector3(8.4, 0.6, 11.5), mat_ramp, Vector3(-12.5, 0.0, 0.0))
	_add_static_box(Vector3(24.0, 1.98, -6.5), Vector3(8.4, 0.5, 5.5), mat_blue)

	# Drift circle cones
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

	# Slalom cones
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

	# Speed bumps
	for b in range(4):
		_add_static_box(Vector3(14.0, 0.08, 12.0 + float(b) * 3.8), Vector3(9.0, 0.16, 0.95), mat_stripe)

	# Test garage bay
	_add_static_box(Vector3(-42.0, 3.2, -38.0), Vector3(18.0, 6.4, 12.0), mat_wall)
	_add_mesh_box(Vector3(-42.0, 6.65, -38.0), Vector3(19.0, 0.55, 13.0), mat_metal)
	_add_mesh_box(Vector3(-42.0, 2.2, -31.95), Vector3(6.8, 4.4, 0.15), mat_metal)

	# Perimeter light poles
	for px in [-52.0, 0.0, 52.0]:
		for pz in [-62.0, 62.0]:
			_add_mesh_box(Vector3(px, 5.2, pz), Vector3(0.32, 10.4, 0.32), mat_metal)
			_add_mesh_box(Vector3(px, 10.3, pz + (1.2 if pz < 0 else -1.2)), Vector3(1.8, 0.25, 2.6), mat_white)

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
	raptor.rotation_degrees = Vector3.ZERO
	raptor.driver_changed.connect(_on_driver_changed)
	raptor.camera_mode_changed.connect(func(fp: bool):
		if _btn_cam_mode != null:
			_btn_cam_mode.text = "ВИД: 1 ЛИЦО" if fp else "ВИД: 3 ЛИЦО"
	)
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
	if driving:
		if _btn_enter != null: _btn_enter.visible = false
		if _btn_tailgate != null: _btn_tailgate.visible = false
		if _btn_edit_hud != null: _btn_edit_hud.visible = true
	else:
		if _editing_layout:
			_set_edit_layout(false)
		if _btn_edit_hud != null: _btn_edit_hud.visible = false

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

	# Top-left title + clean non-overlapping pills (zero collision with HUD top-right!)
	var title_lbl := Label.new()
	title_lbl.text = "ПОЛИГОН  •  FORD F-150 RAPTOR"
	title_lbl.position = Vector2(18, 10)
	title_lbl.add_theme_font_size_override("font_size", 13)
	title_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.94))
	title_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	title_lbl.add_theme_constant_override("shadow_offset_y", 2)
	root.add_child(title_lbl)

	var nav_hb := HBoxContainer.new()
	nav_hb.position = Vector2(18, 34)
	nav_hb.add_theme_constant_override("separation", 8)
	root.add_child(nav_hb)

	var btn_home := Button.new()
	btn_home.text = "ДОМ"
	btn_home.custom_minimum_size = Vector2(76, 32)
	btn_home.focus_mode = Control.FOCUS_NONE
	btn_home.add_theme_font_size_override("font_size", 12)
	btn_home.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.08, 0.10, 0.14, 0.76), 10))
	btn_home.pressed.connect(func():
		GameSettings.next_scene_path = "res://scenes/LivingRoom.tscn"
		get_tree().change_scene_to_file("res://scenes/LivingRoom.tscn")
	)
	nav_hb.add_child(btn_home)

	_btn_daynight = Button.new()
	_btn_daynight.text = "НОЧЬ"
	_btn_daynight.custom_minimum_size = Vector2(76, 32)
	_btn_daynight.focus_mode = Control.FOCUS_NONE
	_btn_daynight.add_theme_font_size_override("font_size", 12)
	_btn_daynight.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.14, 0.24, 0.44, 0.80), 10))
	_btn_daynight.pressed.connect(func(): _apply_time_of_day(not _is_night))
	nav_hb.add_child(_btn_daynight)

	_btn_edit_hud = Button.new()
	_btn_edit_hud.text = "КНОПКИ"
	_btn_edit_hud.visible = false
	_btn_edit_hud.custom_minimum_size = Vector2(84, 32)
	_btn_edit_hud.focus_mode = Control.FOCUS_NONE
	_btn_edit_hud.add_theme_font_size_override("font_size", 12)
	_btn_edit_hud.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.32, 0.22, 0.08, 0.82), 10))
	_btn_edit_hud.pressed.connect(func(): _set_edit_layout(not _editing_layout))
	nav_hb.add_child(_btn_edit_hud)

	# Nearby prompt: Enter pickup
	_btn_enter = Button.new()
	_btn_enter.text = "СЕСТЬ В ПИКАП"
	_btn_enter.visible = false
	_btn_enter.focus_mode = Control.FOCUS_NONE
	_btn_enter.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_btn_enter.position = Vector2(-108, -118)
	_btn_enter.size = Vector2(216, 48)
	_btn_enter.add_theme_font_size_override("font_size", 15)
	_btn_enter.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.14, 0.56, 0.96, 0.92), 24, Color(1, 1, 1, 0.55)))
	_btn_enter.pressed.connect(func():
		if jason != null and jason.has_method("toggle_vehicle"):
			jason.toggle_vehicle()
	)
	root.add_child(_btn_enter)

	# Nearby prompt: Open/Close tailgate (when standing behind truck!)
	_btn_tailgate = Button.new()
	_btn_tailgate.text = "ОТКРЫТЬ КУЗОВ"
	_btn_tailgate.visible = false
	_btn_tailgate.focus_mode = Control.FOCUS_NONE
	_btn_tailgate.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_btn_tailgate.position = Vector2(-108, -174)
	_btn_tailgate.size = Vector2(216, 44)
	_btn_tailgate.add_theme_font_size_override("font_size", 14)
	_btn_tailgate.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.95, 0.52, 0.14, 0.92), 22, Color(1, 1, 1, 0.55)))
	_btn_tailgate.pressed.connect(func():
		if raptor != null:
			raptor.toggle_tailgate()
	)
	root.add_child(_btn_tailgate)

	# Driving overlay
	_drive_panel = Control.new()
	_drive_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_drive_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drive_panel.visible = false
	root.add_child(_drive_panel)

	var feat_hb := HBoxContainer.new()
	feat_hb.set_anchors_preset(Control.PRESET_CENTER_TOP)
	feat_hb.position = Vector2(-288, 14)
	feat_hb.size = Vector2(576, 36)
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
		fb.custom_minimum_size = Vector2(76, 34)
		fb.focus_mode = Control.FOCUS_NONE
		fb.add_theme_font_size_override("font_size", 11)
		fb.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.08, 0.10, 0.14, 0.76), 10))
		fb.pressed.connect(fd[1])
		feat_hb.add_child(fb)

	_btn_cam_mode = Button.new()
	_btn_cam_mode.text = "ВИД: 3 ЛИЦО"
	_btn_cam_mode.custom_minimum_size = Vector2(106, 34)
	_btn_cam_mode.focus_mode = Control.FOCUS_NONE
	_btn_cam_mode.add_theme_font_size_override("font_size", 11)
	_btn_cam_mode.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.14, 0.44, 0.78, 0.85), 10))
	_btn_cam_mode.pressed.connect(func():
		if raptor: raptor.toggle_camera_mode()
	)
	feat_hb.add_child(_btn_cam_mode)

	# Edit-mode control bar
	_edit_bar = HBoxContainer.new()
	_edit_bar.visible = false
	_edit_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_edit_bar.position = Vector2(-170, 58)
	_edit_bar.size = Vector2(340, 38)
	_edit_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_edit_bar.add_theme_constant_override("separation", 10)
	_drive_panel.add_child(_edit_bar)

	var btn_save_hud := Button.new()
	btn_save_hud.text = "ГОТОВО (СОХРАНИТЬ)"
	btn_save_hud.custom_minimum_size = Vector2(170, 34)
	btn_save_hud.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.16, 0.68, 0.34, 0.90), 10))
	btn_save_hud.pressed.connect(func(): _set_edit_layout(false))
	_edit_bar.add_child(btn_save_hud)

	var btn_rst_hud := Button.new()
	btn_rst_hud.text = "СБРОС"
	btn_rst_hud.custom_minimum_size = Vector2(96, 34)
	btn_rst_hud.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.76, 0.22, 0.22, 0.88), 10))
	btn_rst_hud.pressed.connect(func():
		GameSettings.reset_button_positions()
		_apply_saved_button_positions()
	)
	_edit_bar.add_child(btn_rst_hud)

	# Speedometer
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

	# Draggable driving controls
	_btn_left = _make_draggable_hold_button("left", "<", Vector2(28, -118), Vector2(86, 86), Control.PRESET_BOTTOM_LEFT,
		func(): _touch_l = true, func(): _touch_l = false)
	_btn_right = _make_draggable_hold_button("right", ">", Vector2(128, -118), Vector2(86, 86), Control.PRESET_BOTTOM_LEFT,
		func(): _touch_r = true, func(): _touch_r = false)
	_btn_gas = _make_draggable_hold_button("gas", "ГАЗ", Vector2(-116, -138), Vector2(88, 108), Control.PRESET_BOTTOM_RIGHT,
		func(): _touch_gas = true, func(): _touch_gas = false)
	_btn_gas.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.16, 0.68, 0.34, 0.76), 18))
	_btn_brake = _make_draggable_hold_button("brake", "ТОРМОЗ", Vector2(-216, -112), Vector2(86, 82), Control.PRESET_BOTTOM_RIGHT,
		func(): _touch_brake = true, func(): _touch_brake = false)
	_btn_brake.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.76, 0.20, 0.20, 0.76), 18))
	_btn_drift = _make_draggable_hold_button("drift", "ДРИФТ", Vector2(-216, -182), Vector2(86, 56), Control.PRESET_BOTTOM_RIGHT,
		func(): _touch_drift = true, func(): _touch_drift = false)

	_btn_exit = Button.new()
	_btn_exit.text = "ВЫЙТИ"
	_btn_exit.focus_mode = Control.FOCUS_NONE
	_btn_exit.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_btn_exit.position = Vector2(-116, -206)
	_btn_exit.size = Vector2(88, 52)
	_btn_exit.add_theme_font_size_override("font_size", 13)
	_btn_exit.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.95, 0.56, 0.14, 0.88), 14))
	_btn_exit.pressed.connect(func():
		if not _editing_layout and jason != null and jason.has_method("exit_vehicle"):
			jason.exit_vehicle()
	)
	_drive_panel.add_child(_btn_exit)
	_register_draggable("exit", _btn_exit)

	_apply_saved_button_positions()

func _make_draggable_hold_button(key: String, txt: String, pos: Vector2, sz: Vector2, preset: int, on_down: Callable, on_up: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.set_anchors_preset(preset)
	b.position = pos
	b.size = sz
	b.add_theme_font_size_override("font_size", 36 if txt in ["<", ">"] else 15)
	b.add_theme_color_override("font_color", Color(1, 1, 1, 0.96))
	b.add_theme_stylebox_override("normal", _make_btn_sb(Color(0.08, 0.10, 0.14, 0.74), 20, Color(1, 1, 1, 0.42)))
	b.button_down.connect(func():
		if not _editing_layout:
			on_down.call()
	)
	b.button_up.connect(func(): on_up.call())
	_drive_panel.add_child(b)
	_register_draggable(key, b)
	return b

func _register_draggable(key: String, b: Button) -> void:
	_editable_buttons[key] = b
	b.set_meta("default_pos", b.position)
	b.gui_input.connect(func(ev: InputEvent):
		if not _editing_layout:
			return
		if ev is InputEventMouseButton:
			var mb: InputEventMouseButton = ev as InputEventMouseButton
			if mb.pressed:
				_drag_btn_key = key
				_drag_btn = b
				_drag_offset = b.global_position - mb.global_position
			elif _drag_btn == b:
				GameSettings.save_button_position(key, b.global_position)
				_drag_btn = null
				_drag_btn_key = ""
		elif ev is InputEventMouseMotion and _drag_btn == b:
			var mm: InputEventMouseMotion = ev as InputEventMouseMotion
			b.global_position = mm.global_position + _drag_offset
		elif ev is InputEventScreenDrag:
			var sd: InputEventScreenDrag = ev as InputEventScreenDrag
			b.global_position += sd.relative
			GameSettings.save_button_position(key, b.global_position)
	)

func _set_edit_layout(active: bool) -> void:
	_editing_layout = active
	if _edit_bar != null:
		_edit_bar.visible = active
	_touch_l = false
	_touch_r = false
	_touch_gas = false
	_touch_brake = false
	_touch_drift = false

func _apply_saved_button_positions() -> void:
	for k in _editable_buttons.keys():
		var b: Button = _editable_buttons[k]
		if GameSettings.button_positions.has(k):
			b.global_position = GameSettings.button_positions[k]
		elif b.has_meta("default_pos"):
			b.position = b.get_meta("default_pos")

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
		elif k == KEY_V and raptor != null and raptor.get_driver() != null:
			raptor.toggle_camera_mode()
		elif k == KEY_H and raptor != null:
			raptor.toggle_hood()
		elif k == KEY_T and raptor != null:
			raptor.toggle_tailgate()
		elif k == KEY_L and raptor != null:
			raptor.toggle_headlights()
		elif k == KEY_N:
			_apply_time_of_day(not _is_night)
	if not _editing_layout and raptor != null and raptor.get_driver() != null:
		if event is InputEventScreenDrag:
			raptor.add_look_delta(event.relative.x, event.relative.y)

func _process(_delta: float) -> void:
	if raptor == null or jason == null:
		return
	var driving: bool = (raptor.get_driver() != null)
	if driving:
		var steer_val: float = 0.0
		if _touch_l: steer_val -= 1.0
		if _touch_r: steer_val += 1.0
		raptor.set_touch_input(1.0 if _touch_gas else 0.0, 1.0 if _touch_brake else 0.0, steer_val, _touch_drift)
		if _lbl_speed != null:
			_lbl_speed.text = "%d КМ/Ч" % int(roundf(raptor.get_speed_kmh()))
	else:
		var dist: float = jason.global_position.distance_to(raptor.global_position)
		if _btn_enter != null:
			_btn_enter.visible = (dist < 4.2)
		var d_tail: float = jason.global_position.distance_to(raptor.get_tailgate_position())
		if _btn_tailgate != null:
			_btn_tailgate.visible = (d_tail < 2.65)
			_btn_tailgate.text = "ЗАКРЫТЬ КУЗОВ" if raptor.is_tailgate_open() else "ОТКРЫТЬ КУЗОВ"

func _exit_tree() -> void:
	if get_node_or_null("/root/WeatherManager") != null:
		WeatherManager.unbind_outdoor_scene()
