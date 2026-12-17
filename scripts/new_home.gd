extends Node3D

@onready var jason: JasonController = $Jason
@onready var hud: CanvasLayer = get_node_or_null("HUD")
@onready var sun: DirectionalLight3D = get_node_or_null("WinterSun")
@onready var world_env: WorldEnvironment = get_node_or_null("WorldEnvironment")

var director: CutsceneDirector = null
var _ui_layer: CanvasLayer = null
var _t := 0.0
var _interior_lights: Array[OmniLight3D] = []
var _sky_mat: ProceduralSkyMaterial = null

# ZIL Fridge
var _fridge_root: Node3D = null
var _fridge_anim: AnimationPlayer = null
var _fridge_anim_name := ""
var _fridge_shelf_holder: Node3D = null
var _fridge_open := false
var _btn_fridge: Button = null
var _fridge_panel: PanelContainer = null
var _fridge_vbox: VBoxContainer = null

# Home Theater TV (real video + 3D spatial speaker audio)
var _tv_root: Node3D = null
var _tv_screen: MeshInstance3D = null
var _tv_mat: StandardMaterial3D = null
var _tv_video: VideoStreamPlayer = null
var _tv_audio_3d: AudioStreamPlayer3D = null
var _tv_light: OmniLight3D = null
var _tv_on := true
var _btn_tv: Button = null
var _has_real_video := false

# Sleep / Nutrition UI
var _btn_sleep_home: Button = null
var _btn_shop: Button = null
var _btn_city: Button = null
var _hunger_bar: ProgressBar = null
var _thirst_bar: ProgressBar = null
var _buff_lbl: Label = null

const FRIDGE_POS := Vector3(-3.2, 0.0, -2.4)
const TV_POS := Vector3(0.0, 0.0, -3.95)
const BED_POS := Vector3(3.1, 0.0, -2.6)
const EXIT_POS := Vector3(0.0, 0.0, 4.4)
const TV_VIDEO_PATH := "res://assets/video/tv_channel.ogv"

func _ready() -> void:
	GameSettings.set_stage("NewHome:_ready_start")
	_setup_winter_sky()
	_build_house_and_collisions()
	_setup_zil_fridge()
	_setup_home_theater_tv()
	_setup_cutscenes()
	_build_home_ui()
	_apply_day_night_lighting(true)
	if jason:
		jason.global_position = Vector3(0.0, 0.16, 2.5)
		jason.set_door_portal(EXIT_POS, "В ГОРОД", "res://scenes/CityWorld.tscn")
		jason.door_requested.connect(_on_door_cutscene)
	if hud and hud.has_method("show_area_banner"):
		hud.show_area_banner("НОВЫЙ ДОМ • NYC", "ЗИМНИЙ ДЕНЬ • ХОЛОДИЛЬНИК • ТВ")
	GameSettings.set_stage("NewHome:_ready_done")

func _setup_winter_sky() -> void:
	if world_env and world_env.environment:
		_sky_mat = ProceduralSkyMaterial.new()
		world_env.environment.background_mode = Environment.BG_SKY
		var sk := Sky.new()
		sk.sky_material = _sky_mat
		world_env.environment.sky = sk
		world_env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY

func _build_house_and_collisions() -> void:
	# 1. Load optimized new_home.glb (162k tris, 15.12 MB)
	var sc: PackedScene = load("res://assets/models/new_home.glb")
	if sc:
		var inst := sc.instantiate()
		inst.name = "NewHomeMesh"
		add_child(inst)
		_add_trimesh(inst)

	# 2. Solid safety floor slab so Jason can NEVER fall through
	_add_col_box(Vector3(0.0, -0.25, 0.0), Vector3(13.0, 0.5, 14.0))

	# 3. Solid outer perimeter walls matching house bbox (10.47 x 2.53 x 11.58m)
	_add_col_box(Vector3(-5.25, 1.4,  0.0), Vector3(0.4, 3.0, 12.2))
	_add_col_box(Vector3( 5.25, 1.4,  0.0), Vector3(0.4, 3.0, 12.2))
	_add_col_box(Vector3( 0.0,  1.4, -5.75), Vector3(11.0, 3.0, 0.4))
	_add_col_box(Vector3( 0.0,  1.4,  5.75), Vector3(11.0, 3.0, 0.4))

	# 4. Warm ceiling lights (brighter at night when Jason sleeps!)
	for lp in [Vector3(-2.6, 2.35, -1.5), Vector3(2.6, 2.35, -1.5), Vector3(0.0, 2.35, 2.2)]:
		var l := OmniLight3D.new()
		l.position = lp
		l.light_color = Color(1.0, 0.94, 0.84)
		l.light_energy = 1.6
		l.omni_range = 10.5
		l.shadow_enabled = false
		add_child(l)
		_interior_lights.append(l)

	# Exit door glowing marker
	var ring := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.62; cyl.bottom_radius = 0.62; cyl.height = 0.04
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.294, 0.639, 0.890, 0.85)
	rm.emission_enabled = true
	rm.emission = Color(0.294, 0.639, 0.890)
	rm.emission_energy_multiplier = 2.0
	cyl.material = rm
	ring.mesh = cyl
	ring.position = EXIT_POS + Vector3(0, 0.03, 0)
	add_child(ring)

	# Cozy bed/sleep glow ring marker
	var bring := MeshInstance3D.new()
	var bcyl := CylinderMesh.new()
	bcyl.top_radius = 0.55; bcyl.bottom_radius = 0.55; bcyl.height = 0.04
	var brm := StandardMaterial3D.new()
	brm.albedo_color = Color(0.65, 0.45, 0.95, 0.80)
	brm.emission_enabled = true
	brm.emission = Color(0.65, 0.45, 0.95)
	brm.emission_energy_multiplier = 1.8
	bcyl.material = brm
	bring.mesh = bcyl
	bring.position = BED_POS + Vector3(0, 0.03, 0)
	add_child(bring)

func _add_col_box(pos: Vector3, sz: Vector3) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.position = pos
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = sz
	cs.shape = bs
	sb.add_child(cs)
	add_child(sb)

func _add_trimesh(root: Node) -> void:
	for c in root.get_children():
		if c is MeshInstance3D and c.mesh != null:
			c.create_trimesh_collision()
		_add_trimesh(c)

func _setup_zil_fridge() -> void:
	_fridge_root = Node3D.new()
	_fridge_root.name = "FridgeZIL"
	_fridge_root.position = FRIDGE_POS
	_fridge_root.rotation_degrees.y = 45.0
	add_child(_fridge_root)

	var sc: PackedScene = load("res://assets/models/fridge_zil.glb")
	if sc:
		var inst := sc.instantiate()
		inst.scale = Vector3.ONE * 0.0135
		_fridge_root.add_child(inst)
		_fridge_anim = inst.find_child("AnimationPlayer", true, false)
		if _fridge_anim:
			var lst := _fridge_anim.get_animation_list()
			if lst.size() > 0:
				_fridge_anim_name = lst[0]
				_fridge_anim.play(_fridge_anim_name)
				_fridge_anim.seek(0.0, true)
				_fridge_anim.pause()

	_add_col_box(FRIDGE_POS + Vector3(0.0, 0.90, 0.0), Vector3(0.80, 1.80, 0.80))

	_fridge_shelf_holder = Node3D.new()
	_fridge_shelf_holder.position = Vector3(0.0, 0.85, 0.14)
	_fridge_root.add_child(_fridge_shelf_holder)
	_refresh_fridge_shelves()
	GameSettings.fridge_changed.connect(_refresh_fridge_shelves)
	GameSettings.fridge_changed.connect(_rebuild_fridge_panel_items)

func _setup_home_theater_tv() -> void:
	_tv_root = Node3D.new()
	_tv_root.name = "HomeTheaterTV"
	_tv_root.position = TV_POS
	_tv_root.rotation_degrees.y = -90.0
	add_child(_tv_root)

	var sc: PackedScene = load("res://assets/models/home_theater_tv.glb")
	if sc:
		var inst := sc.instantiate()
		inst.scale = Vector3.ONE * 1.15
		_tv_root.add_child(inst)

	# Solid collider for TV unit
	_add_col_box(TV_POS + Vector3(0.0, 0.65, 0.0), Vector3(2.4, 1.3, 0.35))

	# Video screen quad positioned cleanly on the TV front face
	_tv_screen = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(2.15, 1.12)
	_tv_mat = StandardMaterial3D.new()
	_tv_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tv_mat.albedo_color = Color(0.14, 0.22, 0.38)
	_tv_mat.emission_enabled = true
	_tv_mat.emission = Color(0.20, 0.38, 0.72)
	_tv_mat.emission_energy_multiplier = 1.4
	qm.material = _tv_mat
	_tv_screen.mesh = qm
	# In tv_root local space (rotated -90 Y so +X faces +Z room)
	_tv_screen.position = Vector3(0.055, 0.66, 0.0)
	_tv_screen.rotation_degrees.y = 90.0
	_tv_root.add_child(_tv_screen)

	# Soft TV screen bounce light into the room
	_tv_light = OmniLight3D.new()
	_tv_light.position = Vector3(0.55, 0.72, 0.0)
	_tv_light.light_color = Color(0.48, 0.70, 1.0)
	_tv_light.light_energy = 1.35
	_tv_light.omni_range = 6.5
	_tv_light.shadow_enabled = false
	_tv_root.add_child(_tv_light)

	# Real spatialized 3D speaker audio attached right to the TV!
	_tv_audio_3d = AudioStreamPlayer3D.new()
	_tv_audio_3d.position = Vector3(0.12, 0.55, 0.0)
	_tv_audio_3d.unit_size = 3.2
	_tv_audio_3d.max_distance = 14.0
	_tv_audio_3d.volume_db = -2.0
	_tv_root.add_child(_tv_audio_3d)

	# Real VideoStreamPlayer (plays res://assets/video/tv_channel.ogv if user uploads it!)
	if ResourceLoader.exists(TV_VIDEO_PATH):
		var vs: VideoStream = load(TV_VIDEO_PATH)
		if vs:
			_has_real_video = true
			_tv_video = VideoStreamPlayer.new()
			_tv_video.stream = vs
			_tv_video.loop = true
			_tv_video.autoplay = true
			_tv_video.expand = true
			_tv_video.size = Vector2(2, 2)
			_tv_video.modulate = Color(1, 1, 1, 0.0)
			_tv_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_tv_video.volume_db = -2.0
			add_child(_tv_video)
			var vtex: Texture2D = _tv_video.get_video_texture()
			if vtex:
				_tv_mat.albedo_texture = vtex
				_tv_mat.albedo_color = Color.WHITE
				_tv_mat.emission_enabled = false
	else:
		# Fallback subtle ambient speaker sound until video file is supplied
		var amb: AudioStream = load("res://assets/audio/night_city_ambient.wav")
		if amb:
			_tv_audio_3d.stream = amb
			_tv_audio_3d.volume_db = -14.0
			_tv_audio_3d.autoplay = true
			_tv_audio_3d.finished.connect(func():
				if is_inside_tree() and _tv_on:
					_tv_audio_3d.play()
			)

func _setup_cutscenes() -> void:
	director = CutsceneDirector.new()
	add_child(director)
	if hud and hud.has_signal("sleep_requested"):
		hud.sleep_requested.connect(_on_sleep_cutscene)

func _build_home_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 12
	add_child(_ui_layer)

	_btn_city = Button.new()
	_btn_city.text = "В ГОРОД"
	_btn_city.focus_mode = Control.FOCUS_NONE
	_btn_city.position = Vector2(16, 16)
	_btn_city.size = Vector2(110, 36)
	_style_btn(_btn_city, Color(0.294, 0.639, 0.890))
	_btn_city.pressed.connect(func(): _on_door_cutscene("res://scenes/CityWorld.tscn"))
	_ui_layer.add_child(_btn_city)

	_btn_shop = Button.new()
	_btn_shop.text = "МАГАЗИН"
	_btn_shop.focus_mode = Control.FOCUS_NONE
	_btn_shop.position = Vector2(134, 16)
	_btn_shop.size = Vector2(110, 36)
	_style_btn(_btn_shop, Color(0.28, 0.92, 0.45))
	_btn_shop.pressed.connect(func(): _on_door_cutscene("res://scenes/GroceryShop.tscn"))
	_ui_layer.add_child(_btn_shop)

	# Hunger / Thirst / Speed bars
	var sb_box := VBoxContainer.new()
	sb_box.position = Vector2(16, 62)
	sb_box.size = Vector2(136, 44)
	sb_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hunger_bar = ProgressBar.new()
	_hunger_bar.min_value = 0; _hunger_bar.max_value = 100
	_hunger_bar.show_percentage = false
	_hunger_bar.custom_minimum_size = Vector2(136, 10)
	var hbf := StyleBoxFlat.new(); hbf.bg_color = Color(0.95, 0.62, 0.18)
	_hunger_bar.add_theme_stylebox_override("fill", hbf)
	sb_box.add_child(_hunger_bar)
	_thirst_bar = ProgressBar.new()
	_thirst_bar.min_value = 0; _thirst_bar.max_value = 100
	_thirst_bar.show_percentage = false
	_thirst_bar.custom_minimum_size = Vector2(136, 10)
	var tbf := StyleBoxFlat.new(); tbf.bg_color = Color(0.22, 0.72, 1.0)
	_thirst_bar.add_theme_stylebox_override("fill", tbf)
	sb_box.add_child(_thirst_bar)
	_buff_lbl = Label.new()
	_buff_lbl.add_theme_font_size_override("font_size", 11)
	_buff_lbl.add_theme_color_override("font_color", Color(0.35, 1.0, 0.55))
	sb_box.add_child(_buff_lbl)
	_ui_layer.add_child(sb_box)

	# Context buttons
	_btn_fridge = _make_ctx_btn("ХОЛОДИЛЬНИК", Color(0.28, 0.78, 1.0), -110, -124, 220, 44)
	_btn_fridge.pressed.connect(_toggle_fridge)
	_ui_layer.add_child(_btn_fridge)

	_btn_tv = _make_ctx_btn("ТВ: ВКЛ/ВЫКЛ", Color(0.85, 0.55, 1.0), -110, -176, 220, 42)
	_btn_tv.pressed.connect(_toggle_tv)
	_ui_layer.add_child(_btn_tv)

	_btn_sleep_home = _make_ctx_btn("СПАТЬ (+8 ЧАСОВ)", Color(0.65, 0.45, 0.95), -110, -124, 220, 44)
	_btn_sleep_home.pressed.connect(_on_sleep_cutscene)
	_ui_layer.add_child(_btn_sleep_home)

	# Fridge panel
	_fridge_panel = PanelContainer.new()
	_fridge_panel.visible = false
	_fridge_panel.set_anchors_preset(Control.PRESET_CENTER)
	_fridge_panel.offset_left = -170; _fridge_panel.offset_top = -140
	_fridge_panel.offset_right = 170; _fridge_panel.offset_bottom = 140
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.05, 0.07, 0.11, 0.92)
	psb.border_color = Color(0.28, 0.78, 1.0)
	psb.border_width_left = 2; psb.border_width_right = 2
	psb.border_width_top = 2; psb.border_width_bottom = 2
	psb.corner_radius_top_left = 10; psb.corner_radius_top_right = 10
	psb.corner_radius_bottom_left = 10; psb.corner_radius_bottom_right = 10
	_fridge_panel.add_theme_stylebox_override("panel", psb)
	_fridge_vbox = VBoxContainer.new()
	_fridge_vbox.add_theme_constant_override("separation", 6)
	_fridge_panel.add_child(_fridge_vbox)
	_ui_layer.add_child(_fridge_panel)
	_rebuild_fridge_panel_items()

func _make_ctx_btn(txt: String, col: Color, ox: float, oy: float, w: float, h: float) -> Button:
	var b := Button.new()
	b.text = txt
	b.visible = false
	b.focus_mode = Control.FOCUS_NONE
	b.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	b.offset_left = ox; b.offset_top = oy
	b.offset_right = ox + w; b.offset_bottom = oy + h
	_style_btn(b, col)
	return b

func _style_btn(b: Button, border: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.12, 0.88)
	sb.border_color = border
	sb.border_width_left = 2; sb.border_width_right = 2
	sb.border_width_top = 2; sb.border_width_bottom = 2
	sb.corner_radius_top_left = 8; sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_left = 8; sb.corner_radius_bottom_right = 8
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))

func _toggle_tv() -> void:
	_tv_on = not _tv_on
	if _tv_video:
		if _tv_on: _tv_video.play()
		else: _tv_video.stop()
	if _tv_audio_3d:
		if _tv_on and not _has_real_video: _tv_audio_3d.play()
		else: _tv_audio_3d.stop()
	if _tv_mat:
		if _has_real_video and _tv_video:
			_tv_mat.emission_enabled = false
			_tv_mat.albedo_texture = _tv_video.get_video_texture() if _tv_on else null
			_tv_mat.albedo_color = Color.WHITE if _tv_on else Color(0.02, 0.02, 0.03)
		else:
			_tv_mat.emission_enabled = _tv_on
			_tv_mat.albedo_color = Color(0.14, 0.22, 0.38) if _tv_on else Color(0.02, 0.02, 0.03)
	if _tv_light:
		_tv_light.light_energy = 1.35 if _tv_on else 0.0
	if hud and hud.has_method("show_area_banner"):
		hud.show_area_banner("ТЕЛЕВИЗОР", "ВКЛЮЧЁН" if _tv_on else "ВЫКЛЮЧЕН")

func _refresh_fridge_shelves() -> void:
	if _fridge_shelf_holder == null:
		return
	for c in _fridge_shelf_holder.get_children():
		c.queue_free()
	var slot := 0
	for item_id in GameSettings.ITEM_ORDER:
		var cnt: int = int(GameSettings.fridge_items.get(item_id, 0))
		if cnt <= 0:
			continue
		var it: Dictionary = GameSettings.ITEMS[item_id]
		var sc: PackedScene = load(String(it["model"]))
		if sc:
			var m := sc.instantiate()
			m.scale = Vector3.ONE * float(it["scale"]) * 0.95
			m.position = Vector3(-0.18 + float(slot % 3) * 0.18, float(slot / 3) * 0.34, 0.0)
			_fridge_shelf_holder.add_child(m)
		slot += 1

func _toggle_fridge() -> void:
	_fridge_open = not _fridge_open
	if _fridge_open:
		if jason and jason.has_method("play_open_anim"):
			jason.play_open_anim()
		if _fridge_anim and _fridge_anim_name != "":
			_fridge_anim.play(_fridge_anim_name, -1.0, 1.4, false)
		_rebuild_fridge_panel_items()
		if _fridge_panel: _fridge_panel.visible = true
	else:
		if _fridge_anim and _fridge_anim_name != "":
			_fridge_anim.play_backwards(_fridge_anim_name)
		if _fridge_panel: _fridge_panel.visible = false

func _rebuild_fridge_panel_items() -> void:
	if _fridge_vbox == null:
		return
	for c in _fridge_vbox.get_children():
		c.queue_free()
	var title := Label.new()
	title.text = "ХОЛОДИЛЬНИК ЗИЛ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 15)
	_fridge_vbox.add_child(title)
	var has_any := false
	for item_id in GameSettings.ITEM_ORDER:
		var cnt: int = int(GameSettings.fridge_items.get(item_id, 0))
		if cnt <= 0: continue
		has_any = true
		var it: Dictionary = GameSettings.ITEMS[item_id]
		var b := Button.new()
		b.text = "%s (%d) • %s" % [String(it["name"]), cnt, String(it["desc"])]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(316, 36)
		_style_btn(b, Color(0.28, 0.92, 0.45))
		var iid: String = item_id
		b.pressed.connect(func():
			var res: Dictionary = GameSettings.consume_from_fridge(0, iid)
			if not res.is_empty() and jason:
				if float(res["hp"]) > 0.0:
					jason.hp = minf(jason.max_hp, jason.hp + float(res["hp"]))
				if float(res["stamina"]) > 0.0:
					jason.stamina = minf(1.0, jason.stamina + float(res["stamina"]))
				if hud and hud.has_method("show_area_banner"):
					hud.show_area_banner("ДЖЕЙСОН • " + String(res["name"]), String(res["desc"]))
		)
		_fridge_vbox.add_child(b)
	if not has_any:
		var empty_l := Label.new()
		empty_l.text = "Пусто — сходите в МАГАЗИН!"
		empty_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_fridge_vbox.add_child(empty_l)
	var cb := Button.new()
	cb.text = "ЗАКРЫТЬ"
	cb.focus_mode = Control.FOCUS_NONE
	cb.custom_minimum_size = Vector2(316, 32)
	_style_btn(cb, Color(0.85, 0.25, 0.25))
	cb.pressed.connect(func():
		if _fridge_open: _toggle_fridge()
	)
	_fridge_vbox.add_child(cb)

func _apply_day_night_lighting(force_day: bool = false) -> void:
	var hr: float = GameSettings.game_minutes / 60.0
	var is_day: bool = true if force_day else (hr >= 6.5 and hr < 19.0)
	if is_day:
		if _sky_mat:
			_sky_mat.sky_top_color = Color(0.46, 0.68, 0.94)
			_sky_mat.sky_horizon_color = Color(0.84, 0.91, 0.98)
			_sky_mat.ground_horizon_color = Color(0.82, 0.88, 0.95)
		if sun:
			sun.light_color = Color(0.95, 0.97, 1.0)
			sun.light_energy = 1.65
		if world_env and world_env.environment:
			world_env.environment.ambient_light_energy = 1.15
		for l in _interior_lights:
			l.light_energy = 1.25
	else:
		if _sky_mat:
			_sky_mat.sky_top_color = Color(0.03, 0.05, 0.14)
			_sky_mat.sky_horizon_color = Color(0.10, 0.16, 0.28)
			_sky_mat.ground_horizon_color = Color(0.08, 0.11, 0.18)
		if sun:
			sun.light_color = Color(0.55, 0.68, 0.95)
			sun.light_energy = 0.35
		if world_env and world_env.environment:
			world_env.environment.ambient_light_energy = 0.55
		for l in _interior_lights:
			l.light_energy = 2.6

func _on_sleep_cutscene() -> void:
	if director == null or director.is_playing or jason == null:
		return
	jason.cutscene_lock = true
	jason.stop_attack()
	jason.start_sleep_sequence()
	director.begin_cinema(hud, self, true)
	var tw := create_tween()
	tw.tween_property(director.fade_rect, "color:a", 1.0, 0.55)
	await tw.finished

	GameSettings.advance_time(480.0)
	jason.hp = jason.max_hp
	jason.stamina = 1.0
	_apply_day_night_lighting(false)
	var hr: float = GameSettings.game_minutes / 60.0
	var is_day: bool = hr >= 6.5 and hr < 19.0
	director.caption_lbl.text = "+8 ЧАСОВ  •  " + ("ЗИМНИЙ ДЕНЬ" if is_day else "ЗИМНЯЯ НОЧЬ")
	var tw_c := create_tween()
	tw_c.tween_property(director.caption_lbl, "modulate:a", 1.0, 0.35)
	await get_tree().create_timer(1.1).timeout

	jason.is_lying = false
	jason.is_sitting = false
	var tw_out := create_tween().set_parallel(true)
	tw_out.tween_property(director.caption_lbl, "modulate:a", 0.0, 0.30)
	tw_out.tween_property(director.fade_rect, "color:a", 0.0, 0.60)
	await tw_out.finished
	director.end_cinema(hud, jason.camera)
	jason.cutscene_lock = false

func _on_door_cutscene(target_scene: String) -> void:
	if director == null or director.is_playing or jason == null:
		return
	jason.cutscene_lock = true
	jason.stop_attack()
	director.begin_cinema(hud, self, true)
	if jason.has_method("play_open_anim"):
		jason.play_open_anim()
	var tw := create_tween()
	tw.tween_property(director.fade_rect, "color:a", 1.0, 0.55)
	await tw.finished
	GameSettings.next_scene_path = target_scene
	get_tree().change_scene_to_file("res://scenes/LoadingScreen.tscn")

func _process(delta: float) -> void:
	_t += delta
	if _tv_on and _tv_light:
		_tv_light.light_energy = 1.25 + sin(_t * 4.2) * 0.25
	if _tv_on and _tv_mat and not _has_real_video:
		var pulse := 0.5 + 0.5 * sin(_t * 2.2)
		_tv_mat.emission = Color(0.18 + pulse * 0.20, 0.35 + pulse * 0.18, 0.72)

	if jason:
		var d_f := jason.global_position.distance_to(FRIDGE_POS)
		var d_tv := jason.global_position.distance_to(TV_POS)
		var d_bed := jason.global_position.distance_to(BED_POS)
		if _tv_on and _tv_video and _has_real_video:
			var vtex_live: Texture2D = _tv_video.get_video_texture()
			if vtex_live and _tv_mat and _tv_mat.albedo_texture != vtex_live:
				_tv_mat.albedo_texture = vtex_live
			var t_att: float = clampf((d_tv - 1.5) / 10.5, 0.0, 1.0)
			_tv_video.volume_db = lerpf(0.0, -28.0, t_att)
		if _btn_fridge:
			_btn_fridge.visible = (d_f < 2.15) or _fridge_open
			_btn_fridge.text = "ЗАКРЫТЬ ХОЛОД." if _fridge_open else "ХОЛОДИЛЬНИК"
		if _btn_tv:
			_btn_tv.visible = (d_tv < 2.75) and not _fridge_open
			_btn_tv.text = "ТВ: ВЫКЛ" if _tv_on else "ТВ: ВКЛ"
		if _btn_sleep_home:
			_btn_sleep_home.visible = (d_bed < 2.0) and not _fridge_open and (d_f >= 2.15)

	if _hunger_bar and _thirst_bar:
		var st: Dictionary = GameSettings.char_stats[0]
		_hunger_bar.value = float(st["hunger"])
		_thirst_bar.value = float(st["thirst"])
		if _buff_lbl:
			var bt: float = float(st["boost_timer"])
			var tt: float = float(st["tipsy_timer"])
			if bt > 0.1:
				_buff_lbl.text = "СКОРОСТЬ x1.38 • %dс" % int(ceil(bt))
			elif tt > 0.1:
				_buff_lbl.text = "ХМЕЛЬ • %dс" % int(ceil(tt))
			else:
				_buff_lbl.text = ""
