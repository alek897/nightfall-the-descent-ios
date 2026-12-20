extends Control

const TAB_TITLES: Array[String] = ["Сегодня", "Игры", "Приложения", "Arcade", "Поиск"]

var current_tab: int = 0
var _games_filter: String = "Все"
var _apps_filter: String = "Все"
var _search_query: String = ""

var _bg_rect: ColorRect
var _scroll: ScrollContainer
var _scroll_margin: MarginContainer
var _content_vbox: VBoxContainer
var _tab_bar_holder: Control
var _tab_bar: PanelContainer
var _tab_pills: Array[PanelContainer] = []
var _tab_icons: Array[Control] = []
var _tab_labels: Array[Label] = []
var _modal_layer: Control

var _top_pad: int = 50
var _bottom_pad: int = 24
var _side_pad: int = 16
var _theme_pending_rebuild: bool = false

func _ready() -> void:
	_compute_safe_area()
	StoreState.theme_changed.connect(_on_theme_changed)
	get_tree().root.size_changed.connect(_on_viewport_resized)
	_build_shell()
	_show_initial_spinner_then_today()

func _on_viewport_resized() -> void:
	_compute_safe_area()
	if is_instance_valid(_scroll_margin):
		_scroll_margin.add_theme_constant_override("margin_top", _top_pad)
		_scroll_margin.add_theme_constant_override("margin_bottom", 104 + _bottom_pad)
		_scroll_margin.add_theme_constant_override("margin_left", _side_pad)
		_scroll_margin.add_theme_constant_override("margin_right", _side_pad)
	if is_instance_valid(_tab_bar_holder):
		_tab_bar_holder.offset_top = -(74 + _bottom_pad)
		_tab_bar_holder.offset_bottom = -(_bottom_pad + 4)

func _compute_safe_area() -> void:
	var win_size := Vector2(DisplayServer.window_get_size())
	var vp_size := get_viewport().get_visible_rect().size
	if vp_size.y <= 0.0:
		vp_size = Vector2(393, 852)
	var safe := DisplayServer.get_display_safe_area()

	if OS.has_feature("ios") or OS.has_feature("mobile"):
		var scale_y := vp_size.y / maxf(win_size.y, 1.0)
		var detected_top := int(safe.position.y * scale_y)
		var detected_bottom := int((win_size.y - (safe.position.y + safe.size.y)) * scale_y)
		# Guarantee clean notch clearance on iPhone 11 (48pt), 12-16 Pro (50-59pt)
		_top_pad = clampi(maxi(detected_top, 48), 44, 68)
		_bottom_pad = clampi(maxi(detected_bottom, 22), 18, 40)
	else:
		_top_pad = 44
		_bottom_pad = 20

	# Adaptive horizontal padding for iPhone SE (375) vs iPhone 11 (414) vs Pro Max (430+)
	_side_pad = 16 if vp_size.x <= 400.0 else 18

func _build_shell() -> void:
	var pal := StoreState.palette()

	_bg_rect = ColorRect.new()
	_bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_rect.color = pal["bg"]
	add_child(_bg_rect)

	_scroll = ScrollContainer.new()
	_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.follow_focus = true
	add_child(_scroll)

	_scroll_margin = MarginContainer.new()
	_scroll_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll_margin.add_theme_constant_override("margin_top", _top_pad)
	_scroll_margin.add_theme_constant_override("margin_bottom", 104 + _bottom_pad)
	_scroll_margin.add_theme_constant_override("margin_left", _side_pad)
	_scroll_margin.add_theme_constant_override("margin_right", _side_pad)
	_scroll.add_child(_scroll_margin)

	_content_vbox = VBoxContainer.new()
	_content_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_vbox.add_theme_constant_override("separation", 18)
	_scroll_margin.add_child(_content_vbox)

	# Floating Liquid Glass Pill Tab Bar
	_tab_bar_holder = Control.new()
	_tab_bar_holder.anchor_left = 0.0
	_tab_bar_holder.anchor_right = 1.0
	_tab_bar_holder.anchor_top = 1.0
	_tab_bar_holder.anchor_bottom = 1.0
	_tab_bar_holder.offset_top = -(74 + _bottom_pad)
	_tab_bar_holder.offset_bottom = -(_bottom_pad + 4)
	_tab_bar_holder.offset_left = 18
	_tab_bar_holder.offset_right = -18
	add_child(_tab_bar_holder)

	_tab_bar = PanelContainer.new()
	_tab_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tab_bar.add_theme_stylebox_override(
		"panel",
		UIUtils.style_box(pal["tab_bg"], 32, pal["tab_border"], 1, Color(0, 0, 0, 0.45), 18, Vector2(0, 8))
	)
	_tab_bar_holder.add_child(_tab_bar)

	var tm := MarginContainer.new()
	tm.add_theme_constant_override("margin_left", 6)
	tm.add_theme_constant_override("margin_right", 6)
	tm.add_theme_constant_override("margin_top", 5)
	tm.add_theme_constant_override("margin_bottom", 5)
	_tab_bar.add_child(tm)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 2)
	tm.add_child(hbox)

	_tab_pills.clear()
	_tab_icons.clear()
	_tab_labels.clear()

	for i in range(TAB_TITLES.size()):
		var pill := PanelContainer.new()
		pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pill.mouse_filter = Control.MOUSE_FILTER_STOP
		pill.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		var idx := i
		pill.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton:
				var mb := ev as InputEventMouseButton
				if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
					_on_tab_pressed(idx)
		)
		hbox.add_child(pill)

		var pv := VBoxContainer.new()
		pv.alignment = BoxContainer.ALIGNMENT_CENTER
		pv.add_theme_constant_override("separation", 1)
		pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_child(pv)

		var ic := VectorIcons.TabIcon.new(i, Color.WHITE)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		pv.add_child(ic)

		var lbl := UIUtils.add_label(pv, TAB_TITLES[i], 9, Color.WHITE, false, HORIZONTAL_ALIGNMENT_CENTER)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

		_tab_pills.append(pill)
		_tab_icons.append(ic)
		_tab_labels.append(lbl)

	_modal_layer = Control.new()
	_modal_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_layer.visible = false
	_modal_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_modal_layer)

	_update_tab_styles()

func _show_initial_spinner_then_today() -> void:
	_clear_content()
	var pal := StoreState.palette()
	_build_header("Сегодня")

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.custom_minimum_size = Vector2(0, 480)
	box.add_theme_constant_override("separation", 12)
	_content_vbox.add_child(box)

	var spin := VectorIcons.SpinnerWheel.new()
	spin.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(spin)
	UIUtils.add_label(box, "Загрузка...", 15, pal["text_secondary"], false, HORIZONTAL_ALIGNMENT_CENTER)

	await get_tree().create_timer(0.55).timeout
	if current_tab == 0:
		_render_tab(0, true)

func _on_tab_pressed(idx: int) -> void:
	if idx < _tab_pills.size():
		var p := _tab_pills[idx]
		p.pivot_offset = p.size * 0.5
		var tw := create_tween()
		tw.set_trans(Tween.TRANS_SPRING).set_ease(Tween.EASE_OUT)
		tw.tween_property(p, "scale", Vector2(0.88, 0.88), 0.08)
		tw.tween_property(p, "scale", Vector2.ONE, 0.24)
	if current_tab == idx:
		_scroll.scroll_vertical = 0
		return
	current_tab = idx
	_update_tab_styles()
	_render_tab(idx, true)

func _update_tab_styles() -> void:
	var pal := StoreState.palette()
	_bg_rect.color = pal["bg"]
	_tab_bar.add_theme_stylebox_override(
		"panel",
		UIUtils.style_box(pal["tab_bg"], 32, pal["tab_border"], 1, Color(0, 0, 0, 0.45), 18, Vector2(0, 8))
	)
	for i in range(_tab_pills.size()):
		var active := i == current_tab
		var col: Color = pal["accent"] if active else pal["text"]
		if active:
			_tab_pills[i].add_theme_stylebox_override("panel", UIUtils.style_box(pal["tab_active_bg"], 26))
		else:
			_tab_pills[i].add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		(_tab_icons[i] as VectorIcons.TabIcon).set_color(col)
		_tab_labels[i].add_theme_color_override("font_color", col)

func _on_theme_changed(_dark: bool) -> void:
	_update_tab_styles()
	_render_tab(current_tab, false)
	if _modal_layer.visible:
		_theme_pending_rebuild = true

func _clear_content() -> void:
	for c in _content_vbox.get_children():
		c.queue_free()

func _render_tab(idx: int, animate: bool) -> void:
	_clear_content()
	_scroll.scroll_vertical = 0
	if animate:
		_content_vbox.modulate.a = 0.0
		_content_vbox.position.y = 14.0
		var tw := create_tween()
		tw.set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(_content_vbox, "modulate:a", 1.0, 0.24)
		tw.tween_property(_content_vbox, "position:y", 0.0, 0.24)
	else:
		_content_vbox.modulate.a = 1.0

	match idx:
		0: _build_today_tab()
		1: _build_games_tab()
		2: _build_apps_tab()
		3: _build_arcade_tab()
		4: _build_search_tab()

func _build_header(title: String) -> void:
	var pal := StoreState.palette()
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_content_vbox.add_child(row)

	UIUtils.add_label(row, title, 34, pal["text"])
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)

	var avatar_holder := Control.new()
	avatar_holder.custom_minimum_size = Vector2(46, 44)
	avatar_holder.mouse_filter = Control.MOUSE_FILTER_STOP
	avatar_holder.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton:
			var mb := ev as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
				_open_account_sheet()
	)
	row.add_child(avatar_holder)

	var av := PanelContainer.new()
	av.position = Vector2(0, 4)
	av.size = Vector2(36, 36)
	av.mouse_filter = Control.MOUSE_FILTER_IGNORE
	av.add_theme_stylebox_override("panel", UIUtils.style_box(Color("#6E737A"), 18))
	avatar_holder.add_child(av)
	UIUtils.add_label(av, "KS", 13, Color.WHITE, false, HORIZONTAL_ALIGNMENT_CENTER)

	var badge := PanelContainer.new()
	badge.position = Vector2(18, -1)
	badge.custom_minimum_size = Vector2(24, 18)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_theme_stylebox_override("panel", UIUtils.style_box(pal["red_badge"], 9))
	avatar_holder.add_child(badge)
	UIUtils.add_label(badge, str(StoreState.badge_count), 10, Color.WHITE, false, HORIZONTAL_ALIGNMENT_CENTER)

# ================= TODAY TAB (Video 0:00-0:04) =================
func _build_today_tab() -> void:
	_build_header("Сегодня")
	var pal := StoreState.palette()

	# Card 1: Green Special Event Card (pre-rounded banner PNG, zero clip_children bugs!)
	_content_vbox.add_child(_make_layered_story_card(
		"res://assets/banners/hero_today_green.png",
		"ПРОХОДИТ СЕЙЧАС",
		"СПЕЦИАЛЬНОЕ СОБЫТИЕ",
		"Праздник подарков\nв KINGSTOR",
		"Подарков хватит на всех",
		"voxel_world",
		Color(0.04, 0.22, 0.09, 0.85),
		390.0
	))

	# Section: Главные события дня (from video 0:00)
	var sec_v := VBoxContainer.new()
	sec_v.add_theme_constant_override("separation", 2)
	_content_vbox.add_child(sec_v)
	UIUtils.add_label(sec_v, "Главные события дня", 22, pal["text"])
	UIUtils.add_label(sec_v, "Смотрите, играйте и развлекайтесь", 14, pal["text_secondary"])

	# Card 2: Gold/Ruby Event Card
	_content_vbox.add_child(_make_layered_story_card(
		"res://assets/banners/hero_today_gold.png",
		"УЖЕ ДОСТУПНО",
		"ИНДИ",
		"Странствуйте среди\nзвёзд и битв",
		"Открытый мир — целая вселенная",
		"shadow_blade",
		Color(0.18, 0.05, 0.12, 0.85),
		340.0
	))

	# Collection Card: "НЕ ПРОПУСТИТЕ / Популярные приложения iPhone"
	var coll := PanelContainer.new()
	coll.add_theme_stylebox_override("panel", UIUtils.style_box(pal["surface"], 24))
	_content_vbox.add_child(coll)
	var cm := MarginContainer.new()
	cm.add_theme_constant_override("margin_left", 18)
	cm.add_theme_constant_override("margin_right", 18)
	cm.add_theme_constant_override("margin_top", 18)
	cm.add_theme_constant_override("margin_bottom", 18)
	coll.add_child(cm)
	var col_v := VBoxContainer.new()
	col_v.add_theme_constant_override("separation", 12)
	cm.add_child(col_v)
	UIUtils.add_label(col_v, "НЕ ПРОПУСТИТЕ", 11, pal["text_secondary"])
	UIUtils.add_label(col_v, "Популярные\nприложения iPhone", 24, pal["text"], true)
	for pid in ["orbit_chat", "lumina_cam", "flash_notes"]:
		col_v.add_child(_make_app_row(StoreState.get_app(pid), false))

func _make_layered_story_card(
	banner_path: String,
	top_badge: String,
	eyebrow: String,
	title: String,
	subtitle: String,
	app_id: String,
	dock_color: Color,
	card_h: float
) -> Control:
	var app := StoreState.get_app(app_id)
	var card := Control.new()
	card.custom_minimum_size = Vector2(0, card_h)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	UIUtils.attach_spring_press(card, 0.965)

	# Full-bleed pre-rounded artwork
	var bg := TextureRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(banner_path):
		bg.texture = load(banner_path)
	card.add_child(bg)

	# Overlay layout
	var cv := VBoxContainer.new()
	cv.set_anchors_preset(Control.PRESET_FULL_RECT)
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(cv)

	# Top pill badge
	var badge_m := MarginContainer.new()
	badge_m.add_theme_constant_override("margin_left", 16)
	badge_m.add_theme_constant_override("margin_top", 16)
	badge_m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(badge_m)

	var pill := PanelContainer.new()
	pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var psb := UIUtils.style_box(dock_color, 12)
	psb.content_margin_left = 12
	psb.content_margin_right = 12
	psb.content_margin_top = 5
	psb.content_margin_bottom = 5
	pill.add_theme_stylebox_override("panel", psb)
	badge_m.add_child(pill)
	UIUtils.add_label(pill, top_badge, 10, Color.WHITE)

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(sp)

	var text_m := MarginContainer.new()
	text_m.add_theme_constant_override("margin_left", 18)
	text_m.add_theme_constant_override("margin_right", 18)
	text_m.add_theme_constant_override("margin_bottom", 12)
	text_m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(text_m)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 4)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_m.add_child(tv)
	UIUtils.add_label(tv, eyebrow, 11, Color(1, 1, 1, 0.80))
	UIUtils.add_label(tv, title, 26, Color.WHITE, true)
	UIUtils.add_label(tv, subtitle, 13, Color(1, 1, 1, 0.86))

	# Rounded bottom app dock
	var dock_m := MarginContainer.new()
	dock_m.add_theme_constant_override("margin_left", 10)
	dock_m.add_theme_constant_override("margin_right", 10)
	dock_m.add_theme_constant_override("margin_bottom", 10)
	cv.add_child(dock_m)

	var dock := PanelContainer.new()
	dock.add_theme_stylebox_override("panel", UIUtils.style_box(dock_color, 18))
	dock_m.add_child(dock)

	var dm := MarginContainer.new()
	dm.add_theme_constant_override("margin_left", 12)
	dm.add_theme_constant_override("margin_right", 12)
	dm.add_theme_constant_override("margin_top", 10)
	dm.add_theme_constant_override("margin_bottom", 10)
	dock.add_child(dm)

	var dh := HBoxContainer.new()
	dh.alignment = BoxContainer.ALIGNMENT_CENTER
	dh.add_theme_constant_override("separation", 12)
	dm.add_child(dh)
	dh.add_child(UIUtils.make_rounded_icon(app["icon"], 44))
	var di := VBoxContainer.new()
	di.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	di.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dh.add_child(di)
	UIUtils.add_label(di, app["name"], 15, Color.WHITE)
	UIUtils.add_label(di, app["subtitle"], 11, Color(1, 1, 1, 0.80))
	var gb := GetButton.new()
	gb.setup(app["id"], false, true)
	gb.open_requested.connect(_open_app_launch_overlay)
	dh.add_child(gb)

	card.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and not (ev as InputEventMouseButton).pressed:
			_open_story_modal(banner_path, eyebrow, title, subtitle, app["id"])
	)
	return card

# ================= FULL-SCREEN STORY MODAL (Video 0:02-0:03) =================
func _open_story_modal(banner_path: String, eyebrow: String, title: String, subtitle: String, app_id: String) -> void:
	var pal := StoreState.palette()
	var app := StoreState.get_app(app_id)
	_clear_modal()
	_modal_layer.visible = true

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = pal["bg"]
	_modal_layer.add_child(bg)

	# Smooth expand animation matching App Store Today card expansion
	_modal_layer.scale = Vector2(0.92, 0.92)
	_modal_layer.pivot_offset = get_viewport_rect().size * 0.5
	_modal_layer.modulate.a = 0.0
	var tw := create_tween()
	tw.set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_modal_layer, "scale", Vector2.ONE, 0.28)
	tw.tween_property(_modal_layer, "modulate:a", 1.0, 0.22)

	var sc := ScrollContainer.new()
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_modal_layer.add_child(sc)

	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 18)
	sc.add_child(v)

	# Large hero header
	var hero := Control.new()
	hero.custom_minimum_size = Vector2(0, 380)
	v.add_child(hero)
	var hbg := TextureRect.new()
	hbg.set_anchors_preset(Control.PRESET_FULL_RECT)
	hbg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hbg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists(banner_path):
		hbg.texture = load(banner_path)
	hero.add_child(hbg)

	var hv := VBoxContainer.new()
	hv.set_anchors_preset(Control.PRESET_FULL_RECT)
	hero.add_child(hv)
	var hsp := Control.new()
	hsp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hv.add_child(hsp)
	var hm := MarginContainer.new()
	hm.add_theme_constant_override("margin_left", 20)
	hm.add_theme_constant_override("margin_right", 20)
	hm.add_theme_constant_override("margin_bottom", 22)
	hv.add_child(hm)
	var htv := VBoxContainer.new()
	htv.add_theme_constant_override("separation", 6)
	hm.add_child(htv)
	UIUtils.add_label(htv, eyebrow, 12, Color(1, 1, 1, 0.85))
	UIUtils.add_label(htv, title, 30, Color.WHITE, true)
	UIUtils.add_label(htv, subtitle, 15, Color(1, 1, 1, 0.88))

	# Editorial body text
	var body_m := MarginContainer.new()
	body_m.add_theme_constant_override("margin_left", 20)
	body_m.add_theme_constant_override("margin_right", 20)
	body_m.add_theme_constant_override("margin_bottom", 120 + _bottom_pad)
	v.add_child(body_m)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 16)
	body_m.add_child(bv)

	UIUtils.add_label(bv, app["description"], 16, pal["text"], true)
	UIUtils.add_label(bv, "Исследуйте мир без границ", 22, pal["text"])
	UIUtils.add_label(bv, "Каждый элемент интерфейса, освещения и анимаций оптимизирован под экраны iPhone с плавностью до 120 Гц. Вы можете мгновенно переключаться между разделами, загружать обновления и сохранять прогресс.", 15, pal["text_secondary"], true)
	UIUtils.add_label(bv, "Что нового в версии %s" % app["version"], 19, pal["text"])
	UIUtils.add_label(bv, app["whats_new"], 15, pal["text"], true)

	# Close button (top-right circular glass X)
	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.position = Vector2(get_viewport_rect().size.x - 52, _top_pad)
	close_btn.custom_minimum_size = Vector2(34, 34)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_color_override("font_color", Color.WHITE)
	close_btn.add_theme_stylebox_override("normal", UIUtils.style_box(Color(0, 0, 0, 0.52), 17))
	close_btn.pressed.connect(_close_modal)
	_modal_layer.add_child(close_btn)

	# Floating Bottom App Dock (Video 0:03)
	var dock := PanelContainer.new()
	dock.anchor_left = 0.0
	dock.anchor_right = 1.0
	dock.anchor_top = 1.0
	dock.anchor_bottom = 1.0
	dock.offset_left = 16
	dock.offset_right = -16
	dock.offset_top = -(80 + _bottom_pad)
	dock.offset_bottom = -(_bottom_pad + 8)
	dock.add_theme_stylebox_override("panel", UIUtils.style_box(pal["tab_bg"], 24, pal["tab_border"], 1))
	_modal_layer.add_child(dock)
	var dm := MarginContainer.new()
	dm.add_theme_constant_override("margin_left", 12)
	dm.add_theme_constant_override("margin_right", 12)
	dm.add_theme_constant_override("margin_top", 10)
	dm.add_theme_constant_override("margin_bottom", 10)
	dock.add_child(dm)
	var dh := HBoxContainer.new()
	dh.alignment = BoxContainer.ALIGNMENT_CENTER
	dh.add_theme_constant_override("separation", 12)
	dm.add_child(dh)
	dh.add_child(UIUtils.make_rounded_icon(app["icon"], 46))
	var di := VBoxContainer.new()
	di.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dh.add_child(di)
	UIUtils.add_label(di, app["name"], 15, Color.WHITE)
	UIUtils.add_label(di, app["subtitle"], 11, pal["text_secondary"])
	var gb := GetButton.new()
	gb.setup(app["id"], true)
	gb.open_requested.connect(_open_app_launch_overlay)
	dh.add_child(gb)

# ================= GAMES TAB (Video 0:05) =================
func _build_games_tab() -> void:
	_build_header("Игры")
	var pal := StoreState.palette()
	_add_category_chips(["Семейные", "Настольные", "Музыка", "Гонки", "Экшен"], true)

	var feat := StoreState.get_app("shadow_blade")
	UIUtils.add_label(_content_vbox, "УЖЕ ДОСТУПНО", 11, pal["accent"])
	UIUtils.add_label(_content_vbox, "Два героя в одной игре!", 22, pal["text"])
	UIUtils.add_label(_content_vbox, "Объединитесь, чтобы победить босса", 16, pal["text_secondary"])

	_content_vbox.add_child(_make_layered_story_card(
		"res://assets/banners/hero_games.png",
		"ХИТ НЕДЕЛИ",
		"ЭКШЕН",
		feat["name"],
		feat["subtitle"],
		feat["id"],
		Color(0.05, 0.22, 0.10, 0.78),
		220.0
	))

	UIUtils.add_label(_content_vbox, "What We’re Playing  ›", 22, pal["text"])
	for app in StoreState.get_apps_by_kind("game"):
		if _games_filter == "Все" or app["category"] == _games_filter:
			_content_vbox.add_child(_make_app_row(app, false))

# ================= APPS TAB (Video 0:06) =================
func _build_apps_tab() -> void:
	_build_header("Приложения")
	var pal := StoreState.palette()
	_add_category_chips(["Продуктивность", "Фото и видео", "Музыка", "Утилиты"], false)

	UIUtils.add_label(_content_vbox, "С ЧЕГО НАЧАТЬ", 11, pal["accent"])
	UIUtils.add_label(_content_vbox, "iPhone Duo: игры и приложения", 22, pal["text"])
	UIUtils.add_label(_content_vbox, "Раскрываем новые возможности", 16, pal["text_secondary"])

	var showcase := PanelContainer.new()
	showcase.custom_minimum_size = Vector2(0, 198)
	showcase.add_theme_stylebox_override("panel", UIUtils.style_box(Color.WHITE, 20))
	showcase.mouse_filter = Control.MOUSE_FILTER_STOP
	UIUtils.attach_spring_press(showcase, 0.965)
	_content_vbox.add_child(showcase)
	var sm := MarginContainer.new()
	sm.add_theme_constant_override("margin_left", 20)
	sm.add_theme_constant_override("margin_right", 20)
	sm.add_theme_constant_override("margin_top", 20)
	sm.add_theme_constant_override("margin_bottom", 20)
	sm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	showcase.add_child(sm)
	var mock := PanelContainer.new()
	mock.add_theme_stylebox_override("panel", UIUtils.style_box(Color("#1C1C1E"), 18, Color("#8E8E93"), 2))
	mock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sm.add_child(mock)
	var mh := HBoxContainer.new()
	mh.add_theme_constant_override("separation", 12)
	mh.alignment = BoxContainer.ALIGNMENT_CENTER
	mh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mock.add_child(mh)
	var mleft := PanelContainer.new()
	mleft.custom_minimum_size = Vector2(114, 114)
	mleft.add_theme_stylebox_override("panel", UIUtils.style_box(Color("#4E6EF2"), 14))
	mleft.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mh.add_child(mleft)
	UIUtils.add_label(mleft, "On This Day", 11, Color.WHITE, false, HORIZONTAL_ALIGNMENT_CENTER)
	var mright := PanelContainer.new()
	mright.custom_minimum_size = Vector2(114, 114)
	mright.add_theme_stylebox_override("panel", UIUtils.style_box(Color("#4DA3FF"), 14))
	mright.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mh.add_child(mright)
	UIUtils.add_label(mright, "54°\niPhone UI", 13, Color.WHITE, false, HORIZONTAL_ALIGNMENT_CENTER)
	showcase.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and not (ev as InputEventMouseButton).pressed:
			_open_app_detail("orbit_chat")
	)

	UIUtils.add_label(_content_vbox, "Приложения на каждый день  ›", 22, pal["text"])
	UIUtils.add_label(_content_vbox, "Тренды культуры и технологий", 14, pal["text_secondary"])
	for app in StoreState.get_apps_by_kind("app"):
		if _apps_filter == "Все" or app["category"] == _apps_filter:
			_content_vbox.add_child(_make_app_row(app, false))

# ================= ARCADE TAB (Video 0:07-0:08) =================
func _build_arcade_tab() -> void:
	_build_header("Arcade")
	var pal := StoreState.palette()

	var hero := Control.new()
	hero.custom_minimum_size = Vector2(0, 360)
	_content_vbox.add_child(hero)

	var hbg := TextureRect.new()
	hbg.set_anchors_preset(Control.PRESET_FULL_RECT)
	hbg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hbg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists("res://assets/banners/hero_arcade.png"):
		hbg.texture = load("res://assets/banners/hero_arcade.png")
	hero.add_child(hbg)

	var grid_bg := VectorIcons.ArcadeGridBg.new()
	grid_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	hero.add_child(grid_bg)

	var hm := MarginContainer.new()
	hm.set_anchors_preset(Control.PRESET_FULL_RECT)
	hm.add_theme_constant_override("margin_left", 22)
	hm.add_theme_constant_override("margin_right", 22)
	hm.add_theme_constant_override("margin_bottom", 22)
	hero.add_child(hm)
	var hv := VBoxContainer.new()
	hv.alignment = BoxContainer.ALIGNMENT_END
	hv.add_theme_constant_override("separation", 10)
	hm.add_child(hv)

	UIUtils.add_label(hv, "♛ KINGSTOR+ Arcade", 18, Color(1, 1, 1, 0.92), false, HORIZONTAL_ALIGNMENT_CENTER)
	UIUtils.add_label(hv, "3 мес. по цене одного", 26, Color.WHITE, true, HORIZONTAL_ALIGNMENT_CENTER)
	var cta := Button.new()
	cta.text = "Принять предложение"
	cta.custom_minimum_size = Vector2(256, 48)
	cta.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cta.focus_mode = Control.FOCUS_NONE
	cta.add_theme_font_size_override("font_size", 16)
	cta.add_theme_color_override("font_color", pal["accent"])
	var cstyle := UIUtils.style_box(Color.WHITE, 24)
	cta.add_theme_stylebox_override("normal", cstyle)
	cta.add_theme_stylebox_override("hover", cstyle)
	cta.add_theme_stylebox_override("pressed", UIUtils.style_box(Color(0.90, 0.90, 0.95), 24))
	cta.pressed.connect(func() -> void: _open_app_detail("cosmo_craft"))
	hv.add_child(cta)
	UIUtils.add_label(hv, "3 мес. за 6.99 $, затем 6.99 $ в мес.", 12, Color(1, 1, 1, 0.72), false, HORIZONTAL_ALIGNMENT_CENTER)

	_add_category_chips(["Все игры", "Настольные", "Карточные"], true)
	UIUtils.add_label(_content_vbox, "Try Before Subscribing  ›", 22, pal["text"])
	var arc_apps := StoreState.get_arcade_apps()
	for app in arc_apps:
		_content_vbox.add_child(_make_app_row(app, false))

	# Numbered Top Arcade section matching Video 0:08!
	UIUtils.add_label(_content_vbox, "Топ-игры Arcade", 22, pal["text"])
	for i in range(arc_apps.size()):
		_content_vbox.add_child(_make_app_row(arc_apps[i], false, i + 1))

# ================= SEARCH TAB (Video 0:09) =================
func _build_search_tab() -> void:
	_build_header("Поиск")
	var pal := StoreState.palette()

	var search_bar := LineEdit.new()
	search_bar.placeholder_text = "Игры, приложения, статьи и др."
	search_bar.text = _search_query
	search_bar.clear_button_enabled = true
	search_bar.custom_minimum_size = Vector2(0, 44)
	search_bar.add_theme_font_size_override("font_size", 15)
	search_bar.add_theme_color_override("font_color", pal["text"])
	search_bar.add_theme_color_override("font_placeholder_color", pal["text_secondary"])
	var sb := UIUtils.style_box(pal["surface"], 22)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	search_bar.add_theme_stylebox_override("normal", sb)
	search_bar.add_theme_stylebox_override("focus", sb)
	_content_vbox.add_child(search_bar)

	var results_box := VBoxContainer.new()
	results_box.add_theme_constant_override("separation", 14)
	_content_vbox.add_child(results_box)

	var populate := func(q: String) -> void:
		for ch in results_box.get_children():
			ch.queue_free()
		var trimmed := q.strip_edges().to_lower()
		if trimmed == "":
			UIUtils.add_label(results_box, "Рекомендуем  ›", 22, pal["text"])
			for rid in ["flash_notes", "orbit_chat", "voxel_world"]:
				var app := StoreState.get_app(rid)
				results_box.add_child(_make_app_row(app, bool(app.get("is_ad", false))))

			UIUtils.add_label(results_box, "Обзор  ›", 22, pal["text"])
			var grid := GridContainer.new()
			grid.columns = 2
			grid.add_theme_constant_override("h_separation", 10)
			grid.add_theme_constant_override("v_separation", 10)
			results_box.add_child(grid)
			for cat in StoreState.browse_categories:
				grid.add_child(_make_browse_tile(cat))
		else:
			var found: Array[Dictionary] = []
			for app in StoreState.apps:
				var hay := ("%s %s %s %s" % [app["name"], app["subtitle"], app["developer"], app["category"]]).to_lower()
				if hay.contains(trimmed):
					found.append(app)
			if found.is_empty():
				UIUtils.add_label(results_box, "По запросу «%s» ничего не найдено." % q.strip_edges(), 15, pal["text_secondary"], true, HORIZONTAL_ALIGNMENT_CENTER)
			else:
				for app in found:
					results_box.add_child(_make_app_row(app, false))

	search_bar.text_changed.connect(func(new_text: String) -> void:
		_search_query = new_text
		populate.call(new_text)
	)
	populate.call(_search_query)

func _make_browse_tile(cat: Dictionary) -> Control:
	var tile := Control.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.custom_minimum_size = Vector2(0, 108)
	tile.mouse_filter = Control.MOUSE_FILTER_STOP
	UIUtils.attach_spring_press(tile, 0.96)

	var bg := Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_theme_stylebox_override("panel", UIUtils.style_box(cat["c2"], 16))
	tile.add_child(bg)

	var art := VectorIcons.BrowseArt.new(cat["art"])
	art.anchor_left = 1.0
	art.anchor_right = 1.0
	art.offset_left = -74
	art.offset_right = -6
	art.offset_top = 8
	art.offset_bottom = 70
	tile.add_child(art)

	var tm := MarginContainer.new()
	tm.set_anchors_preset(Control.PRESET_FULL_RECT)
	tm.add_theme_constant_override("margin_left", 12)
	tm.add_theme_constant_override("margin_right", 10)
	tm.add_theme_constant_override("margin_bottom", 12)
	tm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(tm)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_END
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tm.add_child(v)
	UIUtils.add_label(v, cat["title"], 14, Color.WHITE, true)

	tile.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and not (ev as InputEventMouseButton).pressed:
			var f: String = cat["filter"]
			if f == "game":
				_games_filter = "Все"
				_on_tab_pressed(1)
			elif f == "app":
				_apps_filter = "Все"
				_on_tab_pressed(2)
			else:
				_search_query = f
				_render_tab(4, false)
	)
	return tile

func _add_category_chips(names: Array[String], is_game: bool) -> void:
	var pal := StoreState.palette()
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	sc.custom_minimum_size = Vector2(0, 42)
	_content_vbox.add_child(sc)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	sc.add_child(h)

	for cname in names:
		var pb := Button.new()
		pb.text = cname
		pb.custom_minimum_size = Vector2(0, 36)
		pb.focus_mode = Control.FOCUS_NONE
		pb.add_theme_font_size_override("font_size", 14)
		var active := (is_game and _games_filter == cname) or (not is_game and _apps_filter == cname)
		var sb := UIUtils.style_box(pal["accent"] if active else pal["surface"], 18)
		sb.content_margin_left = 16
		sb.content_margin_right = 16
		pb.add_theme_stylebox_override("normal", sb)
		pb.add_theme_stylebox_override("hover", sb)
		pb.add_theme_stylebox_override("pressed", sb)
		pb.add_theme_color_override("font_color", Color.WHITE if active else pal["text"])
		var cn := cname
		pb.pressed.connect(func() -> void:
			if is_game:
				_games_filter = "Все" if (_games_filter == cn or cn == "Все игры") else cn
			else:
				_apps_filter = "Все" if _apps_filter == cn else cn
			_render_tab(current_tab, false)
		)
		h.add_child(pb)

func _make_app_row(app: Dictionary, is_ad_card: bool = false, rank_num: int = 0) -> Control:
	var pal := StoreState.palette()
	var outer: Control
	var target_parent: Node

	if is_ad_card:
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", UIUtils.style_box(pal["ad_card"], 18, Color(1, 1, 1, 0.08), 1))
		var pm := MarginContainer.new()
		pm.add_theme_constant_override("margin_left", 10)
		pm.add_theme_constant_override("margin_right", 10)
		pm.add_theme_constant_override("margin_top", 10)
		pm.add_theme_constant_override("margin_bottom", 10)
		panel.add_child(pm)
		outer = panel
		target_parent = pm
	else:
		outer = Control.new()
		outer.custom_minimum_size = Vector2(0, 64)
		target_parent = outer

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	if not is_ad_card:
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	target_parent.add_child(row)

	row.add_child(UIUtils.make_rounded_icon(app["icon"], 58))

	if rank_num > 0:
		var rlbl := UIUtils.add_label(row, str(rank_num), 16, pal["text"])
		rlbl.custom_minimum_size = Vector2(16, 0)
		rlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(info)
	UIUtils.add_label(info, app["name"], 15, pal["text"])
	UIUtils.add_label(info, app["subtitle"], 12, pal["text_secondary"])
	if is_ad_card:
		var ad_badge := PanelContainer.new()
		ad_badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var absb := UIUtils.style_box(Color("#669DF6"), 5)
		absb.content_margin_left = 6
		absb.content_margin_right = 6
		absb.content_margin_top = 1
		absb.content_margin_bottom = 1
		ad_badge.add_theme_stylebox_override("panel", absb)
		info.add_child(ad_badge)
		UIUtils.add_label(ad_badge, "Реклама", 9, Color.WHITE)

	var btn_col := VBoxContainer.new()
	btn_col.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_col.add_theme_constant_override("separation", 2)
	row.add_child(btn_col)
	var gb := GetButton.new()
	gb.setup(app["id"], false)
	gb.open_requested.connect(_open_app_launch_overlay)
	btn_col.add_child(gb)
	if app.get("in_app", false) and StoreState.get_status(app["id"]) == StoreState.AppStatus.NOT_INSTALLED:
		UIUtils.add_label(btn_col, "Встроенные покупки", 7, pal["text_secondary"], false, HORIZONTAL_ALIGNMENT_CENTER)

	row.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and not (ev as InputEventMouseButton).pressed:
			_open_app_detail(app["id"])
	)
	return outer

# ================= FULL APP DETAIL PAGE (Video 0:09-0:13) =================
func _open_app_detail(app_id: String) -> void:
	var app := StoreState.get_app(app_id)
	if app.is_empty():
		return
	var pal := StoreState.palette()
	_clear_modal()
	_modal_layer.visible = true

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = pal["bg"]
	_modal_layer.add_child(bg)

	# Smooth slide-in from right/bottom
	_modal_layer.position.x = 60.0
	_modal_layer.modulate.a = 0.0
	var tw := create_tween()
	tw.set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_modal_layer, "position:x", 0.0, 0.24)
	tw.tween_property(_modal_layer, "modulate:a", 1.0, 0.20)

	var sc := ScrollContainer.new()
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_modal_layer.add_child(sc)

	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_top", _top_pad + 54)
	m.add_theme_constant_override("margin_bottom", 44 + _bottom_pad)
	m.add_theme_constant_override("margin_left", _side_pad)
	m.add_theme_constant_override("margin_right", _side_pad)
	sc.add_child(m)

	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 18)
	m.add_child(v)

	# App header row (Video 0:09)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	v.add_child(head)
	head.add_child(UIUtils.make_rounded_icon(app["icon"], 104))
	var hv := VBoxContainer.new()
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.add_theme_constant_override("separation", 4)
	head.add_child(hv)
	UIUtils.add_label(hv, app["name"], 22, pal["text"], true)
	UIUtils.add_label(hv, app["developer"], 13, pal["text_secondary"])
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hv.add_child(sp)
	var gb := GetButton.new()
	gb.setup(app["id"], true)
	gb.open_requested.connect(_open_app_launch_overlay)
	hv.add_child(gb)

	v.add_child(UIUtils.make_separator(pal["separator"]))

	# Horizontal Stats Strip (Video 0:10-0:11)
	var stats_scroll := ScrollContainer.new()
	stats_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stats_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	stats_scroll.custom_minimum_size = Vector2(0, 62)
	v.add_child(stats_scroll)
	var stats_h := HBoxContainer.new()
	stats_h.add_theme_constant_override("separation", 24)
	stats_scroll.add_child(stats_h)
	var stats_data := [
		["ОЦЕНОК: " + app["rating_count"], "%.1f" % float(app["rating"]), "★★★★★"],
		["ВОЗРАСТ", app["age"], "Лет"],
		["РЕЙТИНГ", "№%d" % int(app["rank"]), app["category"]],
		["ЯЗЫК", "RU", "+ ещё 14"],
		["РАЗМЕР", app["size"], "МБ/ГБ"]
	]
	for s in stats_data:
		var sv := VBoxContainer.new()
		sv.alignment = BoxContainer.ALIGNMENT_CENTER
		sv.custom_minimum_size = Vector2(76, 0)
		stats_h.add_child(sv)
		UIUtils.add_label(sv, s[0], 9, pal["text_secondary"], false, HORIZONTAL_ALIGNMENT_CENTER)
		UIUtils.add_label(sv, s[1], 19, pal["text"], false, HORIZONTAL_ALIGNMENT_CENTER)
		UIUtils.add_label(sv, s[2], 10, pal["text_secondary"], false, HORIZONTAL_ALIGNMENT_CENTER)

	v.add_child(UIUtils.make_separator(pal["separator"]))

	# События mini banner (Video 0:10)
	UIUtils.add_label(v, "События", 20, pal["text"])
	v.add_child(_make_layered_story_card(
		"res://assets/banners/hero_games.png",
		"ПРОХОДИТ СЕЙЧАС",
		"СПЕЦИАЛЬНОЕ СОБЫТИЕ",
		"Фейерверк подарков",
		"Готовьте подарки. Получайте награды.",
		app["id"],
		Color(0.05, 0.22, 0.10, 0.80),
		186.0
	))

	# Что нового
	UIUtils.add_label(v, "Что нового  ›", 20, pal["text"])
	UIUtils.add_label(v, "Версия %s • 3 дня назад" % app["version"], 12, pal["text_secondary"])
	UIUtils.add_label(v, app["whats_new"], 14, pal["text"], true)
	v.add_child(UIUtils.make_separator(pal["separator"]))

	# Детальный просмотр (Video 0:12)
	UIUtils.add_label(v, "Детальный просмотр", 20, pal["text"])
	var shot_scroll := ScrollContainer.new()
	shot_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	shot_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	shot_scroll.custom_minimum_size = Vector2(0, 210)
	v.add_child(shot_scroll)
	var shot_h := HBoxContainer.new()
	shot_h.add_theme_constant_override("separation", 12)
	shot_scroll.add_child(shot_h)
	for cap in ["Играй, смотри, создавай", "120 Гц ProMotion", "Синхронизация iOS"]:
		var frame := PanelContainer.new()
		frame.custom_minimum_size = Vector2(180, 200)
		frame.add_theme_stylebox_override("panel", UIUtils.style_box(pal["surface"], 18, Color(1, 1, 1, 0.10), 1))
		shot_h.add_child(frame)
		var fm := MarginContainer.new()
		fm.add_theme_constant_override("margin_left", 14)
		fm.add_theme_constant_override("margin_right", 14)
		frame.add_child(fm)
		UIUtils.add_label(fm, cap, 14, pal["text"], true, HORIZONTAL_ALIGNMENT_CENTER)

	v.add_child(UIUtils.make_separator(pal["separator"]))

	# Конфиденциальность приложения (Video 0:13)
	UIUtils.add_label(v, "Конфиденциальность приложения  ›", 20, pal["text"])
	for priv_title in ["Связанные с пользователем данные", "Не связанные с пользователем данные"]:
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", UIUtils.style_box(pal["surface"], 18))
		v.add_child(pc)
		var pm := MarginContainer.new()
		pm.add_theme_constant_override("margin_left", 16)
		pm.add_theme_constant_override("margin_right", 16)
		pm.add_theme_constant_override("margin_top", 14)
		pm.add_theme_constant_override("margin_bottom", 14)
		pc.add_child(pm)
		var pv := VBoxContainer.new()
		pv.add_theme_constant_override("separation", 6)
		pm.add_child(pv)
		UIUtils.add_label(pv, priv_title, 15, pal["text"], true, HORIZONTAL_ALIGNMENT_CENTER)
		UIUtils.add_label(pv, "Покупки • Идентификаторы • Диагностика", 12, pal["text_secondary"], true, HORIZONTAL_ALIGNMENT_CENTER)

	# Sticky top navigation bar with round back ‹ button & share button
	var top_nav := Control.new()
	top_nav.anchor_left = 0.0
	top_nav.anchor_right = 1.0
	top_nav.offset_top = 0
	top_nav.offset_bottom = _top_pad + 48
	_modal_layer.add_child(top_nav)

	var nav_bg := ColorRect.new()
	nav_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	nav_bg.color = Color(0, 0, 0, 0.86)
	nav_bg.modulate.a = 0.0
	top_nav.add_child(nav_bg)

	var back_btn := Button.new()
	back_btn.text = "‹"
	back_btn.position = Vector2(_side_pad, _top_pad)
	back_btn.custom_minimum_size = Vector2(36, 36)
	back_btn.focus_mode = Control.FOCUS_NONE
	back_btn.add_theme_font_size_override("font_size", 22)
	back_btn.add_theme_color_override("font_color", Color.WHITE)
	back_btn.add_theme_stylebox_override("normal", UIUtils.style_box(pal["surface"], 18))
	back_btn.pressed.connect(_close_modal)
	top_nav.add_child(back_btn)

	# Fade sticky header in as user scrolls down (Video 0:11)
	var mini_icon := UIUtils.make_rounded_icon(app["icon"], 28)
	mini_icon.position = Vector2(get_viewport_rect().size.x * 0.5 - 14, _top_pad + 4)
	mini_icon.modulate.a = 0.0
	top_nav.add_child(mini_icon)

	sc.get_v_scroll_bar().value_changed.connect(func(val: float) -> void:
		var t := clampf((val - 60.0) / 50.0, 0.0, 1.0)
		nav_bg.modulate.a = t
		mini_icon.modulate.a = t
	)

func _clear_modal() -> void:
	for c in _modal_layer.get_children():
		c.queue_free()

func _close_modal() -> void:
	var tw := create_tween()
	tw.tween_property(_modal_layer, "modulate:a", 0.0, 0.16)
	tw.tween_callback(func() -> void:
		_modal_layer.visible = false
		_modal_layer.modulate.a = 1.0
		_modal_layer.position = Vector2.ZERO
		_modal_layer.scale = Vector2.ONE
		_clear_modal()
		if _theme_pending_rebuild:
			_theme_pending_rebuild = false
			_render_tab(current_tab, false)
	)

func _open_account_sheet() -> void:
	var pal := StoreState.palette()
	_clear_modal()
	_modal_layer.visible = true

	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = pal["overlay"]
	backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			_close_modal()
	)
	_modal_layer.add_child(backdrop)

	var sheet := PanelContainer.new()
	sheet.anchor_left = 0.0
	sheet.anchor_right = 1.0
	sheet.anchor_top = 0.12
	sheet.anchor_bottom = 1.0
	sheet.add_theme_stylebox_override("panel", UIUtils.style_box(pal["surface"], 24))
	_modal_layer.add_child(sheet)

	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sheet.add_child(sc)
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_top", 20)
	m.add_theme_constant_override("margin_bottom", 36 + _bottom_pad)
	m.add_theme_constant_override("margin_left", 18)
	m.add_theme_constant_override("margin_right", 18)
	sc.add_child(m)

	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 16)
	m.add_child(v)

	var hdr := HBoxContainer.new()
	v.add_child(hdr)
	UIUtils.add_label(hdr, "Учётная запись", 24, pal["text"])
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(sp)
	var done_btn := Button.new()
	done_btn.text = "Готово"
	done_btn.flat = true
	done_btn.focus_mode = Control.FOCUS_NONE
	done_btn.add_theme_color_override("font_color", pal["accent"])
	done_btn.add_theme_font_size_override("font_size", 16)
	done_btn.pressed.connect(_close_modal)
	hdr.add_child(done_btn)

	var theme_btn := Button.new()
	theme_btn.text = "Переключить на светлую тему" if StoreState.is_dark_mode else "Переключить на тёмную тему"
	theme_btn.custom_minimum_size = Vector2(0, 44)
	theme_btn.focus_mode = Control.FOCUS_NONE
	theme_btn.add_theme_color_override("font_color", pal["accent"])
	theme_btn.add_theme_stylebox_override("normal", UIUtils.style_box(pal["surface_alt"], 12))
	theme_btn.pressed.connect(func() -> void:
		StoreState.toggle_theme()
		_open_account_sheet()
	)
	v.add_child(theme_btn)

	var updates: Array[Dictionary] = []
	var installed: Array[Dictionary] = []
	for a in StoreState.apps:
		var st := StoreState.get_status(a["id"])
		if st == StoreState.AppStatus.UPDATE_AVAILABLE:
			updates.append(a)
		elif st == StoreState.AppStatus.INSTALLED:
			installed.append(a)

	var upd_hdr := HBoxContainer.new()
	v.add_child(upd_hdr)
	UIUtils.add_label(upd_hdr, "Доступные обновления (%d)" % updates.size(), 16, pal["text"])
	var sp2 := Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	upd_hdr.add_child(sp2)
	if not updates.is_empty():
		var all_btn := Button.new()
		all_btn.text = "Обновить все"
		all_btn.flat = true
		all_btn.focus_mode = Control.FOCUS_NONE
		all_btn.add_theme_color_override("font_color", pal["accent"])
		all_btn.pressed.connect(func() -> void: StoreState.update_all_pending())
		upd_hdr.add_child(all_btn)

	for a in updates:
		v.add_child(_make_app_row(a, false))

	UIUtils.add_label(v, "Установленные (%d)" % installed.size(), 16, pal["text"])
	for a in installed:
		v.add_child(_make_app_row(a, false))

func _open_app_launch_overlay(app_id: String) -> void:
	var app := StoreState.get_app(app_id)
	if app.is_empty():
		return
	_clear_modal()
	_modal_layer.visible = true

	var bg := TextureRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.texture = UIUtils.make_gradient_texture(8, 256, app["c1"], app["c2"], true)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	_modal_layer.add_child(bg)

	var center := VBoxContainer.new()
	center.set_anchors_preset(Control.PRESET_CENTER)
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_theme_constant_override("separation", 16)
	_modal_layer.add_child(center)

	center.add_child(UIUtils.make_rounded_icon(app["icon"], 108))
	UIUtils.add_label(center, app["name"], 26, Color.WHITE, false, HORIZONTAL_ALIGNMENT_CENTER)
	UIUtils.add_label(center, "Демо-запуск приложения в KINGSTOR", 14, Color(1, 1, 1, 0.84), false, HORIZONTAL_ALIGNMENT_CENTER)

	var back := Button.new()
	back.text = "Вернуться в KINGSTOR"
	back.custom_minimum_size = Vector2(210, 44)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.focus_mode = Control.FOCUS_NONE
	back.add_theme_color_override("font_color", Color("#1C1C1E"))
	var bst := UIUtils.style_box(Color.WHITE, 22)
	back.add_theme_stylebox_override("normal", bst)
	back.add_theme_stylebox_override("hover", bst)
	back.add_theme_stylebox_override("pressed", UIUtils.style_box(Color(0.92, 0.92, 0.95), 22))
	back.pressed.connect(_close_modal)
	center.add_child(back)
