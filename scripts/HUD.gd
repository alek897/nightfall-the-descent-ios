class_name HUD
extends CanvasLayer

## Тёмно-фэнтезийный средневековый HUD KINGCRAFT (кованое железо + состаренное золото):
## - верхний левый блок игрока с королевской короной, HP / MP / SP и 5 иконками статусов
## - верхний центральный компас с направлениями света (без мини-карты)
## - справа пергаментный свиток текущего квеста
## - снизу орнаментальный хотбар с номерами слотов и золотой полоской XP
## - справа внизу счётчик XP/блоков с золотым черепом и круглая кнопка прыжка

signal block_selected(block_id: int)
signal jump_pressed()
signal render_distance_changed(new_dist: int)
signal sensitivity_changed(new_sens: float)
signal time_mode_toggled()
signal save_requested()
signal inventory_toggled(is_open: bool)
signal item_used(item_id: int)
signal ui_clicked()

const RENDER_DIST_OPTIONS: Array[int] = [2, 3, 4]
const SENS_OPTIONS: Array[float] = [0.7, 1.0, 1.4, 1.9]

const COL_IRON_BG: Color = Color(0.08, 0.08, 0.09, 0.86)
const COL_IRON_DARK: Color = Color(0.05, 0.05, 0.06, 0.92)
const COL_GOLD: Color = Color(0.76, 0.62, 0.34, 0.95)
const COL_GOLD_BRIGHT: Color = Color(0.95, 0.82, 0.46, 1.0)
const COL_IVORY: Color = Color(0.96, 0.92, 0.84, 1.0)

var selected_slot: int = 0
var _rd_idx: int = 0 # default 2 (iPhone 11)
var _sens_idx: int = 1 # default 1.0

var _fps_label: Label
var _rd_btn: Button
var _sens_btn: Button
var _time_btn: Button
var _save_btn: Button
var _inv_btn: Button
var _settings_btn: Button
var _settings_menu: SettingsMenu
var _inv_ui: InventoryUI
var _inventory_ref: Inventory

var _unit_frame: Control
var _lvl_label: Label
var _hp_bar: ProgressBar
var _hp_label: Label
var _mp_bar: ProgressBar
var _mp_label: Label
var _sp_bar: ProgressBar
var _sp_label: Label
var _status_icons: Array[TextureRect] = [] # hunger, poison, sun, warning, frost

var _compass_node: Control
var _compass_yaw: float = 0.0
var _is_night_flag: bool = false

var _quest_panel: Control
var _quest_title: Label
var _quest_body: Label

var _stats_badge: PanelContainer
var _stats_label: Label

var _xp_bar: ProgressBar
var _xp_label: Label

var _damage_flash: ColorRect
var _water_tint: ColorRect
var _toast_label: Label
var _jump_btn: Button
var _block_name_label: Label
var _hotbar_panel: PanelContainer
var _hotbar_wrap: Control
var _slot_buttons: Array[Button] = []
var _crosshair_node: Control

var _break_progress: float = 0.0
var _is_breaking: bool = false
var _fps_timer: float = 0.0
var _last_hp: float = 100.0
var _last_max_hp: float = 100.0


func _ready() -> void:
	layer = 10
	_build_ui()
	_apply_safe_area()
	call_deferred("_apply_safe_area")
	get_viewport().size_changed.connect(_apply_safe_area)


func _process(delta: float) -> void:
	_fps_timer += delta
	if _fps_timer >= 0.35:
		_fps_timer = 0.0
		if _fps_label:
			_fps_label.text = "%d FPS" % Engine.get_frames_per_second()


func set_break_progress(active: bool, progress: float) -> void:
	_is_breaking = active
	_break_progress = clampf(progress, 0.0, 1.0)
	_crosshair_node.queue_redraw()


func set_health(hp: float, max_hp: float) -> void:
	_last_hp = hp
	_last_max_hp = max_hp
	if _hp_bar:
		_hp_bar.max_value = max_hp
		_hp_bar.value = hp
	if _hp_label:
		_hp_label.text = "HP: %d / %d" % [int(round(hp)), int(round(max_hp))]
	_refresh_warning_icon()


func update_survival_hud(
	hunger: float,
	air: float,
	yaw_rad: float,
	is_raining: bool,
	is_submerged: bool,
	quest_text: String,
	quest_have: int,
	quest_need: int,
	has_quest: bool
) -> void:
	_compass_yaw = yaw_rad
	if _compass_node:
		_compass_node.queue_redraw()

	if _mp_bar:
		_mp_bar.value = clampf(air, 0.0, 100.0)
	if _mp_label:
		_mp_label.text = "MP: %d / 100" % int(round(air))

	if _sp_bar:
		_sp_bar.value = clampf(hunger, 0.0, 100.0)
	if _sp_label:
		_sp_label.text = "SP: %d / 100" % int(round(hunger))

	if _inventory_ref != null:
		if _lvl_label:
			_lvl_label.text = "LVL %d • ИГРОК" % _inventory_ref.level
		if _xp_bar:
			_xp_bar.max_value = maxi(1, _inventory_ref.xp_to_next)
			_xp_bar.value = _inventory_ref.xp
		if _xp_label:
			_xp_label.text = "XP: %d / %d" % [_inventory_ref.xp, _inventory_ref.xp_to_next]
		if _stats_label:
			_stats_label.text = "%d БЛОКОВ" % _inventory_ref.blocks_broken

	if _status_icons.size() == 5:
		# 0: hunger, 1: poison, 2: sun, 3: warning, 4: frost
		_status_icons[0].modulate = Color(1.0, 0.92, 0.92, 1.0) if hunger < 40.0 else Color(0.88, 0.82, 0.80, 0.72)
		_status_icons[1].modulate = Color(0.55, 0.58, 0.56, 0.42) # poison idle
		_status_icons[2].modulate = Color(1.0, 0.96, 0.82, 1.0) if not _is_night_flag else Color(0.55, 0.60, 0.75, 0.48)
		_status_icons[4].modulate = Color(0.92, 0.98, 1.0, 1.0) if (is_raining or is_submerged) else Color(0.75, 0.84, 0.92, 0.52)
	_refresh_warning_icon()

	if _quest_panel:
		_quest_panel.visible = has_quest
		if has_quest:
			_quest_title.text = "КВЕСТ: ЦЕЛЬ"
			_quest_body.text = "• %s\n  Прогресс: %d / %d" % [quest_text, quest_have, quest_need]


func _refresh_warning_icon() -> void:
	if _status_icons.size() == 5:
		var low_hp: bool = (_last_max_hp > 0.0) and (_last_hp / _last_max_hp < 0.45)
		_status_icons[3].modulate = Color(1.0, 0.88, 0.88, 1.0) if low_hp else Color(0.72, 0.66, 0.64, 0.48)


func flash_damage() -> void:
	_damage_flash.color = Color(0.85, 0.12, 0.12, 0.38)
	var tw: Tween = create_tween()
	tw.tween_property(_damage_flash, "color", Color(0.85, 0.12, 0.12, 0.0), 0.28)


func set_night_label(is_night: bool) -> void:
	_is_night_flag = is_night
	_time_btn.text = "НОЧЬ" if is_night else "ДЕНЬ"


func set_underwater(submerged: bool) -> void:
	if _water_tint == null:
		return
	var target_a: float = 0.34 if submerged else 0.0
	_water_tint.color.a = lerpf(_water_tint.color.a, target_a, 0.25)


func show_toast(msg: String) -> void:
	if _toast_label == null:
		return
	_toast_label.text = msg
	_toast_label.modulate.a = 1.0
	var tw: Tween = create_tween()
	tw.tween_interval(1.1)
	tw.tween_property(_toast_label, "modulate:a", 0.0, 0.45)


func get_jump_button_rect() -> Rect2:
	return _jump_btn.get_global_rect().grow(12.0)


func get_hotbar_rect() -> Rect2:
	return _hotbar_panel.get_global_rect().grow(8.0)


func get_top_controls_rect() -> Rect2:
	var r: Rect2 = _rd_btn.get_global_rect()
	r = r.merge(_sens_btn.get_global_rect())
	r = r.merge(_time_btn.get_global_rect())
	r = r.merge(_save_btn.get_global_rect())
	r = r.merge(_inv_btn.get_global_rect())
	if _settings_btn:
		r = r.merge(_settings_btn.get_global_rect())
	return r.grow(8.0)


func _load_hud_tex(filename: String) -> Texture2D:
	var p: String = "res://assets/textures/ui/hud/" + filename
	if ResourceLoader.exists(p):
		return load(p)
	return null


func _make_iron_style(corner: int = 3, border_w: int = 2, bg: Color = COL_IRON_BG, border: Color = COL_GOLD) -> StyleBoxFlat:
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(border_w)
	st.set_corner_radius_all(corner)
	st.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	st.shadow_size = 4
	st.shadow_offset = Vector2(0, 2)
	return st


func _build_ui() -> void:
	# Мягкая подводная тонировка
	_water_tint = ColorRect.new()
	_water_tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_water_tint.color = Color(0.10, 0.46, 0.68, 0.0)
	_water_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_water_tint)

	# Полноэкранная красная вспышка при ударе Goremor
	_damage_flash = ColorRect.new()
	_damage_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_damage_flash.color = Color(0.85, 0.12, 0.12, 0.0)
	_damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_damage_flash)

	# --- 1. ВЕРХНЯЯ ЛЕВАЯ ПАНЕЛЬ ИГРОКА (корона + HP / MP / SP + 5 статусов) ---
	_unit_frame = Control.new()
	_unit_frame.name = "UnitFrame"
	_unit_frame.custom_minimum_size = Vector2(236, 108)
	_unit_frame.size = Vector2(236, 108)
	_unit_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_unit_frame)

	var bars_bg: Panel = Panel.new()
	bars_bg.position = Vector2(46, 8)
	bars_bg.size = Vector2(186, 66)
	bars_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars_bg.add_theme_stylebox_override("panel", _make_iron_style(2, 2, Color(0.09, 0.08, 0.08, 0.88), Color(0.56, 0.48, 0.32, 0.92)))
	_unit_frame.add_child(bars_bg)

	_lvl_label = Label.new()
	_lvl_label.text = "LVL 1 • ИГРОК"
	_lvl_label.position = Vector2(66, 10)
	_lvl_label.size = Vector2(160, 16)
	_lvl_label.add_theme_font_size_override("font_size", 11)
	_lvl_label.add_theme_color_override("font_color", COL_IVORY)
	_lvl_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_lvl_label.add_theme_constant_override("shadow_offset_y", 1)
	_unit_frame.add_child(_lvl_label)

	var hp_pack: Dictionary = _make_rpg_bar(Vector2(62, 26), Vector2(162, 13), Color(0.76, 0.14, 0.14, 1.0), "HP: 100 / 100")
	_hp_bar = hp_pack["bar"]
	_hp_label = hp_pack["label"]
	_unit_frame.add_child(hp_pack["root"])

	var mp_pack: Dictionary = _make_rpg_bar(Vector2(62, 41), Vector2(150, 12), Color(0.14, 0.56, 0.78, 1.0), "MP: 100 / 100")
	_mp_bar = mp_pack["bar"]
	_mp_label = mp_pack["label"]
	_unit_frame.add_child(mp_pack["root"])

	var sp_pack: Dictionary = _make_rpg_bar(Vector2(62, 55), Vector2(142, 12), Color(0.84, 0.68, 0.16, 1.0), "SP: 100 / 100")
	_sp_bar = sp_pack["bar"]
	_sp_label = sp_pack["label"]
	_unit_frame.add_child(sp_pack["root"])

	# Королевская эмблема с короной поверх левого края рамки
	var crest: TextureRect = TextureRect.new()
	crest.texture = _load_hud_tex("crown_crest.png")
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest.position = Vector2(0, 4)
	crest.size = Vector2(64, 64)
	crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_unit_frame.add_child(crest)

	# 5 квадратных значков статусов под полосками (как на референсе)
	var status_files: Array[String] = [
		"status_hunger.png",
		"status_poison.png",
		"status_sun.png",
		"status_warning.png",
		"status_frost.png",
	]
	var status_row: HBoxContainer = HBoxContainer.new()
	status_row.position = Vector2(58, 78)
	status_row.add_theme_constant_override("separation", 5)
	status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_unit_frame.add_child(status_row)

	for fname in status_files:
		var icon: TextureRect = TextureRect.new()
		icon.texture = _load_hud_tex(fname)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(26, 26)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		status_row.add_child(icon)
		_status_icons.append(icon)

	# --- 2. ВЕРХНИЙ ЦЕНТРАЛЬНЫЙ КОМПАС (без карты) ---
	_compass_node = Control.new()
	_compass_node.name = "CompassBar"
	_compass_node.size = Vector2(310, 28)
	_compass_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_compass_node.draw.connect(_draw_compass)
	add_child(_compass_node)

	# --- 3. ВЕРХНЯЯ ПРАВАЯ ПАНЕЛЬ КНОПОК (в стиле кованого железа и золота) ---
	var top_bar: HBoxContainer = HBoxContainer.new()
	top_bar.name = "TopBar"
	top_bar.add_theme_constant_override("separation", 5)
	add_child(top_bar)

	_fps_label = Label.new()
	_fps_label.text = "60 FPS"
	_fps_label.add_theme_font_size_override("font_size", 11)
	_fps_label.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	_fps_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_fps_label.add_theme_constant_override("shadow_offset_y", 1)
	top_bar.add_child(_fps_label)

	_rd_btn = _make_pill_button("ДАЛЬ: %d" % RENDER_DIST_OPTIONS[_rd_idx])
	_rd_btn.pressed.connect(_on_rd_pressed)
	top_bar.add_child(_rd_btn)

	_sens_btn = _make_pill_button("ЧУВ: %.1f" % SENS_OPTIONS[_sens_idx])
	_sens_btn.pressed.connect(_on_sens_pressed)
	top_bar.add_child(_sens_btn)

	_time_btn = _make_pill_button("ДЕНЬ")
	_time_btn.pressed.connect(_on_time_pressed)
	top_bar.add_child(_time_btn)

	_save_btn = _make_pill_button("СОХР")
	_save_btn.pressed.connect(_on_save_pressed)
	top_bar.add_child(_save_btn)

	_inv_btn = _make_pill_button("ИНВ")
	_inv_btn.pressed.connect(_on_inv_pressed)
	top_bar.add_child(_inv_btn)

	_settings_btn = _make_pill_button("НАСТР")
	_settings_btn.pressed.connect(_on_settings_pressed)
	top_bar.add_child(_settings_btn)

	_inv_ui = InventoryUI.new()
	_inv_ui.closed.connect(func(): emit_signal("inventory_toggled", false))
	_inv_ui.ui_clicked.connect(func(): emit_signal("ui_clicked"))
	_inv_ui.item_equipped.connect(func(item_id: int):
		if Inventory.is_block_item(item_id):
			emit_signal("block_selected", item_id)
		show_toast("Взято: " + Inventory.get_item_name(item_id))
	)
	_inv_ui.item_used.connect(func(item_id: int): emit_signal("item_used", item_id))
	add_child(_inv_ui)

	_settings_menu = SettingsMenu.new()
	_settings_menu.ui_clicked.connect(func(): emit_signal("ui_clicked"))
	_settings_menu.closed.connect(func(): emit_signal("inventory_toggled", false))
	_settings_menu.applied.connect(_on_settings_applied)
	add_child(_settings_menu)

	# --- 4. ПРАВАЯ ПЕРГАМЕНТНАЯ ПАНЕЛЬ КВЕСТА (без мини-карты) ---
	_quest_panel = Control.new()
	_quest_panel.name = "QuestPanel"
	_quest_panel.size = Vector2(214, 92)
	_quest_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_quest_panel)

	var scroll_bg: TextureRect = TextureRect.new()
	scroll_bg.texture = _load_hud_tex("quest_parchment.png")
	scroll_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scroll_bg.stretch_mode = TextureRect.STRETCH_SCALE
	scroll_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_panel.add_child(scroll_bg)

	_quest_title = Label.new()
	_quest_title.text = "КВЕСТ: ЦЕЛЬ"
	_quest_title.position = Vector2(18, 16)
	_quest_title.size = Vector2(178, 18)
	_quest_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quest_title.add_theme_font_size_override("font_size", 11)
	_quest_title.add_theme_color_override("font_color", Color(0.22, 0.14, 0.08, 1.0))
	_quest_panel.add_child(_quest_title)

	_quest_body = Label.new()
	_quest_body.text = "• Сломайте 10 блоков\n  Прогресс: 0 / 10"
	_quest_body.position = Vector2(20, 36)
	_quest_body.size = Vector2(174, 44)
	_quest_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quest_body.add_theme_font_size_override("font_size", 11)
	_quest_body.add_theme_color_override("font_color", Color(0.18, 0.12, 0.07, 1.0))
	_quest_panel.add_child(_quest_body)

	# --- 5. ЦЕНТРАЛЬНЫЙ ПРИЦЕЛ ---
	_crosshair_node = Control.new()
	_crosshair_node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_crosshair_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair_node.draw.connect(_draw_crosshair)
	add_child(_crosshair_node)

	# --- 6. КРУГЛАЯ КНОПКА ПРЫЖКА (кованое железо + золото) ---
	_jump_btn = Button.new()
	_jump_btn.name = "JumpBtn"
	_jump_btn.text = "ПРЫЖ"
	_jump_btn.custom_minimum_size = Vector2(74, 74)
	_jump_btn.pivot_offset = Vector2(37, 37)
	_jump_btn.focus_mode = Control.FOCUS_NONE
	_jump_btn.add_theme_font_size_override("font_size", 13)
	_jump_btn.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	var jb_style: StyleBoxFlat = _make_iron_style(37, 2, Color(0.08, 0.08, 0.09, 0.78), COL_GOLD)
	_jump_btn.add_theme_stylebox_override("normal", jb_style)
	var jb_pressed: StyleBoxFlat = jb_style.duplicate()
	jb_pressed.bg_color = Color(0.32, 0.25, 0.12, 0.90)
	jb_pressed.border_color = COL_GOLD_BRIGHT
	_jump_btn.add_theme_stylebox_override("pressed", jb_pressed)
	_jump_btn.add_theme_stylebox_override("hover", jb_style)
	_jump_btn.button_down.connect(_on_jump_down)
	_jump_btn.button_up.connect(_on_jump_up)
	add_child(_jump_btn)

	# --- 7. НИЖНИЙ ПРАВЫЙ СЧЁТЧИК С ЗОЛОТЫМ ЧЕРЕПОМ ---
	_stats_badge = PanelContainer.new()
	_stats_badge.name = "StatsBadge"
	var sb_st: StyleBoxFlat = _make_iron_style(3, 1, Color(0.07, 0.07, 0.08, 0.86), Color(0.58, 0.48, 0.30, 0.90))
	sb_st.content_margin_left = 8
	sb_st.content_margin_right = 8
	sb_st.content_margin_top = 3
	sb_st.content_margin_bottom = 3
	_stats_badge.add_theme_stylebox_override("panel", sb_st)
	_stats_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stats_badge)

	var sb_row: HBoxContainer = HBoxContainer.new()
	sb_row.add_theme_constant_override("separation", 5)
	_stats_badge.add_child(sb_row)

	var skull_icon: TextureRect = TextureRect.new()
	skull_icon.texture = _load_hud_tex("gold_skull.png")
	skull_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	skull_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	skull_icon.custom_minimum_size = Vector2(20, 20)
	sb_row.add_child(skull_icon)

	_stats_label = Label.new()
	_stats_label.text = "0 БЛОКОВ"
	_stats_label.add_theme_font_size_override("font_size", 11)
	_stats_label.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	sb_row.add_child(_stats_label)

	# --- 8. ПОДПИСЬ ВЫБРАННОГО БЛОКА И ТОСТ ---
	_block_name_label = Label.new()
	_block_name_label.name = "BlockName"
	_block_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_block_name_label.add_theme_font_size_override("font_size", 13)
	_block_name_label.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	_block_name_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_block_name_label.add_theme_constant_override("shadow_offset_y", 1)
	add_child(_block_name_label)

	_toast_label = Label.new()
	_toast_label.name = "ToastLabel"
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.modulate.a = 0.0
	_toast_label.add_theme_font_size_override("font_size", 14)
	_toast_label.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	_toast_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_toast_label.add_theme_constant_override("shadow_offset_y", 1)
	add_child(_toast_label)

	# --- 9. ОРНАМЕНТАЛЬНЫЙ ХОТБАР + ЗОЛОТАЯ ПОЛОСКА XP ---
	_hotbar_wrap = Control.new()
	_hotbar_wrap.name = "HotbarWrap"
	_hotbar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hotbar_wrap)

	_hotbar_panel = PanelContainer.new()
	_hotbar_panel.name = "Hotbar"
	var hb_style: StyleBoxFlat = _make_iron_style(4, 2, Color(0.07, 0.07, 0.08, 0.88), COL_GOLD)
	hb_style.set_content_margin_all(5)
	_hotbar_panel.add_theme_stylebox_override("panel", hb_style)
	add_child(_hotbar_panel)

	var hb_vbox: VBoxContainer = VBoxContainer.new()
	hb_vbox.add_theme_constant_override("separation", 4)
	_hotbar_panel.add_child(hb_vbox)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 4)
	hb_vbox.add_child(hbox)

	for i in range(BlockRegistry.HOTBAR_BLOCKS.size()):
		var bid: int = BlockRegistry.HOTBAR_BLOCKS[i]
		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(40, 40)
		btn.pivot_offset = Vector2(20, 20)
		btn.focus_mode = Control.FOCUS_NONE

		var swatch_frame: Panel = Panel.new()
		swatch_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		swatch_frame.offset_left = 7
		swatch_frame.offset_top = 8
		swatch_frame.offset_right = -7
		swatch_frame.offset_bottom = -6
		swatch_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sf_st: StyleBoxFlat = StyleBoxFlat.new()
		sf_st.bg_color = BlockRegistry.get_swatch_color(bid)
		sf_st.border_color = Color(0, 0, 0, 0.45)
		sf_st.set_border_width_all(1)
		sf_st.set_corner_radius_all(2)
		swatch_frame.add_theme_stylebox_override("panel", sf_st)
		btn.add_child(swatch_frame)

		var num_lbl: Label = Label.new()
		num_lbl.text = str(i + 1) if i < 9 else "0"
		num_lbl.position = Vector2(3, 1)
		num_lbl.add_theme_font_size_override("font_size", 9)
		num_lbl.add_theme_color_override("font_color", COL_IVORY)
		num_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
		num_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(num_lbl)

		var idx_copy: int = i
		btn.pressed.connect(func(): _select_slot(idx_copy))
		hbox.add_child(btn)
		_slot_buttons.append(btn)

	# Золотая полоска XP прямо под слотами хотбара
	var xp_row: Control = Control.new()
	xp_row.custom_minimum_size = Vector2(0, 12)
	xp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb_vbox.add_child(xp_row)

	_xp_bar = ProgressBar.new()
	_xp_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_xp_bar.min_value = 0
	_xp_bar.max_value = 40
	_xp_bar.value = 0
	_xp_bar.show_percentage = false
	var xp_bg: StyleBoxFlat = StyleBoxFlat.new()
	xp_bg.bg_color = Color(0.04, 0.04, 0.05, 0.95)
	xp_bg.border_color = Color(0.45, 0.36, 0.20, 0.85)
	xp_bg.set_border_width_all(1)
	xp_bg.set_corner_radius_all(2)
	var xp_fill: StyleBoxFlat = StyleBoxFlat.new()
	xp_fill.bg_color = Color(0.86, 0.68, 0.22, 1.0)
	xp_fill.set_corner_radius_all(2)
	_xp_bar.add_theme_stylebox_override("background", xp_bg)
	_xp_bar.add_theme_stylebox_override("fill", xp_fill)
	xp_row.add_child(_xp_bar)

	_xp_label = Label.new()
	_xp_label.text = "XP: 0 / 40"
	_xp_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_xp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_xp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_xp_label.add_theme_font_size_override("font_size", 9)
	_xp_label.add_theme_color_override("font_color", COL_IVORY)
	_xp_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_xp_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xp_row.add_child(_xp_label)

	_hotbar_wrap.draw.connect(_draw_hotbar_crest)
	_select_slot(0, false)


func _make_rpg_bar(pos: Vector2, bar_size: Vector2, fill_color: Color, initial_text: String) -> Dictionary:
	var root: Control = Control.new()
	root.position = pos
	root.size = bar_size
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var bar: ProgressBar = ProgressBar.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar.min_value = 0
	bar.max_value = 100
	bar.value = 100
	bar.show_percentage = false
	var bg: StyleBoxFlat = StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.05, 0.06, 0.92)
	bg.border_color = Color(0.45, 0.39, 0.28, 0.90)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(2)
	var fill: StyleBoxFlat = StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(1)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar)

	var lbl: Label = Label.new()
	lbl.text = initial_text
	lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lbl.offset_left = 5
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 9)
	lbl.add_theme_color_override("font_color", COL_IVORY)
	lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.92))
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(lbl)

	return {"root": root, "bar": bar, "label": lbl}


func _make_pill_button(label_text: String) -> Button:
	var btn: Button = Button.new()
	btn.text = label_text
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 11)
	btn.add_theme_color_override("font_color", COL_IVORY)
	var st: StyleBoxFlat = _make_iron_style(3, 1, Color(0.09, 0.08, 0.08, 0.80), Color(0.62, 0.50, 0.30, 0.88))
	st.content_margin_left = 8
	st.content_margin_right = 8
	st.content_margin_top = 4
	st.content_margin_bottom = 4
	btn.add_theme_stylebox_override("normal", st)
	btn.add_theme_stylebox_override("hover", st)
	var pst: StyleBoxFlat = st.duplicate()
	pst.border_color = COL_GOLD_BRIGHT
	pst.bg_color = Color(0.24, 0.19, 0.10, 0.90)
	btn.add_theme_stylebox_override("pressed", pst)
	return btn


func _select_slot(slot_idx: int, play_feedback: bool = true) -> void:
	selected_slot = clampi(slot_idx, 0, BlockRegistry.HOTBAR_BLOCKS.size() - 1)
	var bid: int = BlockRegistry.HOTBAR_BLOCKS[selected_slot]
	_block_name_label.text = str(BlockRegistry.NAMES.get(bid, ""))

	for i in range(_slot_buttons.size()):
		var b: Button = _slot_buttons[i]
		var st: StyleBoxFlat = StyleBoxFlat.new()
		st.set_corner_radius_all(3)
		if i == selected_slot:
			st.bg_color = Color(0.24, 0.19, 0.11, 0.95)
			st.border_color = COL_GOLD_BRIGHT
			st.set_border_width_all(2)
			var tw: Tween = create_tween()
			tw.tween_property(b, "scale", Vector2(1.10, 1.10), 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(b, "scale", Vector2(1.04, 1.04), 0.09)
		else:
			st.bg_color = Color(0.10, 0.10, 0.11, 0.88)
			st.border_color = Color(0.45, 0.39, 0.28, 0.72)
			st.set_border_width_all(1)
			var tw2: Tween = create_tween()
			tw2.tween_property(b, "scale", Vector2(1.0, 1.0), 0.09)
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_stylebox_override("hover", st)
		b.add_theme_stylebox_override("pressed", st)

	if play_feedback:
		Input.vibrate_handheld(12)
		emit_signal("ui_clicked")
	emit_signal("block_selected", bid)


func _on_jump_down() -> void:
	var tw: Tween = create_tween()
	tw.tween_property(_jump_btn, "scale", Vector2(0.88, 0.88), 0.06)
	Input.vibrate_handheld(16)
	emit_signal("jump_pressed")


func _on_jump_up() -> void:
	var tw: Tween = create_tween()
	tw.tween_property(_jump_btn, "scale", Vector2(1.0, 1.0), 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_rd_pressed() -> void:
	_rd_idx = (_rd_idx + 1) % RENDER_DIST_OPTIONS.size()
	var val: int = RENDER_DIST_OPTIONS[_rd_idx]
	_rd_btn.text = "ДАЛЬ: %d" % val
	Input.vibrate_handheld(14)
	emit_signal("ui_clicked")
	emit_signal("render_distance_changed", val)


func _on_sens_pressed() -> void:
	_sens_idx = (_sens_idx + 1) % SENS_OPTIONS.size()
	var val: float = SENS_OPTIONS[_sens_idx]
	_sens_btn.text = "ЧУВ: %.1f" % val
	Input.vibrate_handheld(14)
	emit_signal("ui_clicked")
	emit_signal("sensitivity_changed", val)


func _on_time_pressed() -> void:
	Input.vibrate_handheld(14)
	emit_signal("ui_clicked")
	emit_signal("time_mode_toggled")


func _on_save_pressed() -> void:
	Input.vibrate_handheld(14)
	emit_signal("save_requested")


func bind_inventory(inv: Inventory) -> void:
	_inventory_ref = inv


func is_inventory_open() -> bool:
	return (_inv_ui != null and _inv_ui.visible) or (_settings_menu != null and _settings_menu.visible)


func _on_settings_pressed() -> void:
	Input.vibrate_handheld(14)
	emit_signal("ui_clicked")
	if _settings_menu.visible:
		_settings_menu.close_menu()
	else:
		_settings_menu.open_menu()
		emit_signal("inventory_toggled", true)


func _on_settings_applied(cfg: Dictionary) -> void:
	var rd: int = int(cfg.get("render_distance", 2))
	_rd_idx = maxi(0, RENDER_DIST_OPTIONS.find(rd))
	_rd_btn.text = "ДАЛЬ: %d" % rd
	emit_signal("render_distance_changed", rd)

	var sens: float = float(cfg.get("sensitivity", 1.0))
	_sens_idx = maxi(0, SENS_OPTIONS.find(sens))
	_sens_btn.text = "ЧУВ: %.1f" % sens
	emit_signal("sensitivity_changed", sens)

	var want_night: bool = bool(cfg.get("is_night", false))
	if want_night != _is_night_flag:
		emit_signal("time_mode_toggled")
	show_toast("Настройки применены")


func _on_inv_pressed() -> void:
	Input.vibrate_handheld(14)
	emit_signal("ui_clicked")
	if _inv_ui.visible:
		_inv_ui.close_ui()
	elif _inventory_ref != null:
		_inv_ui.open_ui(_inventory_ref, _hp_bar.value, _hp_bar.max_value)
		emit_signal("inventory_toggled", true)


func _apply_safe_area() -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if vp.x < 100.0 or vp.y < 100.0:
		return
	var sa: Rect2i = DisplayServer.get_display_safe_area()
	var win: Vector2i = DisplayServer.window_get_size()
	var left: float = 18.0
	var right: float = 18.0
	var top: float = 10.0
	var bottom: float = 12.0
	if win.x > 0 and win.y > 0 and sa.size.x > 0 and sa.size.y > 0:
		var sx: float = vp.x / float(win.x)
		var sy: float = vp.y / float(win.y)
		left = clampf(float(sa.position.x) * sx + 8.0, 18.0, 56.0)
		top = clampf(float(sa.position.y) * sy + 6.0, 10.0, 26.0)
		right = clampf(float(maxi(0, win.x - (sa.position.x + sa.size.x))) * sx + 8.0, 18.0, 56.0)
		bottom = clampf(float(maxi(0, win.y - (sa.position.y + sa.size.y))) * sy + 8.0, 12.0, 30.0)

	if _unit_frame:
		_unit_frame.position = Vector2(left, top)

	if _compass_node:
		_compass_node.position = Vector2((vp.x - _compass_node.size.x) * 0.5, top + 2.0)

	var top_bar: Control = get_node_or_null("TopBar")
	if top_bar:
		var tb_w: float = top_bar.get_combined_minimum_size().x
		top_bar.position = Vector2(vp.x - right - tb_w, top)

	if _quest_panel:
		_quest_panel.position = Vector2(vp.x - right - _quest_panel.size.x, top + 40.0)

	var hb_size: Vector2 = _hotbar_panel.get_combined_minimum_size()
	_hotbar_panel.position = Vector2((vp.x - hb_size.x) * 0.5, vp.y - hb_size.y - bottom)
	_hotbar_wrap.position = _hotbar_panel.position + Vector2(0, -10)
	_hotbar_wrap.size = Vector2(hb_size.x, 12)
	_hotbar_wrap.queue_redraw()

	_block_name_label.size = Vector2(220, 20)
	_block_name_label.position = Vector2((vp.x - 220.0) * 0.5, _hotbar_panel.position.y - 28.0)

	_toast_label.size = Vector2(260, 24)
	_toast_label.position = Vector2((vp.x - 260.0) * 0.5, top + 36.0)

	_jump_btn.position = Vector2(vp.x - right - 74.0, vp.y - bottom - 86.0)

	if _stats_badge:
		var sb_sz: Vector2 = _stats_badge.get_combined_minimum_size()
		_stats_badge.position = Vector2(vp.x - right - sb_sz.x, _jump_btn.position.y - sb_sz.y - 10.0)


func _draw_compass() -> void:
	var w: float = _compass_node.size.x
	var h: float = _compass_node.size.y
	var cy: float = h * 0.5
	var cx: float = w * 0.5

	# Тёмная тонкая подложка + кованые линии + ромбовидные наконечники
	_compass_node.draw_rect(Rect2(10, cy - 8, w - 20, 16), Color(0.05, 0.05, 0.06, 0.55))
	_compass_node.draw_line(Vector2(10, cy - 8), Vector2(w - 10, cy - 8), Color(0.55, 0.46, 0.30, 0.55), 1.0)
	_compass_node.draw_line(Vector2(10, cy + 8), Vector2(w - 10, cy + 8), Color(0.55, 0.46, 0.30, 0.55), 1.0)

	for end_x in [10.0, w - 10.0]:
		var pts: PackedVector2Array = PackedVector2Array([
			Vector2(end_x - 6, cy),
			Vector2(end_x, cy - 6),
			Vector2(end_x + 6, cy),
			Vector2(end_x, cy + 6),
		])
		_compass_node.draw_colored_polygon(pts, Color(0.18, 0.16, 0.13, 0.9))
		_compass_node.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), COL_GOLD, 1.3)

	var dirs: Array = [
		["N", 0.0], ["NE", PI * 0.25], ["E", PI * 0.5], ["SE", PI * 0.75],
		["S", PI], ["SW", -PI * 0.75], ["W", -PI * 0.5], ["NW", -PI * 0.25],
	]
	var font: Font = ThemeDB.fallback_font
	for entry in dirs:
		var lbl: String = entry[0]
		var ang: float = wrapf(float(entry[1]) + _compass_yaw, -PI, PI)
		if absf(ang) > 1.35:
			continue
		var px: float = cx + (ang / 1.35) * (w * 0.42)
		var alpha: float = clampf(1.0 - absf(ang) / 1.45, 0.2, 1.0)
		var is_cardinal: bool = lbl.length() == 1
		var col: Color = (COL_GOLD_BRIGHT if lbl == "N" else COL_IVORY)
		col.a = alpha
		_compass_node.draw_string(font, Vector2(px - 8, cy + 4), lbl, HORIZONTAL_ALIGNMENT_CENTER, 16, 11 if is_cardinal else 9, col)

	# Центральный золотой маркер взгляда
	var tri: PackedVector2Array = PackedVector2Array([
		Vector2(cx - 4, cy - 11),
		Vector2(cx + 4, cy - 11),
		Vector2(cx, cy - 6),
	])
	_compass_node.draw_colored_polygon(tri, COL_GOLD_BRIGHT)


func _draw_hotbar_crest() -> void:
	var cx: float = _hotbar_wrap.size.x * 0.5
	var pts: PackedVector2Array = PackedVector2Array([
		Vector2(cx - 10, 8),
		Vector2(cx, 0),
		Vector2(cx + 10, 8),
		Vector2(cx, 13),
	])
	_hotbar_wrap.draw_colored_polygon(pts, Color(0.14, 0.12, 0.10, 0.95))
	_hotbar_wrap.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), COL_GOLD_BRIGHT, 1.6)
	_hotbar_wrap.draw_circle(Vector2(cx, 7), 2.5, COL_GOLD_BRIGHT)


func _draw_crosshair() -> void:
	var c: Vector2 = _crosshair_node.size * 0.5
	_crosshair_node.draw_circle(c, 2.2, COL_IVORY)
	_crosshair_node.draw_line(c + Vector2(-9, 0), c + Vector2(-4, 0), Color(0.95, 0.92, 0.84, 0.72), 1.4)
	_crosshair_node.draw_line(c + Vector2(4, 0), c + Vector2(9, 0), Color(0.95, 0.92, 0.84, 0.72), 1.4)
	_crosshair_node.draw_line(c + Vector2(0, -9), c + Vector2(0, -4), Color(0.95, 0.92, 0.84, 0.72), 1.4)
	_crosshair_node.draw_line(c + Vector2(0, 4), c + Vector2(0, 9), Color(0.95, 0.92, 0.84, 0.72), 1.4)
	if _is_breaking and _break_progress > 0.01:
		var end_angle: float = -PI * 0.5 + TAU * _break_progress
		_crosshair_node.draw_arc(c, 19.0, 0.0, TAU, 36, Color(0.1, 0.08, 0.06, 0.45), 3.5, true)
		_crosshair_node.draw_arc(c, 19.0, -PI * 0.5, end_angle, 36, COL_GOLD_BRIGHT, 3.8, true)
