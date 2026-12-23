extends Control

## Главное меню KINGCRAFT с объёмным анимированным параллаксом,
## парящим логотипом, живой надписью «ТВОЙ МИР — ТВОЁ КОРОЛЕВСТВО!» и кнопкой «ИГРАТЬ».

const LOADING_SCENE: String = "res://scenes/LoadingScreen.tscn"

var _bg: TextureRect
var _bg_mat: ShaderMaterial
var _logo: TextureRect
var _tagline_lbl: Label
var _splash_wrap: Control
var _splash_lbl: Label
var _play_btn: Button
var _settings_btn: Button
var _settings_menu: SettingsMenu
var _fade_rect: ColorRect
var _sound_player: AudioStreamPlayer
var _music_player: AudioStreamPlayer
var _clouds: Array[ColorRect] = []

var _elapsed: float = 0.0
var _pointer_target: Vector2 = Vector2.ZERO
var _parallax_cur: Vector2 = Vector2.ZERO
var _transitioning: bool = false


func _ready() -> void:
	GameSettings.ensure_loaded()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	_play_enter_anim()


func _build_ui() -> void:
	_sound_player = AudioStreamPlayer.new()
	if ResourceLoader.exists("res://assets/audio/ui_slot.wav"):
		_sound_player.stream = load("res://assets/audio/ui_slot.wav")
		_sound_player.volume_db = -0.5
	add_child(_sound_player)

	_music_player = AudioStreamPlayer.new()
	_music_player.volume_db = -2.0
	if ResourceLoader.exists("res://assets/audio/menu_music_loop.wav"):
		var mres: Resource = load("res://assets/audio/menu_music_loop.wav")
		if mres is AudioStreamWAV:
			var mwav: AudioStreamWAV = (mres as AudioStreamWAV).duplicate()
			mwav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			mwav.loop_begin = 0
			var bps: int = 2 if mwav.format == AudioStreamWAV.FORMAT_16_BITS else 1
			var ch: int = 2 if mwav.stereo else 1
			var frames: int = int(mwav.data.size() / maxi(1, bps * ch))
			if frames > 0:
				mwav.loop_end = frames
			_music_player.stream = mwav
		elif mres is AudioStream:
			_music_player.stream = mres
	add_child(_music_player)
	if _music_player.stream:
		_music_player.play()

	# 1. Фон с объёмным анимированным параллаксом
	_bg = TextureRect.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.texture = load("res://assets/textures/ui/menu_bg.jpg")
	_bg_mat = ShaderMaterial.new()
	_bg_mat.shader = preload("res://shaders/menu_parallax.gdshader")
	_bg_mat.set_shader_parameter("zoom_amount", 1.11)
	_bg_mat.set_shader_parameter("depth_strength", 0.026)
	_bg_mat.set_shader_parameter("sun_pos", Vector2(0.86, 0.24))
	_bg_mat.set_shader_parameter("shimmer_strength", 0.11)
	_bg_mat.set_shader_parameter("vignette_strength", 0.24)
	_bg.material = _bg_mat
	add_child(_bg)

	# 2. Пролетающие объёмные полупрозрачные облака (передний слой параллакса)
	for i in range(5):
		var cl: ColorRect = ColorRect.new()
		cl.size = Vector2(randf_range(130.0, 220.0), randf_range(22.0, 34.0))
		cl.position = Vector2(randf_range(-100.0, 960.0), randf_range(22.0, 125.0))
		cl.color = Color(1.0, 0.97, 0.90, randf_range(0.08, 0.16))
		cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(cl)
		_clouds.append(cl)

	# 3. Плавающие золотые пылинки / светлячки солнца
	var dust: CPUParticles2D = CPUParticles2D.new()
	dust.position = Vector2(480, 270)
	dust.amount = 34
	dust.lifetime = 4.6
	dust.preprocess = 2.0
	dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	dust.emission_rect_extents = Vector2(520, 280)
	dust.direction = Vector2(0.4, -1.0)
	dust.spread = 110.0
	dust.gravity = Vector2(0.0, -5.0)
	dust.initial_velocity_min = 8.0
	dust.initial_velocity_max = 26.0
	dust.scale_amount_min = 2.0
	dust.scale_amount_max = 4.8
	dust.color = Color(1.0, 0.90, 0.56, 0.65)
	add_child(dust)

	# 4. Центральный блок: логотип KINGCRAFT + подзаголовок + анимированный слоган
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 100.0:
		vp = Vector2(960, 540)

	_logo = TextureRect.new()
	_logo.texture = load("res://assets/textures/ui/kingcraft_logo.png")
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.pivot_offset = Vector2(295, 89)
	_logo.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_logo.offset_left = -295
	_logo.offset_right = 295
	_logo.offset_top = 28
	_logo.offset_bottom = 206
	add_child(_logo)

	_tagline_lbl = Label.new()
	_tagline_lbl.text = "SURVIVAL & EXPLORATION"
	_tagline_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tagline_lbl.add_theme_font_size_override("font_size", 16)
	_tagline_lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.84, 0.96))
	_tagline_lbl.add_theme_color_override("font_outline_color", Color(0.14, 0.10, 0.06, 0.92))
	_tagline_lbl.add_theme_constant_override("outline_size", 5)
	_tagline_lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_tagline_lbl.offset_left = -220
	_tagline_lbl.offset_right = 220
	_tagline_lbl.offset_top = 198
	_tagline_lbl.offset_bottom = 226
	add_child(_tagline_lbl)

	# 5. Анимированная наклонная надпись «ТВОЙ МИР — ТВОЁ КОРОЛЕВСТВО!»
	_splash_wrap = Control.new()
	_splash_wrap.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_splash_wrap.offset_left = 115
	_splash_wrap.offset_right = 415
	_splash_wrap.offset_top = 152
	_splash_wrap.offset_bottom = 228
	_splash_wrap.pivot_offset = Vector2(150, 38)
	_splash_wrap.rotation_degrees = -11.5
	_splash_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_splash_wrap)

	_splash_lbl = Label.new()
	_splash_lbl.text = "ТВОЙ МИР —\nТВОЁ КОРОЛЕВСТВО!"
	_splash_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_splash_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_splash_lbl.add_theme_font_size_override("font_size", 18)
	_splash_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.24, 1.0))
	_splash_lbl.add_theme_color_override("font_outline_color", Color(0.18, 0.11, 0.02, 0.96))
	_splash_lbl.add_theme_constant_override("outline_size", 6)
	_splash_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.72))
	_splash_lbl.add_theme_constant_override("shadow_offset_y", 3)
	_splash_wrap.add_child(_splash_lbl)

	# 6. Орнаментированная кнопка «ИГРАТЬ ▶» в деревянно-золотом стиле с бирюзовой рамкой
	_play_btn = Button.new()
	_play_btn.text = "ИГРАТЬ  ▶"
	_play_btn.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_play_btn.offset_left = -152
	_play_btn.offset_right = 152
	_play_btn.offset_top = 72
	_play_btn.offset_bottom = 148
	_play_btn.pivot_offset = Vector2(152, 38)
	_play_btn.focus_mode = Control.FOCUS_NONE
	_play_btn.add_theme_font_size_override("font_size", 32)
	_play_btn.add_theme_color_override("font_color", Color(1.0, 0.92, 0.68))
	_play_btn.add_theme_color_override("font_outline_color", Color(0.14, 0.08, 0.03, 0.95))
	_play_btn.add_theme_constant_override("outline_size", 6)

	var st_norm: StyleBoxFlat = StyleBoxFlat.new()
	st_norm.bg_color = Color(0.42, 0.26, 0.14, 0.95)
	st_norm.border_color = Color(0.96, 0.76, 0.28, 1.0)
	st_norm.set_border_width_all(4)
	st_norm.set_corner_radius_all(12)
	st_norm.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	st_norm.shadow_size = 10
	st_norm.shadow_offset = Vector2(0, 5)
	_play_btn.add_theme_stylebox_override("normal", st_norm)

	var st_hover: StyleBoxFlat = st_norm.duplicate()
	st_hover.bg_color = Color(0.50, 0.32, 0.17, 0.98)
	st_hover.border_color = Color(0.38, 0.94, 0.98, 1.0)
	_play_btn.add_theme_stylebox_override("hover", st_hover)

	var st_press: StyleBoxFlat = st_norm.duplicate()
	st_press.bg_color = Color(0.30, 0.18, 0.09, 1.0)
	st_press.border_color = Color(0.38, 0.94, 0.98, 1.0)
	_play_btn.add_theme_stylebox_override("pressed", st_press)

	_play_btn.pressed.connect(_on_play_pressed)
	add_child(_play_btn)

	_settings_btn = Button.new()
	_settings_btn.text = "НАСТРОЙКИ"
	_settings_btn.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_settings_btn.offset_left = -112
	_settings_btn.offset_right = 112
	_settings_btn.offset_top = 160
	_settings_btn.offset_bottom = 204
	_settings_btn.focus_mode = Control.FOCUS_NONE
	_settings_btn.add_theme_font_size_override("font_size", 18)
	_settings_btn.add_theme_color_override("font_color", Color(0.96, 0.93, 0.85))
	var sst: StyleBoxFlat = st_norm.duplicate()
	sst.bg_color = Color(0.20, 0.19, 0.18, 0.94)
	sst.border_color = Color(0.62, 0.56, 0.44, 1.0)
	sst.set_border_width_all(3)
	_settings_btn.add_theme_stylebox_override("normal", sst)
	_settings_btn.add_theme_stylebox_override("hover", st_hover)
	_settings_btn.add_theme_stylebox_override("pressed", st_press)
	_settings_btn.pressed.connect(func():
		if _sound_player.stream:
			_sound_player.play()
		_settings_menu.open_menu()
	)
	add_child(_settings_btn)

	# 7. Нижние бейджи (версия + профиль игрока)
	var ver_lbl: Label = Label.new()
	ver_lbl.text = "v0.2.0 - ALPHA  •  KINGSTAR STUDIOS"
	ver_lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	ver_lbl.offset_left = 22
	ver_lbl.offset_top = -34
	ver_lbl.offset_right = 340
	ver_lbl.offset_bottom = -10
	ver_lbl.add_theme_font_size_override("font_size", 12)
	ver_lbl.add_theme_color_override("font_color", Color(0.95, 0.94, 0.88, 0.82))
	ver_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.72))
	ver_lbl.add_theme_constant_override("shadow_offset_y", 1)
	add_child(ver_lbl)

	var player_badge: PanelContainer = PanelContainer.new()
	player_badge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	player_badge.offset_left = -168
	player_badge.offset_right = -20
	player_badge.offset_top = -54
	player_badge.offset_bottom = -14
	var pb_st: StyleBoxFlat = StyleBoxFlat.new()
	pb_st.bg_color = Color(0.10, 0.13, 0.18, 0.78)
	pb_st.border_color = Color(0.94, 0.78, 0.34, 0.75)
	pb_st.set_border_width_all(2)
	pb_st.set_corner_radius_all(8)
	pb_st.set_content_margin_all(6)
	player_badge.add_theme_stylebox_override("panel", pb_st)
	var p_lbl: Label = Label.new()
	p_lbl.text = "ИГРОК  ★" if not SaveManager.has_save() else "МИР СОХРАНЁН"
	p_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p_lbl.add_theme_font_size_override("font_size", 13)
	p_lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.84))
	player_badge.add_child(p_lbl)
	add_child(player_badge)

	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_rect.color = Color(0.02, 0.03, 0.06, 1.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade_rect)

	_settings_menu = SettingsMenu.new()
	_settings_menu.ui_clicked.connect(func():
		if _sound_player.stream and GameSettings.sfx_enabled:
			_sound_player.play()
	)
	_settings_menu.applied.connect(func(_d: Dictionary):
		if _music_player:
			_music_player.volume_db = -2.0 if GameSettings.ambient_enabled else -60.0
	)
	add_child(_settings_menu)


func _play_enter_anim() -> void:
	_logo.scale = Vector2(0.86, 0.86)
	_play_btn.scale = Vector2(0.85, 0.85)
	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.65)
	tw.tween_property(_logo, "scale", Vector2(1.0, 1.0), 0.75).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_play_btn, "scale", Vector2(1.0, 1.0), 0.65).set_delay(0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var vp: Vector2 = get_viewport_rect().size
		if vp.x > 1.0 and vp.y > 1.0:
			_pointer_target = (event.position / vp - Vector2(0.5, 0.5)) * 2.0
	elif event is InputEventScreenDrag:
		var vp2: Vector2 = get_viewport_rect().size
		if vp2.x > 1.0 and vp2.y > 1.0:
			_pointer_target = (event.position / vp2 - Vector2(0.5, 0.5)) * 2.0


func _process(delta: float) -> void:
	_elapsed += delta

	# Живой объёмный параллакс: плавное дыхание + реакция на палец / курсор
	var auto_drift: Vector2 = Vector2(sin(_elapsed * 0.34) * 0.58, cos(_elapsed * 0.27) * 0.36)
	var target: Vector2 = (auto_drift + _pointer_target * 0.45).limit_length(1.0)
	_parallax_cur = _parallax_cur.lerp(target, clampf(delta * 3.0, 0.0, 1.0))

	if _bg_mat:
		_bg_mat.set_shader_parameter("parallax_offset", _parallax_cur)
		_bg_mat.set_shader_parameter("zoom_amount", 1.11 + sin(_elapsed * 0.24) * 0.022)

	# Облака летят на переднем плане с лёгким параллакс-смещением
	var vp_w: float = maxf(960.0, get_viewport_rect().size.x)
	for i in range(_clouds.size()):
		var cl: ColorRect = _clouds[i]
		cl.position.x += delta * (14.0 + float(i) * 4.5)
		if cl.position.x > vp_w + 80.0:
			cl.position.x = -cl.size.x - 40.0

	# Плавное покачивание логотипа KINGCRAFT
	if _logo and not _transitioning:
		_logo.offset_top = 28.0 + sin(_elapsed * 1.45) * 4.5
		_logo.offset_bottom = _logo.offset_top + 178.0

	# Энергичная анимация надписи «ТВОЙ МИР — ТВОЁ КОРОЛЕВСТВО!»
	if _splash_wrap:
		var bounce: float = 1.0 + absf(sin(_elapsed * 3.2)) * 0.11
		_splash_wrap.scale = Vector2(bounce, bounce)
		_splash_wrap.rotation_degrees = -11.5 + sin(_elapsed * 1.9) * 2.2
		var shimmer: float = 0.5 + 0.5 * sin(_elapsed * 4.0)
		_splash_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.18).lerp(Color(1.0, 0.98, 0.72), shimmer))


func _on_play_pressed() -> void:
	if _transitioning:
		return
	_transitioning = true
	Input.vibrate_handheld(18)
	if _sound_player.stream:
		_sound_player.play()
	if _music_player and _music_player.playing:
		var mtw: Tween = create_tween()
		mtw.tween_property(_music_player, "volume_db", -42.0, 0.45)
	var tw: Tween = create_tween()
	tw.tween_property(_play_btn, "scale", Vector2(0.92, 0.92), 0.08)
	tw.tween_property(_play_btn, "scale", Vector2(1.06, 1.06), 0.10)
	tw.tween_property(_fade_rect, "color:a", 1.0, 0.42)
	tw.tween_callback(func(): call_deferred("_do_switch_loading"))


func _do_switch_loading() -> void:
	if ResourceLoader.exists("res://scenes/WorldSelectMenu.tscn"):
		get_tree().change_scene_to_file("res://scenes/WorldSelectMenu.tscn")
	elif not SaveManager.has_save() and ResourceLoader.exists("res://scenes/Cutscene.tscn"):
		get_tree().change_scene_to_file("res://scenes/Cutscene.tscn")
	else:
		get_tree().change_scene_to_file(LOADING_SCENE)
