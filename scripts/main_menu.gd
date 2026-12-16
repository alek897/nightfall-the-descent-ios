extends Control

# Audio
var _sfx_tab: AudioStreamPlayer
var _sfx_click: AudioStreamPlayer
var _sfx_play: AudioStreamPlayer
var _sfx_found: AudioStreamPlayer

# 3D Lobby
var _lobby_vp_container: SubViewportContainer
var _lobby_char_root: Node3D
var _ct_model: Node3D
var _t_model: Node3D

# Navigation & Panels
var _tab_btns: Array[Button] = []
var _panels: Array[Control] = []
var _dim_bg: ColorRect
var _active_tab: int = 0

# Currency labels
var _silver_lbl: Label
var _gold_lbl: Label

# Profile UI (synced with GameState)
var _home_avatar: TextureRect
var _home_nick_lbl: Label
var _clan_self_avatar: TextureRect
var _clan_self_nick_lbl: Label
var _agent_side_lbl: Label

# Modals & Matchmaking
var _nick_modal: PanelContainer
var _nick_input: LineEdit
var _avatar_modal: PanelContainer
var _mode_overlay: Control
var _match_bar: PanelContainer
var _match_timer_lbl: Label
var _match_found_overlay: Control
var _match_found_sub: Label
var _mode_btn_lbl: Label

var _is_searching: bool = false
var _search_elapsed: float = 0.0
var _search_triggered_found: bool = false

const COL_BG := Color(0.08, 0.10, 0.13, 0.96)
const COL_RAIL := Color(0.09, 0.11, 0.14, 0.95)
const COL_CARD := Color(0.14, 0.17, 0.21, 0.92)
const COL_BLUE_BTN := Color(0.45, 0.56, 0.78, 1.0)
const COL_GREEN := Color(0.24, 0.74, 0.24, 1.0)

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_setup_audio()
	_build_3d_lobby()
	_build_ui()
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

func _build_3d_lobby() -> void:
	var bg_base := ColorRect.new()
	bg_base.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_base.color = Color(0.11, 0.15, 0.19, 1.0)
	add_child(bg_base)

	_lobby_vp_container = SubViewportContainer.new()
	_lobby_vp_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lobby_vp_container.stretch = true
	add_child(_lobby_vp_container)

	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.size = Vector2i(1280, 720)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_lobby_vp_container.add_child(vp)

	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 1.32, 2.35)
	cam.rotation_degrees = Vector3(-5.0, 0.0, 0.0)
	cam.fov = 40.0
	vp.add_child(cam)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.84, 0.96)
	e.ambient_light_energy = 0.85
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
	_lobby_char_root.rotation_degrees = Vector3(0.0, 14.0, 0.0)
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

	# Dim overlay used on non-Home tabs
	_dim_bg = ColorRect.new()
	_dim_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim_bg.color = Color(0.08, 0.11, 0.15, 0.88)
	_dim_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim_bg.visible = false
	add_child(_dim_bg)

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
	if _agent_side_lbl:
		_agent_side_lbl.text = "АГЕНТ: СПЕЦНАЗ (CT)" if is_ct else "АГЕНТ: ТЕРРОРИСТЫ (T)"

func _process(delta: float) -> void:
	if _lobby_char_root and _active_tab == 0:
		_lobby_char_root.rotation_degrees.y = 14.0 + sin(Time.get_ticks_msec() * 0.0012) * 5.0

	if _is_searching:
		_search_elapsed += delta
		var secs: int = int(_search_elapsed)
		if _match_timer_lbl:
			_match_timer_lbl.text = "00:%02d" % secs
		if _search_elapsed >= 2.6 and not _search_triggered_found:
			_search_triggered_found = true
			_show_match_found()

func _build_ui() -> void:
	# Left navigation rail
	var rail := PanelContainer.new()
	rail.position = Vector2(0, 0)
	rail.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	rail.offset_right = 88
	var r_sb := StyleBoxFlat.new()
	r_sb.bg_color = COL_RAIL
	rail.add_theme_stylebox_override("panel", r_sb)
	add_child(rail)

	var rail_vb := VBoxContainer.new()
	rail_vb.add_theme_constant_override("separation", 6)
	rail.add_child(rail_vb)

	var tab_icons: Array[String] = ["▶", "🔫", "🪙", "🛒", "🛡", "⚙"]
	var tab_tips: Array[String] = ["Главная", "Инвентарь", "Магазин", "Рынок", "Клан", "Настройки"]
	for i in range(tab_icons.size()):
		var btn := Button.new()
		btn.text = tab_icons[i]
		btn.tooltip_text = tab_tips[i]
		btn.custom_minimum_size = Vector2(88, 66)
		btn.add_theme_font_size_override("font_size", 24)
		var idx: int = i
		btn.pressed.connect(func(): _switch_tab(idx, true))
		rail_vb.add_child(btn)
		_tab_btns.append(btn)

	var rail_spacer := Control.new()
	rail_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail_vb.add_child(rail_spacer)

	var chat_btn := Button.new()
	chat_btn.text = "💬"
	chat_btn.custom_minimum_size = Vector2(88, 60)
	chat_btn.add_theme_font_size_override("font_size", 22)
	chat_btn.pressed.connect(func(): _switch_tab(4, true))
	rail_vb.add_child(chat_btn)

	# Top-right currency bar (visible across all tabs)
	var cur_hb := HBoxContainer.new()
	cur_hb.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	cur_hb.position = Vector2(-310, 14)
	cur_hb.custom_minimum_size = Vector2(290, 38)
	cur_hb.add_theme_constant_override("separation", 10)
	add_child(cur_hb)

	_silver_lbl = _make_currency_pill(cur_hb, "C %d" % GameState.silver_coins, Color(0.32, 0.42, 0.56, 0.9))
	_gold_lbl = _make_currency_pill(cur_hb, "G %.2f" % GameState.gold_coins, Color(0.68, 0.50, 0.16, 0.92))

	# Build 6 tab panels
	_panels.append(_build_home_tab())
	_panels.append(_build_inventory_tab())
	_panels.append(_build_shop_tab())
	_panels.append(_build_market_tab())
	_panels.append(_build_clan_tab())
	_panels.append(_build_settings_tab())

	for p in _panels:
		add_child(p)

	# Overlays
	_build_mode_overlay()
	_build_nick_modal()
	_build_avatar_modal()
	_build_match_found_overlay()

func _make_currency_pill(parent: HBoxContainer, txt: String, bg: Color) -> Label:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	pc.add_theme_stylebox_override("panel", sb)
	parent.add_child(pc)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	pc.add_child(hb)

	var lbl := Label.new()
	lbl.text = txt
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	hb.add_child(lbl)

	var plus := Label.new()
	plus.text = "+"
	plus.add_theme_font_size_override("font_size", 18)
	plus.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))
	hb.add_child(plus)
	return lbl

func _make_tab_root() -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.offset_left = 96
	c.offset_top = 10
	c.offset_right = -14
	c.offset_bottom = -10
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

func _switch_tab(idx: int, play_sound: bool) -> void:
	if play_sound:
		_play_sfx(_sfx_tab)
	_active_tab = idx
	_dim_bg.visible = (idx != 0)
	_lobby_vp_container.visible = (idx == 0)
	for i in range(_panels.size()):
		_panels[i].visible = (i == idx)
	for i in range(_tab_btns.size()):
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.24, 0.29, 0.36, 0.95) if i == idx else Color(0, 0, 0, 0)
		_tab_btns[i].add_theme_stylebox_override("normal", sb)
		_tab_btns[i].add_theme_stylebox_override("hover", sb)
		_tab_btns[i].add_theme_stylebox_override("pressed", sb)

# ================= TAB 0: HOME =================
func _build_home_tab() -> Control:
	var root := _make_tab_root()

	# Left Column: Profile + Friends + Bottom Buttons
	var left_vb := VBoxContainer.new()
	left_vb.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left_vb.offset_right = 275
	left_vb.add_theme_constant_override("separation", 10)
	root.add_child(left_vb)

	# Profile Card
	var prof_pc := PanelContainer.new()
	var p_sb := StyleBoxFlat.new()
	p_sb.bg_color = Color(0.11, 0.14, 0.18, 0.86)
	p_sb.set_corner_radius_all(4)
	p_sb.content_margin_left = 10
	p_sb.content_margin_right = 10
	p_sb.content_margin_top = 10
	p_sb.content_margin_bottom = 10
	prof_pc.add_theme_stylebox_override("panel", p_sb)
	left_vb.add_child(prof_pc)

	var prof_hb := HBoxContainer.new()
	prof_hb.add_theme_constant_override("separation", 10)
	prof_pc.add_child(prof_hb)

	var av_btn := Button.new()
	av_btn.custom_minimum_size = Vector2(64, 64)
	av_btn.tooltip_text = "Сменить иконку профиля"
	av_btn.pressed.connect(func():
		_play_sfx(_sfx_click)
		_avatar_modal.visible = true
	)
	prof_hb.add_child(av_btn)

	_home_avatar = TextureRect.new()
	_home_avatar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_home_avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_home_avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_home_avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	av_btn.add_child(_home_avatar)

	var p_info := VBoxContainer.new()
	p_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p_info.add_theme_constant_override("separation", 4)
	prof_hb.add_child(p_info)

	var nick_row := HBoxContainer.new()
	nick_row.add_theme_constant_override("separation", 6)
	p_info.add_child(nick_row)

	_home_nick_lbl = Label.new()
	_home_nick_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_home_nick_lbl.add_theme_font_size_override("font_size", 16)
	_home_nick_lbl.add_theme_color_override("font_color", Color.WHITE)
	nick_row.add_child(_home_nick_lbl)

	var edit_nick_btn := Button.new()
	edit_nick_btn.text = "✎"
	edit_nick_btn.custom_minimum_size = Vector2(28, 26)
	edit_nick_btn.pressed.connect(func():
		_play_sfx(_sfx_click)
		_nick_input.text = GameState.player_name
		_nick_modal.visible = true
		_nick_input.grab_focus()
	)
	nick_row.add_child(edit_nick_btn)

	var lvl_lbl := Label.new()
	lvl_lbl.text = "LVL 121  |  1712 / 8260 XP"
	lvl_lbl.add_theme_font_size_override("font_size", 12)
	lvl_lbl.add_theme_color_override("font_color", Color(0.95, 0.78, 0.34))
	p_info.add_child(lvl_lbl)

	var xp_bar := ProgressBar.new()
	xp_bar.value = 21
	xp_bar.show_percentage = false
	xp_bar.custom_minimum_size = Vector2(0, 6)
	p_info.add_child(xp_bar)

	# Friends Panel
	var fr_pc := PanelContainer.new()
	fr_pc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fr_pc.add_theme_stylebox_override("panel", p_sb)
	left_vb.add_child(fr_pc)

	var fr_vb := VBoxContainer.new()
	fr_vb.add_theme_constant_override("separation", 6)
	fr_pc.add_child(fr_vb)

	var fr_hdr := Label.new()
	fr_hdr.text = "👥 Мои друзья  +189"
	fr_hdr.add_theme_font_size_override("font_size", 15)
	fr_hdr.add_theme_color_override("font_color", Color(0.88, 0.92, 0.96))
	fr_vb.add_child(fr_hdr)

	var fr_scroll := ScrollContainer.new()
	fr_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fr_vb.add_child(fr_scroll)

	var fr_list := VBoxContainer.new()
	fr_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fr_list.add_theme_constant_override("separation", 5)
	fr_scroll.add_child(fr_list)

	var friends_data: Array = [
		["[26011] V8-Turbo C...", "Недавно", "res://assets/menu/avatar_2.jpg"],
		["кот", "Недавно", "res://assets/menu/avatar_3.jpg"],
		["ШАмАН", "Недавно", "res://assets/menu/avatar_4.jpg"],
		["кукушка", "5 д. назад", "res://assets/menu/avatar_5.jpg"],
		["[RGGQD] _LegenDa_", "7 д. назад", "res://assets/menu/clan_logo.jpg"],
		["[xlsIs] Pers1k", "16 д. назад", "res://assets/icons/avatar_cs2.jpg"],
	]
	for fd in friends_data:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		fr_list.add_child(row)
		var av := TextureRect.new()
		av.texture = load(fd[2])
		av.custom_minimum_size = Vector2(32, 32)
		av.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		row.add_child(av)
		var tv := VBoxContainer.new()
		tv.add_theme_constant_override("separation", 0)
		row.add_child(tv)
		var nl := Label.new()
		nl.text = fd[0]
		nl.add_theme_font_size_override("font_size", 13)
		tv.add_child(nl)
		var sl := Label.new()
		sl.text = fd[1]
		sl.add_theme_font_size_override("font_size", 11)
		sl.add_theme_color_override("font_color", Color(0.62, 0.68, 0.75))
		tv.add_child(sl)

	var find_fr := Button.new()
	find_fr.text = "+ Найти друзей"
	find_fr.custom_minimum_size = Vector2(0, 34)
	find_fr.pressed.connect(func(): _play_sfx(_sfx_click))
	fr_vb.add_child(find_fr)

	# Bottom-left Leaders / DLC
	var btm_hb := HBoxContainer.new()
	btm_hb.add_theme_constant_override("separation", 10)
	left_vb.add_child(btm_hb)
	for bt in ["🏆 ЛИДЕРЫ", "☁ DLC"]:
		var b := Button.new()
		b.text = bt
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 38)
		b.pressed.connect(func(): _play_sfx(_sfx_click))
		btm_hb.add_child(b)

	# Right Column: Promos + Mode Select + Play
	var right_vb := VBoxContainer.new()
	right_vb.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	right_vb.offset_left = -265
	right_vb.offset_top = 62
	right_vb.add_theme_constant_override("separation", 8)
	root.add_child(right_vb)

	var p_mkt := _make_img_banner("res://assets/menu/promo_market.jpg", 94)
	p_mkt.pressed.connect(func(): _switch_tab(3, true))
	right_vb.add_child(p_mkt)

	var ev_hb := HBoxContainer.new()
	ev_hb.add_theme_constant_override("separation", 6)
	right_vb.add_child(ev_hb)
	for et in ["СОБЫТИЯ", "COMMANDER PASS"]:
		var eb := Button.new()
		eb.text = et
		eb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		eb.custom_minimum_size = Vector2(0, 56)
		eb.add_theme_font_size_override("font_size", 12)
		eb.pressed.connect(func(): _play_sfx(_sfx_click))
		ev_hb.add_child(eb)

	var p_shp := _make_img_banner("res://assets/menu/promo_shop.jpg", 94)
	p_shp.pressed.connect(func(): _switch_tab(2, true))
	right_vb.add_child(p_shp)

	var r_sp := Control.new()
	r_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_vb.add_child(r_sp)

	var mode_btn := Button.new()
	mode_btn.custom_minimum_size = Vector2(0, 44)
	var m_sb := StyleBoxFlat.new()
	m_sb.bg_color = Color(0.14, 0.17, 0.22, 0.94)
	mode_btn.add_theme_stylebox_override("normal", m_sb)
	mode_btn.pressed.connect(func():
		_play_sfx(_sfx_click)
		_mode_overlay.visible = true
	)
	right_vb.add_child(mode_btn)

	_mode_btn_lbl = Label.new()
	_mode_btn_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mode_btn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mode_btn_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_mode_btn_lbl.text = "ВЫБЕРИТЕ РЕЖИМ  (%s)" % GameState.selected_mode.to_upper()
	_mode_btn_lbl.add_theme_font_size_override("font_size", 13)
	mode_btn.add_child(_mode_btn_lbl)

	# Matchmaking bar (hidden until ИГРАТЬ pressed)
	_match_bar = PanelContainer.new()
	_match_bar.visible = false
	var mb_sb := StyleBoxFlat.new()
	mb_sb.bg_color = Color(0.12, 0.15, 0.20, 0.96)
	_match_bar.add_theme_stylebox_override("panel", mb_sb)
	right_vb.add_child(_match_bar)

	var mb_hb := HBoxContainer.new()
	mb_hb.add_theme_constant_override("separation", 10)
	_match_bar.add_child(mb_hb)
	_match_timer_lbl = Label.new()
	_match_timer_lbl.text = "00:00"
	_match_timer_lbl.add_theme_font_size_override("font_size", 18)
	mb_hb.add_child(_match_timer_lbl)
	var cancel_btn := Button.new()
	cancel_btn.text = "ОТМЕНА"
	cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_btn.custom_minimum_size = Vector2(0, 46)
	cancel_btn.pressed.connect(func():
		_play_sfx(_sfx_click)
		_is_searching = false
		_match_bar.visible = false
	)
	mb_hb.add_child(cancel_btn)

	var play_btn := Button.new()
	play_btn.text = "ИГРАТЬ"
	play_btn.custom_minimum_size = Vector2(0, 62)
	play_btn.add_theme_font_size_override("font_size", 24)
	var g_sb := StyleBoxFlat.new()
	g_sb.bg_color = COL_GREEN
	play_btn.add_theme_stylebox_override("normal", g_sb)
	play_btn.add_theme_stylebox_override("hover", g_sb)
	play_btn.pressed.connect(_start_matchmaking)
	right_vb.add_child(play_btn)

	return root

func _make_img_banner(tex_path: String, h: int) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, h)
	var tr := TextureRect.new()
	tr.texture = load(tex_path)
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(tr)
	return b

# ================= TAB 1: INVENTORY =================
func _build_inventory_tab() -> Control:
	var root := _make_tab_root()
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 10)
	root.add_child(vb)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	vb.add_child(top)
	var title := Label.new()
	title.text = "ИНВЕНТАРЬ"
	title.add_theme_font_size_override("font_size", 24)
	top.add_child(title)

	var agent_btn := Button.new()
	agent_btn.custom_minimum_size = Vector2(260, 40)
	agent_btn.pressed.connect(func():
		_play_sfx(_sfx_click)
		GameState.player_team = "T" if GameState.player_team == "CT" else "CT"
		GameState.save_profile()
		_refresh_lobby_agent()
	)
	top.add_child(agent_btn)
	_agent_side_lbl = Label.new()
	_agent_side_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_agent_side_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_agent_side_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_agent_side_lbl.add_theme_font_size_override("font_size", 14)
	agent_btn.add_child(_agent_side_lbl)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(sc)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(grid)

	var items: Array = [
		["Legendary Fragment", "res://assets/menu/inv_frag_leg.jpg", Color(0.82, 0.16, 0.62)],
		["Epic Fragment", "res://assets/menu/inv_frag_epic.jpg", Color(0.54, 0.18, 0.85)],
		["Rare Fragment", "res://assets/menu/inv_frag_rare.jpg", Color(0.14, 0.38, 0.88)],
		["Uncommon Fragment", "res://assets/menu/inv_frag_unc.jpg", Color(0.24, 0.64, 0.88)],
		["Sting \"Arcane Surge\"", "res://assets/menu/inv_sting.jpg", Color(0.78, 0.12, 0.16)],
		["Mantis \"Eclipse\"", "res://assets/menu/inv_mantis.jpg", Color(0.78, 0.12, 0.16)],
		["Gloves \"Utility\"", "res://assets/menu/inv_gloves_ut.jpg", Color(0.78, 0.12, 0.16)],
		["Gloves \"Spray\"", "res://assets/menu/inv_gloves_sp.jpg", Color(0.78, 0.12, 0.16)],
		["Smoke \"Kiri\"", "res://assets/menu/inv_smoke.jpg", Color(0.82, 0.16, 0.62)],
		["SPAS \"Glide\"", "res://assets/menu/inv_spas.jpg", Color(0.78, 0.12, 0.16)],
		["M16 \"Raiva\"", "res://assets/menu/inv_m16.jpg", Color(0.78, 0.12, 0.16)],
		["AKR \"Tag King\"", "res://assets/menu/inv_akr.jpg", Color(0.78, 0.12, 0.16)],
		["M4 \"Samurai\"", "res://assets/menu/inv_m4.jpg", Color(0.78, 0.12, 0.16)],
		["Desert Eagle \"Venator\"", "res://assets/menu/inv_deagle.jpg", Color(0.78, 0.12, 0.16)],
	]
	for it in items:
		var card := Button.new()
		card.custom_minimum_size = Vector2(205, 138)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tr := TextureRect.new()
		tr.texture = load(it[1])
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(tr)
		var bar := ColorRect.new()
		bar.color = it[2]
		bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		bar.offset_top = -5
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(bar)
		var item_name: String = it[0]
		card.pressed.connect(func():
			_play_sfx(_sfx_click)
			GameState.equipped_skin = item_name
		)
		grid.add_child(card)
	return root

# ================= TAB 2: SHOP =================
func _build_shop_tab() -> Control:
	var root := _make_tab_root()
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 12)
	root.add_child(vb)

	var hdr := Label.new()
	hdr.text = "МАГАЗИН    |    GOLD"
	hdr.add_theme_font_size_override("font_size", 22)
	vb.add_child(hdr)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(grid)

	var shop_items: Array = [
		"res://assets/menu/shop_div_case.jpg",
		"res://assets/menu/shop_val_case.jpg",
		"res://assets/menu/shop_dyn_case.jpg",
		"res://assets/menu/shop_cham_case.jpg",
		"res://assets/menu/shop_div_crate.jpg",
		"res://assets/menu/shop_val_crate.jpg",
		"res://assets/menu/shop_dyn_crate.jpg",
		"res://assets/menu/shop_cham_box.jpg",
	]
	for sp_path in shop_items:
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var tr := TextureRect.new()
		tr.texture = load(sp_path)
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(tr)
		btn.pressed.connect(func(): _play_sfx(_sfx_click))
		grid.add_child(btn)
	return root

# ================= TAB 3: MARKET =================
func _build_market_tab() -> Control:
	var root := _make_tab_root()
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 12)
	root.add_child(vb)

	var hdr := Label.new()
	hdr.text = "РЫНОК    |    МОИ ЗАПРОСЫ    |    ИСТОРИЯ"
	hdr.add_theme_font_size_override("font_size", 22)
	vb.add_child(hdr)

	var hb := HBoxContainer.new()
	hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hb.add_theme_constant_override("separation", 14)
	vb.add_child(hb)

	var left_sort := VBoxContainer.new()
	left_sort.custom_minimum_size = Vector2(210, 0)
	left_sort.add_theme_constant_override("separation", 8)
	hb.add_child(left_sort)
	for st in ["Сортировать по:", "Редкости", "Цене", "Фильтр"]:
		var b := Button.new()
		b.text = st
		b.custom_minimum_size = Vector2(0, 40)
		b.pressed.connect(func(): _play_sfx(_sfx_click))
		left_sort.add_child(b)

	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hb.add_child(sc)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	sc.add_child(grid)

	var mkt_items: Array = [
		["TEC-9 \"Disguise\"", "G 13.80", "4450 шт.", "res://assets/menu/inv_spas.jpg"],
		["Desert Eagle \"Orochi\"", "G 200.00", "419 шт.", "res://assets/menu/inv_deagle.jpg"],
		["M4 \"Retro Film\"", "G 23.40", "651 шт.", "res://assets/menu/inv_m4.jpg"],
		["AKR \"Tag King\"", "G 489.99", "2748 шт.", "res://assets/menu/inv_akr.jpg"],
		["M16 \"Raiva\"", "G 145.00", "812 шт.", "res://assets/menu/inv_m16.jpg"],
		["Sting \"Arcane Surge\"", "G 1490.00", "112 шт.", "res://assets/menu/inv_sting.jpg"],
		["Gloves \"Spray\"", "G 980.00", "210 шт.", "res://assets/menu/inv_gloves_sp.jpg"],
		["Mantis \"Eclipse\"", "G 1850.00", "76 шт.", "res://assets/menu/inv_mantis.jpg"],
	]
	for mi in mkt_items:
		var pc := PanelContainer.new()
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sb := StyleBoxFlat.new()
		sb.bg_color = COL_CARD
		pc.add_theme_stylebox_override("panel", sb)
		grid.add_child(pc)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 4)
		pc.add_child(cv)
		var tr := TextureRect.new()
		tr.texture = load(mi[3])
		tr.custom_minimum_size = Vector2(0, 100)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		cv.add_child(tr)
		var nl := Label.new()
		nl.text = mi[0]
		nl.add_theme_font_size_override("font_size", 13)
		cv.add_child(nl)
		var pl := Label.new()
		pl.text = "%s   (%s)" % [mi[1], mi[2]]
		pl.add_theme_font_size_override("font_size", 13)
		pl.add_theme_color_override("font_color", Color(0.95, 0.78, 0.25))
		cv.add_child(pl)
	return root

# ================= TAB 4: CLAN =================
func _build_clan_tab() -> Control:
	var root := _make_tab_root()
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 10)
	root.add_child(vb)

	var hdr := Label.new()
	hdr.text = "КЛАН    |    УПРАВЛЕНИЕ    |    ПОИСК КЛАНА    |    ЗАПРОСЫ"
	hdr.add_theme_font_size_override("font_size", 20)
	vb.add_child(hdr)

	var hb := HBoxContainer.new()
	hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hb.add_theme_constant_override("separation", 12)
	vb.add_child(hb)

	# Left Clan Badge
	var left_pc := PanelContainer.new()
	left_pc.custom_minimum_size = Vector2(210, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_CARD
	left_pc.add_theme_stylebox_override("panel", sb)
	hb.add_child(left_pc)
	var lvb := VBoxContainer.new()
	lvb.alignment = BoxContainer.ALIGNMENT_CENTER
	lvb.add_theme_constant_override("separation", 10)
	left_pc.add_child(lvb)
	var clogo := TextureRect.new()
	clogo.texture = load("res://assets/menu/clan_logo.jpg")
	clogo.custom_minimum_size = Vector2(150, 150)
	clogo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	clogo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	lvb.add_child(clogo)
	var cname := Label.new()
	cname.text = "[RGGQD]\nLEOS_YT"
	cname.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cname.add_theme_font_size_override("font_size", 18)
	lvb.add_child(cname)

	# Center Members
	var mid_pc := PanelContainer.new()
	mid_pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_pc.add_theme_stylebox_override("panel", sb)
	hb.add_child(mid_pc)
	var mvb := VBoxContainer.new()
	mvb.add_theme_constant_override("separation", 8)
	mid_pc.add_child(mvb)

	var self_row := HBoxContainer.new()
	self_row.add_theme_constant_override("separation", 10)
	mvb.add_child(self_row)
	_clan_self_avatar = TextureRect.new()
	_clan_self_avatar.custom_minimum_size = Vector2(44, 44)
	_clan_self_avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	self_row.add_child(_clan_self_avatar)
	_clan_self_nick_lbl = Label.new()
	_clan_self_nick_lbl.add_theme_font_size_override("font_size", 16)
	_clan_self_nick_lbl.add_theme_color_override("font_color", Color(0.55, 0.92, 0.55))
	self_row.add_child(_clan_self_nick_lbl)

	var clan_members: Array = [
		"[RGGQD] _LegenDa_  (7д. назад)",
		"[RGGQD] GiNtExX  (Не в сети)",
		"[RGGQD] GoRloVol  (Не в сети)",
		"[RGGQD] Sexy69 music YT  (Не в сети)",
	]
	for cm in clan_members:
		var r := HBoxContainer.new()
		mvb.add_child(r)
		var lbl := Label.new()
		lbl.text = cm
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(lbl)
		var inv := Button.new()
		inv.text = "+ ПРИГЛАСИТЬ"
		inv.pressed.connect(func(): _play_sfx(_sfx_click))
		r.add_child(inv)

	# Right Clan Chat
	var chat_pc := PanelContainer.new()
	chat_pc.custom_minimum_size = Vector2(260, 0)
	chat_pc.add_theme_stylebox_override("panel", sb)
	hb.add_child(chat_pc)
	var cvb := VBoxContainer.new()
	chat_pc.add_child(cvb)
	var chat_log := VBoxContainer.new()
	chat_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cvb.add_child(chat_log)
	var empty_lbl := Label.new()
	empty_lbl.text = "Список пуст"
	empty_lbl.add_theme_color_override("font_color", Color(0.6, 0.65, 0.7))
	chat_log.add_child(empty_lbl)
	var inp_hb := HBoxContainer.new()
	cvb.add_child(inp_hb)
	var chat_inp := LineEdit.new()
	chat_inp.placeholder_text = "Написать сообщение..."
	chat_inp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inp_hb.add_child(chat_inp)
	var send_b := Button.new()
	send_b.text = "➤"
	send_b.pressed.connect(func():
		_play_sfx(_sfx_click)
		var t: String = chat_inp.text.strip_edges()
		if not t.is_empty():
			empty_lbl.visible = false
			var msg := Label.new()
			msg.text = "%s: %s" % [GameState.player_name, t]
			msg.autowrap_mode = TextServer.AUTOWRAP_WORD
			chat_log.add_child(msg)
			chat_inp.text = ""
	)
	inp_hb.add_child(send_b)
	return root

# ================= TAB 5: SETTINGS =================
func _build_settings_tab() -> Control:
	var root := _make_tab_root()
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 12)
	root.add_child(vb)

	var hdr := Label.new()
	hdr.text = "ИГРА    |    ВИДЕО    |    УПРАВЛЕНИЕ    |    ЗВУК"
	hdr.add_theme_font_size_override("font_size", 22)
	vb.add_child(hdr)

	var pc := PanelContainer.new()
	pc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_CARD
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	pc.add_theme_stylebox_override("panel", sb)
	vb.add_child(pc)

	var svb := VBoxContainer.new()
	svb.add_theme_constant_override("separation", 16)
	pc.add_child(svb)

	# Sensitivity
	var s_hb := HBoxContainer.new()
	svb.add_child(s_hb)
	var s_lbl := Label.new()
	s_lbl.text = "Чувствительность прицела: %.2f" % GameState.look_sensitivity
	s_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s_hb.add_child(s_lbl)
	var s_sl := HSlider.new()
	s_sl.min_value = 0.3
	s_sl.max_value = 3.0
	s_sl.step = 0.05
	s_sl.value = GameState.look_sensitivity
	s_sl.custom_minimum_size = Vector2(280, 28)
	s_sl.value_changed.connect(func(v: float):
		GameState.look_sensitivity = v
		s_lbl.text = "Чувствительность прицела: %.2f" % v
	)
	s_hb.add_child(s_sl)

	# Sound volume
	var v_hb := HBoxContainer.new()
	svb.add_child(v_hb)
	var v_lbl := Label.new()
	v_lbl.text = "Громкость звука: %d%%" % int(GameState.sound_volume * 100)
	v_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v_hb.add_child(v_lbl)
	var v_sl := HSlider.new()
	v_sl.min_value = 0.0
	v_sl.max_value = 1.0
	v_sl.step = 0.05
	v_sl.value = GameState.sound_volume
	v_sl.custom_minimum_size = Vector2(280, 28)
	v_sl.value_changed.connect(func(v: float):
		GameState.sound_volume = v
		v_lbl.text = "Громкость звука: %d%%" % int(v * 100)
		_apply_audio_volume()
	)
	v_hb.add_child(v_sl)

	# Viewmodel
	var vm_hb := HBoxContainer.new()
	svb.add_child(vm_hb)
	var vm_lbl := Label.new()
	vm_lbl.text = "Вид рук и оружия"
	vm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vm_hb.add_child(vm_lbl)
	var b_std := Button.new()
	b_std.text = "СТАНДАРТНЫЙ"
	b_std.custom_minimum_size = Vector2(150, 38)
	b_std.pressed.connect(func():
		_play_sfx(_sfx_click)
		GameState.viewmodel_classic = false
	)
	vm_hb.add_child(b_std)
	var b_cls := Button.new()
	b_cls.text = "КЛАССИЧЕСКИЙ"
	b_cls.custom_minimum_size = Vector2(150, 38)
	b_cls.pressed.connect(func():
		_play_sfx(_sfx_click)
		GameState.viewmodel_classic = true
	)
	vm_hb.add_child(b_cls)

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	svb.add_child(sp)

	var apply_hb := HBoxContainer.new()
	svb.add_child(apply_hb)
	var def_b := Button.new()
	def_b.text = "ПО УМОЛЧАНИЮ"
	def_b.custom_minimum_size = Vector2(180, 42)
	def_b.pressed.connect(func():
		_play_sfx(_sfx_click)
		GameState.look_sensitivity = 1.15
		GameState.sound_volume = 1.0
		s_sl.value = 1.15
		v_sl.value = 1.0
		GameState.save_profile()
	)
	apply_hb.add_child(def_b)
	var asp := Control.new()
	asp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	apply_hb.add_child(asp)
	var app_b := Button.new()
	app_b.text = "ПРИМЕНИТЬ"
	app_b.custom_minimum_size = Vector2(180, 42)
	app_b.pressed.connect(func():
		_play_sfx(_sfx_click)
		GameState.save_profile()
	)
	apply_hb.add_child(app_b)
	return root

# ================= MODE SELECTION OVERLAY =================
func _build_mode_overlay() -> void:
	_mode_overlay = ColorRect.new()
	_mode_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mode_overlay.color = Color(0.07, 0.09, 0.13, 0.96)
	_mode_overlay.visible = false
	add_child(_mode_overlay)

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 24
	vb.offset_top = 18
	vb.offset_right = -24
	vb.offset_bottom = -18
	vb.add_theme_constant_override("separation", 12)
	_mode_overlay.add_child(vb)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	vb.add_child(top)
	var back := Button.new()
	back.text = "◀"
	back.custom_minimum_size = Vector2(44, 40)
	back.pressed.connect(func():
		_play_sfx(_sfx_click)
		_mode_overlay.visible = false
	)
	top.add_child(back)
	var title := Label.new()
	title.text = "ВЫБЕРИТЕ РЕЖИМ"
	title.add_theme_font_size_override("font_size", 24)
	top.add_child(title)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	vb.add_child(grid)

	var modes: Array = [
		["Командный Бой", "res://assets/menu/mode_tdm.jpg"],
		["Обезвреживание", "res://assets/menu/mode_def.jpg"],
		["Соревновательный", "res://assets/menu/mode_comp.jpg"],
		["Союзники", "res://assets/menu/mode_ally.jpg"],
		["Дуэль", "res://assets/menu/mode_duel.jpg"],
		["Дуэль 2x2", "res://assets/menu/mode_duel2.jpg"],
		["Изоляция", "res://assets/menu/mode_iso.jpg"],
	]
	for md in modes:
		var mb := Button.new()
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mb.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var tr := TextureRect.new()
		tr.texture = load(md[1])
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mb.add_child(tr)
		var m_name: String = md[0]
		mb.pressed.connect(func():
			_play_sfx(_sfx_click)
			GameState.selected_mode = m_name
			GameState.save_profile()
			_mode_btn_lbl.text = "ВЫБЕРИТЕ РЕЖИМ  (%s)" % m_name.to_upper()
			_mode_overlay.visible = false
		)
		grid.add_child(mb)

	var btm := HBoxContainer.new()
	vb.add_child(btm)
	var map_lbl := Label.new()
	map_lbl.text = "КАРТА: SandYards (CS2 Radar Ready)"
	map_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btm.add_child(map_lbl)
	var ok_b := Button.new()
	ok_b.text = "ВЫБРАТЬ РЕЖИМ"
	ok_b.custom_minimum_size = Vector2(210, 46)
	ok_b.pressed.connect(func():
		_play_sfx(_sfx_click)
		_mode_overlay.visible = false
	)
	btm.add_child(ok_b)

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
	_nick_input.max_length = 18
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
		_clan_self_nick_lbl.text = "%s %s   • В игре" % [GameState.clan_tag, GameState.player_name]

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
