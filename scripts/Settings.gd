extends Control

const MAIN_MENU_SCENE := "res://scenes/MainMenu.tscn"
const MENU_BG_PATH := "res://assets/textures/menu_bg.jpg"

enum Tab { VIDEO, CONTROLS }

var _active_tab: Tab = Tab.VIDEO
var _fade_overlay: ColorRect
var _toast_panel: PanelContainer
var _toast_label: Label
var _toast_tween: Tween

# Draft (unapplied) values
var _draft_quality: int
var _draft_fps_index: int
var _draft_draw_distance: float
var _draft_shadows: bool
var _draft_motion_blur: bool
var _draft_sensitivity: float
var _draft_scheme: int
var _draft_auto_aim: bool

# UI references
var _tab_video_btn: Button
var _tab_controls_btn: Button
var _video_panel: PanelContainer
var _controls_panel: PanelContainer

var _quality_btns: Array[Button] = []
var _fps_btns: Array[Button] = []
var _draw_slider: HSlider
var _draw_val_lbl: Label
var _shadows_toggle: Button
var _shadows_lbl: Label
var _blur_toggle: Button
var _blur_lbl: Label

var _sens_slider: HSlider
var _sens_val_lbl: Label
var _scheme_btns: Array[Button] = []
var _aim_toggle: Button
var _aim_lbl: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_load_draft_from_manager()
	_build_background()
	_build_header()
	_build_tabs()
	_build_content_cards()
	_build_footer()
	_build_toast()
	_build_fade_in()
	_select_tab(Tab.VIDEO)
	_refresh_all_controls()

func _load_draft_from_manager() -> void:
	_draft_quality = SettingsManager.video_quality
	_draft_fps_index = SettingsManager.fps_index
	_draft_draw_distance = SettingsManager.draw_distance
	_draft_shadows = SettingsManager.shadows_reflections
	_draft_motion_blur = SettingsManager.motion_blur
	_draft_sensitivity = SettingsManager.look_sensitivity
	_draft_scheme = SettingsManager.control_scheme
	_draft_auto_aim = SettingsManager.auto_aim

func _build_background() -> void:
	var bg := ParallaxBackgroundController.new()
	bg.name = "ParallaxBackground"
	bg.background_texture = load(MENU_BG_PATH) as Texture2D
	bg.is_settings_mode = true
	bg.max_shift_px = 22.0
	bg.idle_drift_px = 6.0
	add_child(bg)

func _build_header() -> void:
	var header := VBoxContainer.new()
	header.set_anchors_preset(Control.PRESET_TOP_LEFT)
	header.offset_left = 48
	header.offset_top = 28
	header.offset_right = 560
	header.offset_bottom = 128
	header.add_theme_constant_override("separation", 2)
	add_child(header)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 18)
	top_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	header.add_child(top_row)

	var title := Label.new()
	title.text = "НАСТРОЙКИ"
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 1.0))
	title.add_theme_color_override("font_outline_color", Color(0.24, 0.08, 0.34, 1.0))
	title.add_theme_constant_override("outline_size", 8)
	title.add_theme_color_override("font_shadow_color", Color(0.88, 0.28, 0.62, 0.55))
	title.add_theme_constant_override("shadow_offset_y", 4)
	top_row.add_child(title)

	# < Назад button
	var back_btn := Button.new()
	back_btn.custom_minimum_size = Vector2(108, 36)
	back_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back_btn.focus_mode = Control.FOCUS_NONE
	back_btn.add_theme_stylebox_override("normal", _make_box_style(Color(0.18, 0.17, 0.24, 0.68), Color(1, 1, 1, 0.22), 8))
	back_btn.add_theme_stylebox_override("hover", _make_box_style(Color(0.26, 0.23, 0.34, 0.84), Color(0.96, 0.42, 0.74, 0.72), 8))
	back_btn.add_theme_stylebox_override("pressed", _make_box_style(Color(0.22, 0.28, 0.38, 0.92), Color(0.20, 0.92, 0.94, 0.88), 8))
	back_btn.pressed.connect(_on_back_pressed)
	top_row.add_child(back_btn)

	var back_row := HBoxContainer.new()
	back_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back_row.alignment = BoxContainer.ALIGNMENT_CENTER
	back_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back_row.add_theme_constant_override("separation", 6)
	back_btn.add_child(back_row)

	var back_ic := VectorIcon.new()
	back_ic.icon_type = VectorIcon.IconType.BACK
	back_ic.icon_color = Color(0.96, 0.97, 1.0, 0.95)
	back_ic.custom_minimum_size = Vector2(16, 16)
	back_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back_row.add_child(back_ic)

	var back_lbl := Label.new()
	back_lbl.text = "Назад"
	back_lbl.add_theme_font_size_override("font_size", 15)
	back_lbl.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0, 0.95))
	back_row.add_child(back_lbl)

	var subtitle := Label.new()
	subtitle.text = "РОССИЯ X"
	subtitle.add_theme_font_size_override("font_size", 16)
	subtitle.add_theme_color_override("font_color", Color(0.96, 0.94, 0.98, 0.82))
	subtitle.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	subtitle.add_theme_constant_override("shadow_offset_y", 2)
	header.add_child(subtitle)

func _build_tabs() -> void:
	var tab_bar := PanelContainer.new()
	tab_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	tab_bar.offset_left = 48
	tab_bar.offset_right = -48
	tab_bar.offset_top = 132
	tab_bar.offset_bottom = 178
	tab_bar.add_theme_stylebox_override("panel", _make_box_style(Color(0.14, 0.13, 0.20, 0.72), Color(1, 1, 1, 0.18), 10))
	add_child(tab_bar)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 4)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	tab_bar.add_child(hbox)

	_tab_video_btn = _make_tab_button("ВИДЕО", func():
		AudioManager.play_ui_apply(-5.0, 1.12)
		_select_tab(Tab.VIDEO)
	)
	hbox.add_child(_tab_video_btn)

	var sep := ColorRect.new()
	sep.color = Color(1, 1, 1, 0.16)
	sep.custom_minimum_size = Vector2(1, 22)
	sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(sep)

	_tab_controls_btn = _make_tab_button("УПРАВЛЕНИЕ", func():
		AudioManager.play_ui_apply(-5.0, 1.12)
		_select_tab(Tab.CONTROLS)
	)
	hbox.add_child(_tab_controls_btn)

func _make_tab_button(text: String, on_press: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 17)
	btn.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98, 0.85))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0, 1.0))
	btn.pressed.connect(on_press)
	return btn

func _select_tab(tab: Tab) -> void:
	_active_tab = tab
	_video_panel.visible = (tab == Tab.VIDEO)
	_controls_panel.visible = (tab == Tab.CONTROLS)

	var active_sb := _make_box_style(Color(0.36, 0.20, 0.34, 0.62), Color(0.98, 0.42, 0.72, 0.95), 8)
	active_sb.border_width_bottom = 3
	var inactive_sb := StyleBoxEmpty.new()

	_tab_video_btn.add_theme_stylebox_override("normal", active_sb if tab == Tab.VIDEO else inactive_sb)
	_tab_video_btn.add_theme_stylebox_override("hover", active_sb if tab == Tab.VIDEO else _make_box_style(Color(1, 1, 1, 0.06), Color(1, 1, 1, 0.12), 8))
	_tab_controls_btn.add_theme_stylebox_override("normal", active_sb if tab == Tab.CONTROLS else inactive_sb)
	_tab_controls_btn.add_theme_stylebox_override("hover", active_sb if tab == Tab.CONTROLS else _make_box_style(Color(1, 1, 1, 0.06), Color(1, 1, 1, 0.12), 8))

	_tab_video_btn.add_theme_color_override("font_color", Color(1, 1, 1, 1) if tab == Tab.VIDEO else Color(0.84, 0.86, 0.92, 0.78))
	_tab_controls_btn.add_theme_color_override("font_color", Color(1, 1, 1, 1) if tab == Tab.CONTROLS else Color(0.84, 0.86, 0.92, 0.78))

func _build_content_cards() -> void:
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_TOP_WIDE)
	holder.offset_left = 48
	holder.offset_right = -48
	holder.offset_top = 202
	holder.offset_bottom = 602
	add_child(holder)

	_build_video_card(holder)
	_build_controls_card(holder)

func _build_video_card(parent: Control) -> void:
	_video_panel = _make_card_panel("НАСТРОЙКИ ВИДЕО")
	_video_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_video_panel.offset_right = 0
	_video_panel.offset_bottom = 356
	parent.add_child(_video_panel)

	var col: VBoxContainer = _video_panel.get_meta("body")

	# Качество графики
	var q_row := _make_setting_row(col, "Качество графики")
	var q_seg := HBoxContainer.new()
	q_seg.add_theme_constant_override("separation", 4)
	q_row.add_child(q_seg)
	var q_labels := ["Низкое", "Среднее", "Высокое", "УЛЬТРА"]
	_quality_btns.clear()
	for i in q_labels.size():
		var idx := i
		var b := _make_segment_button(q_labels[i], 96, func():
			_draft_quality = idx
			_refresh_all_controls()
		)
		q_seg.add_child(b)
		_quality_btns.append(b)

	_add_divider(col)

	# Частота кадров (FPS)
	var fps_row := _make_setting_row(col, "Частота кадров (FPS)")
	var fps_seg := HBoxContainer.new()
	fps_seg.add_theme_constant_override("separation", 4)
	fps_row.add_child(fps_seg)
	var fps_labels := ["30", "60", "90", "Макс"]
	_fps_btns.clear()
	for i in fps_labels.size():
		var idx := i
		var b := _make_segment_button(fps_labels[i], 96, func():
			_draft_fps_index = idx
			_refresh_all_controls()
		)
		fps_seg.add_child(b)
		_fps_btns.append(b)

	_add_divider(col)

	# Дальность прорисовки
	var draw_row := _make_setting_row(col, "Дальность прорисовки")
	var draw_box := _make_slider_pair(30.0, 100.0, 1.0, func(v: float):
		_draft_draw_distance = v
		_draw_val_lbl.text = "%d%%" % int(round(v))
	)
	_draw_slider = draw_box["slider"]
	_draw_val_lbl = draw_box["label"]
	draw_row.add_child(draw_box["root"])

	_add_divider(col)

	# Тени и отражения
	var sh_row := _make_setting_row(col, "Тени и отражения")
	var sh_box := _make_toggle_pair(func():
		_draft_shadows = not _draft_shadows
		_refresh_all_controls()
	)
	_shadows_toggle = sh_box["btn"]
	_shadows_lbl = sh_box["label"]
	sh_row.add_child(sh_box["root"])

	_add_divider(col)

	# Размытие в движении
	var mb_row := _make_setting_row(col, "Размытие в движении")
	var mb_box := _make_toggle_pair(func():
		_draft_motion_blur = not _draft_motion_blur
		_refresh_all_controls()
	)
	_blur_toggle = mb_box["btn"]
	_blur_lbl = mb_box["label"]
	mb_row.add_child(mb_box["root"])

func _build_controls_card(parent: Control) -> void:
	_controls_panel = _make_card_panel("УПРАВЛЕНИЕ")
	_controls_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_controls_panel.offset_right = 0
	_controls_panel.offset_bottom = 260
	parent.add_child(_controls_panel)

	var col: VBoxContainer = _controls_panel.get_meta("body")

	# Чувствительность обзора
	var sens_row := _make_setting_row(col, "Чувствительность обзора")
	var sens_box := _make_slider_pair(10.0, 100.0, 1.0, func(v: float):
		_draft_sensitivity = v
		_sens_val_lbl.text = "%d%%" % int(round(v))
	)
	_sens_slider = sens_box["slider"]
	_sens_val_lbl = sens_box["label"]
	sens_row.add_child(sens_box["root"])

	_add_divider(col)

	# Схема управления
	var sch_row := _make_setting_row(col, "Схема управления")
	var sch_seg := HBoxContainer.new()
	sch_seg.add_theme_constant_override("separation", 4)
	sch_row.add_child(sch_seg)
	var sch_labels := ["Сенсор", "Геймпад"]
	_scheme_btns.clear()
	for i in sch_labels.size():
		var idx := i
		var b := _make_segment_button(sch_labels[i], 148, func():
			_draft_scheme = idx
			_refresh_all_controls()
		)
		sch_seg.add_child(b)
		_scheme_btns.append(b)

	_add_divider(col)

	# Автоприцеливание
	var aim_row := _make_setting_row(col, "Автоприцеливание")
	var aim_box := _make_toggle_pair(func():
		_draft_auto_aim = not _draft_auto_aim
		_refresh_all_controls()
	)
	_aim_toggle = aim_box["btn"]
	_aim_lbl = aim_box["label"]
	aim_row.add_child(aim_box["root"])

func _make_card_panel(card_title: String) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := _make_box_style(Color(0.14, 0.13, 0.20, 0.74), Color(1.0, 1.0, 1.0, 0.18), 14)
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 20
	sb.content_margin_bottom = 20
	p.add_theme_stylebox_override("panel", sb)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	p.add_child(body)

	var heading := Label.new()
	heading.text = card_title
	heading.add_theme_font_size_override("font_size", 18)
	heading.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0, 0.92))
	body.add_child(heading)

	_add_divider(body)
	p.set_meta("body", body)
	return p

func _make_setting_row(parent: VBoxContainer, label_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, 40)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", Color(0.94, 0.95, 0.98, 0.95))
	row.add_child(lbl)
	return row

func _add_divider(parent: VBoxContainer) -> void:
	var line := ColorRect.new()
	line.color = Color(1.0, 1.0, 1.0, 0.11)
	line.custom_minimum_size = Vector2(0, 1)
	parent.add_child(line)

func _make_segment_button(text: String, min_w: float, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, 34)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 14)
	b.pressed.connect(on_press)
	return b

func _make_slider_pair(min_v: float, max_v: float, step_v: float, on_change: Callable) -> Dictionary:
	var root := HBoxContainer.new()
	root.add_theme_constant_override("separation", 14)
	root.alignment = BoxContainer.ALIGNMENT_END

	var sl := HSlider.new()
	sl.custom_minimum_size = Vector2(310, 26)
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.focus_mode = Control.FOCUS_NONE

	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.08, 0.09, 0.13, 0.85)
	track.set_corner_radius_all(3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	sl.add_theme_stylebox_override("slider", track)

	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.18, 0.84, 0.88, 1.0)
	fill.set_corner_radius_all(3)
	sl.add_theme_stylebox_override("grabber_area", fill)
	sl.add_theme_stylebox_override("grabber_area_highlight", fill)

	sl.value_changed.connect(on_change)
	root.add_child(sl)

	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(54, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.add_theme_font_size_override("font_size", 17)
	val_lbl.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0, 0.95))
	root.add_child(val_lbl)

	return {"root": root, "slider": sl, "label": val_lbl}

func _make_toggle_pair(on_press: Callable) -> Dictionary:
	var root := HBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	root.alignment = BoxContainer.ALIGNMENT_END

	var state_lbl := Label.new()
	state_lbl.custom_minimum_size = Vector2(58, 0)
	state_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	state_lbl.add_theme_font_size_override("font_size", 16)
	root.add_child(state_lbl)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(56, 28)
	btn.focus_mode = Control.FOCUS_NONE
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.pressed.connect(on_press)

	var knob := Panel.new()
	knob.name = "Knob"
	knob.size = Vector2(22, 22)
	knob.position = Vector2(3, 3)
	knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var knob_sb := StyleBoxFlat.new()
	knob_sb.bg_color = Color(0.97, 0.98, 1.0, 1.0)
	knob_sb.set_corner_radius_all(11)
	knob.add_theme_stylebox_override("panel", knob_sb)
	btn.add_child(knob)

	root.add_child(btn)
	return {"root": root, "btn": btn, "label": state_lbl}

func _refresh_all_controls() -> void:
	# Segmented buttons styling
	_style_segment_group(_quality_btns, _draft_quality)
	_style_segment_group(_fps_btns, _draft_fps_index)
	_style_segment_group(_scheme_btns, _draft_scheme)

	# Sliders
	_draw_slider.set_value_no_signal(_draft_draw_distance)
	_draw_val_lbl.text = "%d%%" % int(round(_draft_draw_distance))

	_sens_slider.set_value_no_signal(_draft_sensitivity)
	_sens_val_lbl.text = "%d%%" % int(round(_draft_sensitivity))

	# Toggles
	_apply_toggle_visual(_shadows_toggle, _shadows_lbl, _draft_shadows)
	_apply_toggle_visual(_blur_toggle, _blur_lbl, _draft_motion_blur)
	_apply_toggle_visual(_aim_toggle, _aim_lbl, _draft_auto_aim)

func _style_segment_group(btns: Array[Button], active_idx: int) -> void:
	var active_sb := _make_box_style(Color(0.36, 0.16, 0.34, 0.72), Color(0.98, 0.36, 0.76, 0.98), 6)
	active_sb.set_border_width_all(2)
	var inactive_sb := _make_box_style(Color(0.11, 0.11, 0.16, 0.62), Color(1, 1, 1, 0.18), 6)

	for i in btns.size():
		var is_on := (i == active_idx)
		btns[i].add_theme_stylebox_override("normal", active_sb if is_on else inactive_sb)
		btns[i].add_theme_stylebox_override("hover", active_sb if is_on else _make_box_style(Color(0.20, 0.19, 0.28, 0.76), Color(1, 1, 1, 0.32), 6))
		btns[i].add_theme_color_override("font_color", Color(1, 1, 1, 1) if is_on else Color(0.84, 0.86, 0.92, 0.86))

func _apply_toggle_visual(btn: Button, lbl: Label, is_on: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.78, 0.84, 1.0) if is_on else Color(0.24, 0.24, 0.30, 0.90)
	sb.border_color = Color(0.35, 0.95, 0.98, 0.9) if is_on else Color(1, 1, 1, 0.24)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(14)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)

	var knob := btn.get_node("Knob") as Control
	var target_x := 31.0 if is_on else 3.0
	var tw := create_tween()
	tw.tween_property(knob, "position:x", target_x, 0.12)

	lbl.text = "ВКЛ" if is_on else "ВЫКЛ"
	lbl.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 0.96) if is_on else Color(0.76, 0.78, 0.84, 0.78))

func _build_footer() -> void:
	var bottom := HBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 48
	bottom.offset_right = -48
	bottom.offset_top = -72
	bottom.offset_bottom = -22
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(bottom)

	# СБРОСИТЬ button
	var reset_btn := Button.new()
	reset_btn.custom_minimum_size = Vector2(160, 44)
	reset_btn.focus_mode = Control.FOCUS_NONE
	reset_btn.add_theme_stylebox_override("normal", _make_box_style(Color(0.15, 0.14, 0.21, 0.72), Color(1, 1, 1, 0.24), 10))
	reset_btn.add_theme_stylebox_override("hover", _make_box_style(Color(0.24, 0.22, 0.32, 0.86), Color(0.96, 0.42, 0.74, 0.68), 10))
	reset_btn.pressed.connect(_on_reset_pressed)
	bottom.add_child(reset_btn)

	var r_row := HBoxContainer.new()
	r_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r_row.alignment = BoxContainer.ALIGNMENT_CENTER
	r_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r_row.add_theme_constant_override("separation", 8)
	reset_btn.add_child(r_row)

	var r_ic := VectorIcon.new()
	r_ic.icon_type = VectorIcon.IconType.RESET
	r_ic.icon_color = Color(0.95, 0.96, 1.0, 0.92)
	r_ic.custom_minimum_size = Vector2(18, 18)
	r_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r_row.add_child(r_ic)

	var r_lbl := Label.new()
	r_lbl.text = "СБРОСИТЬ"
	r_lbl.add_theme_font_size_override("font_size", 15)
	r_lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0, 0.92))
	r_row.add_child(r_lbl)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(18, 0)
	bottom.add_child(spacer)

	var ver := Label.new()
	ver.text = "v1.0 (BETA)"
	ver.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ver.add_theme_font_size_override("font_size", 13)
	ver.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98, 0.62))
	bottom.add_child(ver)

	# ПРИМЕНИТЬ orange-gold button
	var apply_btn := Button.new()
	apply_btn.custom_minimum_size = Vector2(184, 46)
	apply_btn.focus_mode = Control.FOCUS_NONE
	apply_btn.add_theme_stylebox_override("normal", _make_box_style(Color(0.98, 0.72, 0.34, 0.98), Color(1.0, 0.90, 0.68, 0.95), 10))
	apply_btn.add_theme_stylebox_override("hover", _make_box_style(Color(1.0, 0.80, 0.44, 1.0), Color(1.0, 0.96, 0.80, 1.0), 10))
	apply_btn.add_theme_stylebox_override("pressed", _make_box_style(Color(0.88, 0.58, 0.24, 1.0), Color(1.0, 0.84, 0.56, 1.0), 10))
	apply_btn.pressed.connect(_on_apply_pressed)
	bottom.add_child(apply_btn)

	var a_row := HBoxContainer.new()
	a_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	a_row.alignment = BoxContainer.ALIGNMENT_CENTER
	a_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	a_row.add_theme_constant_override("separation", 8)
	apply_btn.add_child(a_row)

	var a_ic := VectorIcon.new()
	a_ic.icon_type = VectorIcon.IconType.CHECK
	a_ic.icon_color = Color(0.14, 0.10, 0.06, 1.0)
	a_ic.custom_minimum_size = Vector2(18, 18)
	a_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	a_row.add_child(a_ic)

	var a_lbl := Label.new()
	a_lbl.text = "ПРИМЕНИТЬ"
	a_lbl.add_theme_font_size_override("font_size", 16)
	a_lbl.add_theme_color_override("font_color", Color(0.14, 0.10, 0.06, 1.0))
	a_row.add_child(a_lbl)

func _make_box_style(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	return sb

func _build_toast() -> void:
	_toast_panel = PanelContainer.new()
	_toast_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast_panel.offset_left = -160
	_toast_panel.offset_right = 160
	_toast_panel.offset_top = -72
	_toast_panel.offset_bottom = -28
	_toast_panel.modulate.a = 0.0
	_toast_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.10, 0.11, 0.17, 0.90), Color(0.20, 0.92, 0.94, 0.80), 10))
	add_child(_toast_panel)

	_toast_label = Label.new()
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 14)
	_toast_label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 0.98))
	_toast_panel.add_child(_toast_label)

func _show_toast(msg: String) -> void:
	AudioManager.play_notification(-2.5)
	_toast_label.text = msg
	if _toast_tween and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast_panel, "modulate:a", 1.0, 0.15)
	_toast_tween.tween_interval(1.6)
	_toast_tween.tween_property(_toast_panel, "modulate:a", 0.0, 0.30)

func _build_fade_in() -> void:
	_fade_overlay = ColorRect.new()
	_fade_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_overlay.color = Color(0.06, 0.06, 0.10, 1.0)
	_fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade_overlay)
	var tw := create_tween()
	tw.tween_property(_fade_overlay, "modulate:a", 0.0, 0.22)

func _on_reset_pressed() -> void:
	AudioManager.play_ui_back()
	_draft_quality = SettingsManager.DEFAULT_VIDEO_QUALITY
	_draft_fps_index = SettingsManager.DEFAULT_FPS_INDEX
	_draft_draw_distance = SettingsManager.DEFAULT_DRAW_DISTANCE
	_draft_shadows = SettingsManager.DEFAULT_SHADOWS_REFLECTIONS
	_draft_motion_blur = SettingsManager.DEFAULT_MOTION_BLUR
	_draft_sensitivity = SettingsManager.DEFAULT_LOOK_SENSITIVITY
	_draft_scheme = SettingsManager.DEFAULT_CONTROL_SCHEME
	_draft_auto_aim = SettingsManager.DEFAULT_AUTO_AIM
	_refresh_all_controls()
	_show_toast("Настройки сброшены по умолчанию")

func _on_apply_pressed() -> void:
	AudioManager.play_ui_apply()
	SettingsManager.video_quality = _draft_quality
	SettingsManager.fps_index = _draft_fps_index
	SettingsManager.draw_distance = _draft_draw_distance
	SettingsManager.shadows_reflections = _draft_shadows
	SettingsManager.motion_blur = _draft_motion_blur
	SettingsManager.look_sensitivity = _draft_sensitivity
	SettingsManager.control_scheme = _draft_scheme
	SettingsManager.auto_aim = _draft_auto_aim
	SettingsManager.apply_settings()
	SettingsManager.save_settings()
	_show_toast("Настройки сохранены и применены")

func _on_back_pressed() -> void:
	AudioManager.play_ui_back()
	var tw := create_tween()
	tw.tween_property(_fade_overlay, "modulate:a", 1.0, 0.16)
	tw.tween_callback(func():
		get_tree().change_scene_to_file(MAIN_MENU_SCENE)
	)
