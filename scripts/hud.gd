extends CanvasLayer

var player: PlayerController
var world: VoxelWorld
var main_node: Node3D

var hotbar_slots: Array[int] = [
	Blocks.ID.GRASS, Blocks.ID.DIRT, Blocks.ID.STONE, Blocks.ID.COBBLE,
	Blocks.ID.PLANKS, Blocks.ID.LOG, Blocks.ID.GLASS, Blocks.ID.BRICKS, Blocks.ID.GLOWSTONE
]
var active_slot := 0
var hotbar_buttons: Array[Button] = []

var debug_label: Label
var toast_label: Label
var toast_timer := 0.0

var inv_panel: PanelContainer
var menu_panel: PanelContainer
var fly_btn: Button
var down_btn: Button

# Multi-touch tracking
var move_touch_id := -1
var move_origin := Vector2.ZERO
var look_touch_id := -1
var look_last := Vector2.ZERO
var joy_base: Control
var joy_knob: Control
const JOY_RADIUS := 68.0

var debug_tick := 0.0

func setup(p: PlayerController, w: VoxelWorld, m: Node3D) -> void:
	player = p
	world = w
	main_node = m

func _ready() -> void:
	_build_crosshair()
	_build_debug_pill()
	_build_joystick()
	_build_action_buttons()
	_build_hotbar()
	_build_inventory_panel()
	_build_menu_panel()
	_select_slot(0)

func _build_crosshair() -> void:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_CENTER)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)

	var h := ColorRect.new()
	h.color = Color(1, 1, 1, 0.85)
	h.size = Vector2(18, 2)
	h.position = Vector2(-9, -1)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(h)

	var v := ColorRect.new()
	v.color = Color(1, 1, 1, 0.85)
	v.size = Vector2(2, 18)
	v.position = Vector2(-1, -9)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(v)

func _build_debug_pill() -> void:
	var panel := PanelContainer.new()
	panel.position = Vector2(16, 14)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.12, 0.55)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(6)
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)

	debug_label = Label.new()
	debug_label.text = "NYC · FPS 60"
	debug_label.add_theme_font_size_override("font_size", 14)
	debug_label.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
	panel.add_child(debug_label)

	toast_label = Label.new()
	toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_label.position = Vector2(-140, 22)
	toast_label.custom_minimum_size = Vector2(280, 32)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.add_theme_font_size_override("font_size", 16)
	toast_label.add_theme_color_override("font_color", Color(1, 0.96, 0.72))
	toast_label.visible = false
	add_child(toast_label)

func _show_toast(msg: String) -> void:
	toast_label.text = msg
	toast_label.visible = true
	toast_timer = 2.0

func _build_joystick() -> void:
	joy_base = Control.new()
	joy_base.size = Vector2(JOY_RADIUS * 2.0, JOY_RADIUS * 2.0)
	joy_base.position = Vector2(64, 520)
	joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(joy_base)

	var ring := Panel.new()
	ring.size = joy_base.size
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rsb := StyleBoxFlat.new()
	rsb.bg_color = Color(0.08, 0.10, 0.14, 0.35)
	rsb.border_color = Color(1, 1, 1, 0.42)
	rsb.set_border_width_all(2)
	rsb.set_corner_radius_all(int(JOY_RADIUS))
	ring.add_theme_stylebox_override("panel", rsb)
	joy_base.add_child(ring)

	joy_knob = Panel.new()
	joy_knob.size = Vector2(54, 54)
	joy_knob.position = (joy_base.size - joy_knob.size) * 0.5
	joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ksb := StyleBoxFlat.new()
	ksb.bg_color = Color(1, 1, 1, 0.65)
	ksb.set_corner_radius_all(27)
	joy_knob.add_theme_stylebox_override("panel", ksb)
	joy_base.add_child(joy_knob)

func _make_touch_btn(txt: String, col: Color, min_sz := Vector2(78, 62)) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = min_sz
	b.add_theme_font_size_override("font_size", 15)
	b.focus_mode = Control.FOCUS_NONE
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.border_color = Color(1, 1, 1, 0.38)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	b.add_theme_stylebox_override("normal", sb)
	var sbp := sb.duplicate()
	sbp.bg_color = col.lightened(0.22)
	b.add_theme_stylebox_override("pressed", sbp)
	b.add_theme_stylebox_override("hover", sbp)
	return b

func _build_action_buttons() -> void:
	# Top-right Menu button
	var menu_btn := _make_touch_btn("MENU", Color(0.08, 0.12, 0.18, 0.65), Vector2(86, 44))
	menu_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	menu_btn.offset_left = -104
	menu_btn.offset_top = 14
	menu_btn.offset_right = -16
	menu_btn.offset_bottom = 58
	menu_btn.pressed.connect(func(): menu_panel.visible = not menu_panel.visible; inv_panel.visible = false)
	add_child(menu_btn)

	# Bottom-right Action cluster
	var cluster := Control.new()
	cluster.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	cluster.offset_left = -280
	cluster.offset_top = -235
	cluster.offset_right = -16
	cluster.offset_bottom = -90
	cluster.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cluster)

	var break_btn := _make_touch_btn("BREAK", Color(0.76, 0.24, 0.22, 0.72), Vector2(90, 62))
	break_btn.position = Vector2(10, 74)
	break_btn.pressed.connect(func(): player.try_break_block())
	cluster.add_child(break_btn)

	var place_btn := _make_touch_btn("PLACE", Color(0.22, 0.58, 0.34, 0.72), Vector2(90, 62))
	place_btn.position = Vector2(110, 74)
	place_btn.pressed.connect(func(): player.try_place_block())
	cluster.add_child(place_btn)

	var jump_btn := _make_touch_btn("JUMP", Color(0.18, 0.42, 0.76, 0.72), Vector2(90, 62))
	jump_btn.position = Vector2(110, 2)
	jump_btn.pressed.connect(func(): player.do_jump())
	cluster.add_child(jump_btn)

	fly_btn = _make_touch_btn("FLY", Color(0.42, 0.30, 0.68, 0.68), Vector2(90, 62))
	fly_btn.position = Vector2(10, 2)
	fly_btn.pressed.connect(func():
		player.toggle_fly()
		fly_btn.text = "WALK" if player.is_flying else "FLY"
		down_btn.visible = player.is_flying
		_show_toast("Fly mode ON" if player.is_flying else "Fly mode OFF")
	)
	cluster.add_child(fly_btn)

	down_btn = _make_touch_btn("DOWN", Color(0.26, 0.28, 0.36, 0.72), Vector2(56, 62))
	down_btn.position = Vector2(206, 2)
	down_btn.visible = false
	down_btn.pressed.connect(func(): player.fly_descend())
	cluster.add_child(down_btn)

func _build_hotbar() -> void:
	var bar := PanelContainer.new()
	bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bar.offset_left = -310
	bar.offset_right = 310
	bar.offset_top = -72
	bar.offset_bottom = -12
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.12, 0.68)
	sb.border_color = Color(1, 1, 1, 0.25)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(6)
	bar.add_theme_stylebox_override("panel", sb)
	add_child(bar)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 5)
	bar.add_child(hbox)

	hotbar_buttons.clear()
	for i in range(hotbar_slots.size()):
		var b := Button.new()
		b.custom_minimum_size = Vector2(54, 48)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 10)
		var slot_idx := i
		b.pressed.connect(func(): _select_slot(slot_idx))
		hbox.add_child(b)
		hotbar_buttons.append(b)

	var bag_btn := _make_touch_btn("...", Color(0.18, 0.22, 0.30, 0.85), Vector2(48, 48))
	bag_btn.pressed.connect(func(): inv_panel.visible = not inv_panel.visible; menu_panel.visible = false)
	hbox.add_child(bag_btn)
	_refresh_hotbar()

func _select_slot(idx: int) -> void:
	active_slot = idx
	player.selected_block = hotbar_slots[idx]
	_refresh_hotbar()

func _refresh_hotbar() -> void:
	for i in range(hotbar_buttons.size()):
		var bid := hotbar_slots[i]
		var b := hotbar_buttons[i]
		var col := Blocks.get_block_color(bid)
		b.text = Blocks.get_block_name(bid).left(6)
		var sb := StyleBoxFlat.new()
		sb.bg_color = col.darkened(0.18)
		sb.border_color = Color(1, 0.92, 0.32) if i == active_slot else Color(1, 1, 1, 0.28)
		sb.set_border_width_all(3 if i == active_slot else 1)
		sb.set_corner_radius_all(8)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_stylebox_override("pressed", sb)
		b.add_theme_color_override("font_color", Color.WHITE if col.get_luminance() < 0.6 else Color(0.1, 0.1, 0.12))

func _build_inventory_panel() -> void:
	inv_panel = PanelContainer.new()
	inv_panel.set_anchors_preset(Control.PRESET_CENTER)
	inv_panel.offset_left = -280
	inv_panel.offset_top = -170
	inv_panel.offset_right = 280
	inv_panel.offset_bottom = 170
	inv_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.10, 0.15, 0.94)
	sb.border_color = Color(1, 1, 1, 0.30)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(16)
	sb.set_content_margin_all(16)
	inv_panel.add_theme_stylebox_override("panel", sb)
	add_child(inv_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	inv_panel.add_child(v)

	var title := Label.new()
	title.text = "Select Block for Hotbar Slot %d" % (active_slot + 1)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	v.add_child(title)

	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	v.add_child(grid)

	for bid in Blocks.PLACEABLE_ORDER:
		var b := _make_touch_btn(Blocks.get_block_name(bid), Blocks.get_block_color(bid).darkened(0.22), Vector2(96, 46))
		b.add_theme_font_size_override("font_size", 12)
		var block_id: int = bid
		b.pressed.connect(func():
			hotbar_slots[active_slot] = block_id
			player.selected_block = block_id
			_refresh_hotbar()
			inv_panel.visible = false
			_show_toast("Equipped: " + Blocks.get_block_name(block_id))
		)
		grid.add_child(b)

	var close_b := _make_touch_btn("Close", Color(0.22, 0.24, 0.30), Vector2(120, 40))
	close_b.pressed.connect(func(): inv_panel.visible = false)
	v.add_child(close_b)

func _build_menu_panel() -> void:
	menu_panel = PanelContainer.new()
	menu_panel.set_anchors_preset(Control.PRESET_CENTER)
	menu_panel.offset_left = -190
	menu_panel.offset_top = -170
	menu_panel.offset_right = 190
	menu_panel.offset_bottom = 170
	menu_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.10, 0.15, 0.94)
	sb.border_color = Color(1, 1, 1, 0.30)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(16)
	sb.set_content_margin_all(18)
	menu_panel.add_theme_stylebox_override("panel", sb)
	add_child(menu_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	menu_panel.add_child(v)

	var t := Label.new()
	t.text = "NYC · Nightfall"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 22)
	v.add_child(t)

	var b_resume := _make_touch_btn("Resume", Color(0.22, 0.56, 0.34), Vector2(280, 44))
	b_resume.pressed.connect(func(): menu_panel.visible = false)
	v.add_child(b_resume)

	var b_save := _make_touch_btn("Save World", Color(0.18, 0.42, 0.72), Vector2(280, 44))
	b_save.pressed.connect(func():
		main_node.save_now()
		menu_panel.visible = false
		_show_toast("World saved!")
	)
	v.add_child(b_save)

	var b_time := _make_touch_btn("Toggle Day / Night", Color(0.54, 0.38, 0.16), Vector2(280, 44))
	b_time.pressed.connect(func():
		main_node.toggle_day_night()
		menu_panel.visible = false
	)
	v.add_child(b_time)

	var b_unstuck := _make_touch_btn("Teleport to Surface", Color(0.36, 0.28, 0.58), Vector2(280, 44))
	b_unstuck.pressed.connect(func():
		main_node.reset_player_position()
		menu_panel.visible = false
	)
	v.add_child(b_unstuck)

	var rd_row := HBoxContainer.new()
	v.add_child(rd_row)
	var rd_lbl := Label.new()
	rd_lbl.text = "Render Dist: %d " % world.render_distance
	rd_row.add_child(rd_lbl)
	var rd_slider := HSlider.new()
	rd_slider.min_value = 2
	rd_slider.max_value = 6
	rd_slider.step = 1
	rd_slider.value = world.render_distance
	rd_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rd_slider.value_changed.connect(func(val):
		world.render_distance = int(val)
		rd_lbl.text = "Render Dist: %d " % world.render_distance
		world.last_player_chunk = Vector2i(99999, 99999)
	)
	rd_row.add_child(rd_slider)

func _input(event: InputEvent) -> void:
	if inv_panel.visible or menu_panel.visible:
		move_touch_id = -1
		look_touch_id = -1
		player.move_input = Vector2.ZERO
		return

	var half_w := get_viewport().get_visible_rect().size.x * 0.45

	if event is InputEventScreenTouch:
		if event.pressed:
			if event.position.x < half_w and move_touch_id == -1:
				move_touch_id = event.index
				move_origin = event.position
				joy_base.position = event.position - joy_base.size * 0.5
				joy_knob.position = (joy_base.size - joy_knob.size) * 0.5
			elif event.position.x >= half_w and look_touch_id == -1:
				look_touch_id = event.index
				look_last = event.position
		else:
			if event.index == move_touch_id:
				move_touch_id = -1
				player.move_input = Vector2.ZERO
				joy_knob.position = (joy_base.size - joy_knob.size) * 0.5
			elif event.index == look_touch_id:
				look_touch_id = -1

	elif event is InputEventScreenDrag:
		if event.index == move_touch_id:
			var delta_v := event.position - move_origin
			var clamped := delta_v.limit_length(JOY_RADIUS)
			joy_knob.position = (joy_base.size - joy_knob.size) * 0.5 + clamped
			player.move_input = clamped / JOY_RADIUS
		elif event.index == look_touch_id:
			var d := event.position - look_last
			look_last = event.position
			player.add_look_delta(d)

func _process(delta: float) -> void:
	if toast_timer > 0.0:
		toast_timer -= delta
		if toast_timer <= 0.0:
			toast_label.visible = false

	debug_tick += delta
	if debug_tick >= 0.25:
		debug_tick = 0.0
		var p := player.global_position
		debug_label.text = "NYC · FPS %d · XYZ %d %d %d" % [Engine.get_frames_per_second(), floori(p.x), floori(p.y), floori(p.z)]
