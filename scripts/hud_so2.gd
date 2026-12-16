class_name HudSO2
extends CanvasLayer

signal fire_pressed(active: bool)
signal scope_toggled(scoped: bool)
signal jump_pressed()
signal crouch_toggled(crouching: bool)
signal reload_pressed()
signal inspect_pressed()
signal buy_item_requested(item_id: String)
signal pause_to_menu()

var move_vec: Vector2 = Vector2.ZERO
var look_delta: Vector2 = Vector2.ZERO

var _joy_touch_idx: int = -1
var _joy_center: Vector2 = Vector2.ZERO
var _joy_radius: float = 78.0
var _look_touch_idx: int = -1
var _scoped: bool = false
var _crouching: bool = false
var _paused: bool = false
var _shop_open: bool = false

var _joy_root: Control
var _joy_knob: ColorRect
var _ammo_label: Label
var _hp_label: Label
var _armor_label: Label
var _money_lbl: Label
var _shop_btn: Button
var _ct_score_lbl: Label
var _t_score_lbl: Label
var _timer_lbl: Label
var _fps_lbl: Label
var _killfeed_box: VBoxContainer
var _crosshair_tex: TextureRect
var _crosshair_spread: float = 1.0
var _damage_flash: ColorRect
var _respawn_panel: PanelContainer
var _respawn_lbl: Label
var _pause_panel: PanelContainer
var _shop_panel: PanelContainer
var _shop_balance_lbl: Label
var _shop_item_btns: Dictionary = {}
var _kill_badge_lbl: Label
var _minimap: SO2Minimap

class SO2Minimap extends Control:
	var player_pos: Vector3 = Vector3.ZERO
	var player_yaw: float = 0.0
	var player_team: String = "CT"
	var radar_dots: Array[Dictionary] = [] # {pos: Vector3, team: String}

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.48
		draw_circle(c, r, Color(0.08, 0.10, 0.14, 0.76))
		draw_arc(c, r, 0.0, TAU, 48, Color(0.65, 0.72, 0.82, 0.55), 1.8)
		draw_arc(c, r * 0.55, 0.0, TAU, 36, Color(0.45, 0.52, 0.62, 0.25), 1.0)
		var cone := PackedVector2Array([
			c,
			c + Vector2(-r * 0.42, -r * 0.82),
			c + Vector2(r * 0.42, -r * 0.82)
		])
		draw_colored_polygon(cone, Color(1.0, 1.0, 1.0, 0.18))

		var scale_m: float = r / 42.0
		var cy: float = cos(player_yaw)
		var sy: float = sin(player_yaw)
		for d in radar_dots:
			var dp: Vector3 = d["pos"] - player_pos
			var rx: float = (dp.x * cy - dp.z * sy) * scale_m
			var ry: float = (dp.x * sy + dp.z * cy) * scale_m
			var pt := Vector2(rx, ry)
			if pt.length() > r - 5.0:
				pt = pt.normalized() * (r - 5.0)
			var is_ally: bool = d["team"] == player_team
			var dot_col: Color = Color(0.28, 0.68, 1.0, 0.95) if is_ally else Color(1.0, 0.24, 0.22, 0.95)
			draw_circle(c + pt, 4.2, dot_col)

		draw_circle(c, 4.6, Color(1.0, 1.0, 1.0, 1.0))

func _ready() -> void:
	layer = 10
	_build_ui()

func _tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null

func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Damage red flash
	_damage_flash = ColorRect.new()
	_damage_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_damage_flash.color = Color(0.85, 0.08, 0.08, 0.0)
	_damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_damage_flash)

	# Center dynamic crosshair
	_crosshair_tex = TextureRect.new()
	_crosshair_tex.texture = _tex("res://assets/hud/hud_crosshair.png")
	_crosshair_tex.custom_minimum_size = Vector2(34, 34)
	_crosshair_tex.size = Vector2(34, 34)
	_crosshair_tex.pivot_offset = Vector2(17, 17)
	_crosshair_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_crosshair_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_crosshair_tex.modulate = Color(0.25, 1.0, 0.35, 0.92)
	_crosshair_tex.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair_tex.position = Vector2(-17, -17)
	_crosshair_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_crosshair_tex)

	# TOP-LEFT: Killfeed + Money & Shop Button
	_killfeed_box = VBoxContainer.new()
	_killfeed_box.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_killfeed_box.position = Vector2(18, 16)
	_killfeed_box.custom_minimum_size = Vector2(310, 0)
	_killfeed_box.add_theme_constant_override("separation", 4)
	_killfeed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_killfeed_box)

	var shop_bar := HBoxContainer.new()
	shop_bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
	shop_bar.position = Vector2(18, 138)
	shop_bar.add_theme_constant_override("separation", 10)
	root.add_child(shop_bar)

	_money_lbl = Label.new()
	_money_lbl.text = "$ 16000"
	_money_lbl.add_theme_font_size_override("font_size", 20)
	_money_lbl.add_theme_color_override("font_color", Color(0.38, 0.95, 0.45))
	var sb_m := StyleBoxFlat.new()
	sb_m.bg_color = Color(0.06, 0.08, 0.12, 0.78)
	sb_m.set_corner_radius_all(4)
	sb_m.content_margin_left = 10
	sb_m.content_margin_right = 10
	sb_m.content_margin_top = 4
	sb_m.content_margin_bottom = 4
	_money_lbl.add_theme_stylebox_override("normal", sb_m)
	shop_bar.add_child(_money_lbl)

	_shop_btn = Button.new()
	_shop_btn.text = "МАГАЗИН"
	_shop_btn.custom_minimum_size = Vector2(118, 36)
	_shop_btn.add_theme_font_size_override("font_size", 15)
	var sb_sb := StyleBoxFlat.new()
	sb_sb.bg_color = Color(0.18, 0.52, 0.88, 0.92)
	sb_sb.set_corner_radius_all(4)
	_shop_btn.add_theme_stylebox_override("normal", sb_sb)
	_shop_btn.pressed.connect(_toggle_shop)
	shop_bar.add_child(_shop_btn)

	# TOP-CENTER: Team Avatars + Score + Timer
	var top_bar := HBoxContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	top_bar.offset_top = 10
	top_bar.offset_bottom = 52
	top_bar.add_theme_constant_override("separation", 6)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_bar)

	for i in range(3):
		var av := ColorRect.new()
		av.custom_minimum_size = Vector2(22, 26)
		av.color = Color(0.24, 0.56, 0.92, 0.85)
		top_bar.add_child(av)

	var mid_box := VBoxContainer.new()
	mid_box.add_theme_constant_override("separation", 1)
	top_bar.add_child(mid_box)

	_timer_lbl = Label.new()
	_timer_lbl.text = "05:00"
	_timer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_lbl.add_theme_font_size_override("font_size", 14)
	_timer_lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98))
	mid_box.add_child(_timer_lbl)

	var score_hb := HBoxContainer.new()
	score_hb.add_theme_constant_override("separation", 6)
	mid_box.add_child(score_hb)

	_ct_score_lbl = _make_score_chip("0", Color(0.18, 0.45, 0.85, 0.84))
	_t_score_lbl = _make_score_chip("0", Color(0.85, 0.52, 0.14, 0.84))
	score_hb.add_child(_ct_score_lbl)
	score_hb.add_child(_t_score_lbl)

	for i in range(3):
		var av_t := ColorRect.new()
		av_t.custom_minimum_size = Vector2(22, 26)
		av_t.color = Color(0.92, 0.56, 0.18, 0.85)
		top_bar.add_child(av_t)

	# TOP-RIGHT: Circular Minimap + Pause/Chat/Scoreboard + Secondary Pistol Slot
	_minimap = SO2Minimap.new()
	_minimap.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_minimap.position = Vector2(-188, 12)
	_minimap.custom_minimum_size = Vector2(124, 124)
	_minimap.size = Vector2(124, 124)
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_minimap)

	var right_icons := VBoxContainer.new()
	right_icons.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	right_icons.position = Vector2(-54, 12)
	right_icons.add_theme_constant_override("separation", 6)
	root.add_child(right_icons)

	var pause_btn := _make_icon_btn("res://assets/hud/hud_pause.png", Vector2(36, 36))
	pause_btn.pressed.connect(_toggle_pause)
	right_icons.add_child(pause_btn)

	var chat_btn := _make_icon_btn("res://assets/hud/hud_chat.png", Vector2(32, 32))
	right_icons.add_child(chat_btn)

	var sb_btn := _make_icon_btn("res://assets/hud/hud_scoreboard.png", Vector2(32, 32))
	right_icons.add_child(sb_btn)

	var pistol_tex := TextureRect.new()
	pistol_tex.texture = _tex("res://assets/hud/slot_secondary_pistol.png")
	pistol_tex.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pistol_tex.position = Vector2(-176, 144)
	pistol_tex.custom_minimum_size = Vector2(128, 42)
	pistol_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pistol_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pistol_tex.modulate = Color(1, 1, 1, 0.85)
	pistol_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(pistol_tex)

	# BOTTOM-LEFT: Virtual Joystick + FPS counter
	_joy_root = Control.new()
	_joy_root.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_joy_root.position = Vector2(54, -220)
	_joy_root.custom_minimum_size = Vector2(160, 160)
	_joy_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_joy_root)

	var joy_bg := TextureRect.new()
	joy_bg.texture = _tex("res://assets/hud/hud_joystick.png")
	joy_bg.custom_minimum_size = Vector2(160, 160)
	joy_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	joy_bg.modulate = Color(1, 1, 1, 0.85)
	joy_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_root.add_child(joy_bg)

	_joy_knob = ColorRect.new()
	_joy_knob.color = Color(0.95, 0.96, 1.0, 0.48)
	_joy_knob.custom_minimum_size = Vector2(44, 44)
	_joy_knob.size = Vector2(44, 44)
	_joy_knob.position = Vector2(58, 58)
	_joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_root.add_child(_joy_knob)

	_fps_lbl = Label.new()
	_fps_lbl.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_fps_lbl.position = Vector2(16, -28)
	_fps_lbl.text = "FPS 60"
	_fps_lbl.add_theme_font_size_override("font_size", 13)
	_fps_lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92, 0.72))
	root.add_child(_fps_lbl)

	# BOTTOM-CENTER: Kill Badge + HP/Armor + Ammo
	_kill_badge_lbl = Label.new()
	_kill_badge_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_kill_badge_lbl.offset_top = -92
	_kill_badge_lbl.offset_bottom = -64
	_kill_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_kill_badge_lbl.text = ""
	_kill_badge_lbl.add_theme_font_size_override("font_size", 16)
	_kill_badge_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.30))
	_kill_badge_lbl.modulate.a = 0.0
	root.add_child(_kill_badge_lbl)

	var bottom_bar := HBoxContainer.new()
	bottom_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom_bar.offset_top = -54
	bottom_bar.offset_bottom = -14
	bottom_bar.add_theme_constant_override("separation", 36)
	bottom_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom_bar)

	_hp_label = Label.new()
	_hp_label.text = "+ 100"
	_hp_label.add_theme_font_size_override("font_size", 26)
	_hp_label.add_theme_color_override("font_color", Color(0.42, 0.76, 1.0))
	bottom_bar.add_child(_hp_label)

	_armor_label = Label.new()
	_armor_label.text = "🛡 100"
	_armor_label.add_theme_font_size_override("font_size", 22)
	_armor_label.add_theme_color_override("font_color", Color(0.75, 0.88, 1.0))
	bottom_bar.add_child(_armor_label)

	_ammo_label = Label.new()
	_ammo_label.text = "30 | 90"
	_ammo_label.add_theme_font_size_override("font_size", 26)
	_ammo_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	bottom_bar.add_child(_ammo_label)

	# BOTTOM-RIGHT: Standoff 2 buttons + Primary M4 slot + Inspect button
	var fire_main := _make_icon_btn("res://assets/hud/hud_fire_main.png", Vector2(114, 114))
	fire_main.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	fire_main.position = Vector2(-280, -182)
	fire_main.button_down.connect(func(): fire_pressed.emit(true))
	fire_main.button_up.connect(func(): fire_pressed.emit(false))
	root.add_child(fire_main)

	var fire_red := _make_icon_btn("res://assets/hud/hud_fire_red.png", Vector2(76, 76))
	fire_red.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	fire_red.position = Vector2(-188, -254)
	fire_red.button_down.connect(func(): fire_pressed.emit(true))
	fire_red.button_up.connect(func(): fire_pressed.emit(false))
	root.add_child(fire_red)

	var scope_btn := _make_icon_btn("res://assets/hud/hud_scope_aim.png", Vector2(78, 78))
	scope_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	scope_btn.position = Vector2(-374, -206)
	scope_btn.pressed.connect(func():
		_scoped = not _scoped
		scope_toggled.emit(_scoped)
	)
	root.add_child(scope_btn)

	var jump_btn := _make_icon_btn("res://assets/hud/hud_jump.png", Vector2(84, 84))
	jump_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	jump_btn.position = Vector2(-112, -204)
	jump_btn.pressed.connect(func(): jump_pressed.emit())
	root.add_child(jump_btn)

	var crouch_btn := _make_icon_btn("res://assets/hud/hud_crouch.png", Vector2(80, 80))
	crouch_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	crouch_btn.position = Vector2(-122, -104)
	crouch_btn.pressed.connect(func():
		_crouching = not _crouching
		crouch_toggled.emit(_crouching)
	)
	root.add_child(crouch_btn)

	var reload_btn := _make_icon_btn("res://assets/hud/hud_reload.png", Vector2(64, 64))
	reload_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	reload_btn.position = Vector2(-240, -76)
	reload_btn.pressed.connect(func(): reload_pressed.emit())
	root.add_child(reload_btn)

	var inspect_btn := Button.new()
	inspect_btn.text = "ОСМОТР"
	inspect_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	inspect_btn.position = Vector2(-336, -68)
	inspect_btn.custom_minimum_size = Vector2(84, 34)
	inspect_btn.add_theme_font_size_override("font_size", 12)
	var sb_ins := StyleBoxFlat.new()
	sb_ins.bg_color = Color(0.10, 0.14, 0.20, 0.72)
	sb_ins.set_corner_radius_all(4)
	inspect_btn.add_theme_stylebox_override("normal", sb_ins)
	inspect_btn.pressed.connect(func(): inspect_pressed.emit())
	root.add_child(inspect_btn)

	var rifle_tex := TextureRect.new()
	rifle_tex.texture = _tex("res://assets/hud/slot_primary_rifle.png")
	rifle_tex.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	rifle_tex.position = Vector2(-180, -328)
	rifle_tex.custom_minimum_size = Vector2(156, 48)
	rifle_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rifle_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rifle_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(rifle_tex)

	# In-Match Buy Menu Overlay
	_build_shop_panel(root)

	# Respawn banner
	_respawn_panel = PanelContainer.new()
	_respawn_panel.set_anchors_preset(Control.PRESET_CENTER)
	_respawn_panel.custom_minimum_size = Vector2(440, 84)
	_respawn_panel.position = Vector2(-220, -42)
	_respawn_panel.visible = false
	var sb_resp := StyleBoxFlat.new()
	sb_resp.bg_color = Color(0.08, 0.09, 0.12, 0.86)
	sb_resp.border_color = Color(0.95, 0.25, 0.22, 0.9)
	sb_resp.set_border_width_all(2)
	_respawn_panel.add_theme_stylebox_override("panel", sb_resp)
	root.add_child(_respawn_panel)

	_respawn_lbl = Label.new()
	_respawn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_respawn_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_respawn_lbl.add_theme_font_size_override("font_size", 22)
	_respawn_panel.add_child(_respawn_lbl)

	# Pause overlay
	_pause_panel = PanelContainer.new()
	_pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	_pause_panel.custom_minimum_size = Vector2(360, 200)
	_pause_panel.position = Vector2(-180, -100)
	_pause_panel.visible = false
	var sb_p := StyleBoxFlat.new()
	sb_p.bg_color = Color(0.08, 0.10, 0.14, 0.94)
	sb_p.border_color = Color(0.95, 0.65, 0.18, 0.9)
	sb_p.set_border_width_all(2)
	_pause_panel.add_theme_stylebox_override("panel", sb_p)
	root.add_child(_pause_panel)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 14)
	pv.alignment = BoxContainer.ALIGNMENT_CENTER
	_pause_panel.add_child(pv)

	var p_title := Label.new()
	p_title.text = "ПАУЗА — COUNTERSTAND2"
	p_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p_title.add_theme_font_size_override("font_size", 20)
	pv.add_child(p_title)

	var btn_res := Button.new()
	btn_res.text = "ПРОДОЛЖИТЬ"
	btn_res.custom_minimum_size = Vector2(240, 44)
	btn_res.pressed.connect(_toggle_pause)
	pv.add_child(btn_res)

	var btn_exit := Button.new()
	btn_exit.text = "ВЫЙТИ В МЕНЮ"
	btn_exit.custom_minimum_size = Vector2(240, 44)
	btn_exit.pressed.connect(func():
		get_tree().paused = false
		pause_to_menu.emit()
	)
	pv.add_child(btn_exit)

func _build_shop_panel(root: Control) -> void:
	_shop_panel = PanelContainer.new()
	_shop_panel.set_anchors_preset(Control.PRESET_CENTER)
	_shop_panel.custom_minimum_size = Vector2(560, 395)
	_shop_panel.position = Vector2(-280, -198)
	_shop_panel.visible = false
	var sb_sh := StyleBoxFlat.new()
	sb_sh.bg_color = Color(0.07, 0.09, 0.13, 0.95)
	sb_sh.border_color = Color(0.24, 0.62, 0.98, 0.92)
	sb_sh.set_border_width_all(2)
	sb_sh.set_corner_radius_all(8)
	sb_sh.content_margin_left = 18
	sb_sh.content_margin_right = 18
	sb_sh.content_margin_top = 14
	sb_sh.content_margin_bottom = 14
	_shop_panel.add_theme_stylebox_override("panel", sb_sh)
	root.add_child(_shop_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	_shop_panel.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)

	var title := Label.new()
	title.text = "МАГАЗИН ОРУЖИЯ"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color.WHITE)
	hdr.add_child(title)

	_shop_balance_lbl = Label.new()
	_shop_balance_lbl.text = "$ 16000"
	_shop_balance_lbl.add_theme_font_size_override("font_size", 22)
	_shop_balance_lbl.add_theme_color_override("font_color", Color(0.38, 0.95, 0.45))
	hdr.add_child(_shop_balance_lbl)

	var items := [
		{"id": "m4_gucci", "name": "M4 \"Gucci\" (Анимированная)", "desc": "Штурмовая винтовка • 30/90", "price": 3100},
		{"id": "rifle_fpv", "name": "Tactical Rifle (Тактическая)", "desc": "Перчатки + анимации • 30/90", "price": 3500},
		{"id": "akm_fpv", "name": "AKM Assault Rifle (Анимированный)", "desc": "Мощный урон • 30/90", "price": 2700},
		{"id": "armor", "name": "Бронежилет + Шлем (100)", "desc": "Полное восстановление брони", "price": 1000},
		{"id": "ammo", "name": "Боезапас (30 / 90)", "desc": "Полные магазины для текущего оружия", "price": 300},
	]
	for it in items:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		vb.add_child(row)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)

		var nm := Label.new()
		nm.text = it["name"]
		nm.add_theme_font_size_override("font_size", 17)
		nm.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
		info.add_child(nm)

		var ds := Label.new()
		ds.text = it["desc"]
		ds.add_theme_font_size_override("font_size", 13)
		ds.add_theme_color_override("font_color", Color(0.65, 0.72, 0.82))
		info.add_child(ds)

		var btn := Button.new()
		btn.text = "$ %d" % it["price"]
		btn.custom_minimum_size = Vector2(140, 42)
		btn.add_theme_font_size_override("font_size", 15)
		var item_id: String = it["id"]
		btn.pressed.connect(func(): buy_item_requested.emit(item_id))
		row.add_child(btn)
		_shop_item_btns[item_id] = btn

	var close_btn := Button.new()
	close_btn.text = "ЗАКРЫТЬ"
	close_btn.custom_minimum_size = Vector2(0, 40)
	close_btn.pressed.connect(_toggle_shop)
	vb.add_child(close_btn)

func _toggle_shop() -> void:
	_shop_open = not _shop_open
	_shop_panel.visible = _shop_open
	if _shop_open:
		move_vec = Vector2.ZERO
		_joy_touch_idx = -1
		_look_touch_idx = -1
		fire_pressed.emit(false)

func update_shop_state(money: int, current_weapon: String, owned: Dictionary) -> void:
	_money_lbl.text = "$ %d" % money
	_shop_balance_lbl.text = "$ %d" % money
	var prices := {"m4_gucci": 3100, "rifle_fpv": 3500, "akm_fpv": 2700}
	for wid in ["m4_gucci", "rifle_fpv", "akm_fpv"]:
		if _shop_item_btns.has(wid):
			var b: Button = _shop_item_btns[wid]
			var p: int = prices[wid]
			if current_weapon == wid:
				b.text = "В РУКАХ"
				b.disabled = true
			elif owned.get(wid, false):
				b.text = "ВЫБРАТЬ"
				b.disabled = false
			else:
				b.text = "$ %d" % p
				b.disabled = money < p

func _process(delta: float) -> void:
	_fps_lbl.text = "FPS %d" % Engine.get_frames_per_second()
	_crosshair_spread = lerpf(_crosshair_spread, 1.0, delta * 12.0)
	_crosshair_tex.scale = Vector2(_crosshair_spread, _crosshair_spread)

func pulse_crosshair() -> void:
	_crosshair_spread = 1.55

func show_kill_badge(is_headshot: bool) -> void:
	_kill_badge_lbl.text = "☠ HEADSHOT (+$300)" if is_headshot else "☠ SINGLE KILL (+$300)"
	_kill_badge_lbl.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(1.4)
	tw.tween_property(_kill_badge_lbl, "modulate:a", 0.0, 0.4)

func update_minimap(p_pos: Vector3, p_yaw: float, p_team: String, dots: Array[Dictionary]) -> void:
	_minimap.player_pos = p_pos
	_minimap.player_yaw = p_yaw
	_minimap.player_team = p_team
	_minimap.radar_dots = dots
	_minimap.queue_redraw()

func _make_score_chip(txt: String, col: Color) -> Label:
	var l := Label.new()
	l.text = "  " + txt + "  "
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", Color.WHITE)
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(3)
	l.add_theme_stylebox_override("normal", sb)
	return l

func _make_icon_btn(tex_path: String, min_sz: Vector2) -> TextureButton:
	var b := TextureButton.new()
	b.texture_normal = _tex(tex_path)
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	b.custom_minimum_size = min_sz
	b.size = min_sz
	b.modulate = Color(1, 1, 1, 0.92)
	return b

func _toggle_pause() -> void:
	_paused = not _paused
	_pause_panel.visible = _paused

func _input(event: InputEvent) -> void:
	if _paused or _shop_open:
		return
	var vp_w: float = get_viewport().get_visible_rect().size.x
	if event is InputEventScreenTouch:
		var ev: InputEventScreenTouch = event as InputEventScreenTouch
		var pos: Vector2 = ev.position
		if ev.pressed:
			var joy_rect := Rect2(_joy_root.global_position - Vector2(36, 36), _joy_root.size + Vector2(72, 72))
			if _joy_touch_idx == -1 and joy_rect.has_point(pos):
				_joy_touch_idx = ev.index
				_joy_center = _joy_root.global_position + _joy_root.size * 0.5
				_update_joy(pos)
			elif _look_touch_idx == -1 and pos.x > vp_w * 0.35:
				_look_touch_idx = ev.index
		else:
			if ev.index == _joy_touch_idx:
				_joy_touch_idx = -1
				move_vec = Vector2.ZERO
				_joy_knob.position = Vector2(58, 58)
			elif ev.index == _look_touch_idx:
				_look_touch_idx = -1
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event as InputEventScreenDrag
		if drag.index == _joy_touch_idx:
			_update_joy(drag.position)
		elif drag.index == _look_touch_idx:
			look_delta += drag.relative

func _update_joy(pos: Vector2) -> void:
	var delta: Vector2 = pos - _joy_center
	if delta.length() > _joy_radius:
		delta = delta.normalized() * _joy_radius
	move_vec = delta / _joy_radius
	_joy_knob.position = Vector2(58, 58) + delta * 0.65

func update_vitals(hp: int, armor: int) -> void:
	_hp_label.text = "+ %d" % maxi(hp, 0)
	_armor_label.text = "🛡 %d" % maxi(armor, 0)

func update_ammo(mag: int, reserve: int, reloading: bool) -> void:
	_ammo_label.text = "ПЕРЕЗАРЯДКА..." if reloading else ("%d | %d" % [mag, reserve])

func update_scores(ct: int, t: int, sec_left: int) -> void:
	_ct_score_lbl.text = "  %d  " % ct
	_t_score_lbl.text = "  %d  " % t
	var m: int = sec_left / 60
	var s: int = sec_left % 60
	_timer_lbl.text = "%02d:%02d" % [m, s]

func flash_damage() -> void:
	_damage_flash.color.a = 0.42
	var tw := create_tween()
	tw.tween_property(_damage_flash, "color:a", 0.0, 0.25)

func show_death(killer_name: String) -> void:
	_respawn_lbl.text = "ВАС УБИЛ %s\nВозрождение через 3 сек..." % killer_name
	_respawn_panel.visible = true

func hide_death() -> void:
	_respawn_panel.visible = false

func add_killfeed(killer_name: String, killer_team: String, victim_name: String, victim_team: String, is_headshot: bool) -> void:
	var row := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.12, 0.72)
	sb.border_color = Color(0.92, 0.24, 0.20, 0.85) if is_headshot else Color(0.28, 0.34, 0.42, 0.45)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	row.add_theme_stylebox_override("panel", sb)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	row.add_child(hb)

	var col_ct := Color(0.42, 0.76, 1.0)
	var col_t := Color(1.0, 0.68, 0.25)

	var k_lbl := Label.new()
	k_lbl.text = " " + killer_name
	k_lbl.add_theme_font_size_override("font_size", 14)
	k_lbl.add_theme_color_override("font_color", col_ct if killer_team == "CT" else col_t)
	hb.add_child(k_lbl)

	var w_tex := TextureRect.new()
	w_tex.texture = _tex("res://assets/hud/slot_primary_rifle.png")
	w_tex.custom_minimum_size = Vector2(48, 18)
	w_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	w_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(w_tex)

	if is_headshot:
		var hs_lbl := Label.new()
		hs_lbl.text = "⌖"
		hs_lbl.add_theme_font_size_override("font_size", 15)
		hs_lbl.add_theme_color_override("font_color", Color(1.0, 0.25, 0.22))
		hb.add_child(hs_lbl)

	var v_lbl := Label.new()
	v_lbl.text = victim_name + " "
	v_lbl.add_theme_font_size_override("font_size", 14)
	v_lbl.add_theme_color_override("font_color", col_ct if victim_team == "CT" else col_t)
	hb.add_child(v_lbl)

	_killfeed_box.add_child(row)
	if _killfeed_box.get_child_count() > 5:
		_killfeed_box.get_child(0).queue_free()

	var tw := create_tween()
	tw.tween_interval(4.5)
	tw.tween_property(row, "modulate:a", 0.0, 0.45)
	tw.tween_callback(row.queue_free)
