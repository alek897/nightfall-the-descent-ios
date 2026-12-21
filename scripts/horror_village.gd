extends Node3D

## Special Halloween × Resident Evil 4 Village Horror Mode
## Loads re4_village.glb with full trimesh + perimeter collisions,
## thick eerie fog, flickering Halloween torches, church bells,
## proximity heartbeat, red danger vignette, and the 4-stage Spiky boss!

@onready var jason: CharacterBody3D = $Jason
@onready var hud: CanvasLayer = $HUD

const PLAYER_SPAWN := Vector3(0.0, 1.15, 18.0)
const MONSTER_SPAWN := Vector3(0.0, 2.0, -6.5)

var _monster: SpikyMonster = null
var _ui_layer: CanvasLayer = null
var _boss_lbl: Label = null
var _boss_bar: ProgressBar = null
var _banner_lbl: Label = null
var _danger_vig: ColorRect = null
var _fade_rect: ColorRect = null

var _amb_sfx: AudioStreamPlayer = null
var _bell_sfx: AudioStreamPlayer = null
var _hb_sfx: AudioStreamPlayer = null
var _hb_timer := 0.0
var _banner_timer := 0.0

func _ready() -> void:
	GameSettings.apply_all()
	_build_horror_environment()
	_load_re4_village_with_collisions()
	_add_halloween_lights()
	_setup_horror_audio()
	_setup_jason()
	_spawn_monster()
	_build_ui()
	_play_intro_sequence()

func _build_horror_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.11, 0.12, 0.16)
	# Moody visible RE4 twilight moonlight (readable on iPhone OLED/LCD)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.50, 0.52, 0.62)
	env.ambient_light_energy = 1.15
	# Atmospheric creepy village mist without turning the screen pitch black
	env.fog_enabled = true
	env.fog_light_color = Color(0.24, 0.25, 0.30)
	env.fog_light_energy = 0.95
	env.fog_density = 0.011
	env.fog_sky_affect = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.25
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 0.90
	we.environment = env
	add_child(we)

	# Clear haunting moonlight casting depth across houses and road
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-42.0, -28.0, 0.0)
	moon.light_color = Color(0.80, 0.84, 0.96)
	moon.light_energy = 1.65
	moon.shadow_enabled = false
	add_child(moon)

func _add_trimesh_collisions(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			mi.create_trimesh_collision()
			for ch in mi.get_children():
				if ch is StaticBody3D:
					var sb := ch as StaticBody3D
					sb.collision_layer = 1
					sb.collision_mask = 1 | 2
	for ch in node.get_children():
		_add_trimesh_collisions(ch)

func _load_re4_village_with_collisions() -> void:
	var model_path := "res://assets/models/re4_village.glb"
	if ResourceLoader.exists(model_path):
		var sc := load(model_path) as PackedScene
		if sc != null:
			var inst := sc.instantiate()
			inst.name = "RE4VillageModel"
			add_child(inst)
			_add_trimesh_collisions(inst)

	# Solid perimeter invisible walls so Jason can NEVER fall off the village map!
	var walls := [
		{"pos": Vector3(0.0, 12.0, -56.0), "size": Vector3(160.0, 40.0, 2.0)},
		{"pos": Vector3(0.0, 12.0, 46.0),  "size": Vector3(160.0, 40.0, 2.0)},
		{"pos": Vector3(-76.0, 12.0, -5.0),"size": Vector3(2.0, 40.0, 112.0)},
		{"pos": Vector3(76.0, 12.0, -5.0), "size": Vector3(2.0, 40.0, 112.0)},
		# Safety floor underneath
		{"pos": Vector3(0.0, -2.5, -5.0),  "size": Vector3(180.0, 1.0, 140.0)},
	]
	for w in walls:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 1 | 2
		sb.position = w["pos"]
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = w["size"]
		cs.shape = bx
		sb.add_child(cs)
		add_child(sb)

func _add_halloween_lights() -> void:
	var torches := [
		Vector3(0.0, 3.2, 16.0),
		Vector3(-9.0, 3.2, 8.0),
		Vector3(9.0, 3.2, 6.0),
		Vector3(-4.0, 3.4, -4.0),
		Vector3(10.0, 3.4, -8.0),
		Vector3(-12.0, 3.2, -14.0),
		Vector3(0.0, 5.5, -18.0),
	]
	for p in torches:
		var ol := OmniLight3D.new()
		ol.position = p
		ol.light_color = Color(1.0, 0.42, 0.10) # Spooky Halloween pumpkin-orange glow
		ol.light_energy = 4.2
		ol.omni_range = 22.0
		ol.shadow_enabled = false
		add_child(ol)

func _setup_horror_audio() -> void:
	_amb_sfx = AudioStreamPlayer.new()
	if ResourceLoader.exists("res://assets/audio/horror/re4_ambient.wav"):
		var s: AudioStream = load("res://assets/audio/horror/re4_ambient.wav")
		if s is AudioStreamWAV:
			(s as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
		_amb_sfx.stream = s
	_amb_sfx.volume_db = -4.0
	_amb_sfx.autoplay = true
	add_child(_amb_sfx)

	_bell_sfx = AudioStreamPlayer.new()
	if ResourceLoader.exists("res://assets/audio/horror/re4_bell.wav"):
		_bell_sfx.stream = load("res://assets/audio/horror/re4_bell.wav")
	_bell_sfx.volume_db = -1.5
	add_child(_bell_sfx)

	_hb_sfx = AudioStreamPlayer.new()
	if ResourceLoader.exists("res://assets/audio/horror/horror_heartbeat.wav"):
		_hb_sfx.stream = load("res://assets/audio/horror/horror_heartbeat.wav")
	_hb_sfx.volume_db = -6.0
	add_child(_hb_sfx)

func _setup_jason() -> void:
	if jason == null:
		return
	jason.global_position = PLAYER_SPAWN
	jason.rotation = Vector3(0.0, 0.0, 0.0)
	jason.floor_max_angle = deg_to_rad(52.0)
	jason.floor_snap_length = 0.45
	# Attach creepy flashlight cone on Jason's camera so he illuminates the foggy RE4 village!
	var cam := jason.get_node_or_null("CamPivot/SpringArm3D/Camera3D") as Camera3D
	if cam != null:
		var fl := SpotLight3D.new()
		fl.position = Vector3(0.0, -0.08, -0.1)
		fl.light_color = Color(1.0, 0.93, 0.80)
		fl.light_energy = 4.8
		fl.spot_range = 36.0
		fl.spot_angle = 44.0
		fl.spot_attenuation = 1.0
		fl.shadow_enabled = false
		cam.add_child(fl)
	if hud != null and hud.has_method("set_active_player"):
		hud.set_active_player(jason)

func _spawn_monster() -> void:
	_monster = SpikyMonster.new()
	_monster.name = "SpikyBoss"
	_monster.position = MONSTER_SPAWN
	_monster.target_player = jason
	_monster.stage_changed.connect(_on_monster_stage_changed)
	_monster.monster_downed.connect(_on_monster_downed)
	_monster.monster_revived.connect(_on_monster_revived)
	_monster.monster_defeated.connect(_on_monster_defeated)
	add_child(_monster)

func _make_pill(bg: Color, bd: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.border_color = bd
	sb.corner_radius_top_left = 12
	sb.corner_radius_top_right = 12
	sb.corner_radius_bottom_left = 12
	sb.corner_radius_bottom_right = 12
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 14
	add_child(_ui_layer)

	# Blood-red proximity/damage danger screen overlay
	_danger_vig = ColorRect.new()
	_danger_vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	_danger_vig.color = Color(0.55, 0.02, 0.02, 0.0)
	_danger_vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(_danger_vig)

	# Title badge
	var title := Label.new()
	title.text = "ХЭЛЛОУИН × RESIDENT EVIL 4 • ДЕРЕВНЯ"
	title.position = Vector2(16, 10)
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", Color(1.0, 0.56, 0.16))
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	title.add_theme_constant_override("shadow_offset_x", 1)
	title.add_theme_constant_override("shadow_offset_y", 1)
	_ui_layer.add_child(title)

	# Nav pills
	var bar := HBoxContainer.new()
	bar.position = Vector2(16, 30)
	bar.add_theme_constant_override("separation", 6)
	_ui_layer.add_child(bar)

	var mk_nav := func(txt: String, col: Color, cb: Callable) -> void:
		var b := Button.new()
		b.text = txt
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 10)
		b.add_theme_stylebox_override("normal", _make_pill(col, Color(1.0, 0.55, 0.25, 0.55)))
		b.add_theme_color_override("font_color", Color.WHITE)
		b.pressed.connect(cb)
		bar.add_child(b)

	mk_nav.call("МЕНЮ", Color(0.18, 0.12, 0.12, 0.88), func():
		GameSettings.next_scene_path = "res://scenes/MainMenu.tscn"
		get_tree().change_scene_to_file("res://scenes/LoadingScreen.tscn")
	)
	mk_nav.call("СБРОС БОССА", Color(0.48, 0.12, 0.12, 0.90), func():
		if _monster != null:
			_monster.reset_boss(MONSTER_SPAWN)
		if jason != null:
			jason.global_position = PLAYER_SPAWN
		if _bell_sfx != null:
			_bell_sfx.play()
		_show_banner("КОЛОКОЛ ЗВОНИТ • СТАДИЯ 1/4")
	)

	# Boss Stage & HP bar (top-center below camera/pause icons)
	var boss_box := VBoxContainer.new()
	boss_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	boss_box.offset_left = -130
	boss_box.offset_right = 130
	boss_box.offset_top = 48
	boss_box.add_theme_constant_override("separation", 2)
	_ui_layer.add_child(boss_box)

	_boss_lbl = Label.new()
	_boss_lbl.text = "МОНСТР • СТАДИЯ 1/4"
	_boss_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_lbl.add_theme_font_size_override("font_size", 11)
	_boss_lbl.add_theme_color_override("font_color", Color(1.0, 0.42, 0.22))
	_boss_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	boss_box.add_child(_boss_lbl)

	_boss_bar = ProgressBar.new()
	_boss_bar.custom_minimum_size = Vector2(260, 10)
	_boss_bar.show_percentage = false
	_boss_bar.max_value = 140.0
	_boss_bar.value = 140.0
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.86, 0.14, 0.10)
	fill.corner_radius_top_left = 4; fill.corner_radius_top_right = 4
	fill.corner_radius_bottom_left = 4; fill.corner_radius_bottom_right = 4
	var bg_bar := StyleBoxFlat.new()
	bg_bar.bg_color = Color(0.08, 0.05, 0.05, 0.85)
	bg_bar.corner_radius_top_left = 4; bg_bar.corner_radius_top_right = 4
	bg_bar.corner_radius_bottom_left = 4; bg_bar.corner_radius_bottom_right = 4
	_boss_bar.add_theme_stylebox_override("fill", fill)
	_boss_bar.add_theme_stylebox_override("background", bg_bar)
	boss_box.add_child(_boss_bar)

	# Cinematic center banner
	_banner_lbl = Label.new()
	_banner_lbl.set_anchors_preset(Control.PRESET_CENTER)
	_banner_lbl.offset_left = -260
	_banner_lbl.offset_right = 260
	_banner_lbl.offset_top = -100
	_banner_lbl.offset_bottom = -64
	_banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_lbl.add_theme_font_size_override("font_size", 18)
	_banner_lbl.add_theme_color_override("font_color", Color(1.0, 0.62, 0.18))
	_banner_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	_banner_lbl.modulate.a = 0.0
	_ui_layer.add_child(_banner_lbl)

	# Intro fade
	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.color = Color(0, 0, 0, 1)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(_fade_rect)

func _play_intro_sequence() -> void:
	if _bell_sfx != null:
		_bell_sfx.play()
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 0.0, 1.4)
	_show_banner("ХЭЛЛОУИН × RE4 • ВЫЖИВИ В ДЕРЕВНЕ")

func _show_banner(txt: String) -> void:
	if _banner_lbl == null:
		return
	_banner_lbl.text = txt
	_banner_timer = 3.2
	var tw := create_tween()
	tw.tween_property(_banner_lbl, "modulate:a", 1.0, 0.25)

func _on_monster_stage_changed(stg: int, max_stg: int, cur_hp: float, m_hp: float) -> void:
	if _boss_lbl != null:
		_boss_lbl.text = "МОНСТР • СТАДИЯ %d/%d" % [stg, max_stg]
	if _boss_bar != null:
		_boss_bar.max_value = maxf(1.0, m_hp)
		_boss_bar.value = clampf(cur_hp, 0.0, m_hp)

func _on_monster_downed(stg: int) -> void:
	if _boss_lbl != null:
		_boss_lbl.text = "МОНСТР ПОВЕРЖЕН... НО ОН ВСТАЁТ! (%d/%d)" % [stg, SpikyMonster.MAX_STAGES]
	if _bell_sfx != null:
		_bell_sfx.play()
	_show_banner("ОН УПАЛ... ПОДОЖДИ...")

func _on_monster_revived(stg: int) -> void:
	if _bell_sfx != null:
		_bell_sfx.play()
	_show_banner("ОН СНОВА ВСТАЛ! СТАДИЯ %d/4" % stg)

func _on_monster_defeated() -> void:
	if _boss_lbl != null:
		_boss_lbl.text = "МОНСТР УНИЧТОЖЕН (4/4)"
	if _bell_sfx != null:
		_bell_sfx.play()
	_show_banner("ПОБЕДА! МОНСТР УНИЧТОЖЕН НАВСЕГДА!")

func _physics_process(_delta: float) -> void:
	if jason != null:
		if jason.global_position.y < -2.0:
			jason.global_position = PLAYER_SPAWN
			jason.velocity = Vector3.ZERO
		jason.global_position.x = clampf(jason.global_position.x, -74.0, 74.0)
		jason.global_position.z = clampf(jason.global_position.z, -54.0, 44.0)

func _process(delta: float) -> void:
	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0 and _banner_lbl != null:
			var tw := create_tween()
			tw.tween_property(_banner_lbl, "modulate:a", 0.0, 0.6)

	if _monster == null or jason == null:
		return
	var d := jason.global_position.distance_to(_monster.global_position)
	var alive := (_monster.state != SpikyMonster.State.FINAL_DEAD and _monster.state != SpikyMonster.State.DOWN)

	# Proximity heartbeat gets faster & louder as monster closes in!
	if alive and d < 24.0:
		var prox := clampf(1.0 - (d - 2.5) / 21.5, 0.0, 1.0)
		_hb_timer -= delta
		var interval := lerpf(1.35, 0.48, prox)
		if _hb_timer <= 0.0:
			_hb_timer = interval
			if _hb_sfx != null and _hb_sfx.stream != null:
				_hb_sfx.volume_db = lerpf(-20.0, 1.5, prox)
				_hb_sfx.pitch_scale = lerpf(0.92, 1.18, prox)
				_hb_sfx.play()
		if _danger_vig != null:
			var pulse := (sin(Time.get_ticks_msec() * 0.008) * 0.5 + 0.5)
			_danger_vig.color.a = clampf(prox * 0.28 * (0.55 + 0.45 * pulse), 0.0, 0.36)
	elif _danger_vig != null:
		_danger_vig.color.a = lerpf(_danger_vig.color.a, 0.0, minf(1.0, delta * 4.0))
