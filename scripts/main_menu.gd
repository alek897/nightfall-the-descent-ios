extends Control

# Faithful layout port of Main.unity (Standoff 2 0.11.0 MainController)
# Reference resolution: 1920x1080 (from CanvasScaler in Main.unity)
# Offline-first refactor: Photon/Bolt/SignIn replaced with local bot match UI

const ATLAS_DIR := "res://assets/ui/main_atlas/"

const COLOR_SIDEBAR_BG := Color(0.11, 0.13, 0.17, 0.88)
const COLOR_ACTIVE_BTN := Color(1.0, 1.0, 1.0, 0.16)
const COLOR_NORMAL_BTN := Color(1.0, 1.0, 1.0, 0.0)
const COLOR_LINE := Color(1.0, 1.0, 1.0, 0.234)
const COLOR_ICON := Color(1.0, 1.0, 1.0, 0.784)
const COLOR_ICON_ACTIVE := Color(1.0, 1.0, 1.0, 1.0)
const COLOR_NOTIF := Color(1.0, 0.761, 0.416, 0.9) # Exact from Main.unity NotificationText
const COLOR_MESSAGES_BG := Color(0.118, 0.216, 0.416, 0.85) # Exact from Main.unity MessagesButton
const COLOR_ORANGE := Color(0.95, 0.56, 0.15, 1.0)
const COLOR_CARD := Color(0.12, 0.15, 0.20, 0.82)
const COLOR_DIALOG_BG := Color(0.08, 0.10, 0.14, 0.96)

const MAPS := ["Sandstone", "Rust", "Province", "Zone 9"]
const MODES := ["TDM", "Defuse", "Arms Race"]
const DIFFICULTIES := ["Easy", "Medium", "Hard"]

var _active_tab: String = "play"
var _sidebar_buttons: Dictionary = {}
var _tab_panels: Dictionary = {}
var _confirm_dialog: Control
var _confirm_timer_label: Label
var _fail_dialog: Control
var _fail_text_label: Label
var _countdown_timer: float = 0.0
var _countdown_active: bool = false

var _selected_map_label: Label
var _selected_mode_label: Label
var _selected_bots_label: Label


func _ready() -> void:
	_apply_safe_area_background()
	_build_ui()
	_switch_tab("play")


func _process(delta: float) -> void:
	if _countdown_active:
		_countdown_timer -= delta
		if _confirm_timer_label:
			_confirm_timer_label.text = "%d" % max(0, int(ceil(_countdown_timer)))
		if _countdown_timer <= 0.0:
			_countdown_active = false
			_confirm_dialog.visible = false
			_show_fail_dialog("Сцена карты '%s' ещё не добавлена в проект.\nЗакинь .glb карту на следующем этапе." % GameSettings.selected_map)


func _load_sprite(filename: String) -> Texture2D:
	var path := ATLAS_DIR + filename
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func _apply_safe_area_background() -> void:
	var bg := ColorRect.new()
	bg.name = "Background"
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.06, 0.075, 0.10, 1.0)
	add_child(bg)

	var bg_path := "res://assets/ui/background.png"
	if ResourceLoader.exists(bg_path):
		var tex := TextureRect.new()
		tex.name = "BackgroundTexture"
		tex.texture = load(bg_path)
		tex.set_anchors_preset(Control.PRESET_FULL_RECT)
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		add_child(tex)
	else:
		var accent := ColorRect.new()
		accent.set_anchors_preset(Control.PRESET_FULL_RECT)
		accent.color = Color(0.11, 0.16, 0.24, 0.35)
		add_child(accent)

		var stripe := ColorRect.new()
		stripe.anchor_left = 0.0
		stripe.anchor_right = 1.0
		stripe.anchor_top = 0.0
		stripe.anchor_bottom = 0.0
		stripe.offset_bottom = 6.0
		stripe.color = COLOR_ORANGE
		add_child(stripe)


func _build_ui() -> void:
	var main_ctrl := Control.new()
	main_ctrl.name = "MainController"
	main_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(main_ctrl)

	var sidebar := Panel.new()
	sidebar.name = "Sidebar"
	sidebar.anchor_left = 0.0
	sidebar.anchor_right = 0.0
	sidebar.anchor_top = 0.0
	sidebar.anchor_bottom = 1.0
	sidebar.offset_left = 0.0
	sidebar.offset_right = 130.0
	sidebar.offset_top = 0.0
	sidebar.offset_bottom = 0.0
	sidebar.add_theme_stylebox_override("panel", _make_box(COLOR_SIDEBAR_BG))
	main_ctrl.add_child(sidebar)

	var right_border := ColorRect.new()
	right_border.anchor_left = 1.0
	right_border.anchor_right = 1.0
	right_border.anchor_top = 0.0
	right_border.anchor_bottom = 1.0
	right_border.offset_left = -2.0
	right_border.offset_right = 0.0
	right_border.color = Color(1, 1, 1, 0.14)
	sidebar.add_child(right_border)

	# Icons mapped directly from sliced SpriteAtlasTexture-Main (Group 0)
	_add_sidebar_btn(sidebar, "play", "PLAY", "sidebar_play.png", "sidebar_play_selected.png", "▶", 0.00, 0.15, "")
	_add_sidebar_btn(sidebar, "inventory", "INV", "sidebar_inventory.png", "sidebar_inventory_selected.png", "▣", 0.15, 0.30, "34")
	_add_sidebar_btn(sidebar, "clan", "CLAN", "sidebar_clan.png", "sidebar_clan_selected.png", "◈", 0.30, 0.45, "")
	_add_sidebar_btn(sidebar, "friends", "BOTS", "sidebar_friends.png", "sidebar_friends_selected.png", "☻", 0.45, 0.60, "34")
	_add_sidebar_btn(sidebar, "settings", "OPT", "sidebar_settings.png", "sidebar_settings.png", "⚙", 0.60, 0.76, "")
	_add_messages_btn(sidebar, "sidebar_messages_selected.png", 0.76, 1.00, "OFF")

	var content := Control.new()
	content.name = "Content"
	content.anchor_left = 0.0
	content.anchor_right = 1.0
	content.anchor_top = 0.0
	content.anchor_bottom = 1.0
	content.offset_left = 132.0
	content.offset_right = -24.0
	content.offset_top = 24.0
	content.offset_bottom = -24.0
	main_ctrl.add_child(content)

	_tab_panels["play"] = _build_play_panel(content)
	_tab_panels["inventory"] = _build_placeholder_panel(content, "ИНВЕНТАРЬ", "Оружие и скины подключаются после импорта моделей из Unity (.glb).\nДля оффлайна все пушки будут доступны сразу.")
	_tab_panels["clan"] = _build_placeholder_panel(content, "КЛАН", "В оффлайн-версии сетевые кланы отключены.")
	_tab_panels["friends"] = _build_bots_panel(content)
	_tab_panels["settings"] = _build_settings_panel(content)
	_tab_panels["messages"] = _build_placeholder_panel(content, "СООБЩЕНИЯ / ЛОГ", "Оффлайн режим активен.\nСборка: Kristaliya 0.11.0 (Godot 4.3, iOS Mobile)")

	_build_confirm_dialog(main_ctrl)
	_build_fail_dialog(main_ctrl)


func _add_sidebar_btn(parent: Control, id: String, short_lbl: String, icon_file: String, icon_sel_file: String, fallback_glyph: String, top_anchor: float, bottom_anchor: float, badge: String) -> void:
	var btn := Button.new()
	btn.name = id.capitalize() + "Button"
	btn.anchor_left = 0.0
	btn.anchor_right = 1.0
	btn.anchor_top = top_anchor
	btn.anchor_bottom = bottom_anchor
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(func(): _switch_tab(id))

	var bg := ColorRect.new()
	bg.name = "ActiveBg"
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = COLOR_NORMAL_BTN
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(bg)

	var left_bar := ColorRect.new()
	left_bar.name = "ActiveBar"
	left_bar.anchor_left = 0.0
	left_bar.anchor_right = 0.0
	left_bar.anchor_top = 0.1
	left_bar.anchor_bottom = 0.9
	left_bar.offset_right = 6.0
	left_bar.color = COLOR_ORANGE
	left_bar.visible = false
	left_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(left_bar)

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 6)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(vb)

	var tex_normal := _load_sprite(icon_file)
	var tex_sel := _load_sprite(icon_sel_file)
	var icon_node: CanvasItem

	if tex_normal != null:
		var tr := TextureRect.new()
		tr.texture = tex_normal
		tr.custom_minimum_size = Vector2(56, 56)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.modulate = COLOR_ICON
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(tr)
		icon_node = tr
	else:
		var icon_lbl := Label.new()
		icon_lbl.text = fallback_glyph
		icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon_lbl.add_theme_font_size_override("font_size", 42)
		icon_lbl.add_theme_color_override("font_color", COLOR_ICON)
		icon_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(icon_lbl)
		icon_node = icon_lbl

	var text_lbl := Label.new()
	text_lbl.text = short_lbl
	text_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text_lbl.add_theme_font_size_override("font_size", 18)
	text_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	text_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(text_lbl)

	var line := ColorRect.new()
	line.anchor_left = 0.12
	line.anchor_right = 0.88
	line.anchor_top = 1.0
	line.anchor_bottom = 1.0
	line.offset_top = -3.0
	line.color = COLOR_LINE
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(line)

	if badge != "":
		var notif := Label.new()
		notif.name = "NotificationText"
		notif.text = badge
		notif.anchor_left = 0.55
		notif.anchor_right = 0.95
		notif.anchor_top = 0.1
		notif.anchor_bottom = 0.35
		notif.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		notif.add_theme_font_size_override("font_size", 24)
		notif.add_theme_color_override("font_color", COLOR_NOTIF)
		notif.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(notif)

	parent.add_child(btn)
	_sidebar_buttons[id] = {
		"btn": btn,
		"bg": bg,
		"bar": left_bar,
		"icon": icon_node,
		"tex_normal": tex_normal,
		"tex_sel": tex_sel,
	}


func _add_messages_btn(parent: Control, icon_file: String, top_anchor: float, bottom_anchor: float, badge: String) -> void:
	var btn := Button.new()
	btn.name = "MessagesButton"
	btn.anchor_left = 0.0
	btn.anchor_right = 1.0
	btn.anchor_top = top_anchor
	btn.anchor_bottom = bottom_anchor
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(func(): _switch_tab("messages"))

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = COLOR_MESSAGES_BG
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(bg)

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 6)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(vb)

	var tex := _load_sprite(icon_file)
	var icon_node: CanvasItem
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.custom_minimum_size = Vector2(44, 34)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.modulate = COLOR_ICON_ACTIVE
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(tr)
		icon_node = tr
	else:
		var icon_lbl := Label.new()
		icon_lbl.text = "✉"
		icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon_lbl.add_theme_font_size_override("font_size", 36)
		icon_lbl.add_theme_color_override("font_color", COLOR_ICON_ACTIVE)
		icon_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(icon_lbl)
		icon_node = icon_lbl

	var notif := Label.new()
	notif.text = badge
	notif.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notif.add_theme_font_size_override("font_size", 20)
	notif.add_theme_color_override("font_color", Color.WHITE)
	notif.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(notif)

	parent.add_child(btn)
	_sidebar_buttons["messages"] = {
		"btn": btn,
		"bg": bg,
		"bar": null,
		"icon": icon_node,
		"tex_normal": tex,
		"tex_sel": tex,
	}


func _build_play_panel(parent: Control) -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(root)

	var header := HBoxContainer.new()
	header.anchor_left = 0.0
	header.anchor_right = 1.0
	header.offset_left = 36.0
	header.offset_top = 24.0
	header.offset_bottom = 110.0
	root.add_child(header)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_box)

	var game_title := Label.new()
	game_title.text = "KRISTALIYA"
	game_title.add_theme_font_size_override("font_size", 58)
	game_title.add_theme_color_override("font_color", Color.WHITE)
	title_box.add_child(game_title)

	var subtitle := Label.new()
	subtitle.text = "OFFLINE EDITION  •  v0.11.0"
	subtitle.add_theme_font_size_override("font_size", 22)
	subtitle.add_theme_color_override("font_color", COLOR_ORANGE)
	title_box.add_child(subtitle)

	var card := PanelContainer.new()
	card.anchor_left = 0.0
	card.anchor_right = 0.62
	card.anchor_top = 0.20
	card.anchor_bottom = 0.78
	card.offset_left = 36.0
	card.add_theme_stylebox_override("panel", _make_box(COLOR_CARD, 10))
	root.add_child(card)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 36)
	pad.add_theme_constant_override("margin_right", 36)
	pad.add_theme_constant_override("margin_top", 28)
	pad.add_theme_constant_override("margin_bottom", 28)
	card.add_child(pad)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 22)
	pad.add_child(vb)

	var section_lbl := Label.new()
	section_lbl.text = "ОФФЛАЙН МАТЧ С БОТАМИ"
	section_lbl.add_theme_font_size_override("font_size", 30)
	section_lbl.add_theme_color_override("font_color", Color.WHITE)
	vb.add_child(section_lbl)

	var map_row := HBoxContainer.new()
	map_row.add_theme_constant_override("separation", 14)
	vb.add_child(map_row)
	for m in MAPS:
		map_row.add_child(_make_option_button(m, func():
			GameSettings.selected_map = m
			GameSettings.save_settings()
			_refresh_play_labels()
		))

	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 14)
	vb.add_child(mode_row)
	for md in MODES:
		mode_row.add_child(_make_option_button(md, func():
			GameSettings.selected_mode = md
			GameSettings.save_settings()
			_refresh_play_labels()
		))

	var info_grid := VBoxContainer.new()
	info_grid.add_theme_constant_override("separation", 10)
	vb.add_child(info_grid)

	_selected_map_label = Label.new()
	_selected_map_label.add_theme_font_size_override("font_size", 24)
	_selected_map_label.add_theme_color_override("font_color", Color(0.85, 0.9, 0.96, 1))
	info_grid.add_child(_selected_map_label)

	_selected_mode_label = Label.new()
	_selected_mode_label.add_theme_font_size_override("font_size", 24)
	_selected_mode_label.add_theme_color_override("font_color", Color(0.85, 0.9, 0.96, 1))
	info_grid.add_child(_selected_mode_label)

	_selected_bots_label = Label.new()
	_selected_bots_label.add_theme_font_size_override("font_size", 24)
	_selected_bots_label.add_theme_color_override("font_color", COLOR_NOTIF)
	info_grid.add_child(_selected_bots_label)

	var play_btn := Button.new()
	play_btn.name = "StartMatchButton"
	play_btn.text = "ИГРАТЬ"
	play_btn.anchor_left = 0.66
	play_btn.anchor_right = 0.97
	play_btn.anchor_top = 0.74
	play_btn.anchor_bottom = 0.92
	play_btn.add_theme_font_size_override("font_size", 46)
	play_btn.add_theme_color_override("font_color", Color.WHITE)
	play_btn.add_theme_stylebox_override("normal", _make_box(COLOR_ORANGE, 8))
	play_btn.add_theme_stylebox_override("hover", _make_box(COLOR_ORANGE.lightened(0.12), 8))
	play_btn.add_theme_stylebox_override("pressed", _make_box(COLOR_ORANGE.darkened(0.15), 8))
	play_btn.pressed.connect(_on_play_pressed)
	root.add_child(play_btn)

	_refresh_play_labels()
	return root


func _build_bots_panel(parent: Control) -> Control:
	var panel := PanelContainer.new()
	panel.anchor_left = 0.04
	panel.anchor_right = 0.75
	panel.anchor_top = 0.12
	panel.anchor_bottom = 0.85
	panel.add_theme_stylebox_override("panel", _make_box(COLOR_CARD, 10))
	parent.add_child(panel)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 40)
	pad.add_theme_constant_override("margin_right", 40)
	pad.add_theme_constant_override("margin_top", 36)
	pad.add_theme_constant_override("margin_bottom", 36)
	panel.add_child(pad)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 26)
	pad.add_child(vb)

	var title := Label.new()
	title.text = "НАСТРОЙКА БОТОВ"
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", Color.WHITE)
	vb.add_child(title)

	var count_lbl := Label.new()
	count_lbl.text = "Количество ботов в команде: %d" % GameSettings.bot_count
	count_lbl.add_theme_font_size_override("font_size", 26)
	vb.add_child(count_lbl)

	var slider := HSlider.new()
	slider.min_value = 1
	slider.max_value = 9
	slider.step = 1
	slider.value = GameSettings.bot_count
	slider.custom_minimum_size = Vector2(0, 48)
	slider.value_changed.connect(func(v: float):
		GameSettings.bot_count = int(v)
		count_lbl.text = "Количество ботов в команде: %d" % GameSettings.bot_count
		GameSettings.save_settings()
		_refresh_play_labels()
	)
	vb.add_child(slider)

	var diff_lbl := Label.new()
	diff_lbl.text = "Сложность: %s" % DIFFICULTIES[clampi(GameSettings.bot_difficulty, 0, 2)]
	diff_lbl.add_theme_font_size_override("font_size", 26)
	vb.add_child(diff_lbl)

	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 16)
	vb.add_child(diff_row)
	for i in range(DIFFICULTIES.size()):
		var d_idx := i
		diff_row.add_child(_make_option_button(DIFFICULTIES[i], func():
			GameSettings.bot_difficulty = d_idx
			diff_lbl.text = "Сложность: %s" % DIFFICULTIES[d_idx]
			GameSettings.save_settings()
			_refresh_play_labels()
		))

	return panel


func _build_settings_panel(parent: Control) -> Control:
	var panel := PanelContainer.new()
	panel.anchor_left = 0.04
	panel.anchor_right = 0.78
	panel.anchor_top = 0.10
	panel.anchor_bottom = 0.88
	panel.add_theme_stylebox_override("panel", _make_box(COLOR_CARD, 10))
	parent.add_child(panel)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 40)
	pad.add_theme_constant_override("margin_right", 40)
	pad.add_theme_constant_override("margin_top", 36)
	pad.add_theme_constant_override("margin_bottom", 36)
	panel.add_child(pad)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 24)
	pad.add_child(vb)

	var title := Label.new()
	title.text = "НАСТРОЙКИ (iPhone 11)"
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", Color.WHITE)
	vb.add_child(title)

	var sens_lbl := Label.new()
	sens_lbl.text = "Чувствительность: %.2f" % GameSettings.sensitivity
	sens_lbl.add_theme_font_size_override("font_size", 24)
	vb.add_child(sens_lbl)
	var sens_slider := HSlider.new()
	sens_slider.min_value = 0.05
	sens_slider.max_value = 1.0
	sens_slider.step = 0.01
	sens_slider.value = GameSettings.sensitivity
	sens_slider.value_changed.connect(func(v: float):
		GameSettings.sensitivity = v
		sens_lbl.text = "Чувствительность: %.2f" % v
		GameSettings.save_settings()
	)
	vb.add_child(sens_slider)

	var fov_lbl := Label.new()
	fov_lbl.text = "FOV: %d" % int(GameSettings.fov)
	fov_lbl.add_theme_font_size_override("font_size", 24)
	vb.add_child(fov_lbl)
	var fov_slider := HSlider.new()
	fov_slider.min_value = 60
	fov_slider.max_value = 100
	fov_slider.step = 1
	fov_slider.value = GameSettings.fov
	fov_slider.value_changed.connect(func(v: float):
		GameSettings.fov = v
		fov_lbl.text = "FOV: %d" % int(v)
		GameSettings.save_settings()
	)
	vb.add_child(fov_slider)

	var vol_lbl := Label.new()
	vol_lbl.text = "Громкость: %d%%" % int(GameSettings.master_volume * 100.0)
	vol_lbl.add_theme_font_size_override("font_size", 24)
	vb.add_child(vol_lbl)
	var vol_slider := HSlider.new()
	vol_slider.min_value = 0.0
	vol_slider.max_value = 1.0
	vol_slider.step = 0.05
	vol_slider.value = GameSettings.master_volume
	vol_slider.value_changed.connect(func(v: float):
		GameSettings.master_volume = v
		vol_lbl.text = "Громкость: %d%%" % int(v * 100.0)
		GameSettings.apply_settings()
		GameSettings.save_settings()
	)
	vb.add_child(vol_slider)

	return panel


func _build_placeholder_panel(parent: Control, heading: String, body: String) -> Control:
	var panel := PanelContainer.new()
	panel.anchor_left = 0.04
	panel.anchor_right = 0.72
	panel.anchor_top = 0.16
	panel.anchor_bottom = 0.65
	panel.add_theme_stylebox_override("panel", _make_box(COLOR_CARD, 10))
	parent.add_child(panel)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 40)
	pad.add_theme_constant_override("margin_right", 40)
	pad.add_theme_constant_override("margin_top", 36)
	pad.add_theme_constant_override("margin_bottom", 36)
	panel.add_child(pad)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 20)
	pad.add_child(vb)

	var title := Label.new()
	title.text = heading
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", Color.WHITE)
	vb.add_child(title)

	var txt := Label.new()
	txt.text = body
	txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	txt.add_theme_font_size_override("font_size", 24)
	txt.add_theme_color_override("font_color", Color(0.85, 0.9, 0.95, 1))
	vb.add_child(txt)

	return panel


func _build_confirm_dialog(parent: Control) -> void:
	_confirm_dialog = ColorRect.new()
	_confirm_dialog.name = "MatchmakingConfirmationDialog"
	_confirm_dialog.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm_dialog.color = Color(0, 0, 0, 0.62)
	_confirm_dialog.visible = false
	parent.add_child(_confirm_dialog)

	var box := Panel.new()
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.anchor_top = 0.5
	box.anchor_bottom = 0.5
	box.offset_left = -615.0
	box.offset_right = 615.0
	box.offset_top = -225.0
	box.offset_bottom = 225.0
	box.add_theme_stylebox_override("panel", _make_box(COLOR_DIALOG_BG, 8))
	_confirm_dialog.add_child(box)

	var title := Label.new()
	title.text = "Подтверждение :"
	title.position = Vector2(46, 36)
	title.add_theme_font_size_override("font_size", 38)
	box.add_child(title)

	_confirm_timer_label = Label.new()
	_confirm_timer_label.text = "10"
	_confirm_timer_label.position = Vector2(390, 36)
	_confirm_timer_label.add_theme_font_size_override("font_size", 38)
	_confirm_timer_label.add_theme_color_override("font_color", COLOR_ORANGE)
	box.add_child(_confirm_timer_label)

	var msg := Label.new()
	msg.text = "Запуск оффлайн-матча с ботами..."
	msg.position = Vector2(46, 150)
	msg.add_theme_font_size_override("font_size", 28)
	msg.add_theme_color_override("font_color", Color(0.85, 0.88, 0.94, 1))
	box.add_child(msg)

	var confirm_btn := Button.new()
	confirm_btn.text = "CONFIRM"
	confirm_btn.position = Vector2(454, 312)
	confirm_btn.size = Vector2(323, 88)
	confirm_btn.add_theme_font_size_override("font_size", 32)
	confirm_btn.add_theme_stylebox_override("normal", _make_box(COLOR_ORANGE, 6))
	confirm_btn.pressed.connect(func():
		_countdown_active = false
		_confirm_dialog.visible = false
		_show_fail_dialog("Сцена карты '%s' ещё не добавлена в проект.\nЗакинь .glb карту на следующем этапе." % GameSettings.selected_map)
	)
	box.add_child(confirm_btn)

	var exit_btn := Button.new()
	exit_btn.text = "✕"
	exit_btn.position = Vector2(1134, 24)
	exit_btn.size = Vector2(72, 68)
	exit_btn.add_theme_font_size_override("font_size", 32)
	exit_btn.pressed.connect(func():
		_countdown_active = false
		_confirm_dialog.visible = false
	)
	box.add_child(exit_btn)


func _build_fail_dialog(parent: Control) -> void:
	_fail_dialog = ColorRect.new()
	_fail_dialog.name = "MatchmakingFailDialog"
	_fail_dialog.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fail_dialog.color = Color(0, 0, 0, 0.62)
	_fail_dialog.visible = false
	parent.add_child(_fail_dialog)

	var box := Panel.new()
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.anchor_top = 0.5
	box.anchor_bottom = 0.5
	box.offset_left = -520.0
	box.offset_right = 520.0
	box.offset_top = -220.0
	box.offset_bottom = 220.0
	box.add_theme_stylebox_override("panel", _make_box(COLOR_DIALOG_BG, 8))
	_fail_dialog.add_child(box)

	var title := Label.new()
	title.text = "Уведомление"
	title.position = Vector2(46, 36)
	title.add_theme_font_size_override("font_size", 38)
	box.add_child(title)

	_fail_text_label = Label.new()
	_fail_text_label.position = Vector2(46, 130)
	_fail_text_label.size = Vector2(948, 160)
	_fail_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fail_text_label.add_theme_font_size_override("font_size", 28)
	_fail_text_label.add_theme_color_override("font_color", Color(0.9, 0.9, 0.95, 1))
	box.add_child(_fail_text_label)

	var ok_btn := Button.new()
	ok_btn.text = "OK"
	ok_btn.position = Vector2(408, 316)
	ok_btn.size = Vector2(225, 88)
	ok_btn.add_theme_font_size_override("font_size", 32)
	ok_btn.add_theme_stylebox_override("normal", _make_box(COLOR_ORANGE, 6))
	ok_btn.pressed.connect(func(): _fail_dialog.visible = false)
	box.add_child(ok_btn)


func _switch_tab(tab_id: String) -> void:
	_active_tab = tab_id
	for k in _tab_panels.keys():
		_tab_panels[k].visible = (k == tab_id)
	for k in _sidebar_buttons.keys():
		var info: Dictionary = _sidebar_buttons[k]
		var active: bool = (k == tab_id)
		if info["bar"] != null:
			info["bar"].visible = active
		if k != "messages":
			info["bg"].color = COLOR_ACTIVE_BTN if active else COLOR_NORMAL_BTN
		var icon_node: CanvasItem = info["icon"]
		if icon_node is TextureRect:
			var tr := icon_node as TextureRect
			var target_tex: Texture2D = info["tex_sel"] if active and info["tex_sel"] != null else info["tex_normal"]
			if target_tex != null:
				tr.texture = target_tex
			tr.modulate = COLOR_ICON_ACTIVE if active else COLOR_ICON
		elif icon_node is Label:
			(icon_node as Label).add_theme_color_override("font_color", COLOR_ICON_ACTIVE if active else COLOR_ICON)


func _on_play_pressed() -> void:
	_countdown_timer = 10.0
	_countdown_active = true
	_confirm_timer_label.text = "10"
	_confirm_dialog.visible = true


func _show_fail_dialog(text: String) -> void:
	_fail_text_label.text = text
	_fail_dialog.visible = true


func _refresh_play_labels() -> void:
	if _selected_map_label:
		_selected_map_label.text = "Карта: %s" % GameSettings.selected_map
	if _selected_mode_label:
		_selected_mode_label.text = "Режим: %s" % GameSettings.selected_mode
	if _selected_bots_label:
		_selected_bots_label.text = "Боты: %d  (%s)" % [GameSettings.bot_count, DIFFICULTIES[clampi(GameSettings.bot_difficulty, 0, 2)]]


func _make_option_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(150, 56)
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_stylebox_override("normal", _make_box(Color(1, 1, 1, 0.1), 6))
	b.add_theme_stylebox_override("hover", _make_box(Color(1, 1, 1, 0.2), 6))
	b.add_theme_stylebox_override("pressed", _make_box(COLOR_ORANGE, 6))
	b.pressed.connect(cb)
	return b


func _make_box(col: Color, radius: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	if radius > 0:
		sb.corner_radius_top_left = radius
		sb.corner_radius_top_right = radius
		sb.corner_radius_bottom_left = radius
		sb.corner_radius_bottom_right = radius
	return sb
