extends Control

## GTA 6 Mobile Concept — Cinematic 3D Main Menu for New York Crimes (iPhone 11 / Godot 4.3 Mobile)
## Features a live 3D sunset showroom orbiting the existing Ford F-150 Raptor against a city skyline,
## glassmorphic touch-safe UI respecting iPhone Safe Area / Dynamic Island,
## and full working panels: PLAY, CONTINUE, MODES, GARAGE (360° orbit + specs + live paint),
## 24/7 STORE, PROFILE, SETTINGS (Graphics / Controls / Audio / Game), and EXIT.

const ACCENT_GOLD := Color(1.0, 0.54, 0.24, 1.0)
const ACCENT_PINK := Color(0.95, 0.28, 0.54, 1.0)
const ACCENT_BLUE := Color(0.28, 0.66, 0.96, 1.0)
const GLASS_BG := Color(0.05, 0.06, 0.10, 0.64)
const GLASS_DARK := Color(0.04, 0.05, 0.08, 0.84)
const GLASS_BORDER := Color(1.0, 1.0, 1.0, 0.16)

const MODES := [
	{"label": "Дом #1  (Квартира Джейсона)", "scene": "res://scenes/LivingRoom.tscn", "accent": Color(0.294, 0.639, 0.890)},
	{"label": "Дом Sweet  (Интерьер HD)", "scene": "res://scenes/SweetHouse.tscn", "accent": Color(0.95, 0.65, 0.18)},
	{"label": "Магазин 24/7  (GTA 5)", "scene": "res://scenes/GtaStore.tscn", "accent": Color(0.28, 0.78, 0.44)},
	{"label": "Хэллоуин × RE4  (Хоррор)", "scene": "res://scenes/HorrorVillage.tscn", "accent": Color(0.92, 0.22, 0.22)},
	{"label": "Авто Полигон  (Ford Raptor)", "scene": "res://scenes/TestPolygon.tscn", "accent": Color(0.36, 0.56, 0.95)},
	{"label": "NPC Полигон  (M4A4)", "scene": "res://scenes/NpcPolygon.tscn", "accent": Color(0.62, 0.44, 0.92)},
]

const GARAGE_PAINTS := [
	{"name": "Синий металлик", "col": Color(0.14, 0.34, 0.68)},
	{"name": "Чёрный оникс", "col": Color(0.08, 0.09, 0.11)},
	{"name": "Перламутр белый", "col": Color(0.90, 0.92, 0.95)},
	{"name": "Закатный красный", "col": Color(0.76, 0.14, 0.16)},
	{"name": "Пустынный песок", "col": Color(0.74, 0.62, 0.42)},
	{"name": "Графит", "col": Color(0.28, 0.31, 0.36)},
]

const GARAGE_SPECS := [
	{"label": "Скорость", "val": 0.86, "text": "122 км/ч"},
	{"label": "Ускорение", "val": 0.82, "text": "EcoBoost V6"},
	{"label": "Торможение", "val": 0.78, "text": "ABS + Диски"},
	{"label": "Управляемость", "val": 0.80, "text": "6-ст. АКПП"},
	{"label": "Бездорожье", "val": 0.96, "text": "4×4 Fox"},
]

@onready var bg_art: TextureRect = $BgRoot/BgArt
@onready var fade_overlay: ColorRect = $FadeOverlay
@onready var ambient_player: AudioStreamPlayer = $AmbientPlayer
@onready var sfx_hover: AudioStreamPlayer = $SfxHover
@onready var sfx_select: AudioStreamPlayer = $SfxSelect
@onready var sfx_back: AudioStreamPlayer = $SfxBack
@onready var sfx_play: AudioStreamPlayer = $SfxPlay

# 3D Sunset Showroom nodes
var _vp_container: SubViewportContainer = null
var _vp_3d: SubViewport = null
var _cam_pivot: Node3D = null
var _cam_3d: Camera3D = null
var _showroom_env: Environment = null
var _showroom_sky: ProceduralSkyMaterial = null
var _showroom_sun: DirectionalLight3D = null
var _raptor_root: Node3D = null
var _raptor_anim: AnimationPlayer = null
var _raptor_headlights: Array[SpotLight3D] = []
var _raptor_body_mats: Array[StandardMaterial3D] = []
var _door_anim_name: String = ""
var _hood_anim_name: String = ""
var _tailgate_anim_name: String = ""
var _door_open: bool = false
var _hood_open: bool = false
var _tailgate_open: bool = false
var _lights_on: bool = true

# Orbit camera state
var _orbit_yaw: float = 0.62
var _orbit_pitch: float = -0.14
var _orbit_dist: float = 6.8
var _target_dist: float = 6.8
var _auto_orbit: bool = true
var _dragging_car: bool = false
var _last_drag_x: float = 0.0
var _showroom_mood: int = 0 # 0=Sunset, 1=Day, 2=Night

# UI Panels
var _ui_root: Control = null
var _left_col: VBoxContainer = null
var _panel_modes: PanelContainer = null
var _panel_settings: PanelContainer = null
var _panel_garage: PanelContainer = null
var _panel_profile: PanelContainer = null
var _settings_content: VBoxContainer = null
var _settings_tab: int = 0 # 0=Graphics, 1=Controls, 2=Audio, 3=Game
var _active_subpanel: String = ""
var _mood_btn: Button = null
var _launching: bool = false
var _menu_time: float = 0.0
var _session_secs: float = 0.0

func _ready() -> void:
	Engine.max_fps = GameSettings.target_fps
	Engine.time_scale = 1.0
	GameSettings.apply_all()

	# Keep static fallback texture visible if 3D model is unavailable
	if bg_art != null:
		bg_art.pivot_offset = Vector2(480, 270)
		if bg_art.texture == null and ResourceLoader.exists("res://assets/textures/menu_bg.jpg"):
			bg_art.texture = load("res://assets/textures/menu_bg.jpg")

	if ambient_player != null:
		if ambient_player.stream is AudioStreamMP3:
			(ambient_player.stream as AudioStreamMP3).loop = true
		if not ambient_player.playing:
			ambient_player.play()

	_build_3d_sunset_showroom()
	_build_gta6_ui()

	if fade_overlay != null:
		fade_overlay.color = Color(0, 0, 0, 0)

	# Smooth cinematic fade-in of UI
	if _ui_root != null:
		_ui_root.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_property(_ui_root, "modulate:a", 1.0, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

# --- Style helpers ---

func _make_glass(bg: Color = GLASS_BG, radius: int = 14, bcol: Color = GLASS_BORDER, bw: int = 1, pad_x: int = 16, pad_y: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.border_color = bcol
	sb.border_width_left = bw
	sb.border_width_right = bw
	sb.border_width_top = bw
	sb.border_width_bottom = bw
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb

func _play_sfx(player: AudioStreamPlayer) -> void:
	if player != null and player.stream != null:
		player.play()

func _safe_margin_left() -> float:
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	if safe.size.x > 0 and safe.position.x > 0:
		return clampf(float(safe.position.x) * 0.45 + 24.0, 34.0, 68.0)
	return 36.0

# --- Live 3D Sunset City Showroom with Ford F-150 Raptor ---

func _build_3d_sunset_showroom() -> void:
	if not ResourceLoader.exists("res://assets/models/ford_f150_raptor.glb"):
		return

	_vp_container = SubViewportContainer.new()
	_vp_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vp_container.stretch = true
	_vp_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_vp_container)
	move_child(_vp_container, 1) # Right above BgRoot, behind Scrim/UI

	_vp_3d = SubViewport.new()
	_vp_3d.size = Vector2i(960, 540)
	_vp_3d.own_world_3d = true
	_vp_3d.transparent_bg = false
	_vp_3d.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp_3d.msaa_3d = Viewport.MSAA_DISABLED if GameSettings.graphics_quality == 0 else Viewport.MSAA_2X
	_vp_container.add_child(_vp_3d)

	var root_3d := Node3D.new()
	root_3d.name = "ShowroomRoot"
	_vp_3d.add_child(root_3d)

	# Environment & sunset sky
	var we := WorldEnvironment.new()
	_showroom_env = Environment.new()
	var sky := Sky.new()
	_showroom_sky = ProceduralSkyMaterial.new()
	sky.sky_material = _showroom_sky
	_showroom_env.sky = sky
	_showroom_env.background_mode = Environment.BG_SKY
	_showroom_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_showroom_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_showroom_env.glow_enabled = true
	_showroom_env.glow_intensity = 0.28
	_showroom_env.glow_bloom = 0.08
	_showroom_env.fog_enabled = true
	_showroom_env.adjustment_enabled = true
	_showroom_env.adjustment_contrast = 1.10
	_showroom_env.adjustment_saturation = 1.08
	we.environment = _showroom_env
	root_3d.add_child(we)

	_showroom_sun = DirectionalLight3D.new()
	_showroom_sun.shadow_enabled = GameSettings.shadows_enabled
	_showroom_sun.shadow_opacity = 0.58
	_showroom_sun.directional_shadow_max_distance = 36.0
	_showroom_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	root_3d.add_child(_showroom_sun)

	# Subtle cool rim fill light to define Raptor fenders & curves
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-24.0, 145.0, 0.0)
	rim.light_color = Color(0.55, 0.72, 1.0)
	rim.light_energy = 0.55
	rim.shadow_enabled = false
	root_3d.add_child(rim)

	# Wet reflective sunset terrace floor
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(180.0, 180.0)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.09, 0.10, 0.13)
	fmat.roughness = 0.24 # subtle sunset reflection on damp city asphalt
	fmat.metallic = 0.18
	pm.material = fmat
	floor_mi.mesh = pm
	root_3d.add_child(floor_mi)

	# Stylized NYC city skyline silhouettes with glowing dusk windows behind the Raptor
	_build_city_skyline(root_3d)

	# Load the REAL Ford F-150 Raptor model (same model, textures & proportions)
	var sc: PackedScene = load("res://assets/models/ford_f150_raptor.glb") as PackedScene
	if sc != null:
		_raptor_root = sc.instantiate() as Node3D
		if _raptor_root != null:
			_raptor_root.position = Vector3(0.0, 0.756, 0.0)
			root_3d.add_child(_raptor_root)
			_discover_raptor_parts(_raptor_root)
			_add_raptor_showroom_headlights(_raptor_root)

	# Orbiting camera
	_cam_pivot = Node3D.new()
	_cam_pivot.position = Vector3(0.6, 1.18, 0.0)
	root_3d.add_child(_cam_pivot)

	_cam_3d = Camera3D.new()
	_cam_3d.fov = 44.0
	_cam_3d.near = 0.2
	_cam_3d.far = 260.0
	_cam_3d.position = Vector3(0.0, 0.0, _orbit_dist)
	_cam_pivot.add_child(_cam_3d)

	_apply_showroom_mood(0) # Default: GTA 6 Golden Sunset!

func _build_city_skyline(parent: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 202606
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.08, 0.09, 0.14)
	bmat.roughness = 0.62
	bmat.metallic = 0.25

	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(1.0, 0.78, 0.45)
	wmat.emission_enabled = true
	wmat.emission = Color(1.0, 0.70, 0.36)
	wmat.emission_energy_multiplier = 1.65

	# Ring of skyscrapers in the far background (360° so camera orbit always looks epic)
	for i in range(28):
		var ang: float = float(i) * (TAU / 28.0) + rng.randf_range(-0.08, 0.08)
		var dist: float = rng.randf_range(44.0, 72.0)
		var h: float = rng.randf_range(16.0, 52.0)
		var w: float = rng.randf_range(6.5, 13.0)
		var d: float = rng.randf_range(6.5, 13.0)
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(w, h, d)
		bm.material = bmat
		b.mesh = bm
		b.position = Vector3(cos(ang) * dist, h * 0.5, sin(ang) * dist)
		b.rotation.y = -ang
		parent.add_child(b)

		# Glowing window accent strip facing showroom
		for wy_i in range(3):
			var strip := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(w * 0.65, 0.32, 0.14)
			sm.material = wmat
			strip.mesh = sm
			strip.position = Vector3(0.0, rng.randf_range(-h * 0.28, h * 0.36), d * 0.51)
			b.add_child(strip)

	# Soft warm horizon streetlights near the terrace edge
	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.albedo_color = Color(0.18, 0.20, 0.24)
	for lz in [-14.0, 0.0, 14.0]:
		var pole := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.18, 5.5, 0.18)
		pm.material = lamp_mat
		pole.mesh = pm
		pole.position = Vector3(-11.0, 2.75, lz)
		parent.add_child(pole)
		var ol := OmniLight3D.new()
		ol.position = Vector3(-10.4, 5.2, lz)
		ol.light_color = Color(1.0, 0.68, 0.38)
		ol.light_energy = 2.4
		ol.omni_range = 16.0
		ol.shadow_enabled = false
		parent.add_child(ol)

func _discover_raptor_parts(node: Node) -> void:
	if node is AnimationPlayer:
		_raptor_anim = node as AnimationPlayer
		_raptor_anim.stop()
		for an in _raptor_anim.get_animation_list():
			var low: String = String(an).to_lower()
			var a: Animation = _raptor_anim.get_animation(an)
			if a != null:
				a.loop_mode = Animation.LOOP_NONE
			if "126" in low:
				_door_anim_name = String(an)
			elif "93" in low:
				_hood_anim_name = String(an)
			elif "91" in low:
				_tailgate_anim_name = String(an)
	elif node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for si in range(mi.mesh.get_surface_count()):
				var mat = mi.get_active_material(si)
				if mat is StandardMaterial3D:
					var m_low: String = (String(mi.name) + " " + String(mat.resource_name)).to_lower()
					if ("body" in m_low or "paint" in m_low or "car" in m_low or "hood" in m_low or "door" in m_low) and not ("glass" in m_low or "tire" in m_low or "wheel" in m_low or "light" in m_low or "chrome" in m_low):
						if not _raptor_body_mats.has(mat):
							var dup := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
							mi.set_surface_override_material(si, dup)
							_raptor_body_mats.append(dup)
	for ch in node.get_children():
		_discover_raptor_parts(ch)

func _add_raptor_showroom_headlights(parent: Node3D) -> void:
	for sx in [-0.77, 0.77]:
		var sp := SpotLight3D.new()
		sp.position = Vector3(sx, 0.48, -2.65)
		sp.rotation_degrees = Vector3(-10.0, 0.0, 0.0)
		sp.light_color = Color(1.0, 0.94, 0.82)
		sp.light_energy = 7.5
		sp.spot_range = 28.0
		sp.spot_angle = 36.0
		sp.shadow_enabled = false
		parent.add_child(sp)
		_raptor_headlights.append(sp)

func _apply_showroom_mood(mood_id: int) -> void:
	_showroom_mood = mood_id % 3
	if _showroom_env == null or _showroom_sky == null or _showroom_sun == null:
		return
	if _showroom_mood == 0: # GTA 6 Golden Sunset
		_showroom_sky.sky_top_color = Color(0.20, 0.22, 0.48)
		_showroom_sky.sky_horizon_color = Color(0.98, 0.48, 0.28)
		_showroom_sky.ground_horizon_color = Color(0.45, 0.26, 0.24)
		_showroom_sky.ground_bottom_color = Color(0.08, 0.06, 0.10)
		_showroom_env.ambient_light_energy = 0.62
		_showroom_env.fog_light_color = Color(0.86, 0.44, 0.30)
		_showroom_env.fog_density = 0.0085
		_showroom_env.tonemap_exposure = 1.06
		_showroom_sun.rotation_degrees = Vector3(-15.0, -32.0, 0.0)
		_showroom_sun.light_color = Color(1.0, 0.64, 0.38)
		_showroom_sun.light_energy = 2.05
		if _mood_btn != null: _mood_btn.text = "🌅 ЗАКАТ"
	elif _showroom_mood == 1: # Bright Miami/NYC Day
		_showroom_sky.sky_top_color = Color(0.11, 0.38, 0.84)
		_showroom_sky.sky_horizon_color = Color(0.62, 0.82, 0.98)
		_showroom_sky.ground_horizon_color = Color(0.48, 0.56, 0.64)
		_showroom_sky.ground_bottom_color = Color(0.18, 0.22, 0.26)
		_showroom_env.ambient_light_energy = 0.84
		_showroom_env.fog_light_color = Color(0.64, 0.80, 0.96)
		_showroom_env.fog_density = 0.0040
		_showroom_env.tonemap_exposure = 1.05
		_showroom_sun.rotation_degrees = Vector3(-42.0, 28.0, 0.0)
		_showroom_sun.light_color = Color(1.0, 0.96, 0.88)
		_showroom_sun.light_energy = 1.85
		if _mood_btn != null: _mood_btn.text = "☀ ДЕНЬ"
	else: # Neon Night
		_showroom_sky.sky_top_color = Color(0.02, 0.04, 0.12)
		_showroom_sky.sky_horizon_color = Color(0.09, 0.12, 0.26)
		_showroom_sky.ground_horizon_color = Color(0.04, 0.06, 0.12)
		_showroom_sky.ground_bottom_color = Color(0.01, 0.02, 0.04)
		_showroom_env.ambient_light_energy = 0.36
		_showroom_env.fog_light_color = Color(0.08, 0.11, 0.22)
		_showroom_env.fog_density = 0.010
		_showroom_env.tonemap_exposure = 1.02
		_showroom_sun.rotation_degrees = Vector3(-52.0, -140.0, 0.0)
		_showroom_sun.light_color = Color(0.56, 0.70, 1.0)
		_showroom_sun.light_energy = 0.65
		if _mood_btn != null: _mood_btn.text = "🌙 НОЧЬ"

func _toggle_part_anim(anim_name: String, is_open: bool) -> void:
	if _raptor_anim == null or anim_name == "":
		return
	if not _raptor_anim.has_animation(anim_name):
		return
	if is_open:
		_raptor_anim.play(anim_name, -1, 2.0, false)
	else:
		_raptor_anim.play(anim_name, -1, -2.0, true)

# --- GTA 6 Mobile Concept Glassmorphic UI ---

func _build_gta6_ui() -> void:
	_ui_root = Control.new()
	_ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_ui_root)

	# Subtle left-side glass scrim so text pops against the sunset skyline
	var scrim := ColorRect.new()
	scrim.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	scrim.offset_right = 330
	scrim.color = Color(0.02, 0.02, 0.05, 0.44)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(scrim)

	var safe_l: float = _safe_margin_left()

	# --- Left navigation column ---
	_left_col = VBoxContainer.new()
	_left_col.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_left_col.offset_left = safe_l
	_left_col.offset_right = safe_l + 252.0
	_left_col.offset_top = 24.0
	_left_col.offset_bottom = -20.0
	_left_col.add_theme_constant_override("separation", 7)
	_ui_root.add_child(_left_col)

	var studio := Label.new()
	studio.text = "KINGSTAR GAMES  •  MOBILE CONCEPT"
	studio.add_theme_font_size_override("font_size", 9)
	studio.add_theme_color_override("font_color", ACCENT_GOLD)
	_left_col.add_child(studio)

	var title := Label.new()
	title.text = "NEW YORK\nCRIMES"
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color.WHITE)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	title.add_theme_constant_override("shadow_offset_y", 3)
	title.add_theme_constant_override("line_spacing", -4)
	_left_col.add_child(title)

	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 4)
	_left_col.add_child(sp)

	# Hero PLAY button (GTA 6 coral-sunset accent)
	var btn_play := Button.new()
	btn_play.text = "▶   ИГРАТЬ"
	btn_play.custom_minimum_size = Vector2(0, 48)
	btn_play.focus_mode = Control.FOCUS_NONE
	btn_play.add_theme_font_size_override("font_size", 16)
	btn_play.add_theme_color_override("font_color", Color.WHITE)
	btn_play.add_theme_stylebox_override("normal", _make_glass(Color(0.92, 0.34, 0.28, 0.92), 14, Color(1.0, 0.72, 0.45, 0.78), 1, 18, 10))
	btn_play.add_theme_stylebox_override("hover", _make_glass(Color(0.98, 0.42, 0.30, 0.98), 14, Color.WHITE, 2, 18, 10))
	btn_play.add_theme_stylebox_override("pressed", _make_glass(Color(0.76, 0.24, 0.22, 0.98), 14, Color.WHITE, 2, 18, 10))
	btn_play.pressed.connect(func() -> void:
		_launch_scene(GameSettings.next_scene_path if GameSettings.next_scene_path != "" else "res://scenes/LivingRoom.tscn")
	)
	_left_col.add_child(btn_play)

	# Primary menu buttons (all real working actions)
	_add_nav_btn("↻  ПРОДОЛЖИТЬ", func() -> void:
		_launch_scene(GameSettings.next_scene_path if GameSettings.next_scene_path != "" else "res://scenes/LivingRoom.tscn")
	)
	_add_nav_btn("◎  РЕЖИМЫ ИГРЫ", func() -> void: _toggle_subpanel("modes"))
	_add_nav_btn("◈  ГАРАЖ  •  RAPTOR", func() -> void: _toggle_subpanel("garage"))
	_add_nav_btn("🛠  MAP EDITOR", func() -> void: _launch_scene("res://scenes/MapEditor.tscn"))
	_add_nav_btn("🛒  МАГАЗИН 24/7", func() -> void: _launch_scene("res://scenes/GtaStore.tscn"))
	_add_nav_btn("★  ПРОФИЛЬ", func() -> void: _toggle_subpanel("profile"))
	_add_nav_btn("⚙  НАСТРОЙКИ", func() -> void: _toggle_subpanel("settings"))
	_add_nav_btn("✕  ВЫХОД", func() -> void:
		_play_sfx(sfx_back)
		get_tree().quit()
	)

	# --- Top-right compact mood & balance bar (respects iPhone safe area) ---
	var top_bar := HBoxContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_bar.offset_left = -310
	top_bar.offset_right = -24
	top_bar.offset_top = 18
	top_bar.offset_bottom = 52
	top_bar.alignment = BoxContainer.ALIGNMENT_END
	top_bar.add_theme_constant_override("separation", 8)
	_ui_root.add_child(top_bar)

	_mood_btn = Button.new()
	_mood_btn.text = "🌅 ЗАКАТ"
	_mood_btn.focus_mode = Control.FOCUS_NONE
	_mood_btn.add_theme_font_size_override("font_size", 11)
	_mood_btn.add_theme_color_override("font_color", Color.WHITE)
	_mood_btn.add_theme_stylebox_override("normal", _make_glass(GLASS_BG, 14, GLASS_BORDER, 1, 12, 6))
	_mood_btn.pressed.connect(func() -> void:
		_play_sfx(sfx_select)
		_apply_showroom_mood(_showroom_mood + 1)
	)
	top_bar.add_child(_mood_btn)

	var bal := PanelContainer.new()
	bal.add_theme_stylebox_override("panel", _make_glass(GLASS_BG, 14, Color(0.32, 0.90, 0.56, 0.45), 1, 12, 6))
	top_bar.add_child(bal)
	var bal_lbl := Label.new()
	bal_lbl.text = "$ %d" % GameSettings.money
	bal_lbl.add_theme_font_size_override("font_size", 12)
	bal_lbl.add_theme_color_override("font_color", Color(0.42, 0.96, 0.62))
	bal.add_child(bal_lbl)

	# --- Bottom-right subtle showroom label ---
	var badge := Label.new()
	badge.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	badge.offset_left = -310
	badge.offset_right = -24
	badge.offset_top = -42
	badge.offset_bottom = -16
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	badge.text = "FORD F-150 RAPTOR  •  Вращай свайпом  •  iPhone 11"
	badge.add_theme_font_size_override("font_size", 10)
	badge.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.72))
	badge.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_ui_root.add_child(badge)

	_build_modes_panel()
	_build_garage_panel()
	_build_profile_panel()
	_build_settings_panel()

func _add_nav_btn(txt: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(0, 36)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0))
	b.add_theme_stylebox_override("normal", _make_glass(GLASS_BG, 10, GLASS_BORDER, 1, 14, 7))
	b.add_theme_stylebox_override("hover", _make_glass(Color(0.20, 0.24, 0.36, 0.82), 10, ACCENT_GOLD, 1, 14, 7))
	b.add_theme_stylebox_override("pressed", _make_glass(Color(0.92, 0.38, 0.28, 0.86), 10, Color.WHITE, 1, 14, 7))
	b.pressed.connect(cb)
	_left_col.add_child(b)
	return b

func _toggle_subpanel(id: String) -> void:
	_play_sfx(sfx_select)
	if _active_subpanel == id:
		_active_subpanel = ""
	else:
		_active_subpanel = id
	if _panel_modes != null: _panel_modes.visible = (_active_subpanel == "modes")
	if _panel_garage != null: _panel_garage.visible = (_active_subpanel == "garage")
	if _panel_profile != null: _panel_profile.visible = (_active_subpanel == "profile")
	if _panel_settings != null: _panel_settings.visible = (_active_subpanel == "settings")

	# Move camera smoothly closer when inspecting car in Garage
	if _active_subpanel == "garage":
		_target_dist = 5.4
		_auto_orbit = false
	else:
		_target_dist = 6.8
		_auto_orbit = true

	var target: Control = null
	if _active_subpanel == "modes": target = _panel_modes
	elif _active_subpanel == "garage": target = _panel_garage
	elif _active_subpanel == "profile": target = _panel_profile
	elif _active_subpanel == "settings": target = _panel_settings
	if target != null:
		target.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_property(target, "modulate:a", 1.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

# --- Modes Panel ---

func _build_modes_panel() -> void:
	_panel_modes = PanelContainer.new()
	_panel_modes.visible = false
	_panel_modes.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_panel_modes.offset_left = -380
	_panel_modes.offset_right = -24
	_panel_modes.offset_top = -195
	_panel_modes.offset_bottom = 195
	_panel_modes.add_theme_stylebox_override("panel", _make_glass(GLASS_DARK, 18, ACCENT_GOLD, 1, 20, 16))
	_ui_root.add_child(_panel_modes)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_panel_modes.add_child(vb)

	var hdr := Label.new()
	hdr.text = "ВЫБОР РЕЖИМА ИГРЫ"
	hdr.add_theme_font_size_override("font_size", 15)
	hdr.add_theme_color_override("font_color", ACCENT_GOLD)
	vb.add_child(hdr)

	for m in MODES:
		var mb := Button.new()
		mb.text = String(m["label"])
		mb.custom_minimum_size = Vector2(0, 42)
		mb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		mb.focus_mode = Control.FOCUS_NONE
		var ac: Color = m["accent"]
		mb.add_theme_font_size_override("font_size", 12)
		mb.add_theme_color_override("font_color", Color.WHITE)
		mb.add_theme_stylebox_override("normal", _make_glass(Color(0.10, 0.12, 0.18, 0.88), 10, ac, 2, 14, 8))
		mb.add_theme_stylebox_override("hover", _make_glass(ac.darkened(0.45), 10, Color.WHITE, 2, 14, 8))
		var sc_path: String = String(m["scene"])
		mb.pressed.connect(func() -> void: _launch_scene(sc_path))
		vb.add_child(mb)

	var close_b := Button.new()
	close_b.text = "ЗАКРЫТЬ"
	close_b.focus_mode = Control.FOCUS_NONE
	close_b.add_theme_stylebox_override("normal", _make_glass(Color(0.16, 0.18, 0.24, 0.88), 10, GLASS_BORDER, 1, 14, 6))
	close_b.pressed.connect(func() -> void: _toggle_subpanel(""))
	vb.add_child(close_b)

# --- 3D Garage Panel (Real Raptor specs + live paint + doors/hood/tailgate/headlights) ---

func _build_garage_panel() -> void:
	_panel_garage = PanelContainer.new()
	_panel_garage.visible = false
	_panel_garage.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_panel_garage.offset_left = -336
	_panel_garage.offset_right = -24
	_panel_garage.offset_top = -195
	_panel_garage.offset_bottom = 205
	_panel_garage.add_theme_stylebox_override("panel", _make_glass(GLASS_DARK, 18, ACCENT_BLUE, 1, 16, 14))
	_ui_root.add_child(_panel_garage)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_panel_garage.add_child(vb)

	var hdr := Label.new()
	hdr.text = "ГАРАЖ  •  FORD F-150 RAPTOR"
	hdr.add_theme_font_size_override("font_size", 14)
	hdr.add_theme_color_override("font_color", ACCENT_BLUE)
	vb.add_child(hdr)

	for s in GARAGE_SPECS:
		var row := HBoxContainer.new()
		var ll := Label.new()
		ll.text = String(s["label"])
		ll.custom_minimum_size = Vector2(96, 0)
		ll.add_theme_font_size_override("font_size", 10)
		ll.add_theme_color_override("font_color", Color(0.88, 0.91, 0.96))
		row.add_child(ll)
		var bar := ProgressBar.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.custom_minimum_size = Vector2(0, 10)
		bar.max_value = 1.0
		bar.value = float(s["val"])
		bar.show_percentage = false
		var fill := StyleBoxFlat.new()
		fill.bg_color = ACCENT_GOLD
		fill.corner_radius_top_left = 4; fill.corner_radius_top_right = 4
		fill.corner_radius_bottom_left = 4; fill.corner_radius_bottom_right = 4
		bar.add_theme_stylebox_override("fill", fill)
		row.add_child(bar)
		var vl := Label.new()
		vl.text = String(s["text"])
		vl.custom_minimum_size = Vector2(68, 0)
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		vl.add_theme_font_size_override("font_size", 9)
		vl.add_theme_color_override("font_color", ACCENT_GOLD)
		row.add_child(vl)
		vb.add_child(row)

	var paint_lbl := Label.new()
	paint_lbl.text = "Цвет кузова:"
	paint_lbl.add_theme_font_size_override("font_size", 10)
	paint_lbl.add_theme_color_override("font_color", Color(0.82, 0.86, 0.92))
	vb.add_child(paint_lbl)

	var p_row := HBoxContainer.new()
	p_row.add_theme_constant_override("separation", 6)
	vb.add_child(p_row)
	for pr in GARAGE_PAINTS:
		var cb := Button.new()
		cb.custom_minimum_size = Vector2(36, 26)
		cb.focus_mode = Control.FOCUS_NONE
		var pcol: Color = pr["col"]
		cb.add_theme_stylebox_override("normal", _make_glass(pcol, 8, Color.WHITE, 1, 2, 2))
		cb.pressed.connect(func() -> void:
			_play_sfx(sfx_select)
			for m in _raptor_body_mats:
				m.albedo_color = pcol
		)
		p_row.add_child(cb)

	var act_grid := GridContainer.new()
	act_grid.columns = 2
	act_grid.add_theme_constant_override("h_separation", 6)
	act_grid.add_theme_constant_override("v_separation", 6)
	vb.add_child(act_grid)

	var mk_part := func(txt: String, cb: Callable) -> void:
		var b := Button.new()
		b.text = txt
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 10)
		b.add_theme_stylebox_override("normal", _make_glass(Color(0.12, 0.16, 0.24, 0.88), 8, GLASS_BORDER, 1, 6, 6))
		b.pressed.connect(cb)
		act_grid.add_child(b)

	mk_part.call("🚪 Дверь", func() -> void:
		_door_open = not _door_open
		_toggle_part_anim(_door_anim_name, _door_open)
	)
	mk_part.call("⚙ Капот", func() -> void:
		_hood_open = not _hood_open
		_toggle_part_anim(_hood_anim_name, _hood_open)
	)
	mk_part.call("▭ Борт", func() -> void:
		_tailgate_open = not _tailgate_open
		_toggle_part_anim(_tailgate_anim_name, _tailgate_open)
	)
	mk_part.call("💡 Фары", func() -> void:
		_lights_on = not _lights_on
		for l in _raptor_headlights:
			l.visible = _lights_on
	)

	var test_btn := Button.new()
	test_btn.text = "▶  ВЫЕХАТЬ НА ПОЛИГОН"
	test_btn.custom_minimum_size = Vector2(0, 38)
	test_btn.focus_mode = Control.FOCUS_NONE
	test_btn.add_theme_font_size_override("font_size", 12)
	test_btn.add_theme_stylebox_override("normal", _make_glass(Color(0.18, 0.52, 0.90, 0.94), 10, Color.WHITE, 1, 10, 8))
	test_btn.pressed.connect(func() -> void: _launch_scene("res://scenes/TestPolygon.tscn"))
	vb.add_child(test_btn)

# --- Player Profile Panel ---

func _build_profile_panel() -> void:
	_panel_profile = PanelContainer.new()
	_panel_profile.visible = false
	_panel_profile.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_panel_profile.offset_left = -356
	_panel_profile.offset_right = -24
	_panel_profile.offset_top = -175
	_panel_profile.offset_bottom = 175
	_panel_profile.add_theme_stylebox_override("panel", _make_glass(GLASS_DARK, 18, ACCENT_PINK, 1, 20, 16))
	_ui_root.add_child(_panel_profile)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_panel_profile.add_child(vb)

	var hdr := Label.new()
	hdr.text = "ПРОФИЛЬ ИГРОКА"
	hdr.add_theme_font_size_override("font_size", 15)
	hdr.add_theme_color_override("font_color", ACCENT_PINK)
	vb.add_child(hdr)

	var name_l := Label.new()
	name_l.text = "Jason Duval   •   Уровень %d" % maxi(1, int(GameSettings.money / 1000))
	name_l.add_theme_font_size_override("font_size", 16)
	name_l.add_theme_color_override("font_color", Color.WHITE)
	vb.add_child(name_l)

	var stats := Label.new()
	stats.text = "Баланс: $ %d\nАвтомобиль: Ford F-150 Raptor\nВремя мира: %s\nАдаптивная графика: %s" % [
		GameSettings.money,
		GameSettings.get_time_string(),
		"ВКЛ" if GameSettings.adaptive_resolution else "ВЫКЛ"
	]
	stats.add_theme_font_size_override("font_size", 12)
	stats.add_theme_color_override("font_color", Color(0.88, 0.91, 0.96))
	vb.add_child(stats)

	var ach_hdr := Label.new()
	ach_hdr.text = "Достижения:"
	ach_hdr.add_theme_font_size_override("font_size", 12)
	ach_hdr.add_theme_color_override("font_color", ACCENT_GOLD)
	vb.add_child(ach_hdr)

	var ach := Label.new()
	ach.text = "✓  Добро пожаловать в NYC\n✓  Владелец Ford F-150 Raptor\n%s  Первый миллион ($1M)" % ("✓" if GameSettings.money >= 1000000 else "○")
	ach.add_theme_font_size_override("font_size", 11)
	ach.add_theme_color_override("font_color", Color(0.84, 0.88, 0.94))
	vb.add_child(ach)

	var close_b := Button.new()
	close_b.text = "ЗАКРЫТЬ"
	close_b.focus_mode = Control.FOCUS_NONE
	close_b.add_theme_stylebox_override("normal", _make_glass(Color(0.16, 0.18, 0.24, 0.88), 10, GLASS_BORDER, 1, 14, 6))
	close_b.pressed.connect(func() -> void: _toggle_subpanel(""))
	vb.add_child(close_b)

# --- Categorized Settings Panel (Graphics / Controls / Audio / Game) ---

func _build_settings_panel() -> void:
	_panel_settings = PanelContainer.new()
	_panel_settings.visible = false
	_panel_settings.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_panel_settings.offset_left = -384
	_panel_settings.offset_right = -24
	_panel_settings.offset_top = -195
	_panel_settings.offset_bottom = 195
	_panel_settings.add_theme_stylebox_override("panel", _make_glass(GLASS_DARK, 18, ACCENT_BLUE, 1, 18, 14))
	_ui_root.add_child(_panel_settings)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 10)
	_panel_settings.add_child(root_vb)

	var hdr := Label.new()
	hdr.text = "НАСТРОЙКИ"
	hdr.add_theme_font_size_override("font_size", 15)
	hdr.add_theme_color_override("font_color", ACCENT_BLUE)
	root_vb.add_child(hdr)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 5)
	root_vb.add_child(tabs)
	var tab_names := ["Графика", "Управление", "Звук", "Игра"]
	for i in range(tab_names.size()):
		var tb := Button.new()
		tb.text = tab_names[i]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.focus_mode = Control.FOCUS_NONE
		tb.add_theme_font_size_override("font_size", 10)
		tb.add_theme_stylebox_override("normal", _make_glass(Color(0.16, 0.22, 0.34, 0.90), 8, GLASS_BORDER, 1, 6, 6))
		var ti: int = i
		tb.pressed.connect(func() -> void:
			_play_sfx(sfx_select)
			_settings_tab = ti
			_rebuild_settings_tab()
		)
		tabs.add_child(tb)

	_settings_content = VBoxContainer.new()
	_settings_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_settings_content.add_theme_constant_override("separation", 9)
	root_vb.add_child(_settings_content)

	var close_b := Button.new()
	close_b.text = "СОХРАНИТЬ И ЗАКРЫТЬ"
	close_b.focus_mode = Control.FOCUS_NONE
	close_b.add_theme_stylebox_override("normal", _make_glass(Color(0.18, 0.48, 0.84, 0.90), 10, Color.WHITE, 1, 12, 7))
	close_b.pressed.connect(func() -> void:
		GameSettings.save_settings()
		_play_sfx(sfx_back)
		_toggle_subpanel("")
	)
	root_vb.add_child(close_b)

	_rebuild_settings_tab()

func _add_setting_slider(parent: VBoxContainer, label_prefix: String, val: float, min_v: float, max_v: float, step_v: float, cb: Callable) -> void:
	var lbl := Label.new()
	lbl.text = "%s: %d%%" % [label_prefix, int(round(val * 100.0))]
	lbl.add_theme_font_size_override("font_size", 11)
	parent.add_child(lbl)
	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = val
	sl.value_changed.connect(func(nv: float) -> void:
		lbl.text = "%s: %d%%" % [label_prefix, int(round(nv * 100.0))]
		cb.call(nv)
		GameSettings.save_settings()
	)
	parent.add_child(sl)

func _rebuild_settings_tab() -> void:
	if _settings_content == null:
		return
	for c in _settings_content.get_children():
		c.queue_free()

	if _settings_tab == 0: # Графика
		var q_names := ["Низкое (Экономия батареи)", "Среднее (iPhone 11)", "Высокое (Максимум)"]
		var q_btn := Button.new()
		q_btn.text = "Качество: " + q_names[clampi(GameSettings.graphics_quality, 0, 2)]
		q_btn.focus_mode = Control.FOCUS_NONE
		q_btn.pressed.connect(func() -> void:
			GameSettings.graphics_quality = (GameSettings.graphics_quality + 1) % 3
			GameSettings.apply_graphics()
			GameSettings.save_settings()
			_rebuild_settings_tab()
		)
		_settings_content.add_child(q_btn)

		var fps_btn := Button.new()
		fps_btn.text = "Лимит FPS: %d" % GameSettings.target_fps
		fps_btn.focus_mode = Control.FOCUS_NONE
		fps_btn.pressed.connect(func() -> void:
			GameSettings.target_fps = 30 if GameSettings.target_fps == 60 else 60
			GameSettings.apply_graphics()
			GameSettings.save_settings()
			_rebuild_settings_tab()
		)
		_settings_content.add_child(fps_btn)

		var shd_btn := Button.new()
		shd_btn.text = "Динамические тени: %s" % ("ВКЛ" if GameSettings.shadows_enabled else "ВЫКЛ")
		shd_btn.focus_mode = Control.FOCUS_NONE
		shd_btn.pressed.connect(func() -> void:
			GameSettings.shadows_enabled = not GameSettings.shadows_enabled
			if _showroom_sun != null:
				_showroom_sun.shadow_enabled = GameSettings.shadows_enabled
			GameSettings.save_settings()
			_rebuild_settings_tab()
		)
		_settings_content.add_child(shd_btn)

		var adapt_btn := Button.new()
		adapt_btn.text = "Адаптивное 3D-разрешение: %s" % ("ВКЛ" if GameSettings.adaptive_resolution else "ВЫКЛ")
		adapt_btn.focus_mode = Control.FOCUS_NONE
		adapt_btn.pressed.connect(func() -> void:
			GameSettings.adaptive_resolution = not GameSettings.adaptive_resolution
			GameSettings.save_settings()
			_rebuild_settings_tab()
		)
		_settings_content.add_child(adapt_btn)

	elif _settings_tab == 1: # Управление
		_add_setting_slider(_settings_content, "Чувствительность камеры", GameSettings.cam_sensitivity, 0.4, 1.8, 0.05, func(v: float) -> void:
			GameSettings.cam_sensitivity = v
		)
		_add_setting_slider(_settings_content, "Чувствительность руля", GameSettings.steer_sensitivity, 0.5, 1.6, 0.05, func(v: float) -> void:
			GameSettings.steer_sensitivity = v
		)
		var inv_b := Button.new()
		inv_b.text = "Инверсия Y: %s" % ("ВКЛ" if GameSettings.invert_y else "ВЫКЛ")
		inv_b.focus_mode = Control.FOCUS_NONE
		inv_b.pressed.connect(func() -> void:
			GameSettings.invert_y = not GameSettings.invert_y
			GameSettings.save_settings()
			_rebuild_settings_tab()
		)
		_settings_content.add_child(inv_b)
		var rst_b := Button.new()
		rst_b.text = "Сбросить расположение кнопок HUD"
		rst_b.focus_mode = Control.FOCUS_NONE
		rst_b.pressed.connect(func() -> void:
			GameSettings.reset_button_positions()
			_play_sfx(sfx_select)
		)
		_settings_content.add_child(rst_b)

	elif _settings_tab == 2: # Звук
		_add_setting_slider(_settings_content, "Общая громкость", GameSettings.master_volume, 0.0, 1.0, 0.05, func(v: float) -> void:
			GameSettings.apply_volume(v)
		)
		_add_setting_slider(_settings_content, "Звуки эффектов и погоды", GameSettings.sfx_volume, 0.0, 1.0, 0.05, func(v: float) -> void:
			GameSettings.sfx_volume = v
		)
		_add_setting_slider(_settings_content, "Звук двигателя", GameSettings.engine_volume, 0.0, 1.0, 0.05, func(v: float) -> void:
			GameSettings.engine_volume = v
		)

	else: # Игра
		var info := Label.new()
		info.text = "Язык: Русский\nПоддержка геймпада: ВКЛ (Bluetooth / Xbox / DualSense)\nОриентация: Горизонтальная (Landscape)\nSafe Area / Dynamic Island: Учитывается автоматически"
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_theme_font_size_override("font_size", 11)
		info.add_theme_color_override("font_color", Color(0.88, 0.91, 0.96))
		_settings_content.add_child(info)

		var wm := get_node_or_null("/root/WeatherManager")
		if wm != null:
			var w_btn := Button.new()
			w_btn.text = "Автосмена погоды: %s" % ("ВКЛ" if wm.auto_weather else "ВЫКЛ")
			w_btn.focus_mode = Control.FOCUS_NONE
			w_btn.pressed.connect(func() -> void:
				wm.auto_weather = not wm.auto_weather
				_rebuild_settings_tab()
			)
			_settings_content.add_child(w_btn)

# --- Touch drag to rotate around Ford F-150 Raptor ---

func _input(event: InputEvent) -> void:
	if _active_subpanel in ["modes", "settings", "profile"]:
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and st.position.x > 310.0:
			_dragging_car = true
			_last_drag_x = st.position.x
		else:
			_dragging_car = false
	elif event is InputEventScreenDrag and _dragging_car:
		var sd := event as InputEventScreenDrag
		_orbit_yaw -= (sd.position.x - _last_drag_x) * 0.008
		_last_drag_x = sd.position.x

# --- Scene launch through LoadingScreen.tscn ---

func _launch_scene(scene_path: String) -> void:
	if _launching:
		return
	_launching = true
	GameSettings.next_scene_path = scene_path
	_play_sfx(sfx_play)
	if ambient_player != null:
		var tw_a := create_tween()
		tw_a.tween_property(ambient_player, "volume_db", -45.0, 0.35)
	if fade_overlay != null:
		var tw := create_tween()
		tw.tween_property(fade_overlay, "color:a", 1.0, 0.32)
		await tw.finished
	get_tree().change_scene_to_file("res://scenes/LoadingScreen.tscn")

func _process(delta: float) -> void:
	_menu_time += delta
	_session_secs += delta
	if _cam_pivot != null and _cam_3d != null:
		if _auto_orbit and not _dragging_car:
			_orbit_yaw += delta * 0.14
		_orbit_dist = lerpf(_orbit_dist, _target_dist, clampf(delta * 4.0, 0.0, 1.0))
		_cam_pivot.rotation = Vector3(_orbit_pitch + sin(_menu_time * 0.32) * 0.015, _orbit_yaw, 0.0)
		_cam_3d.position.z = _orbit_dist
	elif bg_art != null:
		var sc: float = 1.03 + sin(_menu_time * 0.25) * 0.02
		bg_art.scale = Vector2(sc, sc)
