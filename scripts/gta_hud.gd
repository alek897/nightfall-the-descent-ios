extends CanvasLayer

@export var player_path: NodePath
@onready var player: JasonController = get_node_or_null(player_path)

@onready var joy_zone: Control = $JoyZone
@onready var joy_bg: Control = $JoyZone/JoyBG
@onready var joy_knob: Control = $JoyZone/JoyBG/JoyKnob
@onready var btn_sprint: Button = $BtnSprint

var btn_menu: Button = null
var btn_crouch: Button = null
var btn_jump: Button = null
var btn_sit: Button = null
var btn_sleep: Button = null
var btn_attack: Button = null
var btn_aim: Button = null
var btn_reload: Button = null
var btn_wheel: Button = null
var btn_door: Button = null

var weapon_wheel: Control = null
var minimap: Control = null
var cash_lbl: Label = null
var cash_delta_lbl: Label = null
var clock_lbl: Label = null
var weapon_lbl: Label = null
var stars_ctrl: Control = null
var crosshair: Control = null
var sleep_fade: ColorRect = null
var wasted_overlay: ColorRect = null
var wasted_lbl: Label = null
var _wanted := 0
var _evading := false

var _joy_touch_idx := -1
var _look_touch_idx := -1
var _joy_center := Vector2.ZERO
var _mouse_mode := 0
var _saw_screen_touch := false
var _sleeping := false
var _hit_flash := 0.0

const JOY_RADIUS := 56.0
const GTA_BLUE := Color(0.294, 0.639, 0.890, 1.0)
const LivingMinimapScript = preload("res://scripts/gta_minimap.gd")
const PolyMinimapScript = preload("res://scripts/polygon_minimap.gd")
const WeaponWheelScript = preload("res://scripts/gta_weapon_wheel.gd")

func _ready() -> void:
	GameSettings.set_stage("HUD:_ready_start")
	if joy_zone:
		joy_zone.offset_left = 244.0
		joy_zone.offset_right = 410.0
	if joy_bg:
		_joy_center = joy_bg.global_position + joy_bg.size * 0.5
	GameSettings.set_stage("HUD:1_sprint")
	_style_sprint_btn()
	GameSettings.set_stage("HUD:2_minimap")
	_add_minimap()
	GameSettings.set_stage("HUD:3_crosshair")
	_add_crosshair()
	GameSettings.set_stage("HUD:4_buttons")
	_add_gta_action_buttons()
	GameSettings.set_stage("HUD:5_topright")
	_add_top_right_hud()
	GameSettings.set_stage("HUD:6_wheel")
	_add_weapon_wheel()
	GameSettings.set_stage("HUD:7_overlay")
	_add_sleep_overlay()
	GameSettings.set_stage("HUD:8_banner")
	var scene := get_parent()
	if scene and scene.name == "TestPolygon":
		_show_area_banner("NEW YORK CRIMES", "ТЕСТОВЫЙ ПОЛИГОН • NYC")
	else:
		_show_area_banner("NEW YORK CRIMES", "АПАРТАМЕНТЫ • NYC")

	GameSettings.set_stage("HUD:9_signals")
	if scene and scene.has_signal("wanted_changed"):
		scene.wanted_changed.connect(_on_wanted_changed)

	GameSettings.money_changed.connect(_on_money_changed)
	if player:
		player.combat_hit.connect(func(): _hit_flash = 0.16)
		player.ammo_updated.connect(_on_ammo_updated)
		player.player_wasted.connect(_on_player_wasted)
	GameSettings.set_stage("HUD:_ready_done")

func _make_gta_btn_style(bg: Color, border: Color, radius: int = 28) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_color = border
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	return sb

func _style_sprint_btn() -> void:
	if not btn_sprint:
		return
	btn_sprint.focus_mode = Control.FOCUS_NONE
	btn_sprint.text = "БЕГ"
	btn_sprint.offset_left = -280.0
	btn_sprint.offset_top = -90.0
	btn_sprint.offset_right = -212.0
	btn_sprint.offset_bottom = -24.0
	btn_sprint.add_theme_font_size_override("font_size", 12)
	_apply_btn_active(btn_sprint, false)

func _apply_btn_active(btn: Button, active: bool, accent: Color = GTA_BLUE) -> void:
	var bg := Color(0.95, 0.96, 0.99, 0.92) if active else Color(0.05, 0.06, 0.09, 0.78)
	var bd := accent if active else Color(1.0, 1.0, 1.0, 0.32)
	var tc := Color(0.05, 0.06, 0.08, 1.0) if active else Color(0.95, 0.96, 0.98, 1.0)
	var st := _make_gta_btn_style(bg, bd, 34)
	btn.add_theme_stylebox_override("normal", st)
	btn.add_theme_stylebox_override("hover", st)
	btn.add_theme_stylebox_override("pressed", _make_gta_btn_style(Color(1, 1, 1, 0.95), accent, 34))
	btn.add_theme_color_override("font_color", tc)
	btn.add_theme_color_override("font_hover_color", tc)
	btn.add_theme_color_override("font_pressed_color", Color(0.05, 0.06, 0.08, 1.0))

func _add_minimap() -> void:
	GameSettings.set_stage("HUD:2a_check_scene")
	var scene := get_parent()
	var is_poly := scene != null and scene.name == "TestPolygon"
	GameSettings.set_stage("HUD:2b_new_minimap")
	minimap = PolyMinimapScript.new() if is_poly else LivingMinimapScript.new()
	GameSettings.set_stage("HUD:2c1_set_player")
	minimap.set("player", player)
	GameSettings.set_stage("HUD:2c2_add_child")
	add_child(minimap)
	GameSettings.set_stage("HUD:2c3_anchors")
	minimap.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	GameSettings.set_stage("HUD:2c4_offsets")
	minimap.offset_left = 26.0
	minimap.offset_top = -148.0
	minimap.offset_right = 222.0
	minimap.offset_bottom = -22.0

func _add_crosshair() -> void:
	crosshair = Control.new()
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.offset_left = -20
	crosshair.offset_top = -20
	crosshair.offset_right = 20
	crosshair.offset_bottom = 20
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair.draw.connect(func():
		var c := Vector2(20, 20)
		var col := Color(1.0, 0.25, 0.25) if _hit_flash > 0.0 else Color(0.98, 0.98, 1.0, 0.95)
		crosshair.draw_circle(c, 3.6, Color(0.0, 0.0, 0.0, 0.65))
		crosshair.draw_circle(c, 2.2, col)
		var show_ticks := player and player.weapon_id == 1 and (player.is_aiming or player.is_firing or _hit_flash > 0.0)
		if show_ticks:
			var sp := 7.0 + player._recoil_kick * 6.0
			crosshair.draw_line(c + Vector2(-sp - 5, 0), c + Vector2(-sp, 0), col, 1.6)
			crosshair.draw_line(c + Vector2(sp, 0), c + Vector2(sp + 5, 0), col, 1.6)
			crosshair.draw_line(c + Vector2(0, -sp - 5), c + Vector2(0, -sp), col, 1.6)
			crosshair.draw_line(c + Vector2(0, sp), c + Vector2(0, sp + 5), col, 1.6)
	)
	add_child(crosshair)

func _add_gta_action_buttons() -> void:
	# Primary Combat Button (Fire / Punch) - Large bottom-right
	btn_attack = Button.new()
	btn_attack.text = "УДАР"
	btn_attack.focus_mode = Control.FOCUS_NONE
	btn_attack.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_attack.offset_left = -112.0
	btn_attack.offset_top = -112.0
	btn_attack.offset_right = -24.0
	btn_attack.offset_bottom = -24.0
	btn_attack.add_theme_font_size_override("font_size", 14)
	_apply_btn_active(btn_attack, false, Color(0.95, 0.30, 0.25))
	btn_attack.button_down.connect(func():
		if player and not _sleeping: player.start_attack()
	)
	btn_attack.button_up.connect(func():
		if player: player.stop_attack()
	)
	add_child(btn_attack)

	# Aim Button (above Fire)
	btn_aim = Button.new()
	btn_aim.text = "ПРИЦЕЛ"
	btn_aim.focus_mode = Control.FOCUS_NONE
	btn_aim.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_aim.offset_left = -104.0
	btn_aim.offset_top = -194.0
	btn_aim.offset_right = -26.0
	btn_aim.offset_bottom = -124.0
	btn_aim.add_theme_font_size_override("font_size", 12)
	_apply_btn_active(btn_aim, false)
	btn_aim.pressed.connect(func():
		if player and not _sleeping:
			player.toggle_aim()
			_apply_btn_active(btn_aim, player.is_aiming, GTA_BLUE)
			_apply_btn_active(btn_sprint, player.is_sprinting, Color(0.95, 0.78, 0.22))
	)
	add_child(btn_aim)

	# Jump Button (left of Aim)
	btn_jump = Button.new()
	btn_jump.text = "ПРЫЖОК"
	btn_jump.focus_mode = Control.FOCUS_NONE
	btn_jump.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_jump.offset_left = -194.0
	btn_jump.offset_top = -178.0
	btn_jump.offset_right = -124.0
	btn_jump.offset_bottom = -112.0
	btn_jump.add_theme_font_size_override("font_size", 11)
	_apply_btn_active(btn_jump, false)
	btn_jump.button_down.connect(func():
		if player and not _sleeping: player.jump()
	)
	add_child(btn_jump)

	# Crouch / Stealth Button (left of Attack)
	btn_crouch = Button.new()
	btn_crouch.text = "ПРИСЕД"
	btn_crouch.focus_mode = Control.FOCUS_NONE
	btn_crouch.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_crouch.offset_left = -194.0
	btn_crouch.offset_top = -90.0
	btn_crouch.offset_right = -124.0
	btn_crouch.offset_bottom = -24.0
	btn_crouch.add_theme_font_size_override("font_size", 11)
	_apply_btn_active(btn_crouch, false)
	btn_crouch.pressed.connect(func():
		if player and not _sleeping:
			player.toggle_crouch()
			_apply_btn_active(btn_crouch, player.is_crouching, GTA_BLUE)
			_apply_btn_active(btn_sprint, player.is_sprinting, Color(0.95, 0.78, 0.22))
	)
	add_child(btn_crouch)

	# Reload Button (left of Aim/Jump, visible when rifle equipped)
	btn_reload = Button.new()
	btn_reload.text = "ЗАРЯД"
	btn_reload.visible = false
	btn_reload.focus_mode = Control.FOCUS_NONE
	btn_reload.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_reload.offset_left = -280.0
	btn_reload.offset_top = -170.0
	btn_reload.offset_right = -212.0
	btn_reload.offset_bottom = -112.0
	btn_reload.add_theme_font_size_override("font_size", 11)
	_apply_btn_active(btn_reload, false)
	btn_reload.pressed.connect(func():
		if player and not _sleeping: player.reload_weapon()
	)
	add_child(btn_reload)

	# Weapon Wheel Button (top-right under HUD or thumb-accessible)
	btn_wheel = Button.new()
	btn_wheel.text = "ОРУЖИЕ"
	btn_wheel.focus_mode = Control.FOCUS_NONE
	btn_wheel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_wheel.offset_left = -104.0
	btn_wheel.offset_top = -268.0
	btn_wheel.offset_right = -26.0
	btn_wheel.offset_bottom = -208.0
	btn_wheel.add_theme_font_size_override("font_size", 11)
	_apply_btn_active(btn_wheel, false, GTA_BLUE)
	btn_wheel.pressed.connect(_open_weapon_wheel)
	add_child(btn_wheel)

	# Context Sit / Stand Button
	btn_sit = Button.new()
	btn_sit.text = "СЕСТЬ"
	btn_sit.visible = false
	btn_sit.focus_mode = Control.FOCUS_NONE
	btn_sit.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_sit.offset_left = -360.0
	btn_sit.offset_top = -90.0
	btn_sit.offset_right = -290.0
	btn_sit.offset_bottom = -36.0
	btn_sit.add_theme_font_size_override("font_size", 11)
	_apply_btn_active(btn_sit, true, GTA_BLUE)
	btn_sit.pressed.connect(func():
		if player and not _sleeping:
			player.toggle_sit()
			_apply_btn_active(btn_crouch, player.is_crouching, GTA_BLUE)
	)
	add_child(btn_sit)

	# Context Sleep Button
	btn_sleep = Button.new()
	btn_sleep.text = "СПАТЬ"
	btn_sleep.visible = false
	btn_sleep.focus_mode = Control.FOCUS_NONE
	btn_sleep.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_sleep.offset_left = -360.0
	btn_sleep.offset_top = -152.0
	btn_sleep.offset_right = -290.0
	btn_sleep.offset_bottom = -98.0
	btn_sleep.add_theme_font_size_override("font_size", 11)
	_apply_btn_active(btn_sleep, false, Color(0.65, 0.45, 0.95))
	btn_sleep.pressed.connect(_on_sleep_pressed)
	add_child(btn_sleep)

	# Context Door Portal Button
	btn_door = Button.new()
	btn_door.text = "НА ПОЛИГОН"
	btn_door.visible = false
	btn_door.focus_mode = Control.FOCUS_NONE
	btn_door.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_door.offset_left = -390.0
	btn_door.offset_top = -152.0
	btn_door.offset_right = -290.0
	btn_door.offset_bottom = -98.0
	btn_door.add_theme_font_size_override("font_size", 11)
	_apply_btn_active(btn_door, true, GTA_BLUE)
	btn_door.pressed.connect(func():
		if player and not _sleeping: player.enter_door()
	)
	add_child(btn_door)

func _reset_touch_state() -> void:
	_joy_touch_idx = -1
	_look_touch_idx = -1
	_mouse_mode = 0
	_reset_joy()
	if player:
		player.stop_attack()

func _add_weapon_wheel() -> void:
	weapon_wheel = WeaponWheelScript.new()
	weapon_wheel.weapon_selected.connect(func(wid: int):
		if player:
			player.equip_weapon(wid)
			_apply_btn_active(btn_aim, player.is_aiming, GTA_BLUE)
	)
	weapon_wheel.wheel_closed.connect(_reset_touch_state)
	add_child(weapon_wheel)

func _open_weapon_wheel() -> void:
	if player and weapon_wheel and not _sleeping:
		_reset_touch_state()
		weapon_wheel.open_wheel(player.weapon_id, player.ammo_mag, player.ammo_reserve)

func _on_ammo_updated(mag: int, res: int, wid: int) -> void:
	if btn_attack:
		btn_attack.text = "ОГОНЬ" if wid == 1 else "УДАР"
	if btn_reload:
		btn_reload.visible = (wid == 1)
	if weapon_lbl:
		weapon_lbl.text = "SG 553  %d / %d" % [mag, res] if wid == 1 else "КУЛАКИ"

func _add_top_right_hud() -> void:
	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	vbox.offset_left = -310.0
	vbox.offset_top = 20.0
	vbox.offset_right = -138.0
	vbox.offset_bottom = 115.0
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vbox)

	cash_lbl = Label.new()
	cash_lbl.text = _format_money(GameSettings.money)
	cash_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cash_lbl.add_theme_font_size_override("font_size", 20)
	cash_lbl.add_theme_color_override("font_color", Color(0.38, 0.84, 0.44, 1.0))
	cash_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	cash_lbl.add_theme_constant_override("shadow_offset_x", 2)
	cash_lbl.add_theme_constant_override("shadow_offset_y", 2)
	vbox.add_child(cash_lbl)

	clock_lbl = Label.new()
	clock_lbl.text = GameSettings.get_time_string() + "  •  NYC"
	clock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	clock_lbl.add_theme_font_size_override("font_size", 12)
	clock_lbl.add_theme_color_override("font_color", Color(0.90, 0.92, 0.96, 0.95))
	clock_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	vbox.add_child(clock_lbl)

	weapon_lbl = Label.new()
	weapon_lbl.text = "КУЛАКИ"
	weapon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	weapon_lbl.add_theme_font_size_override("font_size", 12)
	weapon_lbl.add_theme_color_override("font_color", GTA_BLUE)
	weapon_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	vbox.add_child(weapon_lbl)

	stars_ctrl = Control.new()
	stars_ctrl.custom_minimum_size = Vector2(140, 22)
	stars_ctrl.visible = false
	stars_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stars_ctrl.draw.connect(func():
		for i in range(5):
			var cx := 140.0 - 14.0 - float(4 - i) * 24.0
			var cy := 11.0
			var active := i < _wanted
			var pts := PackedVector2Array()
			for k in range(10):
				var ang := -PI * 0.5 + float(k) * PI * 0.2
				var r := 9.0 if k % 2 == 0 else 4.0
				pts.append(Vector2(cx + cos(ang) * r, cy + sin(ang) * r))
			var col := Color(0.98, 0.98, 1.0, 1.0) if active else Color(0.15, 0.16, 0.20, 0.55)
			stars_ctrl.draw_colored_polygon(pts, col)
	)
	vbox.add_child(stars_ctrl)

	cash_delta_lbl = Label.new()
	cash_delta_lbl.text = ""
	cash_delta_lbl.modulate.a = 0.0
	cash_delta_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cash_delta_lbl.add_theme_font_size_override("font_size", 14)
	cash_delta_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	vbox.add_child(cash_delta_lbl)

	btn_menu = Button.new()
	btn_menu.text = "МЕНЮ"
	btn_menu.focus_mode = Control.FOCUS_NONE
	btn_menu.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	btn_menu.offset_left = -126
	btn_menu.offset_top = 24
	btn_menu.offset_right = -28
	btn_menu.offset_bottom = 64
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.09, 0.78)
	sb.border_width_top = 3
	sb.border_color = GTA_BLUE
	btn_menu.add_theme_stylebox_override("normal", sb)
	var sb_p := sb.duplicate()
	sb_p.bg_color = Color(0.96, 0.97, 1.0, 1.0)
	btn_menu.add_theme_stylebox_override("hover", sb_p)
	btn_menu.add_theme_stylebox_override("pressed", sb_p)
	btn_menu.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98, 1.0))
	btn_menu.add_theme_color_override("font_hover_color", Color(0.05, 0.06, 0.08, 1.0))
	btn_menu.add_theme_color_override("font_pressed_color", Color(0.05, 0.06, 0.08, 1.0))
	btn_menu.pressed.connect(func():
		Engine.time_scale = 1.0
		get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
	)
	add_child(btn_menu)

func _add_sleep_overlay() -> void:
	sleep_fade = ColorRect.new()
	sleep_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	sleep_fade.color = Color(0, 0, 0, 0)
	sleep_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sleep_fade.z_index = 40
	add_child(sleep_fade)

	wasted_overlay = ColorRect.new()
	wasted_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	wasted_overlay.color = Color(0.55, 0.06, 0.08, 0.0)
	wasted_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wasted_overlay.z_index = 45
	add_child(wasted_overlay)

	wasted_lbl = Label.new()
	wasted_lbl.text = "ПОТРАЧЕНО"
	wasted_lbl.visible = false
	wasted_lbl.set_anchors_preset(Control.PRESET_CENTER)
	wasted_lbl.offset_left = -220
	wasted_lbl.offset_right = 220
	wasted_lbl.offset_top = -40
	wasted_lbl.offset_bottom = 40
	wasted_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wasted_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	wasted_lbl.add_theme_font_size_override("font_size", 46)
	wasted_lbl.add_theme_color_override("font_color", Color(0.95, 0.20, 0.20, 1.0))
	wasted_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	wasted_lbl.add_theme_constant_override("shadow_offset_x", 3)
	wasted_lbl.add_theme_constant_override("shadow_offset_y", 3)
	wasted_overlay.add_child(wasted_lbl)

func _format_money(val: int) -> String:
	var s := str(abs(val))
	var out := ""
	var cnt := 0
	for i in range(s.length() - 1, -1, -1):
		if cnt > 0 and cnt % 3 == 0:
			out = "," + out
		out = s[i] + out
		cnt += 1
	return ("-$ " if val < 0 else "$ ") + out

func _on_money_changed(new_amount: int, delta: int) -> void:
	if cash_lbl:
		cash_lbl.text = _format_money(new_amount)
	if cash_delta_lbl:
		cash_delta_lbl.text = ("+ " if delta >= 0 else "- ") + _format_money(abs(delta))
		cash_delta_lbl.add_theme_color_override("font_color", Color(0.42, 0.95, 0.48) if delta >= 0 else Color(0.95, 0.35, 0.35))
		cash_delta_lbl.modulate.a = 1.0
		var tw := create_tween()
		tw.tween_interval(1.2)
		tw.tween_property(cash_delta_lbl, "modulate:a", 0.0, 0.6)

func _on_sleep_pressed() -> void:
	if _sleeping or player == null:
		return
	_sleeping = true
	var tw := create_tween()
	tw.tween_property(sleep_fade, "color:a", 1.0, 0.55)
	tw.tween_callback(func():
		GameSettings.advance_time(480.0)
		player.stamina = 1.0
		if not player.is_sitting:
			player.toggle_sit()
	)
	tw.tween_interval(0.55)
	tw.tween_property(sleep_fade, "color:a", 0.0, 0.65)
	tw.tween_callback(func():
		_sleeping = false
		_show_area_banner("СОН ЗАВЕРШЁН (+8 ЧАСОВ)", "ИГРА СОХРАНЕНА  •  " + GameSettings.get_time_string())
	)

func _show_area_banner(top_txt: String, sub_txt: String) -> void:
	var banner := PanelContainer.new()
	banner.set_anchors_preset(Control.PRESET_TOP_LEFT)
	banner.offset_left = 26.0
	banner.offset_top = 24.0
	banner.offset_right = 360.0
	banner.offset_bottom = 76.0
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.08, 0.86)
	sb.border_width_left = 4
	sb.border_color = GTA_BLUE
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	banner.add_theme_stylebox_override("panel", sb)
	add_child(banner)

	var vb := VBoxContainer.new()
	banner.add_child(vb)
	var t1 := Label.new()
	t1.text = top_txt
	t1.add_theme_font_size_override("font_size", 11)
	t1.add_theme_color_override("font_color", GTA_BLUE)
	vb.add_child(t1)
	var t2 := Label.new()
	t2.text = sub_txt
	t2.add_theme_font_size_override("font_size", 15)
	t2.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0, 1.0))
	vb.add_child(t2)

	banner.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(banner, "modulate:a", 1.0, 0.4)
	tw.tween_interval(2.6)
	tw.tween_property(banner, "modulate:a", 0.0, 0.6)
	tw.tween_callback(func():
		if is_instance_valid(banner):
			banner.queue_free()
	)

func _process(delta: float) -> void:
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta)
	if crosshair:
		crosshair.queue_redraw()
	if clock_lbl:
		clock_lbl.text = GameSettings.get_time_string() + "  •  NYC"
	if player:
		if btn_sit:
			var lbl := player.get_nearby_seat_name()
			btn_sit.visible = (lbl != "")
			if lbl != "":
				btn_sit.text = "ВСТАТЬ" if player.is_sitting else "СЕСТЬ"
		if btn_sleep:
			btn_sleep.visible = player.can_sleep_here() and not _sleeping
		if btn_door:
			var dp := player.get_door_prompt()
			btn_door.visible = (dp != "") and not _sleeping
			if dp != "":
				btn_door.text = dp
	if stars_ctrl and _wanted > 0:
		if _evading:
			stars_ctrl.modulate.a = 0.25 if int(Time.get_ticks_msec() / 240) % 2 == 0 else 1.0
		else:
			stars_ctrl.modulate.a = 1.0
		stars_ctrl.queue_redraw()

func _on_wanted_changed(stars: int, evading: bool) -> void:
	_wanted = stars
	_evading = evading
	if stars_ctrl:
		stars_ctrl.visible = (stars > 0)
		stars_ctrl.queue_redraw()

func _on_player_wasted() -> void:
	if _sleeping:
		return
	_sleeping = true
	_reset_touch_state()
	Engine.time_scale = 0.28
	var snd := AudioStreamPlayer.new()
	snd.stream = load("res://assets/audio/wasted.wav")
	add_child(snd)
	snd.play()
	if wasted_lbl: wasted_lbl.visible = true
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(wasted_overlay, "color:a", 0.55, 0.45)
	tw.tween_interval(1.6)
	tw.tween_property(sleep_fade, "color:a", 1.0, 0.5)
	tw.tween_callback(func():
		Engine.time_scale = 1.0
		wasted_overlay.color.a = 0.0
		if wasted_lbl: wasted_lbl.visible = false
		if is_instance_valid(snd): snd.queue_free()
	)
	tw.tween_property(sleep_fade, "color:a", 0.0, 0.5)
	tw.tween_callback(func():
		_sleeping = false
		_show_area_banner("ГОСПИТАЛЬ • NYC", "МЕДПОМОЩЬ ОПЛАЧЕНА (-$250)")
	)

func _is_over_button(pos: Vector2) -> bool:
	for b in [btn_sprint, btn_menu, btn_crouch, btn_jump, btn_sit, btn_sleep, btn_door, btn_attack, btn_aim, btn_reload, btn_wheel]:
		if b and b.visible and b.get_global_rect().has_point(pos):
			return true
	return false

func _input(event: InputEvent) -> void:
	if player == null or _sleeping or (weapon_wheel and weapon_wheel.visible):
		return
	var vp_w := get_viewport().get_visible_rect().size.x
	var half_w := vp_w * 0.42

	if event is InputEventScreenTouch:
		_saw_screen_touch = true
		if event.pressed:
			if _is_over_button(event.position):
				return
			if event.position.x < half_w and _joy_touch_idx == -1:
				_joy_touch_idx = event.index
				_joy_center = event.position
				_update_joy(event.position)
			elif event.position.x >= half_w and _look_touch_idx == -1:
				_look_touch_idx = event.index
		else:
			if event.index == _joy_touch_idx:
				_joy_touch_idx = -1
				_reset_joy()
			elif event.index == _look_touch_idx:
				_look_touch_idx = -1
	elif event is InputEventScreenDrag:
		if event.index == _joy_touch_idx:
			_update_joy(event.position)
		elif event.index == _look_touch_idx:
			player.add_look_delta(event.relative.x, event.relative.y)
	elif not _saw_screen_touch:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				if _is_over_button(event.position):
					return
				if event.position.x < half_w:
					_mouse_mode = 1
					_joy_center = event.position
					_update_joy(event.position)
				else:
					_mouse_mode = 2
			else:
				if _mouse_mode == 1:
					_reset_joy()
				_mouse_mode = 0
		elif event is InputEventMouseMotion:
			if _mouse_mode == 1:
				_update_joy(event.position)
			elif _mouse_mode == 2:
				player.add_look_delta(event.relative.x, event.relative.y)

func _reset_joy() -> void:
	if player:
		player.move_input = Vector2.ZERO
	if joy_knob and joy_bg:
		joy_knob.position = (joy_bg.size - joy_knob.size) * 0.5

func _update_joy(pos: Vector2) -> void:
	var delta := pos - _joy_center
	var dist := delta.length()
	if dist > JOY_RADIUS:
		delta = delta.normalized() * JOY_RADIUS
	if joy_knob and joy_bg:
		joy_knob.position = (joy_bg.size - joy_knob.size) * 0.5 + delta
	player.move_input = Vector2(delta.x / JOY_RADIUS, delta.y / JOY_RADIUS)

func _on_sprint_pressed() -> void:
	if player and not _sleeping:
		if player.is_crouching:
			player.is_crouching = false
			if btn_crouch:
				_apply_btn_active(btn_crouch, false)
		player.is_sprinting = not player.is_sprinting
		_apply_btn_active(btn_sprint, player.is_sprinting, Color(0.95, 0.78, 0.22, 1.0))
