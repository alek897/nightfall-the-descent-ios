extends Control

# Audio (extracted from user's Standoff 2 video)
var _sfx_tab: AudioStreamPlayer
var _sfx_click: AudioStreamPlayer
var _sfx_play: AudioStreamPlayer
var _sfx_found: AudioStreamPlayer

# Screen layers
var _screen_tex: TextureRect
var _lobby_vp_container: SubViewportContainer
var _lobby_char_root: Node3D
var _ct_model: Node3D
var _t_model: Node3D

# Profile overlays (on Home & Clan screens)
var _home_profile_layer: Control
var _home_avatar: TextureRect
var _home_nick_lbl: Label

var _clan_profile_layer: Control
var _clan_self_avatar: TextureRect
var _clan_self_nick_lbl: Label

# Tab-specific hitbox layers
var _home_hitboxes: Control
var _inv_hitboxes: Control
var _settings_hitboxes: Control
var _mode_overlay: Control
var _nick_modal: PanelContainer
var _nick_input: LineEdit
var _avatar_modal: PanelContainer
var _toast_lbl: Label

# Matchmaking & Match Found
var _match_bar: PanelContainer
var _match_timer_lbl: Label
var _match_found_overlay: Control
var _match_found_sub: Label

var _active_tab: int = 0
var _is_searching: bool = false
var _search_elapsed: float = 0.0
var _search_triggered_found: bool = false

const SCREEN_PATHS: Array[String] = [
	"res://assets/screens/home_bg.jpg",
	"res://assets/screens/screen_inv.jpg",
	"res://assets/screens/screen_shop.jpg",
	"res://assets/screens/screen_market.jpg",
	"res://assets/screens/screen_clan.jpg",
	"res://assets/screens/screen_settings.jpg",
]

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_setup_audio()
	_build_screens_and_3d()
	_build_nav_rail_hitboxes()
	_build_home_overlays()
	_build_inv_hitboxes()
	_build_clan_overlays()
	_build_settings_hitboxes()
	_build_mode_overlay()
	_build_nick_modal()
	_build_avatar_modal()
	_build_match_found_overlay()
	_build_toast()
	_refresh_profile_ui()
	_switch_tab(0, false)

func _setup_audio() -> void:
	_sfx_tab = _make_sfx("res://assets/audio/ui_tab.wav")
	_sfx_click = _make_sfx("res://assets/audio/ui_click.wav")
	_sfx_play = _make_sfx("res://assets/audio/ui_play.wav")
	_sfx_found = _make_sfx("res://assets/audio/match_found.wav")
	_apply_audio_volume()

func _make_sfx(path: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	add_child(p)
	return p

func _apply_audio_volume() -> void:
	var db: float = linear_to_db(maxf(GameState.sound_volume, 0.001))
	for p in [_sfx_tab, _sfx_click, _sfx_play, _sfx_found]:
		if p:
			p.volume_db = db

func _play_sfx(p: AudioStreamPlayer) -> void:
	if p and GameState.sound_volume > 0.01:
		p.play()

func _build_screens_and_3d() -> void:
	# 1. Fullscreen Standoff 2 screenshot layer
	_screen_tex = TextureRect.new()
	_screen_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen_tex.stretch_mode = TextureRect.STRETCH_SCALE
	_screen_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_screen_tex)

	# 2. Animated 3D character standing in the center of home_bg.jpg
	_lobby_vp_container = SubViewportContainer.new()
	_lobby_vp_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lobby_vp_container.stretch = true
	_lobby_vp_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lobby_vp_container)

	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.size = Vector2i(1280, 720)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_lobby_vp_container.add_child(vp)

	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 1.30, 2.25)
	cam.rotation_degrees = Vector3(-4.0, 0.0, 0.0)
	cam.fov = 38.0
	vp.add_child(cam)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.76, 0.85, 0.96)
	e.ambient_light_energy = 0.88
	env.environment = e
	vp.add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35.0, 28.0, 0.0)
	sun.light_energy = 1.25
	vp.add_child(sun)

	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-15.0, -145.0, 0.0)
	rim.light_color = Color(0.55, 0.78, 1.0)
	rim.light_energy = 0.65
	vp.add_child(rim)

	_lobby_char_root = Node3D.new()
	_lobby_char_root.position = Vector3(0.0, 0.0, 0.0)
	_lobby_char_root.rotation_degrees = Vector3(0.0, 12.0, 0.0)
	vp.add_child(_lobby_char_root)

	var ct_res := load("res://assets/models/characters/ct_archie.glb") as PackedScene
	if ct_res:
		_ct_model = ct_res.instantiate()
		_lobby_char_root.add_child(_ct_model)
		_play_idle(_ct_model)

	var t_res := load("res://assets/models/characters/t_zone9.glb") as PackedScene
	if t_res:
		_t_model = t_res.instantiate()
		_lobby_char_root.add_child(_t_model)
		_play_idle(_t_model)

	_refresh_lobby_agent()

func _play_idle(root: Node) -> void:
	for ch in root.get_children():
		if ch is AnimationPlayer:
			var ap: AnimationPlayer = ch as AnimationPlayer
			if ap.has_animation("Idle"):
				ap.play("Idle")
				return
		_play_idle(ch)

func _refresh_lobby_agent() -> void:
	var is_ct: bool = GameState.player_team == "CT"
	if _ct_model:
		_ct_model.visible = is_ct
	if _t_model:
		_t_model.visible = not is_ct

func _process(delta: float) -> void:
	if _lobby_char_root and _active_tab == 0:
		_lobby_char_root.rotation_degrees.y = 12.0 + sin(Time.get_ticks_msec() * 0.0014) * 5.0

	if _is_searching:
		_search_elapsed += delta
		if _match_timer_lbl:
			_match_timer_lbl.text = "00:%02d" % int(_search_elapsed)
		if _search_elapsed >= 2.6 and not _search_triggered_found:
			_search_triggered_found = true
			_show_match_found()

func _make_hitbox(x0: float, y0: float, x1: float, y1: float, cb: Callable) -> Button:
	var b := Button.new()
	b.anchor_left = x0
	b.anchor_top = y0
	b.anchor_right = x1
	b.anchor_bottom = y1
	b.offset_left = 0
	b.offset_top = 0
	b.offset_right = 0
	b.offset_bottom = 0
	var empty := StyleBoxEmpty.new()
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(1, 1, 1, 0.08)
	b.add_theme_stylebox_override("normal", empty)
	b.add_theme_stylebox_override("focus", empty)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.pressed.connect(cb)
	return b

func _build_nav_rail_hitboxes() -> void:
	# Left vertical rail (0..10% width) matching exact positions in screenshots
	var y_ranges: Array = [
		[0.00, 0.14], # 0: Home
		[0.14, 0.28], # 1: Inventory
		[0.28, 0.42], # 2: Shop
		[0.42, 0.56], # 3: Market
		[0.56, 0.71], # 4: Clan
		[0.71, 0.85], # 5: Settings
	]
	for i in range(y_ranges.size()):
		var idx: int = i
		add_child(_make_hitbox(0.0, y_ranges[i][0], 0.10, y_ranges[i][1], func():
			_switch_tab(idx, true)
		))
	# Bottom chat icon -> Clan chat
	add_child(_make_hitbox(0.0, 0.85, 0.10, 1.0, func():
		_switch_tab(4, true)
	))

func _build_home_overlays() -> void:
	_home_hitboxes = Control.new()
	_home_hitboxes.set_anchors_preset(Control.PRESET_FULL_RECT)
	_home_hitboxes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_home_hitboxes)

	_home_profile_layer = Control.new()
	_home_profile_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_home_profile_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home_hitboxes.add_child(_home_profile_layer)

	# Avatar frame overlay (exact position on IMG_1226)
	_home_avatar = TextureRect.new()
	_home_avatar.anchor_left = 0.114
	_home_avatar.anchor_top = 0.036
	_home_avatar.anchor_right = 0.168
	_home_avatar.anchor_bottom = 0.151
	_home_avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_home_avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_home_avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home_profile_layer.add_child(_home_avatar)

	# Nickname cover & label (exact position over "[RGGQD] メし凵 ..." on IMG_1226)
	var nick_bg := ColorRect.new()
	nick_bg.anchor_left = 0.173
	nick_bg.anchor_top = 0.034
	nick_bg.anchor_right = 0.295
	nick_bg.anchor_bottom = 0.082
	nick_bg.color = Color(0.24, 0.29, 0.34, 1.0)
	nick_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home_profile_layer.add_child(nick_bg)

	_home_nick_lbl = Label.new()
	_home_nick_lbl.anchor_left = 0.175
	_home_nick_lbl.anchor_top = 0.034
	_home_nick_lbl.anchor_right = 0.295
	_home_nick_lbl.anchor_bottom = 0.082
	_home_nick_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_home_nick_lbl.add_theme_font_size_override("font_size", 16)
	_home_nick_lbl.add_theme_color_override("font_color", Color.WHITE)
	_home_nick_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home_profile_layer.add_child(_home_nick_lbl)

	# Hitboxes on Home screen
	# Click Avatar -> Avatar Picker
	_home_hitboxes.add_child(_make_hitbox(0.114, 0.036, 0.168, 0.151, func():
		_play_sfx(_sfx_click)
		_avatar_modal.visible = true
	))
	# Click Nickname -> Nickname Editor
	_home_hitboxes.add_child(_make_hitbox(0.172, 0.032, 0.305, 0.095, func():
		_play_sfx(_sfx_click)
		_nick_input.text = GameState.player_name
		_nick_modal.visible = true
		_nick_input.grab_focus()
	))
	# Click "Торговать на Рынке" -> Market tab
	_home_hitboxes.add_child(_make_hitbox(0.775, 0.165, 0.985, 0.335, func():
		_switch_tab(3, true)
	))
	# Click "Перейти в Магазин" -> Shop tab
	_home_hitboxes.add_child(_make_hitbox(0.775, 0.505, 0.985, 0.675, func():
		_switch_tab(2, true)
	))
	# Click "ВЫБЕРИТЕ РЕЖИМ" -> Mode Select screen
	_home_hitboxes.add_child(_make_hitbox(0.775, 0.740, 0.985, 0.840, func():
		_play_sfx(_sfx_click)
		_mode_overlay.visible = true
	))
	# Click "ИГРАТЬ" -> Start Matchmaking
	_home_hitboxes.add_child(_make_hitbox(0.775, 0.850, 0.985, 0.980, _start_matchmaking))

	# Matchmaking searching overlay bar (bottom-right, over ИГРАТЬ)
	_match_bar = PanelContainer.new()
	_match_bar.anchor_left = 0.775
	_match_bar.anchor_top = 0.850
	_match_bar.anchor_right = 0.985
	_match_bar.anchor_bottom = 0.980
	_match_bar.visible = false
	var mb_sb := StyleBoxFlat.new()
	mb_sb.bg_color = Color(0.11, 0.14, 0.19, 0.97)
	_match_bar.add_theme_stylebox_override("panel", mb_sb)
	_home_hitboxes.add_child(_match_bar)

	var mb_hb := HBoxContainer.new()
	mb_hb.add_theme_constant_override("separation", 10)
	_match_bar.add_child(mb_hb)

	_match_timer_lbl = Label.new()
	_match_timer_lbl.text = "00:00"
	_match_timer_lbl.add_theme_font_size_override("font_size", 20)
	_match_timer_lbl.add_theme_color_override("font_color", Color.WHITE)
	mb_hb.add_child(_match_timer_lbl)

	var cancel_b := Button.new()
	cancel_b.text = "ОТМЕНА"
	cancel_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cancel_b.add_theme_font_size_override("font_size", 18)
	cancel_b.pressed.connect(func():
		_play_sfx(_sfx_click)
		_is_searching = false
		_match_bar.visible = false
	)
	mb_hb.add_child(cancel_b)

func _build_inv_hitboxes() -> void:
	_inv_hitboxes = Control.new()
	_inv_hitboxes.set_anchors_preset(Control.PRESET_FULL_RECT)
	_inv_hitboxes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_inv_hitboxes)

	# "НАСТРОЙКА АГЕНТА" button at top of Inventory screen -> switch CT / T
	_inv_hitboxes.add_child(_make_hitbox(0.56, 0.01, 0.78, 0.10, func():
		_play_sfx(_sfx_click)
		GameState.player_team = "T" if GameState.player_team == "CT" else "CT"
		GameState.save_profile()
		_refresh_lobby_agent()
		_show_toast("Агент: %s" % ("Спецназ (CT)" if GameState.player_team == "CT" else "Террористы (T)"))
	))

func _build_clan_overlays() -> void:
	_clan_profile_layer = Control.new()
	_clan_profile_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_clan_profile_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_clan_profile_layer)

	# Overlay player's saved avatar & nickname on slot #1 in Clan screen
	_clan_self_avatar = TextureRect.new()
	_clan_self_avatar.anchor_left = 0.358
	_clan_self_avatar.anchor_top = 0.278
	_clan_self_avatar.anchor_right = 0.402
	_clan_self_avatar.anchor_bottom = 0.365
	_clan_self_avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_clan_self_avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_clan_self_avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clan_profile_layer.add_child(_clan_self_avatar)

	var c_bg := ColorRect.new()
	c_bg.anchor_left = 0.408
	c_bg.anchor_top = 0.298
	c_bg.anchor_right = 0.620
	c_bg.anchor_bottom = 0.340
	c_bg.color = Color(0.28, 0.25, 0.18, 0.96)
	c_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clan_profile_layer.add_child(c_bg)

	_clan_self_nick_lbl = Label.new()
	_clan_self_nick_lbl.anchor_left = 0.410
	_clan_self_nick_lbl.anchor_top = 0.298
	_clan_self_nick_lbl.anchor_right = 0.620
	_clan_self_nick_lbl.anchor_bottom = 0.340
	_clan_self_nick_lbl.add_theme_font_size_override("font_size", 14)
	_clan_self_nick_lbl.add_theme_color_override("font_color", Color.WHITE)
	_clan_self_nick_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clan_profile_layer.add_child(_clan_self_nick_lbl)

func _build_settings_hitboxes() -> void:
	_settings_hitboxes = Control.new()
	_settings_hitboxes.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings_hitboxes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_settings_hitboxes)

	# Viewmodel: СТАНДАРТНЫЙ / КЛАССИЧЕСКИЙ
	_settings_hitboxes.add_child(_make_hitbox(0.71, 0.68, 0.84, 0.78, func():
		_play_sfx(_sfx_click)
		GameState.viewmodel_classic = false
		GameState.save_profile()
		_show_toast("Вид рук: Стандартный")
	))
	_settings_hitboxes.add_child(_make_hitbox(0.85, 0.68, 0.98, 0.78, func():
		_play_sfx(_sfx_click)
		GameState.viewmodel_classic = true
		GameState.save_profile()
		_show_toast("Вид рук: Классический")
	))
	# Interface: ВКЛЮЧЕН / ТОЛЬКО КИЛЛФИД / ОТКЛЮЧЕН
	_settings_hitboxes.add_child(_make_hitbox(0.57, 0.80, 0.70, 0.90, func():
		_play_sfx(_sfx_click)
		GameState.hud_mode = 0
		GameState.save_profile()
		_show_toast("Интерфейс: Включён")
	))
	_settings_hitboxes.add_child(_make_hitbox(0.71, 0.80, 0.84, 0.90, func():
		_play_sfx(_sfx_click)
		GameState.hud_mode = 1
		GameState.save_profile()
		_show_toast("Интерфейс: Только киллфид")
	))
	_settings_hitboxes.add_child(_make_hitbox(0.85, 0.80, 0.98, 0.90, func():
		_play_sfx(_sfx_click)
		GameState.hud_mode = 2
		GameState.save_profile()
		_show_toast("Интерфейс: Отключён")
	))

func _switch_tab(idx: int, play_sound: bool) -> void:
	if play_sound:
		_play_sfx(_sfx_tab)
	_active_tab = idx
	_screen_tex.texture = load(SCREEN_PATHS[idx])
	_lobby_vp_container.visible = (idx == 0)
	_home_hitboxes.visible = (idx == 0)
	_inv_hitboxes.visible = (idx == 1)
	_clan_profile_layer.visible = (idx == 4)
	_settings_hitboxes.visible = (idx == 5)

# ================= MODE SELECT OVERLAY (IMG_1232) =================
func _build_mode_overlay() -> void:
	_mode_overlay = Control.new()
	_mode_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mode_overlay.visible = false
	add_child(_mode_overlay)

	var bg := TextureRect.new()
	bg.texture = load("res://assets/screens/screen_mode.jpg")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	_mode_overlay.add_child(bg)

	# Back arrow "<" top-left
	_mode_overlay.add_child(_make_hitbox(0.03, 0.02, 0.09, 0.11, func():
		_play_sfx(_sfx_click)
		_mode_overlay.visible = false
	))

	# Mode cards hitboxes
	var mode_boxes: Array = [
		["Командный Бой", 0.135, 0.135, 0.385, 0.355],
		["Обезвреживание", 0.395, 0.135, 0.640, 0.355],
		["Соревновательный", 0.135, 0.375, 0.300, 0.855],
		["Союзники", 0.305, 0.375, 0.470, 0.855],
		["Дуэль", 0.475, 0.375, 0.640, 0.855],
		["Дуэль 2x2", 0.648, 0.135, 0.818, 0.855],
		["Изоляция", 0.825, 0.135, 0.995, 0.855],
	]
	for mb in mode_boxes:
		var m_name: String = mb[0]
		_mode_overlay.add_child(_make_hitbox(mb[1], mb[2], mb[3], mb[4], func():
			_play_sfx(_sfx_click)
			GameState.selected_mode = m_name
			GameState.save_profile()
			_show_toast("Режим: %s" % m_name)
		))

	# "ВЫБРАТЬ РЕЖИМ" button bottom-right
	_mode_overlay.add_child(_make_hitbox(0.82, 0.88, 0.99, 0.98, func():
		_play_sfx(_sfx_click)
		_mode_overlay.visible = false
	))

# ================= NICKNAME & AVATAR MODALS =================
func _build_nick_modal() -> void:
	_nick_modal = PanelContainer.new()
	_nick_modal.set_anchors_preset(Control.PRESET_CENTER)
	_nick_modal.offset_left = -210
	_nick_modal.offset_top = -95
	_nick_modal.offset_right = 210
	_nick_modal.offset_bottom = 95
	_nick_modal.visible = false
	add_child(_nick_modal)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	_nick_modal.add_child(vb)

	var lbl := Label.new()
	lbl.text = "ИЗМЕНИТЬ НИКНЕЙМ"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 18)
	vb.add_child(lbl)

	_nick_input = LineEdit.new()
	_nick_input.max_length = 16
	_nick_input.placeholder_text = "Введите ник..."
	vb.add_child(_nick_input)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	vb.add_child(hb)
	var cancel := Button.new()
	cancel.text = "ОТМЕНА"
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(func():
		_play_sfx(_sfx_click)
		_nick_modal.visible = false
	)
	hb.add_child(cancel)
	var save := Button.new()
	save.text = "СОХРАНИТЬ"
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save.pressed.connect(func():
		_play_sfx(_sfx_click)
		var n: String = _nick_input.text.strip_edges()
		if not n.is_empty():
			GameState.player_name = n
			GameState.save_profile()
			_refresh_profile_ui()
		_nick_modal.visible = false
	)
	hb.add_child(save)

func _build_avatar_modal() -> void:
	_avatar_modal = PanelContainer.new()
	_avatar_modal.set_anchors_preset(Control.PRESET_CENTER)
	_avatar_modal.offset_left = -280
	_avatar_modal.offset_top = -150
	_avatar_modal.offset_right = 280
	_avatar_modal.offset_bottom = 150
	_avatar_modal.visible = false
	add_child(_avatar_modal)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	_avatar_modal.add_child(vb)

	var lbl := Label.new()
	lbl.text = "ВЫБЕРИТЕ ИКОНКУ ПРОФИЛЯ"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 18)
	vb.add_child(lbl)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	vb.add_child(grid)

	for i in range(GameState.AVATAR_PATHS.size()):
		var b := Button.new()
		b.custom_minimum_size = Vector2(96, 96)
		var tr := TextureRect.new()
		tr.texture = load(GameState.AVATAR_PATHS[i])
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(tr)
		var idx: int = i
		b.pressed.connect(func():
			_play_sfx(_sfx_click)
			GameState.avatar_index = idx
			GameState.save_profile()
			_refresh_profile_ui()
			_avatar_modal.visible = false
		)
		grid.add_child(b)

	var close_b := Button.new()
	close_b.text = "ЗАКРЫТЬ"
	close_b.pressed.connect(func():
		_play_sfx(_sfx_click)
		_avatar_modal.visible = false
	)
	vb.add_child(close_b)

func _refresh_profile_ui() -> void:
	var av_tex: Texture2D = load(GameState.get_avatar_path())
	if _home_avatar:
		_home_avatar.texture = av_tex
	if _clan_self_avatar:
		_clan_self_avatar.texture = av_tex
	if _home_nick_lbl:
		_home_nick_lbl.text = "%s %s" % [GameState.clan_tag, GameState.player_name]
	if _clan_self_nick_lbl:
		_clan_self_nick_lbl.text = "%s %s" % [GameState.clan_tag, GameState.player_name]

# ================= MATCHMAKING & MATCH FOUND =================
func _start_matchmaking() -> void:
	if _is_searching:
		return
	_play_sfx(_sfx_play)
	_is_searching = true
	_search_elapsed = 0.0
	_search_triggered_found = false
	_match_bar.visible = true

func _build_match_found_overlay() -> void:
	_match_found_overlay = ColorRect.new()
	_match_found_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_match_found_overlay.color = Color(0.06, 0.08, 0.12, 0.98)
	_match_found_overlay.visible = false
	add_child(_match_found_overlay)

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_CENTER)
	vb.offset_left = -320
	vb.offset_top = -220
	vb.offset_right = 320
	vb.offset_bottom = 220
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 12)
	_match_found_overlay.add_child(vb)

	var t1 := Label.new()
	t1.text = "ИГРА НАЙДЕНА"
	t1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t1.add_theme_font_size_override("font_size", 32)
	t1.add_theme_color_override("font_color", Color.WHITE)
	vb.add_child(t1)

	_match_found_sub = Label.new()
	_match_found_sub.text = "Командный Бой: SandYards"
	_match_found_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_match_found_sub.add_theme_font_size_override("font_size", 20)
	_match_found_sub.add_theme_color_override("font_color", Color(0.95, 0.62, 0.18))
	vb.add_child(_match_found_sub)

	var info := Label.new()
	info.text = "Регион: Швеция, Стокгольм    |    Пинг: 24 мс"
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_theme_font_size_override("font_size", 14)
	info.add_theme_color_override("font_color", Color(0.75, 0.80, 0.86))
	vb.add_child(info)

	# CS2-style SandYards tactical radar plan
	var plan_tr := TextureRect.new()
	plan_tr.texture = load("res://assets/icons/sandyards_plan.png")
	plan_tr.custom_minimum_size = Vector2(460, 260)
	plan_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plan_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	vb.add_child(plan_tr)

	var load_lbl := Label.new()
	load_lbl.text = "Загрузка карты SandYards..."
	load_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	load_lbl.add_theme_font_size_override("font_size", 16)
	load_lbl.add_theme_color_override("font_color", Color(0.85, 0.90, 0.96))
	vb.add_child(load_lbl)

func _show_match_found() -> void:
	_is_searching = false
	_match_bar.visible = false
	_match_found_sub.text = "%s: %s" % [GameState.selected_mode, GameState.selected_map]
	_match_found_overlay.visible = true
	_play_sfx(_sfx_found)
	get_tree().create_timer(2.2).timeout.connect(func():
		get_tree().change_scene_to_file("res://scenes/SandYards.tscn")
	)

func _build_toast() -> void:
	_toast_lbl = Label.new()
	_toast_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_toast_lbl.offset_top = -48
	_toast_lbl.offset_bottom = -12
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_size_override("font_size", 16)
	_toast_lbl.add_theme_color_override("font_color", Color(0.95, 0.95, 0.98))
	_toast_lbl.visible = false
	add_child(_toast_lbl)

func _show_toast(msg: String) -> void:
	_toast_lbl.text = msg
	_toast_lbl.visible = true
	get_tree().create_timer(1.6).timeout.connect(func():
		if is_instance_valid(_toast_lbl):
			_toast_lbl.visible = false
	)
