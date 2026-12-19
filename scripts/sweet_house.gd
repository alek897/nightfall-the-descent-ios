extends Node3D

@onready var jason: CharacterBody3D = $Jason
@onready var hud: CanvasLayer = $HUD

const HOUSE_SCALE := 0.02203
const RAW_CENTER := Vector3(3123.95, 2841.1, 222.75)

# Key interior anchors (in normalized meters, floor Y = 0.0)
const DOOR_SPAWN := Vector3(0.15, 0.35, 3.25)
const BED_SLEEP_POS := Vector3(3.85, 0.0, 0.45)
const TV_POS := Vector3(-3.35, 1.46, -2.95)

var _ui_layer: CanvasLayer = null
var _btn_sleep: Button = null
var _btn_sit: Button = null
var _sleep_fade: ColorRect = null
var _tv_player: VideoStreamPlayer = null
var _sleeping: bool = false

# All places where Jason can sit (name, pos, facing_yaw_rad)
const SEAT_SPOTS := [
	{"name": "Диван (гостиная)", "pos": Vector3(-3.35, 0.0, -0.75), "yaw": PI},
	{"name": "Кресло (гостиная)", "pos": Vector3(-1.95, 0.0, -2.45), "yaw": -PI * 0.5},
	{"name": "Кровать (спальня)", "pos": Vector3(3.85, 0.0, 1.35), "yaw": 0.0},
	{"name": "Стул (кухня)", "pos": Vector3(-3.65, 0.0, 3.65), "yaw": PI * 0.5},
]

func _ready() -> void:
	GameSettings.apply_all()
	_build_environment()
	_load_sweet_house_with_collisions()
	_add_room_lighting()
	_add_working_tv()
	_add_music_speaker()
	_setup_jason()
	_build_ui()

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.07, 0.10)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.88, 0.84, 0.78)
	env.ambient_light_energy = 0.68
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.06
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.10
	we.environment = env
	add_child(we)

func _add_trimesh_collisions(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			mi.create_trimesh_collision()
			for ch in mi.get_children():
				if ch is StaticBody3D:
					var sb := ch as StaticBody3D
					sb.collision_layer = 1
					sb.collision_mask = 1
	for ch in node.get_children():
		_add_trimesh_collisions(ch)

func _load_sweet_house_with_collisions() -> void:
	var model_path := "res://assets/models/sweet_house.glb"
	if ResourceLoader.exists(model_path):
		var sc := load(model_path) as PackedScene
		if sc != null:
			var inst := sc.instantiate()
			inst.name = "SweetHouseModel"
			# Scale from raw GTA SA coordinates to exact human meter proportions (ceiling ~3.10m)
			inst.scale = Vector3.ONE * HOUSE_SCALE
			inst.position = -RAW_CENTER * HOUSE_SCALE
			add_child(inst)
			# Exact 1:1 trimesh collision on every wall, floor, stair & furniture piece!
			_add_trimesh_collisions(inst)

	# Safety floor right below Y = 0.0 so Jason can NEVER fall under the map
	var sf := StaticBody3D.new()
	sf.collision_layer = 1
	sf.collision_mask = 1
	sf.position = Vector3(0.0, -0.5, 0.0)
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(24.0, 1.0, 24.0)
	cs.shape = bx
	sf.add_child(cs)
	add_child(sf)

func _add_room_lighting() -> void:
	var lamps := [
		# Central hallway (entry door)
		{"pos": Vector3(0.45, 2.75, 2.2), "col": Color(1.0, 0.92, 0.78), "en": 1.65, "rng": 9.5},
		{"pos": Vector3(0.45, 2.75, -2.5), "col": Color(1.0, 0.90, 0.76), "en": 1.45, "rng": 9.0},
		# Living room (left middle/top)
		{"pos": Vector3(-3.35, 2.72, -1.6), "col": Color(1.0, 0.89, 0.72), "en": 1.95, "rng": 10.5},
		# Kitchen (bottom left)
		{"pos": Vector3(-3.35, 2.72, 3.6), "col": Color(1.0, 0.96, 0.88), "en": 1.75, "rng": 9.5},
		# Bedroom (right, red double bed)
		{"pos": Vector3(3.85, 2.72, 0.45), "col": Color(1.0, 0.86, 0.70), "en": 1.85, "rng": 10.0},
		# Bathroom (top right)
		{"pos": Vector3(1.25, 2.72, -4.1), "col": Color(0.90, 0.96, 1.0), "en": 1.40, "rng": 8.0},
	]
	for l in lamps:
		var ol := OmniLight3D.new()
		ol.position = l["pos"]
		ol.light_color = l["col"]
		ol.light_energy = l["en"]
		ol.omni_range = l["rng"]
		ol.shadow_enabled = false
		add_child(ol)

func _add_working_tv() -> void:
	var tv_root := Node3D.new()
	tv_root.name = "LivingRoomTV"
	tv_root.position = TV_POS
	tv_root.rotation_degrees = Vector3(0.0, 0.0, 0.0)
	add_child(tv_root)

	# Sleek dark bezel frame
	var frame := MeshInstance3D.new()
	var fbm := BoxMesh.new()
	fbm.size = Vector3(1.68, 0.98, 0.08)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.06, 0.06, 0.08)
	fmat.roughness = 0.35
	fmat.metallic = 0.4
	fbm.material = fmat
	frame.mesh = fbm
	tv_root.add_child(frame)

	# Video screen playing tv_channel.ogv
	var screen := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.56, 0.88)
	screen.mesh = qm
	screen.position = Vector3(0.0, 0.0, 0.045)
	tv_root.add_child(screen)

	var vp := SubViewport.new()
	vp.size = Vector2i(512, 288)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)

	_tv_player = VideoStreamPlayer.new()
	_tv_player.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tv_player.expand = true
	_tv_player.loop = true
	_tv_player.volume_db = -14.0
	if ResourceLoader.exists("res://assets/video/tv_channel.ogv"):
		_tv_player.stream = load("res://assets/video/tv_channel.ogv")
	vp.add_child(_tv_player)
	if _tv_player.stream != null:
		_tv_player.play()

	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_texture = vp.get_texture()
	screen.material_override = smat

	# Soft TV screen glow
	var tv_glow := OmniLight3D.new()
	tv_glow.position = Vector3(0.0, 0.0, 0.45)
	tv_glow.light_color = Color(0.65, 0.82, 1.0)
	tv_glow.light_energy = 0.95
	tv_glow.omni_range = 4.2
	tv_glow.shadow_enabled = false
	tv_root.add_child(tv_glow)

func _setup_jason() -> void:
	if jason == null:
		return
	jason.global_position = DOOR_SPAWN
	jason.velocity = Vector3.ZERO
	jason.rotation = Vector3(0.0, 0.0, 0.0)
	if jason.get("is_sitting") != null:
		jason.set("is_sitting", false)
	# Smooth stair climbing
	jason.floor_max_angle = deg_to_rad(52.0)
	jason.floor_snap_length = 0.35

	# Register seating spots into jason if supported
	if jason.get("seat_targets") != null:
		var arr: Array = []
		for s in SEAT_SPOTS:
			arr.append({
				"pos": s["pos"],
				"yaw": s["yaw"],
				"name": s["name"],
			})
		jason.set("seat_targets", arr)

	var sp_node := get_node_or_null("SweetHouseSpeaker") as MusicSpeaker
	if sp_node != null:
		sp_node.set_target_player(jason)
	if hud != null and hud.has_method("set_active_player"):
		hud.set_active_player(jason)

func _make_pill(bg: Color, bd: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.border_color = bd
	sb.corner_radius_top_left = 14
	sb.corner_radius_top_right = 14
	sb.corner_radius_bottom_left = 14
	sb.corner_radius_bottom_right = 14
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	return sb

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 12
	add_child(_ui_layer)

	var lbl := Label.new()
	lbl.text = "ДОМ SWEET • ИНТЕРЬЕР HD"
	lbl.position = Vector2(16, 10)
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	_ui_layer.add_child(lbl)

	var bar := HBoxContainer.new()
	bar.position = Vector2(16, 32)
	bar.add_theme_constant_override("separation", 6)
	_ui_layer.add_child(bar)

	var make_nav := func(txt: String, col: Color, scene_path: String) -> void:
		var b := Button.new()
		b.text = txt
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 11)
		b.add_theme_stylebox_override("normal", _make_pill(col, Color(1, 1, 1, 0.42)))
		b.add_theme_stylebox_override("pressed", _make_pill(Color(1, 1, 1, 0.35), Color.WHITE))
		b.add_theme_color_override("font_color", Color.WHITE)
		b.pressed.connect(func():
			GameSettings.next_scene_path = scene_path
			get_tree().change_scene_to_file("res://scenes/LoadingScreen.tscn")
		)
		bar.add_child(b)

	make_nav.call("ДОМ #1", Color(0.14, 0.16, 0.22, 0.85), "res://scenes/LivingRoom.tscn")
	make_nav.call("АВТО", Color(0.12, 0.24, 0.40, 0.85), "res://scenes/TestPolygon.tscn")
	make_nav.call("NPC", Color(0.22, 0.18, 0.32, 0.85), "res://scenes/NpcPolygon.tscn")
	make_nav.call("МАГАЗИН", Color(0.14, 0.42, 0.28, 0.90), "res://scenes/GtaStore.tscn")
	var b_fix := Button.new()
	b_fix.text = "К ДВЕРИ"
	b_fix.focus_mode = Control.FOCUS_NONE
	b_fix.add_theme_font_size_override("font_size", 11)
	b_fix.add_theme_stylebox_override("normal", _make_pill(Color(0.55, 0.28, 0.12, 0.92), Color(1, 1, 1, 0.5)))
	b_fix.add_theme_color_override("font_color", Color.WHITE)
	b_fix.pressed.connect(func():
		if jason != null:
			jason.global_position = Vector3(-0.35, 0.35, 2.25)
			jason.velocity = Vector3.ZERO
			jason.set("is_sitting", false)
	)
	bar.add_child(b_fix)

	# Contextual "СПАТЬ" button ONLY at the red double bed in the bedroom
	_btn_sleep = Button.new()
	_btn_sleep.text = "СПАТЬ (КРОВАТЬ)"
	_btn_sleep.visible = false
	_btn_sleep.focus_mode = Control.FOCUS_NONE
	_btn_sleep.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_btn_sleep.offset_left = -92
	_btn_sleep.offset_right = 92
	_btn_sleep.offset_top = -126
	_btn_sleep.offset_bottom = -84
	_btn_sleep.add_theme_font_size_override("font_size", 12)
	_btn_sleep.add_theme_stylebox_override("normal", _make_pill(Color(0.36, 0.22, 0.56, 0.92), Color(0.95, 0.92, 1.0, 0.92)))
	_btn_sleep.add_theme_color_override("font_color", Color.WHITE)
	_btn_sleep.pressed.connect(_do_sleep)
	_ui_layer.add_child(_btn_sleep)

	# Contextual "СЕСТЬ" button for sofas, chairs, and bed edge
	_btn_sit = Button.new()
	_btn_sit.text = "СЕСТЬ"
	_btn_sit.visible = false
	_btn_sit.focus_mode = Control.FOCUS_NONE
	_btn_sit.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_btn_sit.offset_left = -74
	_btn_sit.offset_right = 74
	_btn_sit.offset_top = -78
	_btn_sit.offset_bottom = -38
	_btn_sit.add_theme_font_size_override("font_size", 12)
	_btn_sit.add_theme_stylebox_override("normal", _make_pill(Color(0.14, 0.46, 0.78, 0.92), Color.WHITE))
	_btn_sit.add_theme_color_override("font_color", Color.WHITE)
	_btn_sit.pressed.connect(_do_sit_toggle)
	_ui_layer.add_child(_btn_sit)

	_sleep_fade = ColorRect.new()
	_sleep_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sleep_fade.color = Color(0, 0, 0, 0)
	_sleep_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(_sleep_fade)

func _do_sleep() -> void:
	if _sleeping or jason == null:
		return
	_sleeping = true
	if _btn_sleep:
		_btn_sleep.visible = false
	# Smoothly lie Jason onto the red double bed with sleep animation
	jason.global_position = Vector3(BED_SLEEP_POS.x, 0.55, BED_SLEEP_POS.z)
	if jason.has_method("set"):
		jason.set("is_sitting", true)
	var tw := create_tween()
	tw.tween_property(_sleep_fade, "color:a", 1.0, 1.1)
	tw.tween_callback(func():
		GameSettings.advance_time(480) # +8 hours sleep
	)
	tw.tween_interval(1.0)
	tw.tween_property(_sleep_fade, "color:a", 0.0, 1.0)
	tw.tween_callback(func():
		if jason != null:
			jason.set("is_sitting", false)
			jason.global_position = Vector3(BED_SLEEP_POS.x - 0.85, 0.08, BED_SLEEP_POS.z)
		_sleeping = false
	)

func _do_sit_toggle() -> void:
	if jason == null or _sleeping:
		return
	var is_s: bool = bool(jason.get("is_sitting"))
	if is_s:
		jason.set("is_sitting", false)
		return
	var best: Dictionary = {}
	var best_d := 2.4
	for s in SEAT_SPOTS:
		var d: float = jason.global_position.distance_to(s["pos"])
		if d < best_d:
			best_d = d
			best = s
	if not best.is_empty():
		jason.global_position = Vector3(best["pos"].x, 0.14, best["pos"].z)
		if jason.has_node("ModelPivot"):
			(jason.get_node("ModelPivot") as Node3D).rotation.y = best["yaw"]
		jason.set("is_sitting", true)

func _physics_process(_delta: float) -> void:
	# Hard fall protection & interior bounds clamp
	if jason != null and not _sleeping:
		if jason.global_position.y < -0.5:
			jason.global_position.y = 0.08
			jason.velocity.y = 0.0
		jason.global_position.x = clampf(jason.global_position.x, -6.2, 6.2)
		jason.global_position.z = clampf(jason.global_position.z, -5.8, 5.8)

func _process(_delta: float) -> void:
	if jason == null or _sleeping:
		return
	# Sleep ONLY allowed at the double bed in the bedroom!
	if _btn_sleep != null:
		_btn_sleep.visible = jason.global_position.distance_to(BED_SLEEP_POS) < 2.2
	if _btn_sit != null:
		var is_s: bool = bool(jason.get("is_sitting"))
		if is_s:
			_btn_sit.text = "ВСТАТЬ"
			_btn_sit.visible = true
		else:
			var found_name := ""
			var best_d := 2.3
			for s in SEAT_SPOTS:
				var d: float = jason.global_position.distance_to(s["pos"])
				if d < best_d:
					best_d = d
					found_name = s["name"]
			if found_name != "":
				_btn_sit.text = "СЕСТЬ: " + found_name.to_upper()
				_btn_sit.visible = true
			else:
				_btn_sit.visible = false

func _add_music_speaker() -> void:
	var sp := MusicSpeaker.new()
	sp.name = "SweetHouseSpeaker"
	sp.position = Vector3(-2.15, 0.0, -2.75)
	sp.rotation_degrees = Vector3(0.0, -22.0, 0.0)
	sp.speaker_scale = 0.42
	sp.start_on = true
	add_child(sp)
