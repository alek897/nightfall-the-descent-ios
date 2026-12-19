extends Control

const GTA_BLUE := Color(0.294, 0.639, 0.890, 1.0) # #4BA3E3
const DARK_PANEL := Color(0.04, 0.05, 0.08, 0.82)
const DARK_ROW := Color(0.06, 0.07, 0.11, 0.82)
const WHITE_ACTIVE := Color(0.97, 0.98, 1.0, 1.0)
const BLACK_TEXT := Color(0.05, 0.06, 0.08, 1.0)
const WHITE_TEXT := Color(0.94, 0.95, 0.98, 1.0)
const MUTED_TEXT := Color(0.68, 0.72, 0.78, 1.0)

@onready var bg_art: TextureRect = $BgRoot/BgArt
@onready var scrim: TextureRect = $Scrim
@onready var fade_overlay: ColorRect = $FadeOverlay
@onready var ambient_player: AudioStreamPlayer = $AmbientPlayer
@onready var sfx_hover: AudioStreamPlayer = $SfxHover
@onready var sfx_select: AudioStreamPlayer = $SfxSelect
@onready var sfx_back: AudioStreamPlayer = $SfxBack
@onready var sfx_play: AudioStreamPlayer = $SfxPlay

var ui_root: MarginContainer
var tab_buttons: Array[Button] = []
var menu_buttons: Array[Button] = []
var page_home: VBoxContainer
var page_controls: VBoxContainer
var page_settings: VBoxContainer
var info_card: PanelContainer
var footer_hint: Label

var _active_tab := 0
var _selected_row := 0
var _launching := false
var _kb_time := 0.0

func _ready() -> void:
	Engine.max_fps = 60
	GameSettings.apply_volume(GameSettings.master_volume)

	if ambient_player:
		if ambient_player.stream is AudioStreamMP3:
			(ambient_player.stream as AudioStreamMP3).loop = true
		ambient_player.finished.connect(func():
			if not _launching and is_inside_tree():
				ambient_player.play()
		)
		if not ambient_player.playing:
			ambient_player.play()

	_setup_scrim()
	_build_ui()
	_set_tab(0, false)
	_highlight_row(0, false)

	GameSettings.set_stage("OK")
	# Smooth fade-in from KingStarSplash
	fade_overlay.color = Color(0, 0, 0, 1)
	var tw := create_tween()
	tw.tween_property(fade_overlay, "color:a", 0.0, 0.5)
	if GameSettings.pending_crash_report != "":
		_show_crash_modal(GameSettings.pending_crash_report)

func _process(delta: float) -> void:
	if _launching:
		return
	_kb_time += delta
	# Subtle GTA V loading-screen Ken Burns pan & zoom
	if bg_art:
		bg_art.pivot_offset = bg_art.size * 0.5
		var s := 1.045 + 0.035 * sin(_kb_time * 0.24)
		bg_art.scale = Vector2(s, s)
		bg_art.position = Vector2(
			sin(_kb_time * 0.19) * 14.0,
			cos(_kb_time * 0.15) * 8.0
		)
	if footer_hint:
		footer_hint.modulate.a = 0.65 + 0.35 * sin(_kb_time * 2.6)

func _setup_scrim() -> void:
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(0.02, 0.02, 0.04, 0.88),
		Color(0.02, 0.02, 0.04, 0.58),
		Color(0.02, 0.02, 0.04, 0.10)
	])
	grad.offsets = PackedFloat32Array([0.0, 0.42, 1.0])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 256
	tex.height = 16
	tex.fill_from = Vector2(0.0, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	scrim.texture = tex

func _make_style(bg: Color, border_top: int = 0, border_left: int = 0, border_col: Color = GTA_BLUE) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_width_top = border_top
	sb.border_width_left = border_left
	sb.border_color = border_col
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	return sb

func _build_ui() -> void:
	ui_root = MarginContainer.new()
	ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.add_theme_constant_override("margin_left", 46)
	ui_root.add_theme_constant_override("margin_right", 46)
	ui_root.add_theme_constant_override("margin_top", 26)
	ui_root.add_theme_constant_override("margin_bottom", 22)
	add_child(ui_root)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 16)
	ui_root.add_child(main_vbox)

	# --- TOP HEADER & TABS ---
	var header_hbox := HBoxContainer.new()
	header_hbox.add_theme_constant_override("separation", 24)
	main_vbox.add_child(header_hbox)

	var title_vbox := VBoxContainer.new()
	title_vbox.add_theme_constant_override("separation", 2)
	header_hbox.add_child(title_vbox)

	var studio_lbl := Label.new()
	studio_lbl.text = "KINGSTAR GAMES  •  NYC EDITION"
	studio_lbl.add_theme_font_size_override("font_size", 12)
	studio_lbl.add_theme_color_override("font_color", GTA_BLUE)
	title_vbox.add_child(studio_lbl)

	var game_lbl := Label.new()
	game_lbl.text = "NEW YORK CRIMES"
	game_lbl.add_theme_font_size_override("font_size", 28)
	game_lbl.add_theme_color_override("font_color", WHITE_TEXT)
	game_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	game_lbl.add_theme_constant_override("shadow_offset_x", 2)
	game_lbl.add_theme_constant_override("shadow_offset_y", 2)
	title_vbox.add_child(game_lbl)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_hbox.add_child(spacer)

	var tabs_hbox := HBoxContainer.new()
	tabs_hbox.add_theme_constant_override("separation", 6)
	tabs_hbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header_hbox.add_child(tabs_hbox)

	var tab_names := ["ГЛАВНАЯ", "УПРАВЛЕНИЕ", "НАСТРОЙКИ"]
	for i in range(tab_names.size()):
		var tb := Button.new()
		tb.text = tab_names[i]
		tb.custom_minimum_size = Vector2(142, 42)
		tb.focus_mode = Control.FOCUS_NONE
		tb.add_theme_font_size_override("font_size", 14)
		var idx := i
		tb.pressed.connect(func(): _on_tab_pressed(idx))
		tabs_hbox.add_child(tb)
		tab_buttons.append(tb)

	# --- BODY (LEFT MENU + RIGHT FEATURED CARD) ---
	var body_hbox := HBoxContainer.new()
	body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hbox.add_theme_constant_override("separation", 24)
	main_vbox.add_child(body_hbox)

	var left_col := Control.new()
	left_col.custom_minimum_size = Vector2(410, 0)
	left_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hbox.add_child(left_col)

	# Page 0: Home
	page_home = VBoxContainer.new()
	page_home.set_anchors_preset(Control.PRESET_TOP_WIDE)
	page_home.add_theme_constant_override("separation", 8)
	left_col.add_child(page_home)

	var rows := [
		["ИГРАТЬ", "ВХОД В АПАРТАМЕНТЫ"],
		["АВТО-ПОЛИГОН", "FORD F-150 RAPTOR • ТЕСТЫ"],
		["ПОЛИГОН NPC", "ЛЮДИ • ДИАЛОГИ И РЕАКЦИИ"],
		["УПРАВЛЕНИЕ", "СЕНСОР И КАМЕРА"],
		["НАСТРОЙКИ", "ЗВУК И ГРАФИКА"],
		["ОБ ИГРЕ", "KINGSTAR GAMES"]
	]
	for i in range(rows.size()):
		var btn := _create_gta_row(rows[i][0], rows[i][1], i)
		page_home.add_child(btn)
		menu_buttons.append(btn)

	# Page 1: Controls
	page_controls = _build_controls_page()
	page_controls.visible = false
	left_col.add_child(page_controls)

	# Page 2: Settings
	page_settings = _build_settings_page()
	page_settings.visible = false
	left_col.add_child(page_settings)

	var body_spacer := Control.new()
	body_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_hbox.add_child(body_spacer)

	# Right Featured Card (anchored bottom-right so artwork character stays visible!)
	var right_col := VBoxContainer.new()
	right_col.alignment = BoxContainer.ALIGNMENT_END
	right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hbox.add_child(right_col)

	info_card = PanelContainer.new()
	info_card.custom_minimum_size = Vector2(330, 0)
	info_card.add_theme_stylebox_override("panel", _make_style(DARK_PANEL, 3, 0, GTA_BLUE))
	right_col.add_child(info_card)

	var card_vb := VBoxContainer.new()
	card_vb.add_theme_constant_override("separation", 6)
	info_card.add_child(card_vb)

	var card_tag := Label.new()
	card_tag.text = "ЛОКАЦИЯ • РЕЖИМ ИСТОРИИ"
	card_tag.add_theme_font_size_override("font_size", 11)
	card_tag.add_theme_color_override("font_color", GTA_BLUE)
	card_vb.add_child(card_tag)

	var card_title := Label.new()
	card_title.text = "LIVING ROOM — НОЧЬ"
	card_title.add_theme_font_size_override("font_size", 18)
	card_title.add_theme_color_override("font_color", WHITE_TEXT)
	card_vb.add_child(card_title)

	var card_desc := Label.new()
	card_desc.text = "New York Crimes (NYC) • Персонаж: Jason Duval\niPhone 60 FPS • Свободное исследование"
	card_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_desc.add_theme_font_size_override("font_size", 13)
	card_desc.add_theme_color_override("font_color", MUTED_TEXT)
	card_vb.add_child(card_desc)

	# --- BOTTOM GTA V STATUS BAR ---
	var footer_panel := PanelContainer.new()
	footer_panel.add_theme_stylebox_override("panel", _make_style(Color(0.03, 0.03, 0.05, 0.86), 1, 0, Color(1, 1, 1, 0.14)))
	main_vbox.add_child(footer_panel)

	var footer_hb := HBoxContainer.new()
	footer_panel.add_child(footer_hb)

	var ver_lbl := Label.new()
	ver_lbl.text = "● KINGSTAR GAMES   |   BUILD 1.0 iOS"
	ver_lbl.add_theme_font_size_override("font_size", 12)
	ver_lbl.add_theme_color_override("font_color", MUTED_TEXT)
	footer_hb.add_child(ver_lbl)

	var f_sp := Control.new()
	f_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer_hb.add_child(f_sp)

	footer_hint = Label.new()
	footer_hint.text = "НАЖМИТЕ «ИГРАТЬ» ДЛЯ ВХОДА В КОМНАТУ"
	footer_hint.add_theme_font_size_override("font_size", 12)
	footer_hint.add_theme_color_override("font_color", WHITE_TEXT)
	footer_hb.add_child(footer_hint)

func _create_gta_row(title: String, badge: String, idx: int) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(410, 56)
	btn.focus_mode = Control.FOCUS_NONE
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.text = "  " + title
	btn.add_theme_font_size_override("font_size", 18)

	var badge_lbl := Label.new()
	badge_lbl.name = "Badge"
	badge_lbl.text = badge
	badge_lbl.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	badge_lbl.offset_left = -210
	badge_lbl.offset_right = -18
	badge_lbl.offset_top = -10
	badge_lbl.offset_bottom = 10
	badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	badge_lbl.add_theme_font_size_override("font_size", 11)
	badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(badge_lbl)

	btn.pressed.connect(func(): _on_menu_row_pressed(idx))
	return btn

func _build_controls_page() -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_TOP_WIDE)
	vb.add_theme_constant_override("separation", 10)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_style(DARK_PANEL, 3, 0, GTA_BLUE))
	vb.add_child(panel)

	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 10)
	panel.add_child(inner)

	var items := [
		["ЛЕВЫЙ ЭКРАН", "Аналоговый джойстик: шаг и бег"],
		["ПРАВЫЙ ЭКРАН", "Свайп: вращение камеры 360°"],
		["SPRINT", "Переключение ускоренного бега"]
	]
	for it in items:
		var row := HBoxContainer.new()
		var k := Label.new()
		k.text = it[0]
		k.custom_minimum_size = Vector2(140, 0)
		k.add_theme_font_size_override("font_size", 13)
		k.add_theme_color_override("font_color", GTA_BLUE)
		row.add_child(k)

		var v := Label.new()
		v.text = it[1]
		v.add_theme_font_size_override("font_size", 13)
		v.add_theme_color_override("font_color", WHITE_TEXT)
		row.add_child(v)
		inner.add_child(row)

	var back_btn := Button.new()
	back_btn.text = "  ← НАЗАД"
	back_btn.custom_minimum_size = Vector2(200, 46)
	back_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	back_btn.focus_mode = Control.FOCUS_NONE
	back_btn.add_theme_stylebox_override("normal", _make_style(DARK_ROW, 0, 4, GTA_BLUE))
	back_btn.add_theme_stylebox_override("hover", _make_style(WHITE_ACTIVE, 0, 4, GTA_BLUE))
	back_btn.add_theme_stylebox_override("pressed", _make_style(WHITE_ACTIVE, 0, 4, GTA_BLUE))
	back_btn.add_theme_color_override("font_color", WHITE_TEXT)
	back_btn.add_theme_color_override("font_hover_color", BLACK_TEXT)
	back_btn.add_theme_color_override("font_pressed_color", BLACK_TEXT)
	back_btn.pressed.connect(func():
		if sfx_back: sfx_back.play()
		_set_tab(0, false)
	)
	vb.add_child(back_btn)
	return vb

func _build_settings_page() -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_TOP_WIDE)
	vb.add_theme_constant_override("separation", 8)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(390, 290)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _make_style(DARK_PANEL, 3, 0, GTA_BLUE))
	scroll.add_child(panel)

	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 10)
	panel.add_child(inner)

	var make_hdr := func(txt: String) -> void:
		var hl := Label.new()
		hl.text = txt
		hl.add_theme_font_size_override("font_size", 11)
		hl.add_theme_color_override("font_color", GTA_BLUE)
		inner.add_child(hl)

	var make_slider := func(title: String, min_v: float, max_v: float, step_v: float, init_v: float, fmt_fn: Callable, on_chg: Callable) -> void:
		var lbl := Label.new()
		lbl.text = fmt_fn.call(title, init_v)
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", WHITE_TEXT)
		inner.add_child(lbl)
		var sl := HSlider.new()
		sl.min_value = min_v
		sl.max_value = max_v
		sl.step = step_v
		sl.value = init_v
		sl.value_changed.connect(func(v: float):
			on_chg.call(v)
			lbl.text = fmt_fn.call(title, v)
		)
		inner.add_child(sl)

	var fmt_pct: Callable = func(t: String, v: float) -> String: return "%s: %d%%" % [t, int(roundf(v * 100.0))]
	var fmt_mul: Callable = func(t: String, v: float) -> String: return "%s: %.1fx" % [t, v]

	# --- АУДИО ---
	make_hdr.call("АУДИО")
	make_slider.call("ОБЩАЯ ГРОМКОСТЬ", 0.0, 1.0, 0.05, GameSettings.master_volume, fmt_pct, func(v: float):
		GameSettings.master_volume = v
		GameSettings.apply_volume()
		GameSettings.save_settings()
	)
	make_slider.call("ГРОМКОСТЬ ЭФФЕКТОВ", 0.0, 1.0, 0.05, GameSettings.sfx_volume, fmt_pct, func(v: float):
		GameSettings.sfx_volume = v
		GameSettings.save_settings()
	)
	make_slider.call("ГРОМКОСТЬ ДВИГАТЕЛЯ", 0.0, 1.0, 0.05, GameSettings.engine_volume, fmt_pct, func(v: float):
		GameSettings.engine_volume = v
		GameSettings.save_settings()
	)

	# --- ГРАФИКА И FPS ---
	make_hdr.call("ГРАФИКА И FPS")
	var q_names: Array[String] = ["НИЗКОЕ", "СРЕДНЕЕ", "ВЫСОКОЕ"]
	var q_btn := Button.new()
	q_btn.text = "КАЧЕСТВО ГРАФИКИ: " + q_names[clampi(GameSettings.graphics_quality, 0, 2)]
	q_btn.custom_minimum_size = Vector2(0, 36)
	q_btn.focus_mode = Control.FOCUS_NONE
	q_btn.add_theme_stylebox_override("normal", _make_style(DARK_ROW, 0, 3, GTA_BLUE))
	q_btn.add_theme_color_override("font_color", WHITE_TEXT)
	q_btn.pressed.connect(func():
		GameSettings.graphics_quality = (GameSettings.graphics_quality + 1) % 3
		GameSettings.apply_graphics()
		GameSettings.save_settings()
		q_btn.text = "КАЧЕСТВО ГРАФИКИ: " + q_names[GameSettings.graphics_quality]
		if sfx_select: sfx_select.play()
	)
	inner.add_child(q_btn)

	var fps_btn := Button.new()
	fps_btn.text = "ЛИМИТ FPS: %d" % GameSettings.target_fps
	fps_btn.custom_minimum_size = Vector2(0, 36)
	fps_btn.focus_mode = Control.FOCUS_NONE
	fps_btn.add_theme_stylebox_override("normal", _make_style(DARK_ROW, 0, 3, GTA_BLUE))
	fps_btn.add_theme_color_override("font_color", WHITE_TEXT)
	fps_btn.pressed.connect(func():
		GameSettings.target_fps = 30 if GameSettings.target_fps == 60 else 60
		GameSettings.apply_graphics()
		GameSettings.save_settings()
		fps_btn.text = "ЛИМИТ FPS: %d" % GameSettings.target_fps
		if sfx_select: sfx_select.play()
	)
	inner.add_child(fps_btn)

	var sh_btn := Button.new()
	sh_btn.text = "ТЕНИ: " + ("ВКЛ" if GameSettings.shadows_enabled else "ВЫКЛ")
	sh_btn.custom_minimum_size = Vector2(0, 36)
	sh_btn.focus_mode = Control.FOCUS_NONE
	sh_btn.add_theme_stylebox_override("normal", _make_style(DARK_ROW, 0, 3, GTA_BLUE))
	sh_btn.add_theme_color_override("font_color", WHITE_TEXT)
	sh_btn.pressed.connect(func():
		GameSettings.shadows_enabled = not GameSettings.shadows_enabled
		GameSettings.save_settings()
		sh_btn.text = "ТЕНИ: " + ("ВКЛ" if GameSettings.shadows_enabled else "ВЫКЛ")
		if sfx_select: sfx_select.play()
	)
	inner.add_child(sh_btn)

	# --- УПРАВЛЕНИЕ И ЧУВСТВИТЕЛЬНОСТЬ ---
	make_hdr.call("УПРАВЛЕНИЕ И ЧУВСТВИТЕЛЬНОСТЬ")
	make_slider.call("ЧУВСТВИТЕЛЬНОСТЬ КАМЕРЫ", 0.4, 2.0, 0.1, GameSettings.cam_sensitivity, fmt_mul, func(v: float):
		GameSettings.cam_sensitivity = v
		GameSettings.save_settings()
	)
	make_slider.call("ЧУВСТВИТЕЛЬНОСТЬ РУЛЯ", 0.5, 1.6, 0.1, GameSettings.steer_sensitivity, fmt_mul, func(v: float):
		GameSettings.steer_sensitivity = v
		GameSettings.save_settings()
	)

	var inv_btn := Button.new()
	inv_btn.text = "ИНВЕРСИЯ КАМЕРЫ Y: " + ("ВКЛ" if GameSettings.invert_y else "ВЫКЛ")
	inv_btn.custom_minimum_size = Vector2(0, 36)
	inv_btn.focus_mode = Control.FOCUS_NONE
	inv_btn.add_theme_stylebox_override("normal", _make_style(DARK_ROW, 0, 3, GTA_BLUE))
	inv_btn.add_theme_color_override("font_color", WHITE_TEXT)
	inv_btn.pressed.connect(func():
		GameSettings.invert_y = not GameSettings.invert_y
		GameSettings.save_settings()
		inv_btn.text = "ИНВЕРСИЯ КАМЕРЫ Y: " + ("ВКЛ" if GameSettings.invert_y else "ВЫКЛ")
		if sfx_select: sfx_select.play()
	)
	inner.add_child(inv_btn)

	var rst_btn := Button.new()
	rst_btn.text = "СБРОСИТЬ ПОЗИЦИИ КНОПОК"
	rst_btn.custom_minimum_size = Vector2(0, 36)
	rst_btn.focus_mode = Control.FOCUS_NONE
	rst_btn.add_theme_stylebox_override("normal", _make_style(Color(0.32, 0.14, 0.14, 0.92), 0, 3, Color(0.95, 0.35, 0.35)))
	rst_btn.add_theme_color_override("font_color", WHITE_TEXT)
	rst_btn.pressed.connect(func():
		GameSettings.reset_button_positions()
		rst_btn.text = "КНОПКИ СБРОШЕНЫ!"
		if sfx_select: sfx_select.play()
	)
	inner.add_child(rst_btn)

	var back_btn := Button.new()
	back_btn.text = "  ← НАЗАД"
	back_btn.custom_minimum_size = Vector2(200, 42)
	back_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	back_btn.focus_mode = Control.FOCUS_NONE
	back_btn.add_theme_stylebox_override("normal", _make_style(DARK_ROW, 0, 4, GTA_BLUE))
	back_btn.add_theme_stylebox_override("hover", _make_style(WHITE_ACTIVE, 0, 4, GTA_BLUE))
	back_btn.add_theme_stylebox_override("pressed", _make_style(WHITE_ACTIVE, 0, 4, GTA_BLUE))
	back_btn.add_theme_color_override("font_color", WHITE_TEXT)
	back_btn.add_theme_color_override("font_hover_color", BLACK_TEXT)
	back_btn.add_theme_color_override("font_pressed_color", BLACK_TEXT)
	back_btn.pressed.connect(func():
		if sfx_back: sfx_back.play()
		_set_tab(0, false)
	)
	vb.add_child(back_btn)
	return vb

func _on_tab_pressed(idx: int) -> void:
	if _launching or idx == _active_tab:
		return
	if sfx_hover:
		sfx_hover.play()
	_set_tab(idx, true)

func _set_tab(idx: int, animate: bool) -> void:
	_active_tab = idx
	for i in range(tab_buttons.size()):
		var tb := tab_buttons[i]
		var active := (i == idx)
		var st := _make_style(WHITE_ACTIVE if active else DARK_PANEL, 3 if active else 0, 0, GTA_BLUE)
		tb.add_theme_stylebox_override("normal", st)
		tb.add_theme_stylebox_override("hover", st)
		tb.add_theme_stylebox_override("pressed", st)
		tb.add_theme_color_override("font_color", BLACK_TEXT if active else WHITE_TEXT)
		tb.add_theme_color_override("font_hover_color", BLACK_TEXT if active else WHITE_TEXT)
		tb.add_theme_color_override("font_pressed_color", BLACK_TEXT if active else WHITE_TEXT)

	page_home.visible = (idx == 0)
	page_controls.visible = (idx == 1)
	page_settings.visible = (idx == 2)

	if animate:
		var target := page_home if idx == 0 else (page_controls if idx == 1 else page_settings)
		target.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_property(target, "modulate:a", 1.0, 0.18)

func _highlight_row(idx: int, play_sound: bool) -> void:
	_selected_row = idx
	if play_sound and sfx_hover:
		sfx_hover.play()
	for i in range(menu_buttons.size()):
		var b := menu_buttons[i]
		var active := (i == idx)
		var st := _make_style(WHITE_ACTIVE if active else DARK_ROW, 0, 5 if active else 0, GTA_BLUE)
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_stylebox_override("hover", _make_style(WHITE_ACTIVE, 0, 5, GTA_BLUE))
		b.add_theme_stylebox_override("pressed", _make_style(WHITE_ACTIVE, 0, 5, GTA_BLUE))
		b.add_theme_color_override("font_color", BLACK_TEXT if active else WHITE_TEXT)
		b.add_theme_color_override("font_hover_color", BLACK_TEXT)
		b.add_theme_color_override("font_pressed_color", BLACK_TEXT)
		var badge: Label = b.get_node_or_null("Badge")
		if badge:
			badge.add_theme_color_override("font_color", Color(0.25, 0.28, 0.34, 1.0) if active else MUTED_TEXT)
		if active:
			b.pivot_offset = b.size * 0.5
			var tw := create_tween()
			tw.tween_property(b, "scale", Vector2(1.025, 1.025), 0.08)
			tw.tween_property(b, "scale", Vector2(1.0, 1.0), 0.09)

func _on_menu_row_pressed(idx: int) -> void:
	if _launching:
		return
	_highlight_row(idx, false)
	if idx == 0:
		_launch_game("res://scenes/LivingRoom.tscn")
	elif idx == 1:
		_launch_game("res://scenes/TestPolygon.tscn")
	elif idx == 2:
		_launch_game("res://scenes/NpcPolygon.tscn")
	elif idx == 3:
		if sfx_select: sfx_select.play()
		_set_tab(1, true)
	elif idx == 4:
		if sfx_select: sfx_select.play()
		_set_tab(2, true)
	elif idx == 5:
		if sfx_select: sfx_select.play()
		info_card.pivot_offset = info_card.size * 0.5
		var tw := create_tween()
		tw.tween_property(info_card, "scale", Vector2(1.04, 1.04), 0.1)
		tw.tween_property(info_card, "scale", Vector2(1.0, 1.0), 0.12)

func _launch_game(target_scene: String = "res://scenes/LivingRoom.tscn") -> void:
	GameSettings.next_scene_path = target_scene
	_launching = true
	if sfx_play:
		sfx_play.play()
	if ambient_player:
		var tw_a := create_tween()
		tw_a.tween_property(ambient_player, "volume_db", -45.0, 0.65)

	var tw := create_tween().set_parallel(true)
	tw.tween_property(ui_root, "modulate:a", 0.0, 0.35)
	if bg_art:
		bg_art.pivot_offset = bg_art.size * 0.5
		tw.tween_property(bg_art, "scale", Vector2(1.18, 1.18), 0.72).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(fade_overlay, "color:a", 1.0, 0.65).set_delay(0.15)
	tw.chain().tween_callback(func():
		get_tree().change_scene_to_file("res://scenes/LoadingScreen.tscn")
	)

func _show_crash_modal(report_txt: String) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.0, 0.0, 0.0, 0.78)
	layer.add_child(bg)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -340
	panel.offset_right = 340
	panel.offset_top = -175
	panel.offset_bottom = 175
	panel.add_theme_stylebox_override("panel", _make_style(Color(0.06, 0.07, 0.10, 0.96), 4, 0, Color(0.95, 0.25, 0.25, 1.0)))
	layer.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)

	var title := Label.new()
	title.text = "ОБНАРУЖЕН СБОЙ / ОШИБКА В ПРОШЛОМ ЗАПУСКЕ"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35, 1.0))
	vb.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	var body := Label.new()
	body.text = report_txt
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_font_size_override("font_size", 12)
	body.add_theme_color_override("font_color", WHITE_TEXT)
	scroll.add_child(body)

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_END
	hb.add_theme_constant_override("separation", 10)
	vb.add_child(hb)

	var btn_copy := Button.new()
	btn_copy.text = "КОПИРОВАТЬ"
	btn_copy.custom_minimum_size = Vector2(140, 38)
	btn_copy.pressed.connect(func():
		DisplayServer.clipboard_set(report_txt)
		btn_copy.text = "СКОПИРОВАНО!"
	)
	hb.add_child(btn_copy)

	var btn_close := Button.new()
	btn_close.text = "ЗАКРЫТЬ"
	btn_close.custom_minimum_size = Vector2(120, 38)
	btn_close.pressed.connect(func():
		GameSettings.clear_crash_report()
		layer.queue_free()
	)
	hb.add_child(btn_close)
