class_name HudSO2
extends CanvasLayer

signal fire_pressed(active: bool)
signal scope_toggled(scoped: bool)
signal jump_pressed()
signal crouch_toggled(crouching: bool)
signal reload_pressed()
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

var _joy_root: Control
var _joy_knob: ColorRect
var _ammo_label: Label
var _hp_label: Label
var _armor_label: Label
var _ct_score_lbl: Label
var _t_score_lbl: Label
var _timer_lbl: Label
var _killfeed_box: VBoxContainer
var _crosshair_tex: TextureRect
var _damage_flash: ColorRect
var _respawn_panel: PanelContainer
var _respawn_lbl: Label
var _pause_panel: PanelContainer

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

	# Center crosshair
	_crosshair_tex = TextureRect.new()
	_crosshair_tex.texture = _tex("res://assets/hud/hud_crosshair.png")
	_crosshair_tex.custom_minimum_size = Vector2(36, 36)
	_crosshair_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_crosshair_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_crosshair_tex.modulate = Color(0.25, 1.0, 0.35, 0.92)
	_crosshair_tex.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair_tex.position = Vector2(-18, -18)
	_crosshair_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_crosshair_tex)

	# Top center score bar (CT | Time | T)
	var top_bar := HBoxContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	top_bar.offset_top = 12
	top_bar.offset_bottom = 52
	top_bar.add_theme_constant_override("separation", 8)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_bar)

	_ct_score_lbl = _make_score_chip("0", Color(0.18, 0.45, 0.85, 0.78))
	_timer_lbl = _make_score_chip("05:00", Color(0.12, 0.14, 0.18, 0.78))
	_t_score_lbl = _make_score_chip("0", Color(0.85, 0.52, 0.14, 0.78))
	top_bar.add_child(_ct_score_lbl)
	top_bar.add_child(_timer_lbl)
	top_bar.add_child(_t_score_lbl)

	# Top-right Pause button + Killfeed
	var pause_btn := _make_icon_btn("res://assets/hud/hud_pause.png", Vector2(46, 46))
	pause_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pause_btn.position = Vector2(-64, 12)
	pause_btn.pressed.connect(_toggle_pause)
	root.add_child(pause_btn)

	_killfeed_box = VBoxContainer.new()
	_killfeed_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_killfeed_box.position = Vector2(-360, 68)
	_killfeed_box.custom_minimum_size = Vector2(340, 0)
	_killfeed_box.add_theme_constant_override("separation", 4)
	_killfeed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_killfeed_box)

	# Bottom-left Virtual Joystick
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
	_joy_knob.color = Color(0.95, 0.96, 1.0, 0.45)
	_joy_knob.custom_minimum_size = Vector2(44, 44)
	_joy_knob.size = Vector2(44, 44)
	_joy_knob.position = Vector2(58, 58)
	_joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_root.add_child(_joy_knob)

	# Bottom-center HP & Armor
	var vitals_box := HBoxContainer.new()
	vitals_box.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	vitals_box.alignment = BoxContainer.ALIGNMENT_CENTER
	vitals_box.offset_top = -54
	vitals_box.offset_bottom = -14
	vitals_box.add_theme_constant_override("separation", 24)
	vitals_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(vitals_box)

	_hp_label = Label.new()
	_hp_label.text = "+ 100"
	_hp_label.add_theme_font_size_override("font_size", 24)
	_hp_label.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
	vitals_box.add_child(_hp_label)

	_armor_label = Label.new()
	_armor_label.text = "🛡 100"
	_armor_label.add_theme_font_size_override("font_size", 24)
	_armor_label.add_theme_color_override("font_color", Color(0.75, 0.88, 1.0))
	vitals_box.add_child(_armor_label)

	# Bottom-right Action Buttons (Standoff 2 layout)
	var fire_main := _make_icon_btn("res://assets/hud/hud_fire_main.png", Vector2(118, 118))
	fire_main.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	fire_main.position = Vector2(-285, -185)
	fire_main.button_down.connect(func(): fire_pressed.emit(true))
	fire_main.button_up.connect(func(): fire_pressed.emit(false))
	root.add_child(fire_main)

	var fire_red := _make_icon_btn("res://assets/hud/hud_fire_red.png", Vector2(78, 78))
	fire_red.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	fire_red.position = Vector2(-192, -258)
	fire_red.button_down.connect(func(): fire_pressed.emit(true))
	fire_red.button_up.connect(func(): fire_pressed.emit(false))
	root.add_child(fire_red)

	var scope_btn := _make_icon_btn("res://assets/hud/hud_scope_aim.png", Vector2(82, 82))
	scope_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	scope_btn.position = Vector2(-382, -210)
	scope_btn.pressed.connect(func():
		_scoped = not _scoped
		scope_toggled.emit(_scoped)
	)
	root.add_child(scope_btn)

	var jump_btn := _make_icon_btn("res://assets/hud/hud_jump.png", Vector2(86, 86))
	jump_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	jump_btn.position = Vector2(-114, -205)
	jump_btn.pressed.connect(func(): jump_pressed.emit())
	root.add_child(jump_btn)

	var crouch_btn := _make_icon_btn("res://assets/hud/hud_crouch.png", Vector2(82, 82))
	crouch_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	crouch_btn.position = Vector2(-126, -104)
	crouch_btn.pressed.connect(func():
		_crouching = not _crouching
		crouch_toggled.emit(_crouching)
	)
	root.add_child(crouch_btn)

	var reload_btn := _make_icon_btn("res://assets/hud/hud_reload.png", Vector2(66, 66))
	reload_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	reload_btn.position = Vector2(-245, -78)
	reload_btn.pressed.connect(func(): reload_pressed.emit())
	root.add_child(reload_btn)

	# Weapon slot & Ammo counter
	var slot_box := VBoxContainer.new()
	slot_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	slot_box.position = Vector2(-460, -104)
	slot_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(slot_box)

	var rifle_tex := TextureRect.new()
	rifle_tex.texture = _tex("res://assets/hud/slot_primary_rifle.png")
	rifle_tex.custom_minimum_size = Vector2(148, 48)
	rifle_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rifle_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rifle_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot_box.add_child(rifle_tex)

	_ammo_label = Label.new()
	_ammo_label.text = "30 / 90"
	_ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ammo_label.add_theme_font_size_override("font_size", 22)
	_ammo_label.add_theme_color_override("font_color", Color(1, 1, 1))
	slot_box.add_child(_ammo_label)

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

func _make_score_chip(txt: String, col: Color) -> Label:
	var l := Label.new()
	l.text = "  " + txt + "  "
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", Color.WHITE)
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(4)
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
	if _paused:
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
	_ammo_label.text = "ПЕРЕЗАРЯДКА..." if reloading else ("%d / %d" % [mag, reserve])

func update_scores(ct: int, t: int, sec_left: int) -> void:
	_ct_score_lbl.text = "  %d  " % ct
	_t_score_lbl.text = "  %d  " % t
	var m: int = sec_left / 60
	var s: int = sec_left % 60
	_timer_lbl.text = "  %02d:%02d  " % [m, s]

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
	sb.bg_color = Color(0.08, 0.10, 0.14, 0.80)
	sb.border_color = Color(0.85, 0.25, 0.22, 0.8) if is_headshot else Color(0.28, 0.34, 0.42, 0.6)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	row.add_theme_stylebox_override("panel", sb)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	hb.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(hb)

	var col_ct := Color(0.38, 0.70, 1.0)
	var col_t := Color(1.0, 0.68, 0.25)

	var k_lbl := Label.new()
	k_lbl.text = " " + killer_name
	k_lbl.add_theme_font_size_override("font_size", 15)
	k_lbl.add_theme_color_override("font_color", col_ct if killer_team == "CT" else col_t)
	hb.add_child(k_lbl)

	var w_tex := TextureRect.new()
	w_tex.texture = _tex("res://assets/hud/slot_primary_rifle.png")
	w_tex.custom_minimum_size = Vector2(54, 20)
	w_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	w_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(w_tex)

	if is_headshot:
		var hs_lbl := Label.new()
		hs_lbl.text = "⌖"
		hs_lbl.add_theme_font_size_override("font_size", 16)
		hs_lbl.add_theme_color_override("font_color", Color(1.0, 0.25, 0.22))
		hb.add_child(hs_lbl)

	var v_lbl := Label.new()
	v_lbl.text = victim_name + " "
	v_lbl.add_theme_font_size_override("font_size", 15)
	v_lbl.add_theme_color_override("font_color", col_ct if victim_team == "CT" else col_t)
	hb.add_child(v_lbl)

	_killfeed_box.add_child(row)
	if _killfeed_box.get_child_count() > 5:
		var oldest := _killfeed_box.get_child(0)
		oldest.queue_free()

	var tw := create_tween()
	tw.tween_interval(4.5)
	tw.tween_property(row, "modulate:a", 0.0, 0.45)
	tw.tween_callback(row.queue_free)
