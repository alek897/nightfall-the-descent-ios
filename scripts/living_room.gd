extends Node3D

@onready var room_holder: Node3D = $RoomMeshHolder
@onready var fireplace_light: OmniLight3D = $Lighting/FireplaceLight
@onready var tv_light: SpotLight3D = $Lighting/TVBounceLight
@onready var win_l: OmniLight3D = $Lighting/WindowMoonL
@onready var win_r: OmniLight3D = $Lighting/WindowMoonR
@onready var jason: JasonController = $Jason
@onready var hud: CanvasLayer = get_node_or_null("HUD")

var director: CutsceneDirector = null
var _t := 0.0
var _pickups: Array[Dictionary] = []
var _cash_audio: AudioStreamPlayer = null

# Dual playable character & GTA-5 wardrobe state
var girl: GirlCharacter = null
var active_char := 0 # 0 = Jason, 1 = Girlfriend
var _switching := false
var _jason_ai_target := Vector3.ZERO
var _jason_ai_timer := 4.5
var _jason_ai_state := "idle" # "idle", "walk", "approach_girl"
var _switch_layer: CanvasLayer = null
var _btn_switch: Button = null
var _btn_wardrobe: Button = null
var _wardrobe_panel: PanelContainer = null
var _girl_joy_dir := Vector2.ZERO
var _girl_drag_id := -1
var _girl_last_drag := Vector2.ZERO
const JASON_DOOR_SPAWN := Vector3(1.95, -0.12, 2.55)
const JASON_WANDER_POINTS := [
	Vector3(0.25, -0.12, 1.15),
	Vector3(1.35, -0.12, 0.85),
	Vector3(-1.10, -0.12, -1.65),
	Vector3(1.55, -0.12, -2.15),
	Vector3(1.85, -0.12, 2.25),
	Vector3(-0.65, -0.12, 0.95),
]

const PICKUP_DEFS := [
	{"id": "cash_table", "pos": Vector3(-0.05, 0.65, -2.05), "amount": 500},
	{"id": "cash_dj", "pos": Vector3(2.10, 0.92, -1.45), "amount": 750},
	{"id": "cash_console", "pos": Vector3(-2.15, 0.78, 0.45), "amount": 350}
]

const PROP_DEFS := [
	{"pos": Vector3(-0.35, 0.56, -1.75), "col": Color(0.22, 0.85, 0.45)},
	{"pos": Vector3(0.25, 0.56, -2.25), "col": Color(0.95, 0.45, 0.18)},
	{"pos": Vector3(-2.18, 0.84, -0.35), "col": Color(0.35, 0.72, 1.0)},
	{"pos": Vector3(-2.18, 0.84, 0.05), "col": Color(0.85, 0.30, 0.95)},
	{"pos": Vector3(2.12, 0.98, -0.85), "col": Color(0.95, 0.82, 0.25)}
]

func _ready() -> void:
	GameSettings.set_stage("LivingRoom:_ready_start")
	var r_scene: PackedScene = load("res://assets/models/living_room.glb")
	if r_scene:
		var r := r_scene.instantiate()
		room_holder.add_child(r)
		_add_interior_collisions(r)
	_enhance_interior_atmosphere()
	_setup_fireplace_fx()
	_setup_room_audio()
	_spawn_cash_pickups()
	_spawn_shootable_props()
	_setup_polygon_door()
	_setup_cutscenes()
	_setup_dual_characters()
	GameSettings.set_stage("LivingRoom:_ready_done")

func _enhance_interior_atmosphere() -> void:
	var we: WorldEnvironment = get_node_or_null("WorldEnvironment")
	if we and we.environment:
		var env: Environment = we.environment
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_exposure = 1.16
		env.glow_enabled = true
		env.glow_intensity = 0.62
		env.glow_bloom = 0.24

func _spawn_shootable_props() -> void:
	for pd in PROP_DEFS:
		var prop := ShootableProp.new()
		prop.position = pd["pos"]
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.032
		cyl.bottom_radius = 0.044
		cyl.height = 0.22
		var mat := StandardMaterial3D.new()
		var c: Color = pd["col"]
		mat.albedo_color = c
		mat.roughness = 0.15
		mat.metallic = 0.25
		mat.emission_enabled = true
		mat.emission = c
		mat.emission_energy_multiplier = 0.9
		cyl.material = mat
		mi.mesh = cyl
		mi.position.y = 0.11
		prop.add_child(mi)

		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(0.14, 0.26, 0.14)
		cs.shape = bs
		cs.position.y = 0.12
		prop.add_child(cs)
		add_child(prop)

func _setup_cutscenes() -> void:
	director = CutsceneDirector.new()
	add_child(director)
	if hud and hud.has_signal("sleep_requested"):
		hud.sleep_requested.connect(_on_sleep_cutscene)
	if jason and jason.has_signal("door_requested"):
		jason.door_requested.connect(_on_door_cutscene)

func _add_interior_collisions(root: Node) -> void:
	for c in root.get_children():
		if c.name == "Object_0":
			continue
		if c is MeshInstance3D and c.mesh != null:
			if "Object_0" in c.mesh.resource_name:
				continue
			c.create_trimesh_collision()
		_add_interior_collisions(c)

func _make_glow_tex(col_inner: Color, col_outer: Color) -> GradientTexture2D:
	var grad := Gradient.new()
	grad.colors = PackedColorArray([col_inner, col_outer, Color(col_outer.r, col_outer.g, col_outer.b, 0.0)])
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	return tex

func _setup_fireplace_fx() -> void:
	var fx_root := Node3D.new()
	fx_root.name = "FireplaceFX"
	fx_root.position = Vector3(0.0, 0.24, -4.60)
	add_child(fx_root)

	var flames := CPUParticles3D.new()
	flames.amount = 34
	flames.lifetime = 0.72
	flames.preprocess = 1.0
	flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	flames.emission_box_extents = Vector3(0.42, 0.04, 0.08)
	flames.direction = Vector3(0.0, 1.0, 0.0)
	flames.spread = 16.0
	flames.gravity = Vector3(0.0, 1.35, 0.0)
	flames.initial_velocity_min = 0.28
	flames.initial_velocity_max = 0.72
	flames.scale_amount_min = 0.18
	flames.scale_amount_max = 0.36

	var f_grad := Gradient.new()
	f_grad.colors = PackedColorArray([
		Color(1.0, 0.92, 0.45, 0.85),
		Color(1.0, 0.45, 0.08, 0.75),
		Color(0.85, 0.12, 0.02, 0.0)
	])
	f_grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	flames.color_ramp = f_grad

	var f_mat := StandardMaterial3D.new()
	f_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	f_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	f_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	f_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	f_mat.vertex_color_use_as_albedo = true
	f_mat.albedo_texture = _make_glow_tex(Color(1.0, 0.85, 0.4, 1.0), Color(1.0, 0.35, 0.05, 0.6))
	f_mat.disable_receive_shadows = true
	flames.mesh = QuadMesh.new()
	flames.mesh.size = Vector2(0.45, 0.55)
	flames.mesh.material = f_mat
	fx_root.add_child(flames)

	var sparks := CPUParticles3D.new()
	sparks.amount = 18
	sparks.lifetime = 1.25
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	sparks.emission_box_extents = Vector3(0.40, 0.05, 0.06)
	sparks.direction = Vector3(0.0, 1.0, 0.0)
	sparks.spread = 28.0
	sparks.gravity = Vector3(0.0, 0.45, 0.0)
	sparks.initial_velocity_min = 0.35
	sparks.initial_velocity_max = 0.85
	sparks.scale_amount_min = 0.04
	sparks.scale_amount_max = 0.09

	var s_mat := StandardMaterial3D.new()
	s_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	s_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	s_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	s_mat.albedo_texture = _make_glow_tex(Color(1.0, 0.9, 0.5, 1.0), Color(1.0, 0.4, 0.05, 0.5))
	sparks.mesh = QuadMesh.new()
	sparks.mesh.size = Vector2(0.22, 0.22)
	sparks.mesh.material = s_mat
	fx_root.add_child(sparks)

func _setup_room_audio() -> void:
	var fp_stream: AudioStream = load("res://assets/audio/fireplace_crackling.wav")
	if fp_stream:
		var fp_audio := AudioStreamPlayer3D.new()
		fp_audio.stream = fp_stream
		fp_audio.position = Vector3(0.0, 0.42, -4.60)
		fp_audio.unit_size = 2.4
		fp_audio.max_distance = 9.0
		fp_audio.volume_db = -3.0
		fp_audio.autoplay = true
		fp_audio.finished.connect(func():
			if is_inside_tree(): fp_audio.play()
		)
		add_child(fp_audio)

	var city_stream: AudioStream = load("res://assets/audio/night_city_ambient.wav")
	if city_stream:
		var city_audio := AudioStreamPlayer.new()
		city_audio.stream = city_stream
		city_audio.volume_db = -13.5
		city_audio.autoplay = true
		city_audio.finished.connect(func():
			if is_inside_tree(): city_audio.play()
		)
		add_child(city_audio)

	_cash_audio = AudioStreamPlayer.new()
	_cash_audio.stream = load("res://assets/audio/cash_pickup.wav")
	_cash_audio.volume_db = -2.0
	add_child(_cash_audio)

func _spawn_cash_pickups() -> void:
	for pd in PICKUP_DEFS:
		var pid: String = pd["id"]
		if pid in GameSettings.collected_pickups:
			continue
		var holder := Node3D.new()
		holder.position = pd["pos"]
		add_child(holder)

		var mesh_inst := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.26, 0.08, 0.14)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.22, 0.78, 0.34, 1.0)
		mat.emission_enabled = true
		mat.emission = Color(0.25, 0.90, 0.38, 1.0)
		mat.emission_energy_multiplier = 1.4
		box.material = mat
		mesh_inst.mesh = box
		holder.add_child(mesh_inst)

		var glow := OmniLight3D.new()
		glow.light_color = Color(0.30, 0.95, 0.42, 1.0)
		glow.light_energy = 0.65
		glow.omni_range = 1.6
		glow.shadow_enabled = false
		holder.add_child(glow)

		_pickups.append({"id": pid, "node": holder, "base_y": pd["pos"].y, "amount": pd["amount"]})

func _process(delta: float) -> void:
	_t += delta
	if fireplace_light:
		fireplace_light.light_energy = 2.55 + sin(_t * 11.3) * 0.28 + sin(_t * 23.7) * 0.16
	if tv_light:
		tv_light.light_energy = 1.25 + sin(_t * 3.8) * 0.18

	var hr := GameSettings.game_minutes / 60.0
	var is_day := hr >= 6.5 and hr < 19.5
	var win_col := Color(1.0, 0.90, 0.72) if is_day else Color(0.55, 0.72, 1.0)
	var win_e := 1.45 if is_day else 0.85
	if win_l:
		win_l.light_color = win_col
		win_l.light_energy = win_e
	if win_r:
		win_r.light_color = win_col
		win_r.light_energy = win_e

	if jason:
		var j_xz := Vector2(jason.global_position.x, jason.global_position.z)
		for i in range(_pickups.size() - 1, -1, -1):
			var pk: Dictionary = _pickups[i]
			var n: Node3D = pk["node"]
			n.rotation.y += delta * 2.2
			n.position.y = pk["base_y"] + sin(_t * 3.0 + float(i)) * 0.05
			var p_xz := Vector2(n.position.x, n.position.z)
			if j_xz.distance_to(p_xz) < 1.15:
				GameSettings.collected_pickups.append(pk["id"])
				GameSettings.add_money(pk["amount"])
				if _cash_audio:
					_cash_audio.play()
				n.queue_free()
				_pickups.remove_at(i)

func _setup_polygon_door() -> void:
	var door_pos := Vector3(2.25, -0.12, 3.45)
	var ring := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.62
	cyl.bottom_radius = 0.62
	cyl.height = 0.04
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.294, 0.639, 0.890, 0.85)
	mat.emission_enabled = true
	mat.emission = Color(0.294, 0.639, 0.890, 1.0)
	mat.emission_energy_multiplier = 2.0
	cyl.material = mat
	ring.mesh = cyl
	ring.position = door_pos + Vector3(0, 0.03, 0)
	add_child(ring)
	if jason:
		jason.set_door_portal(door_pos, "В ГОРОД", "res://scenes/CityWorld.tscn")

func _on_sleep_cutscene() -> void:
	if director == null or director.is_playing or jason == null:
		return
	jason.cutscene_lock = true
	jason.stop_attack()
	jason.global_position = Vector3(-1.35, -0.12, -2.05)
	jason.model_pivot.rotation.y = -1.57
	jason.start_sleep_sequence()

	director.begin_cinema(hud, self, true)
	var cam := director.cam
	cam.global_position = Vector3(-0.20, 1.45, -1.05)
	cam.look_at(Vector3(-1.85, 0.70, -2.05), Vector3.UP)

	var tw_move := create_tween()
	tw_move.tween_property(jason, "global_position", Vector3(-1.90, -0.12, -2.05), 1.15)
	var tw_cam := create_tween()
	tw_cam.tween_property(cam, "global_position", Vector3(0.45, 2.05, -2.45), 2.80)
	await _wait_cutscene(2.85)

	var tw_fade := create_tween()
	tw_fade.tween_property(director.fade_rect, "color:a", 1.0, 0.55)
	await tw_fade.finished

	GameSettings.advance_time(480.0)
	jason.stamina = 1.0
	jason.hp = jason.max_hp
	director.caption_lbl.text = "+8 ЧАСОВ  •  ИГРА СОХРАНЕНА"
	var tw_cap := create_tween()
	tw_cap.tween_property(director.caption_lbl, "modulate:a", 1.0, 0.35)
	await _wait_cutscene(1.15)

	jason.is_lying = false
	jason.is_sitting = false
	jason.global_position = Vector3(-1.15, -0.12, -2.05)
	jason.rotation.y = 0.0
	cam.global_position = Vector3(0.20, 1.65, -0.95)
	cam.look_at(jason.global_position + Vector3(0, 1.25, 0), Vector3.UP)

	var tw_out := create_tween().set_parallel(true)
	tw_out.tween_property(director.caption_lbl, "modulate:a", 0.0, 0.30)
	tw_out.tween_property(director.fade_rect, "color:a", 0.0, 0.60)
	await tw_out.finished
	await _wait_cutscene(0.45)

	director.end_cinema(hud, jason.camera)
	jason.cutscene_lock = false
	if hud and hud.has_method("show_area_banner"):
		hud.show_area_banner("СОН ЗАВЕРШЁН (+8 ЧАСОВ)", "ИГРА СОХРАНЕНА  •  " + GameSettings.get_time_string())

func _on_door_cutscene(target_scene: String) -> void:
	if director == null or director.is_playing or jason == null:
		return
	jason.cutscene_lock = true
	jason.stop_attack()
	director.begin_cinema(hud, self, true)
	var cam := director.cam
	var door_pos := Vector3(2.25, -0.12, 3.45)
	cam.global_position = Vector3(0.95, 1.35, 1.85)
	cam.look_at(door_pos + Vector3(0, 0.95, 0), Vector3.UP)

	var tw_move := create_tween().set_parallel(true)
	tw_move.tween_property(jason, "global_position", door_pos, 0.85)
	tw_move.tween_property(cam, "global_position", Vector3(1.25, 1.25, 2.25), 0.85)
	await _wait_cutscene(0.75)

	var tw_fade := create_tween()
	tw_fade.tween_property(director.fade_rect, "color:a", 1.0, 0.45)
	await tw_fade.finished

	GameSettings.next_scene_path = target_scene
	get_tree().change_scene_to_file("res://scenes/LoadingScreen.tscn")

func _wait_cutscene(sec: float) -> void:
	var elapsed := 0.0
	while elapsed < sec:
		if director == null or director.is_skipped() or not is_inside_tree():
			return
		await get_tree().process_frame
		elapsed += get_process_delta_time()

func _setup_dual_characters() -> void:
	# Spawn Jason near the door
	if jason:
		jason.global_position = JASON_DOOR_SPAWN
		jason.yaw = 0.25
		jason.target_yaw = 0.25
		if jason.model_pivot:
			jason.model_pivot.rotation.y = 0.25

	# Spawn Girlfriend sitting on the sofa watching TV
	girl = GirlCharacter.new()
	girl.name = "Girlfriend"
	add_child(girl)
	girl.sit_on_sofa_instant()
	girl.set_active(false)

	# Build compact switch & wardrobe HUD overlay
	_build_switch_and_wardrobe_ui()

func _build_switch_and_wardrobe_ui() -> void:
	_switch_layer = CanvasLayer.new()
	_switch_layer.layer = 12
	add_child(_switch_layer)

	# GTA-style Character Switch button (top-left under minimap area / clear side)
	_btn_switch = Button.new()
	_btn_switch.text = "ПЕРС: ДЖЕЙСОН"
	_btn_switch.focus_mode = Control.FOCUS_NONE
	_btn_switch.position = Vector2(16, 16)
	_btn_switch.size = Vector2(148, 38)
	_style_hud_btn(_btn_switch, Color(0.294, 0.639, 0.890, 0.92))
	_btn_switch.pressed.connect(_on_switch_character_pressed)
	_switch_layer.add_child(_btn_switch)

	# Wardrobe button (visible when controlling Girlfriend)
	_btn_wardrobe = Button.new()
	_btn_wardrobe.text = "ОДЕЖДА"
	_btn_wardrobe.focus_mode = Control.FOCUS_NONE
	_btn_wardrobe.position = Vector2(174, 16)
	_btn_wardrobe.size = Vector2(110, 38)
	_btn_wardrobe.visible = false
	_style_hud_btn(_btn_wardrobe, Color(0.92, 0.56, 0.22, 0.92))
	_btn_wardrobe.pressed.connect(_toggle_wardrobe_panel)
	_switch_layer.add_child(_btn_wardrobe)

	# Sleek GTA-5 dark-glass Wardrobe Panel
	_wardrobe_panel = PanelContainer.new()
	_wardrobe_panel.visible = false
	_wardrobe_panel.position = Vector2(16, 66)
	_wardrobe_panel.size = Vector2(268, 250)
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.05, 0.06, 0.09, 0.88)
	psb.border_color = Color(0.294, 0.639, 0.890, 0.90)
	psb.border_width_left = 2
	psb.border_width_top = 2
	psb.border_width_right = 2
	psb.border_width_bottom = 2
	psb.corner_radius_top_left = 8
	psb.corner_radius_top_right = 8
	psb.corner_radius_bottom_left = 8
	psb.corner_radius_bottom_right = 8
	_wardrobe_panel.add_theme_stylebox_override("panel", psb)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	var title := Label.new()
	title.text = "ГАРДЕРОБ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98))
	vbox.add_child(title)

	for i in range(GirlCharacter.OUTFITS.size()):
		var b := Button.new()
		b.text = String(GirlCharacter.OUTFITS[i]["name"])
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(244, 34)
		_style_hud_btn(b, Color(0.18, 0.22, 0.30, 0.92))
		var idx := i
		b.pressed.connect(func():
			if girl:
				girl.set_outfit(idx)
				if hud and hud.has_method("show_area_banner"):
					hud.show_area_banner("ГАРДЕРОБ", String(GirlCharacter.OUTFITS[idx]["name"]))
			_wardrobe_panel.visible = false
		)
		vbox.add_child(b)

	var close_b := Button.new()
	close_b.text = "ЗАКРЫТЬ"
	close_b.focus_mode = Control.FOCUS_NONE
	close_b.custom_minimum_size = Vector2(244, 30)
	_style_hud_btn(close_b, Color(0.45, 0.16, 0.16, 0.92))
	close_b.pressed.connect(func(): _wardrobe_panel.visible = false)
	vbox.add_child(close_b)

	_wardrobe_panel.add_child(vbox)
	_switch_layer.add_child(_wardrobe_panel)

func _style_hud_btn(b: Button, border_col: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.12, 0.84)
	sb.border_color = border_col
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.corner_radius_top_left = 6
	sb.corner_radius_top_right = 6
	sb.corner_radius_bottom_left = 6
	sb.corner_radius_bottom_right = 6
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0))

func _toggle_wardrobe_panel() -> void:
	if _wardrobe_panel:
		_wardrobe_panel.visible = not _wardrobe_panel.visible

func _on_switch_character_pressed() -> void:
	if _switching or jason == null or girl == null:
		return
	_switching = true
	if _wardrobe_panel:
		_wardrobe_panel.visible = false

	var next_char := 1 if active_char == 0 else 0
	var from_cam: Camera3D = jason.camera if active_char == 0 else girl.camera
	var to_cam: Camera3D = girl.camera if next_char == 1 else jason.camera

	# GTA-5-style smooth camera fly-over transition
	var trans_cam := Camera3D.new()
	trans_cam.fov = 58.0
	add_child(trans_cam)
	if from_cam:
		trans_cam.global_transform = from_cam.global_transform
	trans_cam.current = true

	var target_pos := to_cam.global_position if to_cam else Vector3.ZERO
	var mid_pos := (trans_cam.global_position + target_pos) * 0.5 + Vector3(0.0, 1.35, 0.0)
	var tw := create_tween()
	tw.tween_property(trans_cam, "global_position", mid_pos, 0.28).set_trans(Tween.TRANS_SINE)
	tw.tween_property(trans_cam, "global_position", target_pos, 0.30).set_trans(Tween.TRANS_SINE)
	await tw.finished
	trans_cam.queue_free()

	active_char = next_char
	GameSettings.active_character = active_char

	if active_char == 1:
		# Switching to Girlfriend: Jason walks over toward her!
		jason.cutscene_lock = true
		jason.stop_attack()
		jason.set_move_input(Vector2.ZERO)
		_jason_ai_state = "approach_girl"
		_jason_ai_target = girl.global_position + Vector3(0.65, 0.0, 0.85)
		_jason_ai_timer = 4.5
		girl.set_active(true)
		_btn_switch.text = "ПЕРС: ДЕВУШКА"
		_btn_wardrobe.visible = true
		if hud and hud.has_method("show_area_banner"):
			hud.show_area_banner("ПЕРЕКЛЮЧЕНИЕ", "ДЕВУШКА • ГАРДЕРОБ ДОСТУПЕН")
	else:
		# Switching back to Jason: Girlfriend resumes natural AI
		girl.set_active(false)
		jason.cutscene_lock = false
		if jason.camera:
			jason.camera.current = true
		_btn_switch.text = "ПЕРС: ДЖЕЙСОН"
		_btn_wardrobe.visible = false
		if hud and hud.has_method("show_area_banner"):
			hud.show_area_banner("ПЕРЕКЛЮЧЕНИЕ", "ДЖЕЙСОН")

	_switching = false

func _input(event: InputEvent) -> void:
	if active_char != 1 or girl == null or (_wardrobe_panel and _wardrobe_panel.visible):
		return
	if event is InputEventScreenTouch:
		if event.pressed and event.position.x > 260.0 and _girl_drag_id == -1:
			_girl_drag_id = event.index
			_girl_last_drag = event.position
		elif not event.pressed and event.index == _girl_drag_id:
			_girl_drag_id = -1
	elif event is InputEventScreenDrag and event.index == _girl_drag_id:
		var d: Vector2 = event.position - _girl_last_drag
		_girl_last_drag = event.position
		girl.add_look_delta(d.x, d.y)

func _physics_process(delta: float) -> void:
	if active_char != 1 or jason == null or girl == null or _switching:
		return

	# Forward HUD joystick input to the girlfriend while she is active
	if hud and hud.get("joy_vec") != null:
		var jv: Vector2 = hud.get("joy_vec")
		girl.move_input = Vector2(jv.x, -jv.y)

	# Autonomous room AI for Jason when player controls the Girlfriend
	_jason_ai_timer -= delta
	if _jason_ai_state == "approach_girl":
		_jason_ai_target = girl.global_position + Vector3(0.68, 0.0, 0.82)
		var to_g := _jason_ai_target - jason.global_position
		to_g.y = 0.0
		if to_g.length() > 0.45 and _jason_ai_timer > 0.0:
			var step := to_g.normalized() * 1.85 * delta
			jason.global_position += step
			jason.velocity = step / maxf(0.001, delta)
			if jason.model_pivot:
				jason.model_pivot.rotation.y = lerp_angle(jason.model_pivot.rotation.y, atan2(-step.x, -step.z), delta * 9.0)
		else:
			jason.velocity = Vector3.ZERO
			_jason_ai_state = "idle"
			_jason_ai_timer = randf_range(3.0, 6.0)
	elif _jason_ai_state == "walk":
		var to_t := _jason_ai_target - jason.global_position
		to_t.y = 0.0
		if to_t.length() > 0.35 and _jason_ai_timer > 0.0:
			var step := to_t.normalized() * 1.65 * delta
			jason.global_position += step
			jason.velocity = step / maxf(0.001, delta)
			if jason.model_pivot:
				jason.model_pivot.rotation.y = lerp_angle(jason.model_pivot.rotation.y, atan2(-step.x, -step.z), delta * 9.0)
		else:
			jason.velocity = Vector3.ZERO
			_jason_ai_state = "idle"
			_jason_ai_timer = randf_range(2.5, 5.5)
	else:
		jason.velocity = Vector3.ZERO
		if _jason_ai_timer <= 0.0:
			if randf() < 0.35:
				_jason_ai_state = "approach_girl"
			else:
				_jason_ai_state = "walk"
				_jason_ai_target = JASON_WANDER_POINTS[randi() % JASON_WANDER_POINTS.size()]
			_jason_ai_timer = randf_range(4.5, 8.5)
