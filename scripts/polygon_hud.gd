extends CanvasLayer

signal wasted_sequence_done()

@export var player_path: NodePath
@onready var player: JasonController = get_node_or_null(player_path)

@onready var joy_zone: Control = $JoyZone
@onready var joy_bg: Control = $JoyZone/JoyBG
@onready var joy_knob: Control = $JoyZone/JoyBG/JoyKnob
@onready var btn_sprint: Button = $BtnSprint

var btn_menu: Button = null
var btn_crouch: Button = null
var btn_jump: Button = null
var btn_attack: Button = null
var btn_aim: Button = null
var btn_reload: Button = null
var btn_wheel: Button = null
var btn_door: Button = null

# Driving HUD
var btn_enter_car: Button = null
var btn_gas: Button = null
var btn_brake: Button = null
var btn_handbrake: Button = null
var speed_lbl: Label = null
var _gas_held := false
var _brake_held := false

var weapon_wheel: Control = null
var minimap: Control = null
var cash_lbl: Label = null
var cash_delta_lbl: Label = null
var clock_lbl: Label = null
var weapon_lbl: Label = null
var stars_ctrl: Control = null
var crosshair: Control = null
var fade_overlay: ColorRect = null
var wasted_overlay: ColorRect = null
var wasted_lbl: Label = null

var _joy_touch_idx := -1
var _look_touch_idx := -1
var _joy_center := Vector2.ZERO
var _mouse_mode := 0
var _saw_screen_touch := false
var _locked := false
var _hit_flash := 0.0
var _wanted := 0
var _evading := false

const JOY_RADIUS := 56.0
const GTA_BLUE := Color(0.294, 0.639, 0.890, 1.0)
const PolyMinimapScript = preload("res://scripts/polygon_minimap.gd")
const WeaponWheelScript = preload("res://scripts/gta_weapon_wheel.gd")

func _ready() -> void:
	GameSettings.set_stage("PolyHUD:_ready_start")
	if joy_zone:
		joy_zone.offset_left = 244.0
		joy_zone.offset_right = 410.0
	if joy_bg:
		_joy_center = joy_bg.global_position + joy_bg.size * 0.5
	_style_sprint_btn()
	_add_minimap()
	_add_crosshair()
	_add_action_buttons()
	_add_driving_buttons()
	_add_top_right_hud()
	_add_weapon_wheel()
	_add_overlays()
	show_area_banner("NEW YORK CRIMES", "ОТКРЫТЫЙ МИР • NYC")

	var scene := get_parent()
	if scene and scene.has_signal("wanted_changed"):
		scene.wanted_changed.connect(_on_wanted_changed)

	GameSettings.money_changed.connect(_on_money_changed)
	if player:
		player.combat_hit.connect(func(): _hit_flash = 0.16)
		player.ammo_updated.connect(_on_ammo_updated)
		player.player_wasted.connect(_on_player_wasted)
		player.vehicle_changed.connect(_on_vehicle_changed)
	GameSettings.set_stage("PolyHUD:_ready_done")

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
	minimap = PolyMinimapScript.new()
	add_child(minimap)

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
		var is_hit := _hit_flash > 0.0
		var col := Color(1.0, 0.22, 0.22) if is_hit else Color(0.98, 0.99, 1.0, 0.96)
		crosshair.draw_circle(c, 3.4, Color(0.0, 0.0, 0.0, 0.72))
		crosshair.draw_circle(c, 2.1, col)
		var show_ticks: bool = (player != null) and (player.weapon_id == 1 or player.weapon_id == 2) and (player.is_aiming or player.is_firing or is_hit)
		if show_ticks:
			var sp := 6.0 + player._recoil_kick * 7.0
			crosshair.draw_line(c + Vector2(-sp - 6, 0), c + Vector2(-sp, 0), col, 1.8)
			crosshair.draw_line(c + Vector2(sp, 0), c + Vector2(sp + 6, 0), col, 1.8)
			crosshair.draw_line(c + Vector2(0, -sp - 6), c + Vector2(0, -sp), col, 1.8)
			crosshair.draw_line(c + Vector2(0, sp), c + Vector2(0, sp + 6), col, 1.8)
		if is_hit:
			crosshair.draw_line(c + Vector2(-6, -6), c + Vector2(-2, -2), Color(1.0, 0.2, 0.2), 2.0)
			crosshair.draw_line(c + Vector2(2, 2), c + Vector2(6, 6), Color(1.0, 0.2, 0.2), 2.0)
			crosshair.draw_line(c + Vector2(6, -6), c + Vector2(2, -2), Color(1.0, 0.2, 0.2), 2.0)
			crosshair.draw_line(c + Vector2(-2, 2), c + Vector2(-6, 6), Color(1.0, 0.2, 0.2), 2.0)
	)
	add_child(crosshair)

func _add_action_buttons() -> void:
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
		if player and not _locked: player.start_attack()
	)
	btn_attack.button_up.connect(func():
		if player: player.stop_attack()
	)
	add_child(btn_attack)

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
		if player and not _locked:
			player.toggle_aim()
			_apply_btn_active(btn_aim, player.is_aiming, GTA_BLUE)
			_apply_btn_active(btn_sprint, player.is_sprinting, Color(0.95, 0.78, 0.22))
	)
	add_child(btn_aim)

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
		if player and not _locked: player.jump()
	)
	add_child(btn_jump)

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
		if player and not _locked:
			player.toggle_crouch()
			_apply_btn_active(btn_crouch, player.is_crouching, GTA_BLUE)
			_apply_btn_active(btn_sprint, player.is_sprinting, Color(0.95, 0.78, 0.22))
	)
	add_child(btn_crouch)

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
		if player and not _locked: player.reload_weapon()
	)
	add_child(btn_reload)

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

	btn_door = Button.new()
	btn_door.text = "В АПАРТАМЕНТЫ"
	btn_door.visible = false
	btn_door.focus_mode = Control.FOCUS_NONE
	btn_door.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_door.offset_left = -410.0
	btn_door.offset_top = -152.0
	btn_door.offset_right = -290.0
	btn_door.offset_bottom = -98.0
	btn_door.add_theme_font_size_override("font_size", 11)
	_apply_btn_active(btn_door, true, GTA_BLUE)
	btn_door.pressed.connect(func():
		if player and not _locked: player.enter_door()
	)
	add_child(btn_door)

func _add_driving_buttons() -> void:
	btn_enter_car = Button.new()
	btn_enter_car.text = "СЕСТЬ В АВТО"
	btn_enter_car.visible = false
	btn_enter_car.focus_mode = Control.FOCUS_NONE
	btn_enter_car.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_enter_car.offset_left = -410.0
	btn_enter_car.offset_top = -90.0
	btn_enter_car.offset_right = -290.0
	btn_enter_car.offset_bottom = -36.0
	btn_enter_car.add_theme_font_size_override("font_size", 11)
	_apply_btn_active(btn_enter_car, true, Color(0.95, 0.78, 0.22))
	btn_enter_car.pressed.connect(func():
		if player and not _locked:
			player.toggle_vehicle()
	)
	add_child(btn_enter_car)

	btn_gas = Button.new()
	btn_gas.text = "ГАЗ"
	btn_gas.visible = false
	btn_gas.focus_mode = Control.FOCUS_NONE
	btn_gas.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_gas.offset_left = -114.0
	btn_gas.offset_top = -132.0
	btn_gas.offset_right = -24.0
	btn_gas.offset_bottom = -24.0
	btn_gas.add_theme_font_size_override("font_size", 15)
	_apply_btn_active(btn_gas, false, Color(0.32, 0.90, 0.45))
	btn_gas.button_down.connect(func():
		_gas_held = true
	)
	btn_gas.button_up.connect(func():
		_gas_held = false
	)
	add_child(btn_gas)

	btn_brake = Button.new()
	btn_brake.text = "ТОРМОЗ"
	btn_brake.visible = false
	btn_brake.focus_mode = Control.FOCUS_NONE
	btn_brake.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_brake.offset_left = -212.0
	btn_brake.offset_top = -104.0
	btn_brake.offset_right = -126.0
	btn_brake.offset_bottom = -24.0
	btn_brake.add_theme_font_size_override("font_size", 12)
	_apply_btn_active(btn_brake, false, Color(0.95, 0.28, 0.25))
	btn_brake.button_down.connect(func():
		_brake_held = true
	)
	btn_brake.button_up.connect(func():
		_brake_held = false
	)
	add_child(btn_brake)

	btn_handbrake = Button.new()
	btn_handbrake.text = "РУЧНИК"
	btn_handbrake.visible = false
	btn_handbrake.focus_mode = Control.FOCUS_NONE
	btn_handbrake.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_handbrake.offset_left = -212.0
	btn_handbrake.offset_top = -182.0
	btn_handbrake.offset_right = -126.0
	btn_handbrake.offset_bottom = -116.0
	btn_handbrake.add_theme_font_size_override("font_size", 11)
	_apply_btn_active(btn_handbrake, false, Color(0.95, 0.78, 0.22))
	btn_handbrake.button_down.connect(func():
		if player and player.driving_vehicle:
			player.driving_vehicle.handbrake = true
	)
	btn_handbrake.button_up.connect(func():
		if player and player.driving_vehicle:
			player.driving_vehicle.handbrake = false
	)
	add_child(btn_handbrake)

	speed_lbl = Label.new()
	speed_lbl.text = "0 KM/H"
	speed_lbl.visible = false
	speed_lbl.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	speed_lbl.offset_left = -220.0
	speed_lbl.offset_top = -226.0
	speed_lbl.offset_right = -24.0
	speed_lbl.offset_bottom = -194.0
	speed_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speed_lbl.add_theme_font_size_override("font_size", 22)
	speed_lbl.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0, 1.0))
	speed_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	add_child(speed_lbl)

func _on_vehicle_changed(veh: GTAVehicle) -> void:
	var in_car: bool = (veh != null)
	_gas_held = false
	_brake_held = false
	if btn_sprint: btn_sprint.visible = not in_car
	if btn_crouch: btn_crouch.visible = not in_car
	if btn_jump: btn_jump.visible = not in_car
	if btn_attack: btn_attack.visible = not in_car
	if btn_aim: btn_aim.visible = not in_car
	if btn_wheel: btn_wheel.visible = not in_car
	if btn_reload: btn_reload.visible = (not in_car) and (player != null and (player.weapon_id == 1 or player.weapon_id == 2))
	if crosshair: crosshair.visible = not in_car

	if btn_gas: btn_gas.visible = in_car
	if btn_brake: btn_brake.visible = in_car
	if btn_handbrake: btn_handbrake.visible = in_car
	if speed_lbl: speed_lbl.visible = in_car

func _reset_touch_state() -> void:
	_joy_touch_idx = -1
	_look_touch_idx = -1
	_mouse_mode = 0
	_gas_held = false
	_brake_held = false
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
	if player and weapon_wheel and not _locked and player.driving_vehicle == null:
		_reset_touch_state()
		weapon_wheel.open_wheel(player.weapon_id, player.ammo_mag, player.ammo_reserve, player.pistol_mag, player.pistol_reserve)

func _on_ammo_updated(mag: int, res: int, wid: int) -> void:
	if btn_attack:
		btn_attack.text = "ОГОНЬ" if wid == 1 else "УДАР"
	if btn_reload:
		btn_reload.visible = (wid == 1 or wid == 2) and (player == null or player.driving_vehicle == null)
	if weapon_lbl:
		weapon_lbl.text = "SG 553  %d / %d" % [mag, res] if wid == 1 else ("ПИСТОЛЕТ  %d / %d" % [mag, res] if wid == 2 else "КУЛАКИ")

func _add_top_right_hud() -> void:
	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	vbox.offset_left = -310.0
	vbox.offset_top = 20.0
	vbox.offset_right = -138.0
	vbox.offset_bottom = 140.0
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vbox)

	cash_lbl = Label.new()
	cash_lbl.text = _format_money(GameSettings.money)
	cash_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cash_lbl.add_theme_font_size_override("font_size", 20)
	cash_lbl.add_theme_color_override("font_color", Color(0.38, 0.84, 0.44, 1.0))
	cash_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	vbox.add_child(cash_lbl)

	clock_lbl = Label.new()
	clock_lbl.text = GameSettings.get_time_string() + "  •  NYC"
	clock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	clock_lbl.add_theme_font_size_override("font_size", 12)
	clock_lbl.add_theme_color_override("font_color", Color(0.90, 0.92, 0.96, 0.95))
	vbox.add_child(clock_lbl)

	weapon_lbl = Label.new()
	weapon_lbl.text = "КУЛАКИ"
	weapon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	weapon_lbl.add_theme_font_size_override("font_size", 12)
	weapon_lbl.add_theme_color_override("font_color", GTA_BLUE)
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
			stars_ctrl.draw_colored_polygon(pts, Color(0.98, 0.98, 1.0, 1.0) if active else Color(0.15, 0.16, 0.20, 0.55))
	)
	vbox.add_child(stars_ctrl)

	cash_delta_lbl = Label.new()
	cash_delta_lbl.text = ""
	cash_delta_lbl.modulate.a = 0.0
	cash_delta_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cash_delta_lbl.add_theme_font_size_override("font_size", 14)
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
	btn_menu.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98, 1.0))
	btn_menu.pressed.connect(func():
		Engine.time_scale = 1.0
		get_tree().call_deferred("change_scene_to_file", "res://scenes/MainMenu.tscn")
	)
	add_child(btn_menu)

func _add_overlays() -> void:
	fade_overlay = ColorRect.new()
	fade_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_overlay.color = Color(0, 0, 0, 0)
	fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_overlay.z_index = 40
	add_child(fade_overlay)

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

func _on_wanted_changed(stars: int, evading: bool) -> void:
	_wanted = stars
	_evading = evading
	if stars_ctrl:
		stars_ctrl.visible = (stars > 0)
		stars_ctrl.queue_redraw()

func _on_player_wasted() -> void:
	if _locked:
		return
	_locked = true
	_reset_touch_state()
	Engine.time_scale = 0.28
	var snd := AudioStreamPlayer.new()
	var st = load("res://assets/audio/wasted.wav")
	if st != null:
		snd.stream = st
		add_child(snd)
		snd.play()
	if wasted_lbl: wasted_lbl.visible = true
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(wasted_overlay, "color:a", 0.55, 0.45)
	tw.tween_interval(1.6)
	tw.tween_property(fade_overlay, "color:a", 1.0, 0.5)
	tw.tween_callback(func():
		Engine.time_scale = 1.0
		wasted_overlay.color.a = 0.0
		if wasted_lbl: wasted_lbl.visible = false
		if is_instance_valid(snd): snd.queue_free()
		emit_signal("wasted_sequence_done")
	)
	tw.tween_property(fade_overlay, "color:a", 0.0, 0.45)
	tw.tween_callback(func():
		_locked = false
	)

func show_area_banner(top_txt: String, sub_txt: String) -> void:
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
	if crosshair and crosshair.visible:
		crosshair.queue_redraw()
	if clock_lbl:
		clock_lbl.text = GameSettings.get_time_string() + "  •  NYC"

	if player and btn_door:
		var dp := player.get_door_prompt()
		btn_door.visible = (dp != "") and not _locked
		if dp != "":
			btn_door.text = dp

	if player and btn_enter_car:
		var in_car: bool = (player.driving_vehicle != null)
		var can_enter: bool = (player.nearby_vehicle != null)
		btn_enter_car.visible = (in_car or can_enter) and not _locked
		btn_enter_car.text = "ВЫЙТИ" if in_car else "СЕСТЬ В АВТО"

	if player and player.driving_vehicle != null and is_instance_valid(player.driving_vehicle):
		var veh: GTAVehicle = player.driving_vehicle
		var thr := 0.0
		if _gas_held:
			thr += 1.0
		if _brake_held:
			thr -= 1.0
		if absf(thr) < 0.05:
			thr = Input.get_action_strength("ui_up") - Input.get_action_strength("ui_down")
		veh.throttle_input = thr
		if _joy_touch_idx == -1 and _mouse_mode != 1:
			var kb_steer := Input.get_action_strength("ui_right") - Input.get_action_strength("ui_left")
			veh.steer_input = kb_steer
		if speed_lbl:
			var kmh := int(round(absf(veh.speed_fwd) * 3.6))
			speed_lbl.text = "%d KM/H" % kmh

	if stars_ctrl and _wanted > 0:
		if _evading:
			stars_ctrl.modulate.a = 0.25 if int(Time.get_ticks_msec() / 240) % 2 == 0 else 1.0
		else:
			stars_ctrl.modulate.a = 1.0
		stars_ctrl.queue_redraw()

func _is_over_button(pos: Vector2) -> bool:
	for b in [btn_sprint, btn_menu, btn_crouch, btn_jump, btn_door, btn_attack, btn_aim, btn_reload, btn_wheel, btn_enter_car, btn_gas, btn_brake, btn_handbrake]:
		if b and b.visible and b.get_global_rect().has_point(pos):
			return true
	return false

func _input(event: InputEvent) -> void:
	if not visible or player == null or _locked or player.cutscene_lock or (weapon_wheel and weapon_wheel.visible):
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
		if player.driving_vehicle != null and is_instance_valid(player.driving_vehicle):
			player.driving_vehicle.steer_input = 0.0
	if joy_knob and joy_bg:
		joy_knob.position = (joy_bg.size - joy_knob.size) * 0.5

func _update_joy(pos: Vector2) -> void:
	var delta := pos - _joy_center
	var dist := delta.length()
	if dist > JOY_RADIUS:
		delta = delta.normalized() * JOY_RADIUS
	if joy_knob and joy_bg:
		joy_knob.position = (joy_bg.size - joy_knob.size) * 0.5 + delta
	if player:
		var norm := Vector2(delta.x / JOY_RADIUS, delta.y / JOY_RADIUS)
		player.move_input = norm
		if player.driving_vehicle != null and is_instance_valid(player.driving_vehicle):
			player.driving_vehicle.steer_input = norm.x

func _on_sprint_pressed() -> void:
	if player and not _locked and player.driving_vehicle == null:
		if player.is_crouching:
			player.is_crouching = false
			if btn_crouch:
				_apply_btn_active(btn_crouch, false)
		player.is_sprinting = not player.is_sprinting
		_apply_btn_active(btn_sprint, player.is_sprinting, Color(0.95, 0.78, 0.22, 1.0))
