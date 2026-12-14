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
var minimap: GTAMinimap = null
var banner_panel: PanelContainer = null

var _joy_touch_idx := -1
var _look_touch_idx := -1
var _joy_center := Vector2.ZERO
var _mouse_mode := 0
var _saw_screen_touch := false
const JOY_RADIUS := 56.0
const GTA_BLUE := Color(0.294, 0.639, 0.890, 1.0)

func _ready() -> void:
	if joy_zone:
		joy_zone.offset_left = 244.0
		joy_zone.offset_right = 410.0
	if joy_bg:
		_joy_center = joy_bg.global_position + joy_bg.size * 0.5
	_style_sprint_btn()
	_add_minimap()
	_add_gta_action_buttons()
	_add_top_right_hud()
	_show_area_banner()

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
	btn_sprint.offset_left = -104.0
	btn_sprint.offset_top = -98.0
	btn_sprint.offset_right = -28.0
	btn_sprint.offset_bottom = -26.0
	btn_sprint.add_theme_font_size_override("font_size", 13)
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
	minimap = GTAMinimap.new()
	minimap.player = player
	minimap.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	minimap.offset_left = 26.0
	minimap.offset_top = -148.0
	minimap.offset_right = 222.0
	minimap.offset_bottom = -22.0
	add_child(minimap)

func _add_gta_action_buttons() -> void:
	# Jump button (above Sprint)
	btn_jump = Button.new()
	btn_jump.text = "ПРЫЖОК"
	btn_jump.focus_mode = Control.FOCUS_NONE
	btn_jump.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_jump.offset_left = -104.0
	btn_jump.offset_top = -182.0
	btn_jump.offset_right = -28.0
	btn_jump.offset_bottom = -112.0
	btn_jump.add_theme_font_size_override("font_size", 12)
	_apply_btn_active(btn_jump, false)
	btn_jump.pressed.connect(func():
		if player: player.jump()
	)
	add_child(btn_jump)

	# Crouch / Stealth button (left of Sprint)
	btn_crouch = Button.new()
	btn_crouch.text = "ПРИСЕД"
	btn_crouch.focus_mode = Control.FOCUS_NONE
	btn_crouch.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_crouch.offset_left = -194.0
	btn_crouch.offset_top = -98.0
	btn_crouch.offset_right = -118.0
	btn_crouch.offset_bottom = -26.0
	btn_crouch.add_theme_font_size_override("font_size", 12)
	_apply_btn_active(btn_crouch, false)
	btn_crouch.pressed.connect(func():
		if player:
			player.toggle_crouch()
			_apply_btn_active(btn_crouch, player.is_crouching, GTA_BLUE)
			_apply_btn_active(btn_sprint, player.is_sprinting, Color(0.95, 0.78, 0.22, 1.0))
	)
	add_child(btn_crouch)

	# Context Sit / Stand button (GTA 6 style)
	btn_sit = Button.new()
	btn_sit.text = "СЕСТЬ"
	btn_sit.visible = false
	btn_sit.focus_mode = Control.FOCUS_NONE
	btn_sit.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_sit.offset_left = -226.0
	btn_sit.offset_top = -172.0
	btn_sit.offset_right = -118.0
	btn_sit.offset_bottom = -118.0
	btn_sit.add_theme_font_size_override("font_size", 13)
	_apply_btn_active(btn_sit, true, GTA_BLUE)
	btn_sit.pressed.connect(func():
		if player:
			player.toggle_sit()
			_apply_btn_active(btn_crouch, player.is_crouching, GTA_BLUE)
	)
	add_child(btn_sit)

func _add_top_right_hud() -> void:
	# GTA V Cash & Clock display next to Menu button
	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	vbox.offset_left = -290.0
	vbox.offset_top = 22.0
	vbox.offset_right = -138.0
	vbox.offset_bottom = 72.0
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vbox)

	var cash := Label.new()
	cash.text = "$ 2,450"
	cash.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cash.add_theme_font_size_override("font_size", 20)
	cash.add_theme_color_override("font_color", Color(0.38, 0.80, 0.42, 1.0))
	cash.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	cash.add_theme_constant_override("shadow_offset_x", 2)
	cash.add_theme_constant_override("shadow_offset_y", 2)
	vbox.add_child(cash)

	var clock := Label.new()
	clock.text = "23:42  •  NYC"
	clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	clock.add_theme_font_size_override("font_size", 12)
	clock.add_theme_color_override("font_color", Color(0.88, 0.90, 0.95, 0.92))
	clock.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	vbox.add_child(clock)

	# Menu button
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
		get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
	)
	add_child(btn_menu)

func _show_area_banner() -> void:
	banner_panel = PanelContainer.new()
	banner_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	banner_panel.offset_left = 26.0
	banner_panel.offset_top = 24.0
	banner_panel.offset_right = 340.0
	banner_panel.offset_bottom = 74.0
	banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.08, 0.84)
	sb.border_width_left = 4
	sb.border_color = GTA_BLUE
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	banner_panel.add_theme_stylebox_override("panel", sb)
	add_child(banner_panel)

	var vb := VBoxContainer.new()
	banner_panel.add_child(vb)
	var t1 := Label.new()
	t1.text = "NEW YORK CRIMES"
	t1.add_theme_font_size_override("font_size", 11)
	t1.add_theme_color_override("font_color", GTA_BLUE)
	vb.add_child(t1)
	var t2 := Label.new()
	t2.text = "АПАРТАМЕНТЫ • НОЧЬ"
	t2.add_theme_font_size_override("font_size", 16)
	t2.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0, 1.0))
	vb.add_child(t2)

	banner_panel.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(banner_panel, "modulate:a", 1.0, 0.45)
	tw.tween_interval(2.8)
	tw.tween_property(banner_panel, "modulate:a", 0.0, 0.65)
	tw.tween_callback(func():
		if is_instance_valid(banner_panel):
			banner_panel.queue_free()
	)

func _process(_delta: float) -> void:
	if player and btn_sit:
		var lbl := player.get_nearby_seat_name()
		if lbl != "":
			btn_sit.visible = true
			btn_sit.text = lbl
		else:
			btn_sit.visible = false

func _is_over_button(pos: Vector2) -> bool:
	for b in [btn_sprint, btn_menu, btn_crouch, btn_jump, btn_sit]:
		if b and b.visible and b.get_global_rect().has_point(pos):
			return true
	return false

func _input(event: InputEvent) -> void:
	if player == null:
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
	if player:
		if player.is_crouching:
			player.is_crouching = false
			if btn_crouch:
				_apply_btn_active(btn_crouch, false)
		player.is_sprinting = not player.is_sprinting
		_apply_btn_active(btn_sprint, player.is_sprinting, Color(0.95, 0.78, 0.22, 1.0))
