extends CanvasLayer
class_name TouchHUD

## Safe-Area-aware iPhone landscape multitouch HUD for New York Crimes (GTA 6 style).
## - Left floating virtual joystick (light tilt = walk, full tilt = run)
## - Right half free-look swipe zone (independent touch finger index!)
## - Context-sensitive action buttons (normal / aim / cover)
## - Hold weapon button -> Weapon Wheel with slow-motion (Engine.time_scale = 0.25)
## - Top camera controls: 3 distances, cinematic, look-back (hold), settings drawer
## - First-person optical scope reticle overlay & hitmarker

var alex: AlexController = null
var cam_rig: GTA6Camera = null
var settings: CameraSettings = null
var graphics: GraphicsManager = null

# Multitouch finger tracking
var _joy_finger: int = -1
var _joy_origin: Vector2 = Vector2.ZERO
var _joy_vec: Vector2 = Vector2.ZERO
var _look_finger: int = -1
var _look_last: Vector2 = Vector2.ZERO
const JOY_RADIUS := 62.0

# Floating joystick visuals
var _joy_base: Panel = null
var _joy_knob: Panel = null

# Context button groups
var _normal_group: Control = null
var _aim_group: Control = null
var _cover_group: Control = null

# HUD elements
var _hp_bar: ProgressBar = null
var _stam_bar: ProgressBar = null
var _ammo_lbl: Label = null
var _prompt_lbl: Label = null
var _dist_btn: Button = null
var _cine_btn: Button = null
var _weapon_btn: Button = null
var _wheel_panel: Control = null
var _settings_panel: PanelContainer = null
var _scope_overlay: Control = null
var _reticle: Label = null
var _hitmarker_timer: float = 0.0
var _weapon_hold_t: float = 0.0
var _weapon_held: bool = false

func set_graphics(p_gfx: GraphicsManager) -> void:
	graphics = p_gfx

func setup(p_alex: AlexController, p_cam: GTA6Camera, p_settings: CameraSettings) -> void:
	alex = p_alex
	cam_rig = p_cam
	settings = p_settings

func _ready() -> void:
	layer = 10
	var sx := _safe_x()
	var sb := _safe_bottom()

	_build_joystick_visuals()
	_build_top_bar(sx)
	_build_stats(sx)
	_build_context_buttons(sx, sb)
	_build_weapon_wheel()
	_build_settings_panel(sx)
	_build_reticle_and_scope()

	if alex != null:
		alex.state_changed.connect(_on_state_changed)
		alex.stats_changed.connect(_on_stats_changed)
		alex.hit_confirmed.connect(_on_hit_confirmed)
		alex.action_prompt_changed.connect(func(txt: String) -> void:
			if _prompt_lbl != null:
				_prompt_lbl.text = txt
				_prompt_lbl.visible = txt != ""
		)

func _build_joystick_visuals() -> void:
	_joy_base = Panel.new()
	_joy_base.size = Vector2(JOY_RADIUS * 2.0, JOY_RADIUS * 2.0)
	_joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_base.visible = false
	var bs := StyleBoxFlat.new()
	bs.bg_color = Color(0.08, 0.10, 0.16, 0.34)
	bs.border_color = Color(1.0, 1.0, 1.0, 0.45)
	bs.border_width_left = 2
	bs.border_width_right = 2
	bs.border_width_top = 2
	bs.border_width_bottom = 2
	bs.corner_radius_top_left = int(JOY_RADIUS)
	bs.corner_radius_top_right = int(JOY_RADIUS)
	bs.corner_radius_bottom_left = int(JOY_RADIUS)
	bs.corner_radius_bottom_right = int(JOY_RADIUS)
	_joy_base.add_theme_stylebox_override("panel", bs)
	add_child(_joy_base)

	_joy_knob = Panel.new()
	_joy_knob.size = Vector2(44, 44)
	_joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_knob.visible = false
	var ks := StyleBoxFlat.new()
	ks.bg_color = Color(0.95, 0.96, 1.0, 0.72)
	ks.corner_radius_top_left = 22
	ks.corner_radius_top_right = 22
	ks.corner_radius_bottom_left = 22
	ks.corner_radius_bottom_right = 22
	_joy_knob.add_theme_stylebox_override("panel", ks)
	add_child(_joy_knob)

func _make_btn(label: String, pos: Vector2, sz: Vector2, anchor_br: bool = false) -> Button:
	var b := Button.new()
	b.text = label
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 11)
	if anchor_br:
		b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		b.offset_left = pos.x
		b.offset_top = pos.y
		b.offset_right = pos.x + sz.x
		b.offset_bottom = pos.y + sz.y
	else:
		b.position = pos
		b.size = sz
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.06, 0.08, 0.14, 0.68)
	st.border_color = Color(0.90, 0.94, 1.0, 0.35)
	st.border_width_left = 1
	st.border_width_right = 1
	st.border_width_top = 1
	st.border_width_bottom = 1
	st.corner_radius_top_left = int(sz.y * 0.42)
	st.corner_radius_top_right = int(sz.y * 0.42)
	st.corner_radius_bottom_left = int(sz.y * 0.42)
	st.corner_radius_bottom_right = int(sz.y * 0.42)
	b.add_theme_stylebox_override("normal", st)
	return b

func _build_top_bar(sx: float) -> void:
	var hb := HBoxContainer.new()
	hb.position = Vector2(sx, 14)
	hb.add_theme_constant_override("separation", 6)
	add_child(hb)

	_dist_btn = _make_btn("КАМ: СРЕД", Vector2.ZERO, Vector2(88, 30))
	_dist_btn.custom_minimum_size = Vector2(88, 30)
	_dist_btn.pressed.connect(func() -> void:
		if cam_rig != null:
			_dist_btn.text = "КАМ: " + cam_rig.cycle_distance()
	)
	hb.add_child(_dist_btn)

	_cine_btn = _make_btn("КИНО", Vector2.ZERO, Vector2(60, 30))
	_cine_btn.custom_minimum_size = Vector2(60, 30)
	_cine_btn.pressed.connect(func() -> void:
		if cam_rig != null:
			var on := cam_rig.toggle_cinematic()
			_cine_btn.text = "СТОП" if on else "КИНО"
	)
	hb.add_child(_cine_btn)

	var back_btn := _make_btn("НАЗАД", Vector2.ZERO, Vector2(66, 30))
	back_btn.custom_minimum_size = Vector2(66, 30)
	back_btn.button_down.connect(func() -> void:
		if cam_rig != null:
			cam_rig.set_look_back(true)
	)
	back_btn.button_up.connect(func() -> void:
		if cam_rig != null:
			cam_rig.set_look_back(false)
	)
	hb.add_child(back_btn)

	var set_btn := _make_btn("НАСТ", Vector2.ZERO, Vector2(56, 30))
	set_btn.custom_minimum_size = Vector2(56, 30)
	set_btn.pressed.connect(func() -> void:
		if _settings_panel != null:
			_settings_panel.visible = not _settings_panel.visible
	)
	hb.add_child(set_btn)

	# Weapon hold button on top-right
	_weapon_btn = _make_btn("ОРУЖИЕ", Vector2(-(sx + 102), 14), Vector2(102, 34))
	_weapon_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_weapon_btn.offset_left = -(sx + 102)
	_weapon_btn.offset_right = -sx
	_weapon_btn.offset_top = 14
	_weapon_btn.offset_bottom = 48
	_weapon_btn.button_down.connect(func() -> void:
		_weapon_held = true
		_weapon_hold_t = 0.0
	)
	_weapon_btn.button_up.connect(func() -> void:
		if _weapon_held and _weapon_hold_t < 0.28 and alex != null:
			alex.set_weapon((alex.weapon_id + 1) % 3)
		_weapon_held = false
		_close_weapon_wheel()
	)
	add_child(_weapon_btn)

func _build_stats(sx: float) -> void:
	_hp_bar = ProgressBar.new()
	_hp_bar.position = Vector2(sx, 54)
	_hp_bar.size = Vector2(130, 10)
	_hp_bar.max_value = 100
	_hp_bar.value = 100
	_hp_bar.show_percentage = false
	add_child(_hp_bar)

	_stam_bar = ProgressBar.new()
	_stam_bar.position = Vector2(sx, 68)
	_stam_bar.size = Vector2(130, 7)
	_stam_bar.max_value = 100
	_stam_bar.value = 100
	_stam_bar.show_percentage = false
	add_child(_stam_bar)

	_ammo_lbl = Label.new()
	_ammo_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_ammo_lbl.offset_left = -(sx + 120)
	_ammo_lbl.offset_right = -sx
	_ammo_lbl.offset_top = 52
	_ammo_lbl.offset_bottom = 78
	_ammo_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ammo_lbl.add_theme_font_size_override("font_size", 14)
	_ammo_lbl.text = "КУЛАКИ"
	add_child(_ammo_lbl)

	_prompt_lbl = Label.new()
	_prompt_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_lbl.offset_left = -160
	_prompt_lbl.offset_right = 160
	_prompt_lbl.offset_top = -90
	_prompt_lbl.offset_bottom = -64
	_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_lbl.add_theme_font_size_override("font_size", 14)
	_prompt_lbl.visible = false
	add_child(_prompt_lbl)

func _build_context_buttons(sx: float, sb: float) -> void:
	# Normal mode buttons
	_normal_group = Control.new()
	_normal_group.set_anchors_preset(Control.PRESET_FULL_RECT)
	_normal_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_normal_group)

	var bx := -(sx + 68)
	var by := -(sb + 68)

	var punch_b := _make_btn("УДАР", Vector2(bx, by), Vector2(64, 64), true)
	punch_b.pressed.connect(func() -> void:
		if alex != null: alex.try_punch()
	)
	_normal_group.add_child(punch_b)

	var jump_b := _make_btn("ПРЫЖ", Vector2(bx - 74, by + 6), Vector2(58, 52), true)
	jump_b.pressed.connect(func() -> void:
		if alex != null: alex.try_jump()
	)
	_normal_group.add_child(jump_b)

	var sprint_b := _make_btn("СПР", Vector2(bx, by - 64), Vector2(58, 52), true)
	sprint_b.button_down.connect(func() -> void:
		if alex != null: alex.is_sprinting = true
	)
	sprint_b.button_up.connect(func() -> void:
		if alex != null: alex.is_sprinting = false
	)
	_normal_group.add_child(sprint_b)

	var crouch_b := _make_btn("ПРИС", Vector2(bx - 74, by - 58), Vector2(58, 46), true)
	crouch_b.pressed.connect(func() -> void:
		if alex != null: alex.set_crouch(not alex.is_crouching)
	)
	_normal_group.add_child(crouch_b)

	var cover_b := _make_btn("УКР", Vector2(bx - 142, by + 10), Vector2(56, 46), true)
	cover_b.pressed.connect(func() -> void:
		if alex != null: alex.toggle_cover()
	)
	_normal_group.add_child(cover_b)

	var aim_b := _make_btn("ПРИЦ", Vector2(bx - 142, by - 54), Vector2(58, 50), true)
	aim_b.pressed.connect(func() -> void:
		if alex != null: alex.set_aiming(true)
	)
	_normal_group.add_child(aim_b)

	var act_b := _make_btn("ДЕЙС", Vector2(bx, by - 124), Vector2(58, 46), true)
	act_b.pressed.connect(func() -> void:
		if alex != null: alex.try_action()
	)
	_normal_group.add_child(act_b)

	# Aim mode buttons
	_aim_group = Control.new()
	_aim_group.set_anchors_preset(Control.PRESET_FULL_RECT)
	_aim_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aim_group.visible = false
	add_child(_aim_group)

	var fire_b := _make_btn("ОГОНЬ", Vector2(bx - 6, by - 8), Vector2(72, 72), true)
	fire_b.pressed.connect(func() -> void:
		if alex != null: alex.try_fire()
	)
	_aim_group.add_child(fire_b)

	var rel_b := _make_btn("ПЕР", Vector2(bx - 78, by + 8), Vector2(58, 48), true)
	rel_b.pressed.connect(func() -> void:
		if alex != null: alex.start_reload()
	)
	_aim_group.add_child(rel_b)

	var sh_b := _make_btn("ПЛЕЧО", Vector2(bx, by - 72), Vector2(64, 48), true)
	sh_b.pressed.connect(func() -> void:
		if cam_rig != null: cam_rig.swap_shoulder()
	)
	_aim_group.add_child(sh_b)

	var scope_b := _make_btn("ОПТИК", Vector2(bx - 78, by - 64), Vector2(60, 48), true)
	scope_b.pressed.connect(func() -> void:
		if alex != null: alex.toggle_scope()
	)
	_aim_group.add_child(scope_b)

	var un_aim_b := _make_btn("ВЫХ", Vector2(bx - 148, by + 8), Vector2(58, 48), true)
	un_aim_b.pressed.connect(func() -> void:
		if alex != null: alex.set_aiming(false)
	)
	_aim_group.add_child(un_aim_b)

	# Cover mode buttons
	_cover_group = Control.new()
	_cover_group.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cover_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover_group.visible = false
	add_child(_cover_group)

	var peek_b := _make_btn("ВЫГЛ", Vector2(bx, by), Vector2(64, 64), true)
	peek_b.pressed.connect(func() -> void:
		if alex != null: alex.set_aiming(true)
	)
	_cover_group.add_child(peek_b)

	var exit_c_b := _make_btn("ВЫЙТИ", Vector2(bx - 78, by + 8), Vector2(64, 48), true)
	exit_c_b.pressed.connect(func() -> void:
		if alex != null: alex.exit_cover()
	)
	_cover_group.add_child(exit_c_b)

func _build_weapon_wheel() -> void:
	_wheel_panel = PanelContainer.new()
	_wheel_panel.set_anchors_preset(Control.PRESET_CENTER)
	_wheel_panel.custom_minimum_size = Vector2(260, 96)
	_wheel_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.11, 0.90)
	sb.corner_radius_top_left = 18
	sb.corner_radius_top_right = 18
	sb.corner_radius_bottom_left = 18
	sb.corner_radius_bottom_right = 18
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	_wheel_panel.add_theme_stylebox_override("panel", sb)
	add_child(_wheel_panel)

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 8)
	_wheel_panel.add_child(hb)

	var items := [["КУЛАКИ", 0], ["GLOCK", 1], ["ОПТИКА", 2]]
	for it in items:
		var b := _make_btn(it[0], Vector2.ZERO, Vector2(76, 56))
		b.custom_minimum_size = Vector2(76, 56)
		var wid: int = it[1]
		b.pressed.connect(func() -> void:
			if alex != null:
				alex.set_weapon(wid)
			_close_weapon_wheel()
		)
		hb.add_child(b)

func _open_weapon_wheel() -> void:
	if _wheel_panel != null and not _wheel_panel.visible:
		_wheel_panel.visible = true
		Engine.time_scale = 0.25

func _close_weapon_wheel() -> void:
	if _wheel_panel != null:
		_wheel_panel.visible = false
	Engine.time_scale = 1.0

func _build_settings_panel(sx: float) -> void:
	_settings_panel = PanelContainer.new()
	_settings_panel.position = Vector2(sx, 84)
	_settings_panel.custom_minimum_size = Vector2(236, 230)
	_settings_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.12, 0.90)
	sb.corner_radius_top_left = 12
	sb.corner_radius_top_right = 12
	sb.corner_radius_bottom_left = 12
	sb.corner_radius_bottom_right = 12
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	_settings_panel.add_theme_stylebox_override("panel", sb)
	add_child(_settings_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	_settings_panel.add_child(vb)

	var ttl := Label.new()
	ttl.text = "НАСТРОЙКИ КАМЕРЫ"
	ttl.add_theme_font_size_override("font_size", 11)
	vb.add_child(ttl)

	_add_slider(vb, "Чувствительность", 0.12, 0.85, settings.sensitivity, func(v: float) -> void: settings.sensitivity = v)
	_add_slider(vb, "Высота камеры", 1.25, 2.35, settings.camera_height, func(v: float) -> void: settings.camera_height = v)
	_add_slider(vb, "Скорость следования", 3.0, 18.0, settings.follow_speed, func(v: float) -> void: settings.follow_speed = v)

	var c1 := CheckButton.new()
	c1.text = "Тряска камеры"
	c1.button_pressed = settings.shake_enabled
	c1.add_theme_font_size_override("font_size", 10)
	c1.toggled.connect(func(v: bool) -> void: settings.shake_enabled = v)
	vb.add_child(c1)

	var c2 := CheckButton.new()
	c2.text = "Покачивание"
	c2.button_pressed = settings.bob_enabled
	c2.add_theme_font_size_override("font_size", 10)
	c2.toggled.connect(func(v: bool) -> void: settings.bob_enabled = v)
	vb.add_child(c2)

	var c3 := CheckButton.new()
	c3.text = "Инверсия Y"
	c3.button_pressed = settings.invert_y
	c3.add_theme_font_size_override("font_size", 10)
	c3.toggled.connect(func(v: bool) -> void: settings.invert_y = v)
	vb.add_child(c3)

	var c4 := CheckButton.new()
	c4.text = "Помощь в прицеле"
	c4.button_pressed = settings.aim_assist
	c4.add_theme_font_size_override("font_size", 10)
	c4.toggled.connect(func(v: bool) -> void: settings.aim_assist = v)
	vb.add_child(c4)

	var g_row := HBoxContainer.new()
	g_row.add_theme_constant_override("separation", 4)
	var t_btn := _make_btn("ЗАКАТ", Vector2.ZERO, Vector2(68, 28))
	t_btn.custom_minimum_size = Vector2(68, 28)
	t_btn.pressed.connect(func() -> void:
		if graphics != null:
			t_btn.text = graphics.cycle_time()
	)
	g_row.add_child(t_btn)

	var r_btn := _make_btn("ЯСНО", Vector2.ZERO, Vector2(64, 28))
	r_btn.custom_minimum_size = Vector2(64, 28)
	r_btn.pressed.connect(func() -> void:
		if graphics != null:
			r_btn.text = "ДОЖДЬ" if graphics.toggle_rain() else "ЯСНО"
	)
	g_row.add_child(r_btn)

	var q_btn := _make_btn("ВЫСОК", Vector2.ZERO, Vector2(72, 28))
	q_btn.custom_minimum_size = Vector2(72, 28)
	q_btn.pressed.connect(func() -> void:
		if graphics != null:
			q_btn.text = graphics.cycle_quality()
	)
	g_row.add_child(q_btn)
	vb.add_child(g_row)

func _add_slider(parent: Control, label: String, mn: float, mx: float, val: float, cb: Callable) -> void:
	var l := Label.new()
	l.text = label
	l.add_theme_font_size_override("font_size", 10)
	parent.add_child(l)
	var sl := HSlider.new()
	sl.min_value = mn
	sl.max_value = mx
	sl.step = 0.02
	sl.value = val
	sl.value_changed.connect(cb)
	parent.add_child(sl)

func _build_reticle_and_scope() -> void:
	_reticle = Label.new()
	_reticle.set_anchors_preset(Control.PRESET_CENTER)
	_reticle.offset_left = -16
	_reticle.offset_right = 16
	_reticle.offset_top = -16
	_reticle.offset_bottom = 16
	_reticle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reticle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_reticle.text = "+"
	_reticle.add_theme_font_size_override("font_size", 22)
	_reticle.visible = false
	add_child(_reticle)

	_scope_overlay = ColorRect.new()
	_scope_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scope_overlay.color = Color(0.0, 0.0, 0.0, 0.35)
	_scope_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scope_overlay.visible = false
	var cross := Label.new()
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.text = "──┼──"
	cross.add_theme_font_size_override("font_size", 32)
	cross.add_theme_color_override("font_color", Color(0.2, 1.0, 0.4))
	_scope_overlay.add_child(cross)
	add_child(_scope_overlay)

func _input(event: InputEvent) -> void:
	var vw := get_viewport().get_visible_rect().size.x
	if event is InputEventScreenTouch:
		var te := event as InputEventScreenTouch
		if te.pressed:
			if te.position.x < vw * 0.48 and _joy_finger == -1:
				_joy_finger = te.index
				_joy_origin = te.position
				_joy_vec = Vector2.ZERO
				_joy_base.position = _joy_origin - Vector2(JOY_RADIUS, JOY_RADIUS)
				_joy_knob.position = _joy_origin - Vector2(22, 22)
				_joy_base.visible = true
				_joy_knob.visible = true
			elif te.position.x >= vw * 0.48 and _look_finger == -1:
				_look_finger = te.index
				_look_last = te.position
		else:
			if te.index == _joy_finger:
				_joy_finger = -1
				_joy_vec = Vector2.ZERO
				_joy_base.visible = false
				_joy_knob.visible = false
				if alex != null:
					alex.move_input = Vector2.ZERO
			elif te.index == _look_finger:
				_look_finger = -1
	elif event is InputEventScreenDrag:
		var de := event as InputEventScreenDrag
		if de.index == _joy_finger:
			var diff := de.position - _joy_origin
			if diff.length() > JOY_RADIUS:
				diff = diff.normalized() * JOY_RADIUS
			_joy_vec = diff / JOY_RADIUS
			_joy_knob.position = _joy_origin + diff - Vector2(22, 22)
			if alex != null:
				alex.move_input = _joy_vec
		elif de.index == _look_finger and cam_rig != null:
			cam_rig.apply_swipe_delta(de.position - _look_last)
			_look_last = de.position

func _process(delta: float) -> void:
	var real_dt := delta / maxf(0.05, Engine.time_scale)
	if _weapon_held:
		_weapon_hold_t += real_dt
		if _weapon_hold_t >= 0.28:
			_open_weapon_wheel()
	if _hitmarker_timer > 0.0:
		_hitmarker_timer -= real_dt
		if _hitmarker_timer <= 0.0 and _reticle != null:
			_reticle.add_theme_color_override("font_color", Color.WHITE)
	if alex != null:
		if _reticle != null:
			_reticle.visible = alex.is_aiming and not alex.is_scoped
		if _scope_overlay != null:
			_scope_overlay.visible = alex.is_scoped

func _on_state_changed(mode: String) -> void:
	if _normal_group != null: _normal_group.visible = (mode == "normal")
	if _aim_group != null: _aim_group.visible = (mode == "aim")
	if _cover_group != null: _cover_group.visible = (mode == "cover")

func _on_stats_changed(hp: float, stam: float, ammo: int, max_ammo: int, wid: int) -> void:
	if _hp_bar != null: _hp_bar.value = hp
	if _stam_bar != null: _stam_bar.value = stam
	if _ammo_lbl != null:
		match wid:
			0: _ammo_lbl.text = "КУЛАКИ"
			1: _ammo_lbl.text = "GLOCK %d/%d" % [ammo, max_ammo]
			2: _ammo_lbl.text = "ОПТИКА %d/%d" % [ammo, max_ammo]

func _on_hit_confirmed(is_kill: bool) -> void:
	_hitmarker_timer = 0.16
	if _reticle != null:
		_reticle.add_theme_color_override("font_color", Color(1.0, 0.22, 0.22) if is_kill else Color(1.0, 0.88, 0.22))

func _safe_x() -> float:
	var s := DisplayServer.get_display_safe_area()
	if s.size.x > 0 and s.position.x > 0:
		return clampf(float(s.position.x) * 0.4 + 12.0, 20.0, 52.0)
	return 18.0

func _safe_bottom() -> float:
	var s := DisplayServer.get_display_safe_area()
	var win := DisplayServer.window_get_size()
	if s.size.y > 0 and win.y > 0:
		var inset := float(win.y - (s.position.y + s.size.y))
		if inset > 0.0:
			return clampf(inset * 0.4 + 12.0, 14.0, 40.0)
	return 14.0
