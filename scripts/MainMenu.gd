extends Control

const SETTINGS_SCENE := "res://scenes/Settings.tscn"
const SHOP_SCENE := "res://scenes/Shop.tscn"
const MENU_BG_PATH := "res://assets/textures/menu_bg.jpg"

var _fade_overlay: ColorRect
var _toast_panel: PanelContainer
var _toast_label: Label
var _toast_tween: Tween
var _play_button: Button
var _shop_button: Button
var _settings_button: Button
var _exit_button: Button

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_show_boot_log.call_deferred()
	_build_top_right_hud()
	_build_left_menu()
	_build_bottom_left_footer()
	_build_toast()
	_build_fade_in()

func _build_background() -> void:
	var bg := ParallaxBackgroundController.new()
	bg.name = "ParallaxBackground"
	bg.background_texture = load(MENU_BG_PATH) as Texture2D
	bg.is_settings_mode = false
	bg.max_shift_px = 26.0
	bg.idle_drift_px = 8.0
	add_child(bg)

func _build_top_right_hud() -> void:
	var bar := HBoxContainer.new()
	bar.name = "TopRightHUD"
	bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	bar.offset_left = -490
	bar.offset_right = -28
	bar.offset_top = 24
	bar.offset_bottom = 72
	bar.alignment = BoxContainer.ALIGNMENT_END
	bar.add_theme_constant_override("separation", 10)
	add_child(bar)

	# Level Pill (Уровень 22)
	var level_pill := _make_glass_pill(190, 44)
	bar.add_child(level_pill)

	var lv_row := HBoxContainer.new()
	lv_row.add_theme_constant_override("separation", 8)
	lv_row.alignment = BoxContainer.ALIGNMENT_CENTER
	level_pill.add_child(lv_row)

	var badge := _make_level_circle("22")
	lv_row.add_child(badge)

	var lv_col := VBoxContainer.new()
	lv_col.alignment = BoxContainer.ALIGNMENT_CENTER
	lv_col.add_theme_constant_override("separation", 4)
	lv_row.add_child(lv_col)

	var lv_lbl := Label.new()
	lv_lbl.text = "Уровень"
	lv_lbl.add_theme_font_size_override("font_size", 13)
	lv_lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 0.99, 0.95))
	lv_col.add_child(lv_lbl)

	var pb_bg := PanelContainer.new()
	pb_bg.custom_minimum_size = Vector2(96, 6)
	var pb_sb := StyleBoxFlat.new()
	pb_sb.bg_color = Color(0.08, 0.09, 0.14, 0.72)
	pb_sb.set_corner_radius_all(3)
	pb_bg.add_theme_stylebox_override("panel", pb_sb)
	lv_col.add_child(pb_bg)

	var pb_fill := ColorRect.new()
	pb_fill.color = Color(1.0, 0.64, 0.36, 0.96)
	pb_fill.custom_minimum_size = Vector2(46, 6)
	pb_fill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	pb_bg.add_child(pb_fill)

	# Money Pill (₽ 2,450,800)
	var money_pill := _make_glass_pill(148, 44)
	bar.add_child(money_pill)

	var money_row := HBoxContainer.new()
	money_row.alignment = BoxContainer.ALIGNMENT_CENTER
	money_row.add_theme_constant_override("separation", 8)
	money_pill.add_child(money_row)

	var money_lbl := Label.new()
	money_lbl.text = SettingsManager.format_rubles(SettingsManager.player_money)
	money_lbl.add_theme_font_size_override("font_size", 14)
	money_lbl.add_theme_color_override("font_color", Color(0.97, 0.98, 1.0, 0.96))
	money_row.add_child(money_lbl)

	var coin := VectorIcon.new()
	coin.icon_type = VectorIcon.IconType.COIN
	coin.custom_minimum_size = Vector2(20, 20)
	money_row.add_child(coin)

	# Signal + Battery pill
	var sys_pill := _make_glass_pill(72, 44)
	bar.add_child(sys_pill)

	var sys_row := HBoxContainer.new()
	sys_row.alignment = BoxContainer.ALIGNMENT_CENTER
	sys_row.add_theme_constant_override("separation", 6)
	sys_pill.add_child(sys_row)

	var sig := VectorIcon.new()
	sig.icon_type = VectorIcon.IconType.SIGNAL
	sig.custom_minimum_size = Vector2(20, 20)
	sys_row.add_child(sig)

	var bat := VectorIcon.new()
	bat.icon_type = VectorIcon.IconType.BATTERY
	bat.icon_color = Color(0.95, 0.96, 1.0, 0.92)
	bat.custom_minimum_size = Vector2(24, 20)
	sys_row.add_child(bat)

	# Quick settings gear button
	var gear_btn := Button.new()
	gear_btn.custom_minimum_size = Vector2(44, 44)
	gear_btn.focus_mode = Control.FOCUS_NONE
	gear_btn.add_theme_stylebox_override("normal", _make_pill_style(Color(0.14, 0.14, 0.20, 0.62), Color(1, 1, 1, 0.18), 10))
	gear_btn.add_theme_stylebox_override("hover", _make_pill_style(Color(0.22, 0.20, 0.30, 0.78), Color(1.0, 0.62, 0.80, 0.55), 10))
	gear_btn.add_theme_stylebox_override("pressed", _make_pill_style(Color(0.28, 0.22, 0.36, 0.88), Color(0.25, 0.90, 0.92, 0.85), 10))
	gear_btn.pressed.connect(_on_settings_pressed)
	bar.add_child(gear_btn)

	var gear_icon := VectorIcon.new()
	gear_icon.icon_type = VectorIcon.IconType.GEAR
	gear_icon.icon_color = Color(0.95, 0.96, 1.0, 0.92)
	gear_icon.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	gear_icon.custom_minimum_size = Vector2(22, 22)
	gear_icon.position = Vector2(11, 11)
	gear_btn.add_child(gear_icon)

func _build_left_menu() -> void:
	var panel := VBoxContainer.new()
	panel.name = "LeftMenuColumn"
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.offset_left = 54
	panel.offset_top = 56
	panel.offset_right = 368
	panel.offset_bottom = 640
	panel.add_theme_constant_override("separation", 18)
	add_child(panel)

	# Stylized РОССИЯ X logo block
	var logo_box := VBoxContainer.new()
	logo_box.alignment = BoxContainer.ALIGNMENT_CENTER
	logo_box.add_theme_constant_override("separation", 2)
	panel.add_child(logo_box)

	var title_lbl := Label.new()
	title_lbl.text = "РОССИЯ"
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 58)
	title_lbl.add_theme_color_override("font_color", Color(1.0, 0.82, 0.52, 1.0))
	title_lbl.add_theme_color_override("font_outline_color", Color(0.18, 0.06, 0.24, 1.0))
	title_lbl.add_theme_constant_override("outline_size", 10)
	title_lbl.add_theme_color_override("font_shadow_color", Color(0.88, 0.20, 0.58, 0.65))
	title_lbl.add_theme_constant_override("shadow_offset_y", 5)
	title_lbl.add_theme_constant_override("shadow_outline_size", 6)
	logo_box.add_child(title_lbl)

	var x_row := HBoxContainer.new()
	x_row.alignment = BoxContainer.ALIGNMENT_CENTER
	x_row.add_theme_constant_override("separation", 12)
	logo_box.add_child(x_row)

	var left_line := ColorRect.new()
	left_line.color = Color(0.95, 0.36, 0.72, 0.90)
	left_line.custom_minimum_size = Vector2(72, 3)
	left_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	x_row.add_child(left_line)

	var x_lbl := Label.new()
	x_lbl.text = "X"
	x_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	x_lbl.add_theme_font_size_override("font_size", 64)
	x_lbl.add_theme_color_override("font_color", Color(1.0, 0.44, 0.78, 1.0))
	x_lbl.add_theme_color_override("font_outline_color", Color(0.18, 0.05, 0.24, 1.0))
	x_lbl.add_theme_constant_override("outline_size", 10)
	x_lbl.add_theme_color_override("font_shadow_color", Color(0.98, 0.62, 0.30, 0.65))
	x_lbl.add_theme_constant_override("shadow_offset_y", 4)
	x_row.add_child(x_lbl)

	var right_line := ColorRect.new()
	right_line.color = Color(1.0, 0.72, 0.36, 0.90)
	right_line.custom_minimum_size = Vector2(72, 3)
	right_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	x_row.add_child(right_line)

	var sub_lbl := Label.new()
	sub_lbl.text = "M O B I L E"
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lbl.add_theme_font_size_override("font_size", 16)
	sub_lbl.add_theme_color_override("font_color", Color(0.96, 0.94, 0.98, 0.88))
	sub_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.55))
	sub_lbl.add_theme_constant_override("shadow_offset_y", 2)
	logo_box.add_child(sub_lbl)

	# Vertical spacer between logo and buttons
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 26)
	panel.add_child(sp)

	# Menu buttons container: ИГРАТЬ, МАГАЗИН, НАСТРОЙКИ, ВЫХОД
	var btn_col := VBoxContainer.new()
	btn_col.name = "ButtonsList"
	btn_col.add_theme_constant_override("separation", 12)
	panel.add_child(btn_col)

	_play_button = _make_primary_play_button("ИГРАТЬ")
	_play_button.pressed.connect(_on_play_pressed)
	btn_col.add_child(_play_button)

	_shop_button = _make_secondary_button("МАГАЗИН", VectorIcon.IconType.COIN, Color(0.88, 0.44, 1.0, 1.0))
	_shop_button.pressed.connect(_on_shop_pressed)
	btn_col.add_child(_shop_button)

	_settings_button = _make_secondary_button("НАСТРОЙКИ", VectorIcon.IconType.GEAR, Color(0.45, 0.82, 0.98, 1.0))
	_settings_button.pressed.connect(_on_settings_pressed)
	btn_col.add_child(_settings_button)

	_exit_button = _make_secondary_button("ВЫХОД", VectorIcon.IconType.EXIT, Color(1.0, 0.52, 0.58, 1.0))
	_exit_button.pressed.connect(_on_exit_pressed)
	btn_col.add_child(_exit_button)

func _build_bottom_left_footer() -> void:
	var footer := HBoxContainer.new()
	footer.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	footer.offset_left = 56
	footer.offset_bottom = -22
	footer.offset_top = -50
	footer.offset_right = 440
	footer.add_theme_constant_override("separation", 14)
	footer.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(footer)

	var ver := Label.new()
	ver.text = "ВЕРСИЯ 1.0 (BETA)"
	ver.add_theme_font_size_override("font_size", 12)
	ver.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98, 0.65))
	footer.add_child(ver)

	var badge_icon := VectorIcon.new()
	badge_icon.icon_type = VectorIcon.IconType.BADGE
	badge_icon.icon_color = Color(0.92, 0.94, 0.98, 0.65)
	badge_icon.custom_minimum_size = Vector2(20, 16)
	badge_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(badge_icon)

	var hint := Label.new()
	hint.text = "РОССИЯ X • iOS"
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98, 0.65))
	footer.add_child(hint)

func _make_primary_play_button(label_text: String) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(304, 62)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	btn.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	btn.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())

	# Glowing gradient neon border layer
	var glow := ColorRect.new()
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := load("res://shaders/neon_border.gdshader") as Shader
	if sh:
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("color_left", Color(0.20, 0.92, 0.94, 1.0))
		mat.set_shader_parameter("color_mid", Color(0.96, 0.36, 0.72, 1.0))
		mat.set_shader_parameter("color_right", Color(1.00, 0.70, 0.36, 1.0))
		mat.set_shader_parameter("fill_left", Color(0.18, 0.44, 0.50, 0.68))
		mat.set_shader_parameter("fill_right", Color(0.46, 0.25, 0.32, 0.56))
		mat.set_shader_parameter("border_width", 0.048)
		mat.set_shader_parameter("corner_radius", 0.16)
		glow.material = mat
	btn.add_child(glow)

	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 20
	row.offset_right = -20
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 16)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	btn.add_child(row)

	var ic := VectorIcon.new()
	ic.icon_type = VectorIcon.IconType.PLAY
	ic.icon_color = Color(0.98, 0.99, 1.0, 1.0)
	ic.custom_minimum_size = Vector2(24, 24)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", 21)
	lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.98))
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.45))
	lbl.add_theme_constant_override("shadow_offset_y", 2)
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(lbl)

	btn.mouse_entered.connect(func():
		var tw := create_tween()
		tw.tween_property(btn, "scale", Vector2(1.02, 1.02), 0.12)
	)
	btn.mouse_exited.connect(func():
		var tw := create_tween()
		tw.tween_property(btn, "scale", Vector2.ONE, 0.12)
	)
	btn.pivot_offset = Vector2(152, 31)
	return btn

func _make_secondary_button(label_text: String, icon_type: VectorIcon.IconType, icon_col: Color) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(304, 58)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_stylebox_override("normal", _make_pill_style(Color(0.15, 0.14, 0.21, 0.62), Color(1.0, 1.0, 1.0, 0.18), 11))
	btn.add_theme_stylebox_override("hover", _make_pill_style(Color(0.24, 0.21, 0.32, 0.78), Color(0.95, 0.42, 0.74, 0.68), 11))
	btn.add_theme_stylebox_override("pressed", _make_pill_style(Color(0.20, 0.26, 0.36, 0.86), Color(0.20, 0.92, 0.94, 0.88), 11))

	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 20
	row.offset_right = -20
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 16)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	btn.add_child(row)

	var ic := VectorIcon.new()
	ic.icon_type = icon_type
	ic.icon_color = icon_col
	ic.custom_minimum_size = Vector2(24, 24)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", 19)
	lbl.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0, 0.96))
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.45))
	lbl.add_theme_constant_override("shadow_offset_y", 2)
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(lbl)

	btn.pivot_offset = Vector2(152, 29)
	btn.mouse_entered.connect(func():
		var tw := create_tween()
		tw.tween_property(btn, "scale", Vector2(1.015, 1.015), 0.12)
	)
	btn.mouse_exited.connect(func():
		var tw := create_tween()
		tw.tween_property(btn, "scale", Vector2.ONE, 0.12)
	)
	return btn

func _make_glass_pill(w: float, h: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(w, h)
	p.add_theme_stylebox_override("panel", _make_pill_style(Color(0.14, 0.14, 0.20, 0.62), Color(1.0, 1.0, 1.0, 0.18), 10))
	return p

func _make_pill_style(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb

func _make_level_circle(num_text: String) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(36, 36)
	holder.draw.connect(func():
		var c := holder.size * 0.5
		holder.draw_circle(c, 17.0, Color(0.10, 0.10, 0.15, 0.85))
		holder.draw_arc(c, 17.0, -PI * 0.5, TAU * 0.72 - PI * 0.5, 32, Color(1.0, 0.64, 0.36, 0.95), 2.5, true)
		holder.draw_arc(c, 17.0, TAU * 0.72 - PI * 0.5, TAU * 1.0 - PI * 0.5, 16, Color(1.0, 1.0, 1.0, 0.16), 2.0, true)
	)

	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", -4)
	holder.add_child(v)

	var cap := Label.new()
	cap.text = "УР."
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_theme_font_size_override("font_size", 7)
	cap.add_theme_color_override("font_color", Color(0.86, 0.88, 0.94, 0.82))
	v.add_child(cap)

	var n := Label.new()
	n.text = num_text
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.add_theme_font_size_override("font_size", 13)
	n.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.98))
	v.add_child(n)
	return holder

func _build_toast() -> void:
	_toast_panel = PanelContainer.new()
	_toast_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_toast_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_toast_panel.offset_right = -32
	_toast_panel.offset_left = -380
	_toast_panel.offset_bottom = -28
	_toast_panel.offset_top = -78
	_toast_panel.modulate.a = 0.0
	_toast_panel.add_theme_stylebox_override("panel", _make_pill_style(Color(0.10, 0.11, 0.17, 0.88), Color(0.22, 0.90, 0.94, 0.72), 10))
	add_child(_toast_panel)

	_toast_label = Label.new()
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 14)
	_toast_label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 0.98))
	_toast_panel.add_child(_toast_label)

func _show_toast(msg: String) -> void:
	AudioManager.play_notification()
	_toast_label.text = msg
	if _toast_tween and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast_panel, "modulate:a", 1.0, 0.18)
	_toast_tween.tween_interval(2.0)
	_toast_tween.tween_property(_toast_panel, "modulate:a", 0.0, 0.35)

func _build_fade_in() -> void:
	_fade_overlay = ColorRect.new()
	_fade_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_overlay.color = Color(0.06, 0.06, 0.10, 1.0)
	_fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade_overlay)
	var tw := create_tween()
	tw.tween_property(_fade_overlay, "modulate:a", 0.0, 0.22)

func _on_play_pressed() -> void:
	if _fade_overlay.mouse_filter == Control.MOUSE_FILTER_STOP:
		return
	_fade_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	AudioManager.play_ui_apply()
	var tw := create_tween()
	tw.tween_property(_fade_overlay, "modulate:a", 1.0, 0.18)
	tw.tween_callback(func():
		preload("res://scripts/TokyoWorld.gd").mark("сцена города и игрок")
		get_tree().change_scene_to_file("res://scenes/City.tscn")
	)

func _on_shop_pressed() -> void:
	if _fade_overlay.mouse_filter == Control.MOUSE_FILTER_STOP:
		return
	_fade_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	AudioManager.play_ui_apply(-1.5, 1.08)
	var tw := create_tween()
	tw.tween_property(_fade_overlay, "modulate:a", 1.0, 0.16)
	tw.tween_callback(func():
		get_tree().change_scene_to_file(SHOP_SCENE)
	)

func _on_settings_pressed() -> void:
	if _fade_overlay.mouse_filter == Control.MOUSE_FILTER_STOP:
		return
	_fade_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	AudioManager.play_ui_apply(-2.0, 1.06)
	var tw := create_tween()
	tw.tween_property(_fade_overlay, "modulate:a", 1.0, 0.16)
	tw.tween_callback(func():
		get_tree().change_scene_to_file(SETTINGS_SCENE)
	)

func _on_exit_pressed() -> void:
	AudioManager.play_ui_back()
	if OS.has_feature("ios"):
		_show_toast("На iOS сверните приложение жестом «Домой»")
	else:
		get_tree().quit()

func _show_boot_log() -> void:
	var s: String = FileAccess.get_file_as_string("user://boot.txt")
	if s == "" or s == "OK":
		return
	var l := Label.new()
	l.text = "Прошлый вылет на этапе: " + s
	l.position = Vector2(40, 140)
	l.add_theme_font_size_override("font_size", 30)
	l.add_theme_color_override("font_color", Color.YELLOW)
	add_child(l)
