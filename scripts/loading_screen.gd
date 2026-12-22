extends Control

## Poster-Grade AAA Loading Screen (GTA 6 Mobile Concept) for New York Crimes (NYC)
## Unifies real 3D Ford F-150 Raptor + real 3D Jason Duval with curated sunset photo
## references used as a curved panoramic sky/horizon cyclorama behind a full 3D coastal city,
## swaying palms, Art Deco neon storefronts, wet reflective asphalt, streetlamps, ocean,
## distant moving traffic, helicopter silhouette, volumetric headlight cones, contact shadows,
## 5-stage cinematic camera, and REAL ResourceLoader.load_threaded_request progress.

const ACCENT_CORAL := Color(1.0, 0.42, 0.34, 1.0)
const ACCENT_PINK := Color(0.96, 0.32, 0.64, 1.0)
const ACCENT_CYAN := Color(0.24, 0.86, 0.96, 1.0)
const ACCENT_GOLD := Color(1.0, 0.76, 0.36, 1.0)
const LOAD_MIN_DURATION := 3.2

const TIPS := [
	"Следи за состоянием автомобиля — песок, грязь и дождь реально меняют сцепление шин.",
	"Используй игровой смартфон для связи в Telegram, фото, музыки и навигации.",
	"Погода в Нью-Йорке меняется динамически — закат, туман, дождь и гроза влияют на дорогу.",
	"Исследуй открытый мир, полигон для Ford F-150 Raptor и Хэллоуин-деревню.",
	"Настрой графику и чувствительность управления под свой iPhone в меню настроек.",
	"Подойди к телевизору или колонке в гостиной, чтобы управлять медиа в реальном времени.",
]

const STATUS_STAGES := [
	"Загрузка игрового мира…",
	"Подготовка окружения…",
	"Загрузка автомобилей…",
	"Подготовка освещения…",
	"Загрузка текстур…",
	"Подготовка игровых систем…",
	"Почти готово…",
]

@onready var bg_a: TextureRect = $BgRoot/SlideA
@onready var bg_b: TextureRect = $BgRoot/SlideB
@onready var fade_rect: ColorRect = $FadeOverlay
@onready var ambient: AudioStreamPlayer = $AmbientPlayer

# 3D scene references
var _vp_container: SubViewportContainer = null
var _vp: SubViewport = null
var _cam: Camera3D = null
var _raptor_root: Node3D = null
var _jason_root: Node3D = null
var _jason_skel: Skeleton3D = null
var _jason_bones: Dictionary = {}
var _jason_rest_quats: Dictionary = {}
var _palms: Array[Node3D] = []
var _clouds: Array[Node3D] = []
var _traffic_cars: Array[Dictionary] = []
var _heli_node: Node3D = null
var _ocean_mat: StandardMaterial3D = null
var _sun_light: DirectionalLight3D = null
var _sky_dome_mat: StandardMaterial3D = null
var _city_player: AudioStreamPlayer = null

# Loading state
var _elapsed := 0.0
var _tip_timer := 0.0
var _tip_idx := 0
var _spin_ang := 0.0
var _finishing := false
var _target_path := ""
var _load_started := false
var _load_progress: Array = []
var _real_pct := 0.0
var _display_pct := 0.0
var _cam_push_finale := 0.0

# UI references
var _ui_root: Control = null
var _logo_group: Control = null
var _shimmer_bar: ColorRect = null
var _bar_fill: Panel = null
var _bar_track_w: float = 340.0
var _pct_lbl: Label = null
var _status_lbl: Label = null
var _tip_lbl: Label = null
var _spinner: Control = null

func _ready() -> void:
	Engine.max_fps = 60
	Engine.time_scale = 1.0

	if bg_a != null:
		bg_a.visible = false
	if bg_b != null:
		bg_b.visible = false

	_setup_audio()
	_build_3d_poster_scene()
	_build_minimal_poster_ui()

	# Smooth initial fade-in
	if fade_rect != null:
		fade_rect.color = Color(0.02, 0.01, 0.03, 1.0)
		create_tween().tween_property(fade_rect, "color:a", 0.0, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	# Smooth logo entrance
	if _logo_group != null:
		_logo_group.modulate.a = 0.0
		var end_y := _logo_group.position.y
		_logo_group.position.y = end_y - 10.0
		var ltw := create_tween().set_parallel(true)
		ltw.tween_property(_logo_group, "modulate:a", 1.0, 0.8).set_delay(0.12)
		ltw.tween_property(_logo_group, "position:y", end_y, 0.8).set_delay(0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	# Start REAL asynchronous background loading of target scene
	_target_path = GameSettings.next_scene_path
	if _target_path == "":
		_target_path = "res://scenes/LivingRoom.tscn"
	GameSettings.set_stage("LoadingScreen:threaded_req " + _target_path)
	var err := ResourceLoader.load_threaded_request(_target_path, "", true)
	_load_started = (err == OK)

func _get_safe_margin_x() -> float:
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	if safe.size.x > 0 and safe.position.x > 0:
		return clampf(float(safe.position.x) * 0.45 + 22.0, 34.0, 68.0)
	return 36.0

func _setup_audio() -> void:
	if ambient != null:
		if ResourceLoader.exists("res://assets/audio/menu_music.mp3"):
			var mus := load("res://assets/audio/menu_music.mp3") as AudioStream
			if mus != null:
				ambient.stream = mus
		ambient.volume_db = -36.0
		ambient.play()
		create_tween().tween_property(ambient, "volume_db", -11.0, 1.2)
		ambient.finished.connect(func() -> void:
			if not _finishing and is_inside_tree():
				ambient.play()
		)

	if ResourceLoader.exists("res://assets/audio/night_city_ambient.wav"):
		_city_player = AudioStreamPlayer.new()
		_city_player.stream = load("res://assets/audio/night_city_ambient.wav") as AudioStream
		_city_player.volume_db = -40.0
		add_child(_city_player)
		_city_player.play()
		create_tween().tween_property(_city_player, "volume_db", -18.0, 1.4)
		_city_player.finished.connect(func() -> void:
			if not _finishing and is_inside_tree() and _city_player != null:
				_city_player.play()
		)

# ---------------- FULL 3D SUNSET COASTAL SCENE (REFS + RAPTOR + JASON) ----------------
func _build_3d_poster_scene() -> void:
	_vp_container = SubViewportContainer.new()
	_vp_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vp_container.stretch = true
	_vp_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_vp_container)
	move_child(_vp_container, 1)

	_vp = SubViewport.new()
	_vp.size = Vector2i(960, 540)
	_vp.scaling_3d_scale = 0.90
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_DISABLED
	_vp_container.add_child(_vp)

	var root_3d := Node3D.new()
	root_3d.name = "PosterWorld3D"
	_vp.add_child(root_3d)

	# Cinematic Environment: magenta/orange/teal sunset grading matching uploaded references
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.11, 0.14, 0.34)
	sky_mat.sky_horizon_color = Color(0.98, 0.42, 0.34)
	sky_mat.ground_bottom_color = Color(0.05, 0.04, 0.09)
	sky_mat.ground_horizon_color = Color(0.56, 0.24, 0.36)
	sky_mat.sun_angle_max = 38.0
	sky_mat.sun_curve = 0.07
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.05
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.16
	env.fog_enabled = true
	env.fog_light_color = Color(0.92, 0.44, 0.48)
	env.fog_density = 0.0085
	env.fog_sky_affect = 0.18
	env.glow_enabled = true
	env.glow_intensity = 0.62
	env.glow_bloom = 0.24
	var we := WorldEnvironment.new()
	we.environment = env
	root_3d.add_child(we)

	# Dual-tone Cinematic Lighting (golden sunset left + cool teal sky right + magenta bounce)
	_sun_light = DirectionalLight3D.new()
	_sun_light.rotation_degrees = Vector3(-11.0, 138.0, 0.0)
	_sun_light.light_color = Color(1.0, 0.60, 0.34)
	_sun_light.light_energy = 2.85
	_sun_light.shadow_enabled = true
	_sun_light.shadow_blur = 1.4
	root_3d.add_child(_sun_light)

	var teal_rim := DirectionalLight3D.new()
	teal_rim.rotation_degrees = Vector3(-20.0, -48.0, 0.0)
	teal_rim.light_color = Color(0.26, 0.78, 0.96)
	teal_rim.light_energy = 1.15
	teal_rim.shadow_enabled = false
	root_3d.add_child(teal_rim)

	# Dedicated warm hero light for Jason's face & clothes
	var jason_key := OmniLight3D.new()
	jason_key.position = Vector3(-2.6, 2.0, 2.8)
	jason_key.light_color = Color(1.0, 0.76, 0.56)
	jason_key.light_energy = 2.6
	jason_key.omni_range = 8.0
	root_3d.add_child(jason_key)

	# Magenta-pink neon bounce light from right storefronts onto Raptor side
	var neon_bounce := OmniLight3D.new()
	neon_bounce.position = Vector3(4.5, 1.5, 1.8)
	neon_bounce.light_color = Color(0.98, 0.34, 0.68)
	neon_bounce.light_energy = 2.1
	neon_bounce.omni_range = 12.0
	root_3d.add_child(neon_bounce)

	# Distant curved panoramic sunset backdrop using curated uploaded photo reference
	_build_reference_cyclorama(root_3d)

	# Wet reflective coastal boulevard road + ocean on the left
	_build_boulevard_and_ocean(root_3d)

	# 3D City skyline, Art Deco neon storefronts, swaying palms, streetlamps, clouds, traffic, helicopter
	_build_city_skyline(root_3d)
	_build_art_deco_strip(root_3d)
	_build_swaying_palms(root_3d)
	_build_streetlamps(root_3d)
	_build_sunset_clouds(root_3d)
	_build_distant_traffic(root_3d)
	_build_distant_helicopter(root_3d)

	# Load shared soft contact shadow texture
	var shadow_tex: Texture2D = null
	if ResourceLoader.exists("res://assets/textures/loading_refs/contact_shadow.png"):
		shadow_tex = load("res://assets/textures/loading_refs/contact_shadow.png") as Texture2D

	# HERO #1: Existing Ford F-150 Raptor (unchanged model & proportions, enhanced reflections)
	if ResourceLoader.exists("res://assets/models/ford_f150_raptor.glb"):
		var r_sc := load("res://assets/models/ford_f150_raptor.glb") as PackedScene
		if r_sc != null:
			_raptor_root = r_sc.instantiate() as Node3D
			if _raptor_root != null:
				_raptor_root.name = "HeroRaptor"
				_raptor_root.position = Vector3(0.55, 0.756, 0.0)
				_raptor_root.rotation_degrees.y = -24.0
				root_3d.add_child(_raptor_root)
				_polish_raptor_materials(_raptor_root)
				_add_raptor_lights_and_beams(_raptor_root)
				if shadow_tex != null:
					_add_contact_shadow(root_3d, Vector3(0.55, 0.014, 0.0), Vector2(3.1, 6.2), -24.0, shadow_tex)

	# HERO #2: Existing Jason Duval beside driver's door (zero clipping!)
	var hero_path := "res://assets/models/alex_nyc.glb" if ResourceLoader.exists("res://assets/models/alex_nyc.glb") else "res://assets/models/jason_duval.glb"
	if ResourceLoader.exists(hero_path):
		var j_sc := load(hero_path) as PackedScene
		if j_sc != null:
			_jason_root = j_sc.instantiate() as Node3D
			if _jason_root != null:
				_jason_root.name = "HeroAlex"
				_jason_root.scale = Vector3.ONE * (1.84 if hero_path.ends_with("alex_nyc.glb") else 2.77)
				_jason_root.position = Vector3(-1.38, 0.0, 0.48)
				_jason_root.rotation_degrees.y = 148.0
				root_3d.add_child(_jason_root)
				_bind_jason_skeleton(_jason_root)
				if shadow_tex != null:
					_add_contact_shadow(root_3d, Vector3(-1.38, 0.015, 0.48), Vector2(1.05, 1.05), 0.0, shadow_tex)

	# Camera3D (starts at wide establishing view of city + Raptor)
	_cam = Camera3D.new()
	_cam.fov = 44.0
	_cam.current = true
	_cam.position = Vector3(0.6, 2.35, 8.8)
	root_3d.add_child(_cam)
	_cam.look_at(Vector3(-0.2, 1.35, -2.0), Vector3.UP)

func _build_reference_cyclorama(root: Node3D) -> void:
	# Uses the user's sunset boulevard reference strictly as a FAR background horizon plate
	# behind all 3D buildings, palms, ocean, traffic, Raptor, and Jason for authentic depth.
	var ref_path := "res://assets/textures/loading_refs/ref_sunset_boulevard.jpg"
	if not ResourceLoader.exists(ref_path):
		return
	var tex := load(ref_path) as Texture2D
	if tex == null:
		return
	_sky_dome_mat = StandardMaterial3D.new()
	_sky_dome_mat.albedo_texture = tex
	_sky_dome_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sky_dome_mat.albedo_color = Color(1.0, 0.94, 0.92, 0.92)
	_sky_dome_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sky_dome_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var cyl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(175.0, 62.0)
	pm.material = _sky_dome_mat
	cyl.mesh = pm
	cyl.position = Vector3(0.0, 22.0, -76.0)
	cyl.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	root.add_child(cyl)

func _build_boulevard_and_ocean(root: Node3D) -> void:
	# Wet reflective asphalt boulevard
	var road_mi := MeshInstance3D.new()
	var rpm := PlaneMesh.new()
	rpm.size = Vector2(22.0, 140.0)
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.07, 0.07, 0.10)
	rmat.roughness = 0.20
	rmat.metallic = 0.44
	rpm.material = rmat
	road_mi.mesh = rpm
	road_mi.position = Vector3(0.0, 0.0, -25.0)
	root.add_child(road_mi)

	# Double yellow center lines
	var ymat := StandardMaterial3D.new()
	ymat.albedo_color = Color(1.0, 0.78, 0.28)
	ymat.emission_enabled = true
	ymat.emission = Color(1.0, 0.72, 0.24)
	ymat.emission_energy_multiplier = 0.45
	for lx in [-0.18, 0.18]:
		var line := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.11, 0.014, 90.0)
		lm.material = ymat
		line.mesh = lm
		line.position = Vector3(lx, 0.01, -24.0)
		root.add_child(line)

	# Turquoise-gold sunset ocean plane on the left (inspired by photo references #1 & #4)
	var ocean_mi := MeshInstance3D.new()
	var om := PlaneMesh.new()
	om.size = Vector2(110.0, 150.0)
	_ocean_mat = StandardMaterial3D.new()
	_ocean_mat.albedo_color = Color(0.10, 0.38, 0.44)
	_ocean_mat.roughness = 0.12
	_ocean_mat.metallic = 0.72
	_ocean_mat.emission_enabled = true
	_ocean_mat.emission = Color(0.42, 0.28, 0.24)
	_ocean_mat.emission_energy_multiplier = 0.32
	om.material = _ocean_mat
	ocean_mi.mesh = om
	ocean_mi.position = Vector3(-66.0, -0.05, -28.0)
	root.add_child(ocean_mi)

	# Sidewalk curb on left & right
	var curb_mat := StandardMaterial3D.new()
	curb_mat.albedo_color = Color(0.22, 0.20, 0.25)
	curb_mat.roughness = 0.72
	for cx in [-11.5, 11.5]:
		var curb := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(2.4, 0.18, 120.0)
		cm.material = curb_mat
		curb.mesh = cm
		curb.position = Vector3(cx, 0.09, -24.0)
		root.add_child(curb)

func _polish_raptor_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var sc := mi.get_surface_override_material_count()
		if sc == 0 and mi.mesh != null:
			sc = mi.mesh.get_surface_count()
		for i in range(sc):
			var mat := mi.get_active_material(i)
			if mat is StandardMaterial3D:
				var sm := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				var nm := sm.resource_name.to_lower()
				if "tire" in nm or "rubber" in nm or "wheel" in nm:
					sm.roughness = 0.78
				elif "glass" in nm or "window" in nm:
					sm.roughness = 0.05
					sm.metallic = 0.35
					sm.clearcoat_enabled = true
					sm.clearcoat = 1.0
				else:
					sm.roughness = minf(sm.roughness, 0.28)
					sm.metallic = maxf(sm.metallic, 0.38)
					sm.clearcoat_enabled = true
					sm.clearcoat = 0.85
				mi.set_surface_override_material(i, sm)
	for c in node.get_children():
		_polish_raptor_materials(c)

func _add_contact_shadow(root: Node3D, pos: Vector3, sz: Vector2, yaw_deg: float, tex: Texture2D) -> void:
	var sh := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = sz
	var sm := StandardMaterial3D.new()
	sm.albedo_texture = tex
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.material = sm
	sh.mesh = pm
	sh.position = pos
	sh.rotation_degrees.y = yaw_deg
	root.add_child(sh)

func _add_raptor_lights_and_beams(raptor: Node3D) -> void:
	var head_mat := StandardMaterial3D.new()
	head_mat.albedo_color = Color(1.0, 0.97, 0.88)
	head_mat.emission_enabled = true
	head_mat.emission = Color(1.0, 0.95, 0.84)
	head_mat.emission_energy_multiplier = 4.6

	var tail_mat := StandardMaterial3D.new()
	tail_mat.albedo_color = Color(1.0, 0.14, 0.10)
	tail_mat.emission_enabled = true
	tail_mat.emission = Color(1.0, 0.12, 0.08)
	tail_mat.emission_energy_multiplier = 3.8

	var beam_mat := StandardMaterial3D.new()
	beam_mat.albedo_color = Color(1.0, 0.94, 0.80, 0.08)
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	for sx in [-0.82, 0.82]:
		var hl := MeshInstance3D.new()
		var hbm := SphereMesh.new()
		hbm.radius = 0.11
		hbm.material = head_mat
		hl.mesh = hbm
		hl.position = Vector3(sx, 0.24, 2.38)
		raptor.add_child(hl)

		# Subtle volumetric dusk headlight cone
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.10
		cm.bottom_radius = 1.15
		cm.height = 5.4
		cm.radial_segments = 12
		cm.material = beam_mat
		cone.mesh = cm
		cone.rotation_degrees = Vector3(-84.0, 0.0, 0.0)
		cone.position = Vector3(sx, 0.02, 5.0)
		raptor.add_child(cone)

		var spot := SpotLight3D.new()
		spot.position = Vector3(sx, 0.24, 2.42)
		spot.rotation_degrees = Vector3(-8.0, 180.0, 0.0)
		spot.light_color = Color(1.0, 0.94, 0.82)
		spot.light_energy = 5.2
		spot.spot_range = 24.0
		spot.spot_angle = 36.0
		raptor.add_child(spot)

		var tl := MeshInstance3D.new()
		var tbm := BoxMesh.new()
		tbm.size = Vector3(0.18, 0.26, 0.08)
		tbm.material = tail_mat
		tl.mesh = tbm
		tl.position = Vector3(sx * 1.02, 0.30, -2.52)
		raptor.add_child(tl)

	var amber_mat := StandardMaterial3D.new()
	amber_mat.emission_enabled = true
	amber_mat.emission = Color(1.0, 0.56, 0.12)
	amber_mat.emission_energy_multiplier = 4.0
	for ax in [-0.28, 0.0, 0.28]:
		var drl := MeshInstance3D.new()
		var dm := BoxMesh.new()
		dm.size = Vector3(0.12, 0.045, 0.04)
		dm.material = amber_mat
		drl.mesh = dm
		drl.position = Vector3(ax, 0.30, 2.43)
		raptor.add_child(drl)

func _build_city_skyline(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 202612
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.06, 0.06, 0.12)
	bmat.roughness = 0.58

	var win_warm := StandardMaterial3D.new()
	win_warm.emission_enabled = true
	win_warm.emission = Color(1.0, 0.72, 0.36)
	win_warm.emission_energy_multiplier = 1.8

	var win_pink := StandardMaterial3D.new()
	win_pink.emission_enabled = true
	win_pink.emission = Color(0.98, 0.34, 0.64)
	win_pink.emission_energy_multiplier = 1.7

	var win_cyan := StandardMaterial3D.new()
	win_cyan.emission_enabled = true
	win_cyan.emission = Color(0.24, 0.88, 1.0)
	win_cyan.emission_energy_multiplier = 1.6

	for i in range(32):
		var w := rng.randf_range(3.2, 7.8)
		var h := rng.randf_range(12.0, 44.0)
		var d := rng.randf_range(3.2, 7.0)
		var bx := lerpf(-34.0, 38.0, float(i) / 31.0)
		var bz := rng.randf_range(-56.0, -34.0)

		var tower := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(w, h, d)
		bm.material = bmat
		tower.mesh = bm
		tower.position = Vector3(bx, h * 0.5, bz)
		root.add_child(tower)

		for s in range(3):
			var strip := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(w * 0.74, 0.34, 0.12)
			sm.material = win_pink if (i + s) % 3 == 0 else (win_cyan if (i + s) % 3 == 1 else win_warm)
			strip.mesh = sm
			strip.position = Vector3(bx, h * (0.28 + float(s) * 0.24), bz + d * 0.5 + 0.08)
			root.add_child(strip)

func _build_art_deco_strip(root: Node3D) -> void:
	# Right-side coastal Art Deco storefronts with cyan & magenta neon awnings (refs #3, #4, #8)
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.14, 0.12, 0.19)
	bmat.roughness = 0.72

	var neon_pink := StandardMaterial3D.new()
	neon_pink.emission_enabled = true
	neon_pink.emission = Color(1.0, 0.28, 0.68)
	neon_pink.emission_energy_multiplier = 3.2

	var neon_cyan := StandardMaterial3D.new()
	neon_cyan.emission_enabled = true
	neon_cyan.emission = Color(0.20, 0.90, 1.0)
	neon_cyan.emission_energy_multiplier = 3.0

	for i in range(4):
		var z_pos := -4.0 - float(i) * 11.5
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(6.5, 6.2 + float(i % 2) * 3.0, 8.8)
		bm.material = bmat
		b.mesh = bm
		b.position = Vector3(14.8, bm.size.y * 0.5, z_pos)
		root.add_child(b)

		var awn := MeshInstance3D.new()
		var am := BoxMesh.new()
		am.size = Vector3(1.6, 0.18, 7.6)
		am.material = neon_cyan if i % 2 == 0 else neon_pink
		awn.mesh = am
		awn.position = Vector3(11.1, 3.2, z_pos)
		root.add_child(awn)

func _build_swaying_palms(root: Node3D) -> void:
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.22, 0.14, 0.11)
	trunk_mat.roughness = 0.92

	var frond_mat := StandardMaterial3D.new()
	frond_mat.albedo_color = Color(0.06, 0.20, 0.11)
	frond_mat.roughness = 0.72

	var positions := [
		Vector3(-7.4, 0.0, -3.5),
		Vector3(-10.8, 0.0, -10.0),
		Vector3(-11.2, 0.0, -21.0),
		Vector3(7.6, 0.0, -3.8),
		Vector3(11.2, 0.0, -11.5),
		Vector3(10.8, 0.0, -22.5),
		Vector3(-12.0, 0.0, -31.0),
		Vector3(12.2, 0.0, -32.0),
	]
	for idx in range(positions.size()):
		var p_root := Node3D.new()
		p_root.position = positions[idx]
		p_root.rotation = Vector3(0.04 if idx % 2 == 0 else -0.04, float(idx) * 1.15, -0.06 if idx < 4 else 0.06)

		var trunk := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.13
		cm.bottom_radius = 0.28
		cm.height = 6.8 + float(idx % 3) * 1.3
		cm.radial_segments = 8
		cm.material = trunk_mat
		trunk.mesh = cm
		trunk.position.y = cm.height * 0.5
		p_root.add_child(trunk)

		var crown := Node3D.new()
		crown.position.y = cm.height
		for fi in range(7):
			var frond := MeshInstance3D.new()
			var fm := BoxMesh.new()
			fm.size = Vector3(0.46, 0.07, 2.95)
			fm.material = frond_mat
			frond.mesh = fm
			frond.rotation = Vector3(0.32, float(fi) * (TAU / 7.0), 0.0)
			frond.position = Vector3(sin(frond.rotation.y) * 1.35, -0.22, cos(frond.rotation.y) * 1.35)
			crown.add_child(frond)
		p_root.add_child(crown)
		root.add_child(p_root)
		_palms.append(p_root)

func _build_streetlamps(root: Node3D) -> void:
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.14, 0.15, 0.18)
	pole_mat.metallic = 0.65

	var bulb_mat := StandardMaterial3D.new()
	bulb_mat.emission_enabled = true
	bulb_mat.emission = Color(1.0, 0.80, 0.48)
	bulb_mat.emission_energy_multiplier = 3.8

	for i in range(4):
		var z_p := -6.0 - float(i) * 12.0
		var lamp := Node3D.new()
		lamp.position = Vector3(10.3, 0.0, z_p)
		var pole := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.07
		pm.bottom_radius = 0.10
		pm.height = 5.4
		pm.material = pole_mat
		pole.mesh = pm
		pole.position.y = 2.7
		lamp.add_child(pole)

		var head := MeshInstance3D.new()
		var hm := SphereMesh.new()
		hm.radius = 0.22
		hm.material = bulb_mat
		head.mesh = hm
		head.position = Vector3(-0.9, 5.3, 0.0)
		lamp.add_child(head)
		root.add_child(lamp)

func _build_sunset_clouds(root: Node3D) -> void:
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(1.0, 0.58, 0.60, 0.20)
	cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	for i in range(6):
		var c := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(16.0 + float(i % 3) * 5.0, 0.58, 4.5)
		bm.material = cmat
		c.mesh = bm
		c.position = Vector3(-38.0 + float(i) * 16.0, 19.0 + float(i % 3) * 3.2, -38.0 - float(i % 2) * 12.0)
		root.add_child(c)
		_clouds.append(c)

func _build_distant_traffic(root: Node3D) -> void:
	var head_m := StandardMaterial3D.new()
	head_m.emission_enabled = true
	head_m.emission = Color(1.0, 0.96, 0.86)
	head_m.emission_energy_multiplier = 3.5

	var tail_m := StandardMaterial3D.new()
	tail_m.emission_enabled = true
	tail_m.emission = Color(1.0, 0.16, 0.14)
	tail_m.emission_energy_multiplier = 3.2

	for i in range(6):
		var car := Node3D.new()
		var dir: float = 1.0 if i % 2 == 0 else -1.0
		var x_lane: float = -3.8 if dir > 0.0 else 3.8
		car.position = Vector3(x_lane, 0.55, -14.0 - float(i) * 10.5)
		var l_mat := tail_m if dir < 0.0 else head_m
		for lx in [-0.42, 0.42]:
			var bulb := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.14
			sm.material = l_mat
			bulb.mesh = sm
			bulb.position = Vector3(lx, 0.0, 0.0)
			car.add_child(bulb)
		root.add_child(car)
		_traffic_cars.append({"node": car, "dir": dir, "speed": 7.0 + float(i % 3) * 2.2})

func _build_distant_helicopter(root: Node3D) -> void:
	# Distant helicopter silhouette gliding across the sunset sky (inspired by photo #3!)
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(0.05, 0.04, 0.08)
	_heli_node = Node3D.new()
	_heli_node.position = Vector3(-18.0, 14.5, -42.0)
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.2, 0.72, 0.85)
	bm.material = hm
	body.mesh = bm
	_heli_node.add_child(body)
	var rotor := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(4.2, 0.08, 0.25)
	rm.material = hm
	rotor.mesh = rm
	rotor.position.y = 0.52
	_heli_node.add_child(rotor)
	root.add_child(_heli_node)

func _bind_jason_skeleton(root: Node3D) -> void:
	_jason_skel = _find_skeleton(root)
	if _jason_skel == null:
		return
	var bone_names := [
		"ValveBiped.Bip01_Spine_54",
		"ValveBiped.Bip01_Spine1_53",
		"ValveBiped.Bip01_Spine2_52",
		"ValveBiped.Bip01_Head1_29",
		"ValveBiped.Bip01_L_UpperArm_26",
		"ValveBiped.Bip01_R_UpperArm_49",
	]
	for bn in bone_names:
		var idx := _jason_skel.find_bone(bn)
		if idx >= 0:
			_jason_bones[bn] = idx
			_jason_rest_quats[bn] = _jason_skel.get_bone_pose_rotation(idx)

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var s := _find_skeleton(c)
		if s != null:
			return s
	return null

func _apply_jason_idle_anim(t: float) -> void:
	if _jason_skel == null:
		return
	var breath := sin(t * 1.55)
	var sway := sin(t * 0.68)
	var offsets := {
		"ValveBiped.Bip01_Spine_54": Vector3(0.0, sway * 0.025, breath * 0.024),
		"ValveBiped.Bip01_Spine1_53": Vector3(0.0, 0.0, breath * 0.018),
		"ValveBiped.Bip01_Spine2_52": Vector3(0.0, 0.0, breath * 0.016),
		"ValveBiped.Bip01_Head1_29": Vector3(sway * 0.095, 0.0, -0.02 + breath * 0.015),
		"ValveBiped.Bip01_L_UpperArm_26": Vector3(0.0, 0.06, -0.08 + breath * 0.02),
		"ValveBiped.Bip01_R_UpperArm_49": Vector3(0.0, -0.06, 0.08 - breath * 0.02),
	}
	for bn in offsets.keys():
		if _jason_bones.has(bn):
			var idx: int = int(_jason_bones[bn])
			var base_q: Quaternion = _jason_rest_quats[bn]
			var off: Vector3 = offsets[bn]
			_jason_skel.set_bone_pose_rotation(idx, base_q * Quaternion.from_euler(off))

# ---------------- MINIMAL POSTER-GRADE UI ----------------
func _build_minimal_poster_ui() -> void:
	_ui_root = Control.new()
	_ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui_root)

	var sx := _get_safe_margin_x()

	var bot_scrim := ColorRect.new()
	bot_scrim.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bot_scrim.offset_top = -140
	bot_scrim.color = Color(0.03, 0.02, 0.06, 0.62)
	bot_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(bot_scrim)

	# Top-left original game logo
	_logo_group = Control.new()
	_logo_group.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_logo_group.offset_left = sx
	_logo_group.offset_top = 24
	_logo_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_logo_group)

	var kicker := Label.new()
	kicker.text = "KINGSTAR  •  LOADING"
	kicker.position = Vector2(2, 0)
	kicker.add_theme_font_size_override("font_size", 10)
	kicker.add_theme_color_override("font_color", ACCENT_GOLD)
	_logo_group.add_child(kicker)

	var title := Label.new()
	title.text = "NEW YORK CRIMES"
	title.position = Vector2(0, 14)
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(1.0, 0.98, 0.96))
	title.add_theme_color_override("font_shadow_color", Color(0.06, 0.02, 0.10, 0.88))
	title.add_theme_constant_override("shadow_offset_y", 3)
	_logo_group.add_child(title)

	var underline := ColorRect.new()
	underline.position = Vector2(0, 50)
	underline.size = Vector2(180, 3)
	underline.color = ACCENT_CORAL
	underline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo_group.add_child(underline)

	_shimmer_bar = ColorRect.new()
	_shimmer_bar.position = Vector2(0, 50)
	_shimmer_bar.size = Vector2(44, 3)
	_shimmer_bar.color = Color(1.0, 0.96, 0.86, 0.95)
	_shimmer_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo_group.add_child(_shimmer_bar)

	# Bottom-left minimal glass tip card
	var tip_panel := PanelContainer.new()
	tip_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	tip_panel.offset_left = sx
	tip_panel.offset_top = -94
	tip_panel.offset_right = sx + 430
	tip_panel.offset_bottom = -22
	tip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(0.05, 0.04, 0.09, 0.70)
	tsb.border_width_left = 3
	tsb.border_color = ACCENT_PINK
	tsb.corner_radius_top_right = 12
	tsb.corner_radius_bottom_right = 12
	tsb.content_margin_left = 14
	tsb.content_margin_right = 14
	tsb.content_margin_top = 8
	tsb.content_margin_bottom = 8
	tip_panel.add_theme_stylebox_override("panel", tsb)
	_ui_root.add_child(tip_panel)

	var tvb := VBoxContainer.new()
	tvb.add_theme_constant_override("separation", 2)
	tip_panel.add_child(tvb)

	var th := Label.new()
	th.text = "СОВЕТ"
	th.add_theme_font_size_override("font_size", 9)
	th.add_theme_color_override("font_color", ACCENT_CYAN)
	tvb.add_child(th)

	_tip_lbl = Label.new()
	_tip_lbl.text = TIPS[0]
	_tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_lbl.add_theme_font_size_override("font_size", 12)
	_tip_lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98))
	tvb.add_child(_tip_lbl)

	# Bottom-right thin glowing progress bar + real %
	var load_box := VBoxContainer.new()
	load_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	load_box.offset_left = -(sx + _bar_track_w)
	load_box.offset_top = -82
	load_box.offset_right = -sx
	load_box.offset_bottom = -22
	load_box.add_theme_constant_override("separation", 6)
	load_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(load_box)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	load_box.add_child(top_row)

	_status_lbl = Label.new()
	_status_lbl.text = STATUS_STAGES[0]
	_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_lbl.add_theme_font_size_override("font_size", 11)
	_status_lbl.add_theme_color_override("font_color", Color(0.90, 0.92, 0.97))
	top_row.add_child(_status_lbl)

	_pct_lbl = Label.new()
	_pct_lbl.text = "0%"
	_pct_lbl.add_theme_font_size_override("font_size", 13)
	_pct_lbl.add_theme_color_override("font_color", Color.WHITE)
	top_row.add_child(_pct_lbl)

	_spinner = Control.new()
	_spinner.custom_minimum_size = Vector2(18, 18)
	_spinner.draw.connect(func() -> void:
		var c := Vector2(9, 9)
		_spinner.draw_arc(c, 7, 0.0, TAU, 24, Color(1, 1, 1, 0.22), 2.0)
		_spinner.draw_arc(c, 7, _spin_ang, _spin_ang + PI * 1.25, 20, ACCENT_CORAL, 2.2)
	)
	top_row.add_child(_spinner)

	var track := Panel.new()
	track.custom_minimum_size = Vector2(_bar_track_w, 5)
	var tr_sb := StyleBoxFlat.new()
	tr_sb.bg_color = Color(1, 1, 1, 0.16)
	tr_sb.corner_radius_top_left = 3
	tr_sb.corner_radius_top_right = 3
	tr_sb.corner_radius_bottom_left = 3
	tr_sb.corner_radius_bottom_right = 3
	track.add_theme_stylebox_override("panel", tr_sb)
	load_box.add_child(track)

	_bar_fill = Panel.new()
	_bar_fill.position = Vector2(0, 0)
	_bar_fill.size = Vector2(0, 5)
	var fl_sb := StyleBoxFlat.new()
	fl_sb.bg_color = ACCENT_CORAL
	fl_sb.corner_radius_top_left = 3
	fl_sb.corner_radius_top_right = 3
	fl_sb.corner_radius_bottom_left = 3
	fl_sb.corner_radius_bottom_right = 3
	_bar_fill.add_theme_stylebox_override("panel", fl_sb)
	track.add_child(_bar_fill)

# ---------------- LIVE ANIMATION, 5-STAGE CAMERA & REAL LOADING ----------------
func _process(delta: float) -> void:
	_elapsed += delta
	_tip_timer += delta
	_spin_ang += delta * 6.0
	if _spinner != null:
		_spinner.queue_redraw()

	if _shimmer_bar != null:
		var u := fposmod(_elapsed * 0.65, 1.4)
		_shimmer_bar.position.x = clampf(u * 150.0 - 20.0, 0.0, 136.0)

	# Swaying palms
	for i in range(_palms.size()):
		var p := _palms[i]
		p.rotation.x = sin(_elapsed * 0.90 + float(i)) * 0.035 + (0.04 if i % 2 == 0 else -0.04)

	# Drifting sunset clouds
	for c in _clouds:
		c.position.x += delta * 0.85
		if c.position.x > 48.0:
			c.position.x = -48.0

	# Ocean sunset shimmer
	if _ocean_mat != null:
		_ocean_mat.emission_energy_multiplier = 0.28 + sin(_elapsed * 0.8) * 0.08

	# Moving distant traffic along the boulevard
	for item in _traffic_cars:
		var n: Node3D = item["node"]
		var d: float = float(item["dir"])
		var s: float = float(item["speed"])
		n.position.z += d * s * delta
		if d > 0.0 and n.position.z > 10.0:
			n.position.z = -70.0
		elif d < 0.0 and n.position.z < -70.0:
			n.position.z = 10.0

	# Distant helicopter crossing the sunset sky
	if _heli_node != null:
		_heli_node.position.x += delta * 1.45
		_heli_node.position.y = 14.5 + sin(_elapsed * 1.2) * 0.35
		if _heli_node.position.x > 26.0:
			_heli_node.position.x = -24.0

	if _sun_light != null:
		_sun_light.light_energy = 2.85 + sin(_elapsed * 0.55) * 0.14

	_apply_jason_idle_anim(_elapsed)

	# 5-STAGE CINEMATIC CAMERA:
	# 1. Wide establishing view -> 2. Closer to Raptor -> 3. Pan to Jason -> 4. Joint hero -> 5. Poster stop
	if _cam != null:
		var t := clampf(_elapsed / 12.0, 0.0, 1.0)
		var p1 := Vector3(0.6, 2.35, 8.8)
		var p2 := Vector3(3.4, 1.28, 4.1)
		var p3 := Vector3(-3.35, 1.48, 3.6)
		var p4 := Vector3(-0.75, 1.75, 5.8)
		var p5 := Vector3(-0.35 + sin(_elapsed * 0.18) * 0.25, 1.80, 6.2 - _cam_push_finale * 1.2)

		var l1 := Vector3(-0.2, 1.35, -2.0)
		var l2 := Vector3(0.55, 1.12, 0.1)
		var l3 := Vector3(-1.25, 1.48, 0.42)
		var l4 := Vector3(-0.35, 1.28, 0.0)
		var l5 := Vector3(-0.25, 1.28, -0.4)

		if t < 0.24:
			var k := smoothstep(0.0, 0.24, t)
			_cam.position = p1.lerp(p2, k)
			_cam.look_at(l1.lerp(l2, k), Vector3.UP)
		elif t < 0.50:
			var k := smoothstep(0.24, 0.50, t)
			_cam.position = p2.lerp(p3, k)
			_cam.look_at(l2.lerp(l3, k), Vector3.UP)
		elif t < 0.78:
			var k := smoothstep(0.50, 0.78, t)
			_cam.position = p3.lerp(p4, k)
			_cam.look_at(l3.lerp(l4, k), Vector3.UP)
		else:
			var k := smoothstep(0.78, 1.0, t)
			_cam.position = p4.lerp(p5, k)
			_cam.look_at(l4.lerp(l5, k), Vector3.UP)

	if _tip_timer >= 4.2 and not _finishing:
		_tip_timer = 0.0
		_rotate_tip()

	if _finishing:
		return

	# REAL asynchronous progress tracking
	if _load_started:
		var status := ResourceLoader.load_threaded_get_status(_target_path, _load_progress)
		if _load_progress.size() > 0:
			_real_pct = clampf(float(_load_progress[0]) * 100.0, 0.0, 100.0)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			_real_pct = 100.0
			_display_pct = move_toward(_display_pct, 100.0, delta * 95.0)
			_update_progress_ui(_display_pct)
			if _elapsed >= LOAD_MIN_DURATION and _display_pct >= 99.5:
				var packed := ResourceLoader.load_threaded_get(_target_path) as PackedScene
				_finish_with_scene(packed)
			return
		elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_finish_with_scene(null)
			return
		else:
			_display_pct = move_toward(_display_pct, minf(98.0, _real_pct), delta * 42.0)
			_update_progress_ui(_display_pct)
	else:
		_display_pct = minf(99.0, (_elapsed / LOAD_MIN_DURATION) * 100.0)
		_update_progress_ui(_display_pct)
		if _elapsed >= LOAD_MIN_DURATION:
			_finish_with_scene(null)

func _update_progress_ui(pct: float) -> void:
	var p := clampf(pct, 0.0, 100.0)
	if _pct_lbl != null:
		_pct_lbl.text = "%d%%" % int(round(p))
	if _bar_fill != null:
		_bar_fill.size.x = _bar_track_w * (p / 100.0)
	if _status_lbl != null:
		var st_idx := clampi(int((p / 100.0) * float(STATUS_STAGES.size() - 1)), 0, STATUS_STAGES.size() - 1)
		_status_lbl.text = STATUS_STAGES[st_idx]

func _rotate_tip() -> void:
	if _tip_lbl == null:
		return
	_tip_idx = (_tip_idx + 1) % TIPS.size()
	var tw := create_tween()
	tw.tween_property(_tip_lbl, "modulate:a", 0.0, 0.25)
	tw.tween_callback(func() -> void:
		if _tip_lbl != null:
			_tip_lbl.text = TIPS[_tip_idx]
	)
	tw.tween_property(_tip_lbl, "modulate:a", 1.0, 0.28)

func _finish_with_scene(packed: PackedScene) -> void:
	if _finishing:
		return
	_finishing = true
	_update_progress_ui(100.0)
	if _status_lbl != null:
		_status_lbl.text = "Готово"

	if ambient != null:
		create_tween().tween_property(ambient, "volume_db", -48.0, 0.65)
	if _city_player != null:
		create_tween().tween_property(_city_player, "volume_db", -48.0, 0.65)
	if _ui_root != null:
		create_tween().tween_property(_ui_root, "modulate:a", 0.0, 0.45)

	create_tween().tween_property(self, "_cam_push_finale", 1.0, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)

	await get_tree().process_frame
	await get_tree().process_frame

	if fade_rect != null:
		var tw := create_tween()
		tw.tween_property(fade_rect, "color:a", 1.0, 0.48).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		await tw.finished

	GameSettings.set_stage("LoadingScreen -> " + _target_path)
	if packed != null:
		get_tree().change_scene_to_packed(packed)
	else:
		get_tree().change_scene_to_file(_target_path)
