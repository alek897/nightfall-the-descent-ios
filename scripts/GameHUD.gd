extends CanvasLayer
class_name GameHUD

const MAIN_MENU_SCENE := "res://scenes/MainMenu.tscn"
const SETTINGS_SCENE := "res://scenes/Settings.tscn"

var player: PlayerController

# Live minimap bounds matching living_room.glb
const ROOM_MIN_X := -2.70
const ROOM_MAX_X := 2.93
const ROOM_MIN_Z := -4.83
const ROOM_MAX_Z := 4.39

# Touch tracking for multitouch (joystick + camera look simultaneously)
var _joy_touch_id: int = -1
var _look_touch_id: int = -1
var _joy_center_global: Vector2 = Vector2.ZERO
var _joy_radius: float = 72.0
var _joy_knob: Control
var _joy_base: Control
var _look_last_pos: Vector2 = Vector2.ZERO

# HUD nodes
var _root: Control
var _minimap_canvas: Control
var _hp_fill: ColorRect
var _armor_fill: ColorRect
var _stars_row: HBoxContainer
var _money_lbl: Label
var _weapon_card: PanelContainer
var _ammo_lbl: Label
var _med_btn: Button

# Context-sensitive buttons
var _btn_crouch: Control
var _btn_walk: Control
var _btn_sprint: Control
var _btn_jump: Control
var _btn_punch: Control
var _btn_phone_bottom: Control
var _btn_car: Control
var _btn_fire: Control
var _btn_aim: Control
var _btn_reload: Control
var _btn_cover: Control

# Overlays
var _pause_overlay: Control
var _phone_overlay: Control
var _is_weapon_equipped: bool = false
var _is_near_vehicle: bool = false

func setup(p: PlayerController) -> void:
	player = p

func _ready() -> void:
	layer = 10
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_build_top_left()
	_build_top_right()
	_build_bottom_left()
	_build_bottom_center()
	_build_bottom_right()
	_build_pause_overlay()
	_build_phone_overlay()
	_apply_context_visibility()

func _process(_delta: float) -> void:
	if player == null:
		return
	_hp_fill.size.x = 160.0 * clampf(player.health / maxf(player.max_health, 1.0), 0.0, 1.0)
	_armor_fill.size.x = 160.0 * clampf(player.armor / maxf(player.max_armor, 1.0), 0.0, 1.0)
	_minimap_canvas.queue_redraw()
	_ammo_lbl.text = "%d / %d" % [player.ammo_in_mag, player.ammo_reserve]

	# Update context-sensitive Medkit visibility
	var needs_heal := (player.health < player.max_health - 0.5) or (player.armor < player.max_armor - 0.5)
	_med_btn.visible = needs_heal

	# Highlight toggleable buttons
	_set_circle_active(_btn_crouch, player.is_crouching)
	_set_circle_active(_btn_walk, player.is_walking)
	_set_circle_active(_btn_sprint, player.is_sprinting)

func set_weapon_equipped(equipped: bool) -> void:
	_is_weapon_equipped = equipped
	if player:
		player.weapon_equipped = equipped
	_apply_context_visibility()

func set_near_vehicle(near: bool) -> void:
	_is_near_vehicle = near
	_apply_context_visibility()

func _apply_context_visibility() -> void:
	# Buttons appear ONLY when needed right now
	_weapon_card.visible = _is_weapon_equipped
	_btn_fire.visible = _is_weapon_equipped
	_btn_aim.visible = _is_weapon_equipped
	_btn_reload.visible = _is_weapon_equipped
	_btn_cover.visible = _is_weapon_equipped
	_btn_car.visible = _is_near_vehicle

# ==================== TOP LEFT ====================
func _build_top_left() -> void:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_TOP_LEFT)
	box.offset_left = 22
	box.offset_top = 18
	box.offset_right = 270
	box.offset_bottom = 300
	box.add_theme_constant_override("separation", 8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(box)

	# Circular Minimap
	var map_wrap := Control.new()
	map_wrap.custom_minimum_size = Vector2(146, 146)
	map_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(map_wrap)

	_minimap_canvas = Control.new()
	_minimap_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_minimap_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap_canvas.draw.connect(_draw_minimap)
	map_wrap.add_child(_minimap_canvas)

	# Health + Armor Card
	var stat_panel := PanelContainer.new()
	stat_panel.add_theme_stylebox_override("panel", _glass_box(Color(0.10, 0.11, 0.16, 0.62), Color(1, 1, 1, 0.16), 8))
	stat_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(stat_panel)

	var stat_col := VBoxContainer.new()
	stat_col.add_theme_constant_override("separation", 6)
	stat_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stat_panel.add_child(stat_col)

	_hp_fill = _make_stat_bar(stat_col, VectorIcon.IconType.HEART, Color(0.96, 0.36, 0.42, 1.0), "ЗДОРОВЬЕ")
	_armor_fill = _make_stat_bar(stat_col, VectorIcon.IconType.SHIELD, Color(0.24, 0.80, 0.96, 1.0), "БРОНЯ")

	# Wanted Stars Bar
	var stars_panel := PanelContainer.new()
	stars_panel.add_theme_stylebox_override("panel", _glass_box(Color(0.10, 0.11, 0.16, 0.62), Color(1, 1, 1, 0.14), 8))
	stars_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(stars_panel)

	_stars_row = HBoxContainer.new()
	_stars_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_stars_row.add_theme_constant_override("separation", 6)
	_stars_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stars_panel.add_child(_stars_row)

	for i in 5:
		var st := VectorIcon.new()
		st.icon_type = VectorIcon.IconType.STAR
		st.icon_color = Color(0.96, 0.72, 0.28, 0.28)
		st.custom_minimum_size = Vector2(20, 20)
		_stars_row.add_child(st)

	var badge := VectorIcon.new()
	badge.icon_type = VectorIcon.IconType.POLICE
	badge.icon_color = Color(0.95, 0.74, 0.62, 0.85)
	badge.custom_minimum_size = Vector2(22, 22)
	_stars_row.add_child(badge)

func _make_stat_bar(parent: VBoxContainer, ic_type: VectorIcon.IconType, col: Color, text: String) -> ColorRect:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)

	var ic := VectorIcon.new()
	ic.icon_type = ic_type
	ic.icon_color = col
	ic.custom_minimum_size = Vector2(16, 16)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)

	var track := Control.new()
	track.custom_minimum_size = Vector2(160, 8)
	track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(track)

	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.06, 0.10, 0.78)
	bg.size = Vector2(160, 8)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(bg)

	var fill := ColorRect.new()
	fill.color = col
	fill.size = Vector2(160, 8)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(fill)

	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", Color(0.94, 0.96, 1.0, 0.88))
	row.add_child(lbl)
	return fill

func _draw_minimap() -> void:
	var c := _minimap_canvas.size * 0.5
	var r := minf(c.x, c.y) - 4.0
	# Dark circular map background
	_minimap_canvas.draw_circle(c, r, Color(0.11, 0.13, 0.18, 0.88))

	# Draw simplified room rectangle inside minimap
	var room_w := r * 0.92
	var room_h := r * 1.44
	var room_rect := Rect2(c.x - room_w * 0.5, c.y - room_h * 0.5, room_w, room_h)
	_minimap_canvas.draw_rect(room_rect, Color(0.24, 0.27, 0.34, 0.90), true)
	_minimap_canvas.draw_rect(room_rect, Color(0.55, 0.62, 0.75, 0.55), false, 1.5)

	# Coffee table & rug hint inside room
	var rug := Rect2(c.x - room_w * 0.24, c.y - room_h * 0.34, room_w * 0.48, room_h * 0.38)
	_minimap_canvas.draw_rect(rug, Color(0.32, 0.35, 0.44, 0.75), true)
	var tbl := Rect2(c.x - room_w * 0.10, c.y - room_h * 0.24, room_w * 0.20, room_h * 0.22)
	_minimap_canvas.draw_rect(tbl, Color(0.14, 0.15, 0.20, 0.92), true)

	# Player position dot + directional arrow
	if player:
		var nx := clampf((player.global_position.x - ROOM_MIN_X) / (ROOM_MAX_X - ROOM_MIN_X), 0.0, 1.0)
		var nz := clampf((player.global_position.z - ROOM_MIN_Z) / (ROOM_MAX_Z - ROOM_MIN_Z), 0.0, 1.0)
		var px := room_rect.position.x + nx * room_rect.size.x
		var py := room_rect.position.y + nz * room_rect.size.y
		var p_pos := Vector2(px, py)
		var yaw := -player.get_camera_yaw() - PI * 0.5
		var tip := p_pos + Vector2(cos(yaw), sin(yaw)) * 8.0
		var left := p_pos + Vector2(cos(yaw + 2.4), sin(yaw + 2.4)) * 6.0
		var right := p_pos + Vector2(cos(yaw - 2.4), sin(yaw - 2.4)) * 6.0
		_minimap_canvas.draw_colored_polygon(PackedVector2Array([tip, left, right]), Color(0.95, 0.97, 1.0, 1.0))

	# Outer rim
	_minimap_canvas.draw_arc(c, r, 0.0, TAU, 48, Color(0.92, 0.94, 0.98, 0.55), 2.2, true)
	# North dot indicator
	_minimap_canvas.draw_circle(Vector2(c.x, c.y - r), 9.0, Color(0.14, 0.15, 0.22, 0.92))
	var f := ThemeDB.fallback_font
	if f:
		_minimap_canvas.draw_string(f, Vector2(c.x - 4.0, c.y - r + 4.0), "N", HORIZONTAL_ALIGNMENT_CENTER, -1, 11, Color(1, 1, 1, 0.95))

# ==================== TOP RIGHT ====================
func _build_top_right() -> void:
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	col.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	col.offset_left = -230
	col.offset_right = -22
	col.offset_top = 18
	col.offset_bottom = 220
	col.alignment = BoxContainer.ALIGNMENT_BEGIN
	col.add_theme_constant_override("separation", 8)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(col)

	var top_btns := HBoxContainer.new()
	top_btns.alignment = BoxContainer.ALIGNMENT_END
	top_btns.add_theme_constant_override("separation", 10)
	col.add_child(top_btns)

	var phone_btn := _make_square_icon_btn(VectorIcon.IconType.PHONE, func(): _toggle_phone())
	top_btns.add_child(phone_btn)

	var pause_btn := _make_square_icon_btn(VectorIcon.IconType.PAUSE, func(): _toggle_pause(true))
	top_btns.add_child(pause_btn)

	# Context-sensitive Weapon Card (AK-47 + 30/120) — hidden while unarmed!
	_weapon_card = PanelContainer.new()
	_weapon_card.add_theme_stylebox_override("panel", _glass_box(Color(0.10, 0.11, 0.16, 0.68), Color(1, 1, 1, 0.18), 8))
	col.add_child(_weapon_card)

	var w_col := VBoxContainer.new()
	w_col.add_theme_constant_override("separation", 4)
	_weapon_card.add_child(w_col)

	var ak := VectorIcon.new()
	ak.icon_type = VectorIcon.IconType.AK47
	ak.icon_color = Color(0.96, 0.98, 1.0, 0.92)
	ak.custom_minimum_size = Vector2(150, 36)
	w_col.add_child(ak)

	_ammo_lbl = Label.new()
	_ammo_lbl.text = "30 / 120"
	_ammo_lbl.add_theme_font_size_override("font_size", 15)
	_ammo_lbl.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 0.95))
	w_col.add_child(_ammo_lbl)

	# Money Pill
	var money_panel := PanelContainer.new()
	money_panel.add_theme_stylebox_override("panel", _glass_box(Color(0.10, 0.11, 0.16, 0.68), Color(1, 1, 1, 0.18), 8))
	money_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	col.add_child(money_panel)

	_money_lbl = Label.new()
	_money_lbl.text = "₽ 2,450,800"
	_money_lbl.add_theme_font_size_override("font_size", 18)
	_money_lbl.add_theme_color_override("font_color", Color(0.97, 0.98, 1.0, 0.96))
	money_panel.add_child(_money_lbl)

# ==================== BOTTOM LEFT ====================
func _build_bottom_left() -> void:
	# Virtual Joystick
	_joy_base = Control.new()
	_joy_base.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_joy_base.offset_left = 48
	_joy_base.offset_top = -208
	_joy_base.offset_right = 208
	_joy_base.offset_bottom = -48
	_joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_base.draw.connect(_draw_joystick_base)
	_root.add_child(_joy_base)

	_joy_knob = Control.new()
	_joy_knob.size = Vector2(64, 64)
	_joy_knob.position = Vector2(48, 48)
	_joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_knob.draw.connect(func():
		var c := _joy_knob.size * 0.5
		_joy_knob.draw_circle(c, 30.0, Color(0.75, 0.78, 0.86, 0.34))
		_joy_knob.draw_arc(c, 30.0, 0.0, TAU, 32, Color(1, 1, 1, 0.65), 2.0, true)
	)
	_joy_base.add_child(_joy_knob)

	# ПРИСЕД button
	_btn_crouch = _make_circle_action(Vector2(228, -148), 54, VectorIcon.IconType.CROUCH, "ПРИСЕД", Color(1, 1, 1, 0.92), Color(0.14, 0.14, 0.20, 0.62), Color(1, 1, 1, 0.38), func():
		if player: player.toggle_crouch()
	, Control.PRESET_BOTTOM_LEFT)

	# ШАГ button
	_btn_walk = _make_circle_action(Vector2(214, -76), 54, VectorIcon.IconType.WALK, "ШАГ", Color(1, 1, 1, 0.92), Color(0.14, 0.14, 0.20, 0.62), Color(1, 1, 1, 0.38), func():
		if player: player.toggle_walk()
	, Control.PRESET_BOTTOM_LEFT)

	# Context-sensitive Medkit + Armor quick pill (shown ONLY when damaged!)
	_med_btn = Button.new()
	_med_btn.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_med_btn.offset_left = 290
	_med_btn.offset_top = -68
	_med_btn.offset_right = 374
	_med_btn.offset_bottom = -26
	_med_btn.focus_mode = Control.FOCUS_NONE
	_med_btn.visible = false
	_med_btn.add_theme_stylebox_override("normal", _glass_box(Color(0.14, 0.15, 0.22, 0.72), Color(1, 1, 1, 0.32), 10))
	_med_btn.pressed.connect(func():
		if player:
			player.health = player.max_health
			player.armor = player.max_armor
	)
	_root.add_child(_med_btn)

	var m_row := HBoxContainer.new()
	m_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m_row.alignment = BoxContainer.ALIGNMENT_CENTER
	m_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m_row.add_theme_constant_override("separation", 6)
	_med_btn.add_child(m_row)

	var mk := VectorIcon.new()
	mk.icon_type = VectorIcon.IconType.MEDKIT
	mk.custom_minimum_size = Vector2(20, 20)
	m_row.add_child(mk)

	var vt := VectorIcon.new()
	vt.icon_type = VectorIcon.IconType.VEST
	vt.custom_minimum_size = Vector2(20, 20)
	m_row.add_child(vt)

func _draw_joystick_base() -> void:
	var c := _joy_base.size * 0.5
	var r := 76.0
	_joy_base.draw_circle(c, r, Color(0.12, 0.13, 0.18, 0.38))
	_joy_base.draw_arc(c, r, 0.0, TAU, 48, Color(1, 1, 1, 0.35), 2.0, true)
	_joy_base.draw_arc(c, r * 0.80, 0.0, TAU, 40, Color(1, 1, 1, 0.16), 1.5, true)
	# Directional chevrons
	var col := Color(1, 1, 1, 0.55)
	_joy_base.draw_line(c + Vector2(-58, 0), c + Vector2(-52, -6), col, 2.0, true)
	_joy_base.draw_line(c + Vector2(-58, 0), c + Vector2(-52, 6), col, 2.0, true)
	_joy_base.draw_line(c + Vector2(58, 0), c + Vector2(52, -6), col, 2.0, true)
	_joy_base.draw_line(c + Vector2(58, 0), c + Vector2(52, 6), col, 2.0, true)
	_joy_base.draw_line(c + Vector2(0, -58), c + Vector2(-6, -52), col, 2.0, true)
	_joy_base.draw_line(c + Vector2(0, -58), c + Vector2(6, -52), col, 2.0, true)
	_joy_base.draw_line(c + Vector2(0, 58), c + Vector2(-6, 52), col, 2.0, true)
	_joy_base.draw_line(c + Vector2(0, 58), c + Vector2(6, 52), col, 2.0, true)

# ==================== BOTTOM CENTER ====================
func _build_bottom_center() -> void:
	var pill := PanelContainer.new()
	pill.set_anchors_preset(Control.PRESET_BOTTOM_CENTER)
	pill.offset_left = -84
	pill.offset_right = 84
	pill.offset_top = -54
	pill.offset_bottom = -20
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_theme_stylebox_override("panel", _glass_box(Color(0.10, 0.11, 0.16, 0.62), Color(1, 1, 1, 0.22), 14))
	_root.add_child(pill)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(row)

	var mi := VectorIcon.new()
	mi.icon_type = VectorIcon.IconType.MOUSE_LOOK
	mi.custom_minimum_size = Vector2(14, 16)
	row.add_child(mi)

	var lbl := Label.new()
	lbl.text = "ОСМОТРЕТЬСЯ"
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0, 0.90))
	row.add_child(lbl)

# ==================== BOTTOM RIGHT ====================
func _build_bottom_right() -> void:
	# Always visible in exploration mode
	_btn_sprint = _make_circle_action(Vector2(-74, -296), 54, VectorIcon.IconType.SPRINT, "БЕГ", Color(1, 1, 1, 0.95), Color(0.14, 0.14, 0.20, 0.62), Color(1, 1, 1, 0.38), func():
		if player: player.set_sprinting(not player.is_sprinting)
	, Control.PRESET_BOTTOM_RIGHT)

	_btn_jump = _make_circle_action(Vector2(-74, -196), 54, VectorIcon.IconType.JUMP, "ПРЫЖОК", Color(1, 1, 1, 0.95), Color(0.14, 0.14, 0.20, 0.62), Color(1, 1, 1, 0.38), func():
		if player: player.trigger_jump()
	, Control.PRESET_BOTTOM_RIGHT)

	_btn_punch = _make_circle_action(Vector2(-92, -88), 54, VectorIcon.IconType.PUNCH, "УДАР", Color(1, 1, 1, 0.95), Color(0.14, 0.14, 0.20, 0.62), Color(1, 1, 1, 0.38), func():
		if player: player.trigger_punch()
	, Control.PRESET_BOTTOM_RIGHT)

	_btn_phone_bottom = _make_circle_action(Vector2(-390, -68), 46, VectorIcon.IconType.PHONE, "ТЕЛЕФОН", Color(1, 1, 1, 0.92), Color(0.14, 0.14, 0.20, 0.62), Color(1, 1, 1, 0.32), func():
		_toggle_phone()
	, Control.PRESET_BOTTOM_RIGHT)

	# Context-sensitive: Weapon & Vehicle buttons (hidden until needed!)
	_btn_fire = _make_circle_action(Vector2(-190, -172), 92, VectorIcon.IconType.CROSSHAIR, "ОГОНЬ", Color(1.0, 0.68, 0.66, 1.0), Color(0.32, 0.12, 0.14, 0.72), Color(1.0, 0.45, 0.44, 0.95), func():
		if player and player.ammo_in_mag > 0:
			player.ammo_in_mag -= 1
	, Control.PRESET_BOTTOM_RIGHT)

	_btn_aim = _make_circle_action(Vector2(-176, -280), 54, VectorIcon.IconType.CROSSHAIR, "ПРИЦЕЛ", Color(1, 1, 1, 0.95), Color(0.14, 0.14, 0.20, 0.62), Color(1, 1, 1, 0.38), func():
		pass
	, Control.PRESET_BOTTOM_RIGHT)

	_btn_reload = _make_circle_action(Vector2(-268, -242), 54, VectorIcon.IconType.RELOAD, "ПЕРЕЗАРЯДКА", Color(1, 1, 1, 0.95), Color(0.14, 0.14, 0.20, 0.62), Color(1, 1, 1, 0.38), func():
		if player:
			var need := 30 - player.ammo_in_mag
			var take := mini(need, player.ammo_reserve)
			player.ammo_in_mag += take
			player.ammo_reserve -= take
	, Control.PRESET_BOTTOM_RIGHT)

	_btn_cover = _make_circle_action(Vector2(-236, -78), 54, VectorIcon.IconType.COVER, "УКРЫТИЕ", Color(1, 1, 1, 0.95), Color(0.14, 0.14, 0.20, 0.62), Color(1, 1, 1, 0.38), func():
		pass
	, Control.PRESET_BOTTOM_RIGHT)

	_btn_car = _make_circle_action(Vector2(-304, -158), 64, VectorIcon.IconType.CAR, "В АВТО", Color(1.0, 0.78, 0.44, 1.0), Color(0.32, 0.18, 0.10, 0.72), Color(1.0, 0.62, 0.28, 0.95), func():
		pass
	, Control.PRESET_BOTTOM_RIGHT)

func _make_circle_action(pos_offset: Vector2, diameter: float, ic_type: VectorIcon.IconType, label_text: String, icon_col: Color, bg_col: Color, border_col: Color, on_press: Callable, anchor: int) -> Control:
	var wrap := Control.new()
	wrap.set_anchors_preset(anchor)
	wrap.offset_left = pos_offset.x - diameter * 0.5
	wrap.offset_top = pos_offset.y - diameter * 0.5
	wrap.offset_right = pos_offset.x + diameter * 0.5
	wrap.offset_bottom = pos_offset.y + diameter * 0.5
	wrap.set_meta("bg_col", bg_col)
	wrap.set_meta("border_col", border_col)
	_root.add_child(wrap)

	var btn := Button.new()
	btn.name = "CircleBtn"
	btn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_stylebox_override("normal", _circle_style(diameter, bg_col, border_col, 2))
	btn.add_theme_stylebox_override("hover", _circle_style(diameter, bg_col.lightened(0.14), border_col, 2))
	btn.add_theme_stylebox_override("pressed", _circle_style(diameter, Color(0.22, 0.80, 0.90, 0.65), Color(1, 1, 1, 0.95), 3))
	btn.pressed.connect(on_press)
	wrap.add_child(btn)

	var ic := VectorIcon.new()
	ic.icon_type = ic_type
	ic.icon_color = icon_col
	ic.custom_minimum_size = Vector2(diameter * 0.52, diameter * 0.52)
	ic.position = Vector2(diameter * 0.24, diameter * 0.24)
	wrap.add_child(ic)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.position = Vector2(-24, diameter + 4)
	lbl.size = Vector2(diameter + 48, 18)
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0, 0.94))
	lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	wrap.add_child(lbl)
	return wrap

func _set_circle_active(wrap: Control, active: bool) -> void:
	if wrap == null:
		return
	var btn := wrap.get_node_or_null("CircleBtn") as Button
	if btn == null:
		return
	var diameter := wrap.size.x
	var bg: Color = Color(0.16, 0.72, 0.82, 0.72) if active else wrap.get_meta("bg_col")
	var bd: Color = Color(0.42, 0.96, 1.0, 0.98) if active else wrap.get_meta("border_col")
	btn.add_theme_stylebox_override("normal", _circle_style(diameter, bg, bd, 2))

func _make_square_icon_btn(ic_type: VectorIcon.IconType, on_press: Callable) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(44, 44)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_stylebox_override("normal", _glass_box(Color(0.10, 0.11, 0.16, 0.66), Color(1, 1, 1, 0.22), 8))
	btn.add_theme_stylebox_override("hover", _glass_box(Color(0.18, 0.20, 0.28, 0.82), Color(0.95, 0.42, 0.74, 0.72), 8))
	btn.pressed.connect(on_press)

	var ic := VectorIcon.new()
	ic.icon_type = ic_type
	ic.icon_color = Color(0.96, 0.98, 1.0, 0.95)
	ic.position = Vector2(11, 11)
	ic.custom_minimum_size = Vector2(22, 22)
	btn.add_child(ic)
	return btn

# ==================== MULTITOUCH INPUT ====================
func _input(event: InputEvent) -> void:
	if _pause_overlay.visible or _phone_overlay.visible or player == null:
		return

	var vp_size := _root.get_viewport_rect().size
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			# Left-bottom quadrant -> virtual joystick
			if st.position.x < vp_size.x * 0.34 and st.position.y > vp_size.y * 0.42 and _joy_touch_id == -1:
				_joy_touch_id = st.index
				_joy_center_global = _joy_base.get_global_rect().get_center()
				_update_joystick(st.position)
			# Right side -> camera look
			elif st.position.x >= vp_size.x * 0.34 and _look_touch_id == -1:
				_look_touch_id = st.index
				_look_last_pos = st.position
		else:
			if st.index == _joy_touch_id:
				_joy_touch_id = -1
				_reset_joystick()
			elif st.index == _look_touch_id:
				_look_touch_id = -1

	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _joy_touch_id:
			_update_joystick(sd.position)
		elif sd.index == _look_touch_id:
			var rel := sd.position - _look_last_pos
			_look_last_pos = sd.position
			player.rotate_camera(rel)

func _update_joystick(touch_pos: Vector2) -> void:
	var delta := touch_pos - _joy_center_global
	var len := delta.length()
	if len > _joy_radius:
		delta = delta.normalized() * _joy_radius
	_joy_knob.position = (_joy_base.size * 0.5) - (_joy_knob.size * 0.5) + delta
	player.move_input = delta / _joy_radius

func _reset_joystick() -> void:
	_joy_knob.position = (_joy_base.size * 0.5) - (_joy_knob.size * 0.5)
	if player:
		player.move_input = Vector2.ZERO

# ==================== OVERLAYS ====================
func _build_pause_overlay() -> void:
	_pause_overlay = ColorRect.new()
	_pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.color = Color(0.05, 0.06, 0.10, 0.72)
	_pause_overlay.visible = false
	_root.add_child(_pause_overlay)

	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.offset_left = -160
	card.offset_right = 160
	card.offset_top = -150
	card.offset_bottom = 150
	card.add_theme_stylebox_override("panel", _glass_box(Color(0.14, 0.13, 0.20, 0.92), Color(0.95, 0.42, 0.74, 0.72), 14))
	_pause_overlay.add_child(card)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 12)
	card.add_child(col)

	var title := Label.new()
	title.text = "ПАУЗА"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	col.add_child(title)

	col.add_child(_make_overlay_btn("ПРОДОЛЖИТЬ", Color(0.18, 0.72, 0.82, 0.88), func(): _toggle_pause(false)))
	col.add_child(_make_overlay_btn("НАСТРОЙКИ", Color(0.20, 0.19, 0.28, 0.88), func():
		get_tree().paused = false
		get_tree().change_scene_to_file(SETTINGS_SCENE)
	))
	col.add_child(_make_overlay_btn("В МЕНЮ", Color(0.32, 0.16, 0.20, 0.88), func():
		get_tree().paused = false
		get_tree().change_scene_to_file(MAIN_MENU_SCENE)
	))

func _build_phone_overlay() -> void:
	_phone_overlay = ColorRect.new()
	_phone_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_phone_overlay.color = Color(0.0, 0.0, 0.0, 0.45)
	_phone_overlay.visible = false
	_root.add_child(_phone_overlay)

	var phone := PanelContainer.new()
	phone.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	phone.offset_left = -256
	phone.offset_right = -26
	phone.offset_top = -410
	phone.offset_bottom = -30
	phone.add_theme_stylebox_override("panel", _glass_box(Color(0.08, 0.09, 0.14, 0.96), Color(0.95, 0.42, 0.74, 0.65), 22))
	_phone_overlay.add_child(phone)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	phone.add_child(col)

	var clock := Label.new()
	clock.text = "22:45"
	clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock.add_theme_font_size_override("font_size", 32)
	clock.add_theme_color_override("font_color", Color(1, 1, 1, 0.98))
	col.add_child(clock)

	var sub := Label.new()
	sub.text = "РОССИЯ X • СЕТЬ"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 11)
	sub.add_theme_color_override("font_color", Color(0.32, 0.90, 0.96, 0.9))
	col.add_child(sub)

	var info := Label.new()
	info.text = "Баланс: ₽ 2,450,800\nЛокация: Квартира\nЗадания: Скоро"
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_theme_font_size_override("font_size", 13)
	info.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98, 0.9))
	col.add_child(info)

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(sp)

	col.add_child(_make_overlay_btn("ЗАКРЫТЬ", Color(0.24, 0.22, 0.34, 0.92), func(): _phone_overlay.visible = false))

func _toggle_pause(show_pause: bool) -> void:
	_pause_overlay.visible = show_pause
	if show_pause:
		_phone_overlay.visible = false
		_reset_joystick()

func _toggle_phone() -> void:
	if _pause_overlay.visible:
		return
	_phone_overlay.visible = not _phone_overlay.visible
	if _phone_overlay.visible:
		_reset_joystick()

func _make_overlay_btn(text: String, bg: Color, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(240, 44)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_stylebox_override("normal", _glass_box(bg, Color(1, 1, 1, 0.25), 10))
	b.add_theme_stylebox_override("hover", _glass_box(bg.lightened(0.15), Color(1, 1, 1, 0.65), 10))
	b.pressed.connect(on_press)
	return b

func _glass_box(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

func _circle_style(diameter: float, bg: Color, border: Color, bw: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(int(diameter * 0.5))
	return sb
