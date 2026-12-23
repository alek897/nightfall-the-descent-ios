extends Control

## Меню выбора режима и мира KINGCRAFT (в стиле предоставленного референса).
## Сохраняет выбор в глобальный автолоад GameState.

var _mode_cards: Dictionary = {} # GameState.GameMode -> PanelContainer
var _world_cards: Array[Dictionary] = [] # [{panel, world_id, name}]
var _worlds_vbox: VBoxContainer
var _create_modal: Control
var _new_world_edit: LineEdit
var _sound_player: AudioStreamPlayer
var _fade_rect: ColorRect
var _transitioning: bool = false


func _ready() -> void:
	GameSettings.ensure_loaded()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	_refresh_selection_visuals()
	var tw: Tween = create_tween()
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.35)


func _build_ui() -> void:
	_sound_player = AudioStreamPlayer.new()
	if ResourceLoader.exists("res://assets/audio/ui_slot.wav"):
		_sound_player.stream = load("res://assets/audio/ui_slot.wav")
		_sound_player.volume_db = -1.0
	add_child(_sound_player)

	# 1. Фон «Зона-01» с лёгким затемнением
	var bg: TextureRect = TextureRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists("res://assets/textures/ui/wasteland_bg.jpg"):
		bg.texture = load("res://assets/textures/ui/wasteland_bg.jpg")
	add_child(bg)

	var tint: ColorRect = ColorRect.new()
	tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tint.color = Color(0.05, 0.06, 0.05, 0.56)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tint)

	# 2. Логотип KINGCRAFT сверху
	var logo: TextureRect = TextureRect.new()
	if ResourceLoader.exists("res://assets/textures/ui/kingcraft_logo.png"):
		logo.texture = load("res://assets/textures/ui/kingcraft_logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	logo.offset_left = -165
	logo.offset_right = 165
	logo.offset_top = 8
	logo.offset_bottom = 86
	add_child(logo)

	# 3. Главная каменная/железная рамка окна
	var frame: PanelContainer = PanelContainer.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	frame.offset_left = -430
	frame.offset_right = 430
	frame.offset_top = -178
	frame.offset_bottom = 192
	var frame_st: StyleBoxFlat = StyleBoxFlat.new()
	frame_st.bg_color = Color(0.14, 0.14, 0.13, 0.94)
	frame_st.border_color = Color(0.42, 0.40, 0.36, 1.0)
	frame_st.set_border_width_all(4)
	frame_st.set_corner_radius_all(6)
	frame_st.set_content_margin_all(18)
	frame_st.shadow_color = Color(0, 0, 0, 0.7)
	frame_st.shadow_size = 18
	frame.add_theme_stylebox_override("panel", frame_st)
	add_child(frame)

	var content_hbox: HBoxContainer = HBoxContainer.new()
	content_hbox.add_theme_constant_override("separation", 18)
	frame.add_child(content_hbox)

	# ---- ЛЕВАЯ КОЛОНКА: РЕЖИМ ИГРЫ ----
	var left_col: PanelContainer = _make_inner_column()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.size_flags_stretch_ratio = 0.95
	content_hbox.add_child(left_col)

	var left_v: VBoxContainer = VBoxContainer.new()
	left_v.add_theme_constant_override("separation", 10)
	left_col.add_child(left_v)

	left_v.add_child(_make_section_header("РЕЖИМ ИГРЫ"))

	var modes: Array[Dictionary] = [
		{
			"id": GameState.GameMode.SURVIVAL,
			"title": "⚔  ВЫЖИВАНИЕ",
			"sub": "Режим: ВЫЖИВАНИЕ",
			"desc": "Опасный мир, сбор ресурсов, голод, монстры и выживание.",
			"thumb": "res://assets/textures/ui/menu_bg.jpg",
		},
		{
			"id": GameState.GameMode.APOCALYPSE,
			"title": "☠  АПОКАЛИПСИС (ПУСТОШЬ)",
			"sub": "Режим: ПУСТОШЬ (ХОРРОР)",
			"desc": "Мёртвый мир, радиация, аномалии, дефицит ресурсов.",
			"thumb": "res://assets/textures/ui/wasteland_thumb.jpg",
		},
		{
			"id": GameState.GameMode.CREATIVE,
			"title": "⚒  ТВОРЧЕСТВО",
			"sub": "Режим: КРЕАТИВ",
			"desc": "Свободное строительство без ограничений и угроз.",
			"thumb": "res://assets/textures/ui/loading_bg.jpg",
		},
	]
	for m in modes:
		var card: PanelContainer = _make_mode_card(m)
		left_v.add_child(card)
		_mode_cards[m["id"]] = card

	# ---- ПРАВАЯ КОЛОНКА: ИГРОВЫЕ МИРЫ ----
	var right_col: PanelContainer = _make_inner_column()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_stretch_ratio = 1.15
	content_hbox.add_child(right_col)

	var right_v: VBoxContainer = VBoxContainer.new()
	right_v.add_theme_constant_override("separation", 10)
	right_col.add_child(right_v)

	right_v.add_child(_make_section_header("ИГРОВЫЕ МИРЫ"))

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_v.add_child(scroll)

	_worlds_vbox = VBoxContainer.new()
	_worlds_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_worlds_vbox.add_theme_constant_override("separation", 10)
	scroll.add_child(_worlds_vbox)

	_rebuild_world_cards()

	# Баннер-заголовок окна поверх верхней кромки рамки
	var banner: PanelContainer = PanelContainer.new()
	banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	banner.offset_left = -195
	banner.offset_right = 195
	banner.offset_top = -196
	banner.offset_bottom = -160
	var b_st: StyleBoxFlat = StyleBoxFlat.new()
	b_st.bg_color = Color(0.24, 0.22, 0.19, 1.0)
	b_st.border_color = Color(0.66, 0.58, 0.42, 1.0)
	b_st.set_border_width_all(3)
	b_st.set_corner_radius_all(4)
	banner.add_theme_stylebox_override("panel", b_st)
	var b_lbl: Label = Label.new()
	b_lbl.text = "ВЫБОР РЕЖИМА И МИРА"
	b_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b_lbl.add_theme_font_size_override("font_size", 18)
	b_lbl.add_theme_color_override("font_color", Color(0.95, 0.90, 0.78))
	b_lbl.add_theme_color_override("font_outline_color", Color(0.08, 0.06, 0.04, 1.0))
	b_lbl.add_theme_constant_override("outline_size", 3)
	banner.add_child(b_lbl)
	add_child(banner)

	# 4. Нижние кнопки: «НАЗАД» и «НАЧАТЬ ИГРУ»
	var bottom_hbox: HBoxContainer = HBoxContainer.new()
	bottom_hbox.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bottom_hbox.offset_left = -220
	bottom_hbox.offset_right = 220
	bottom_hbox.offset_top = -62
	bottom_hbox.offset_bottom = -14
	bottom_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom_hbox.add_theme_constant_override("separation", 20)
	add_child(bottom_hbox)

	var back_btn: Button = _make_action_btn("←  НАЗАД", false)
	back_btn.custom_minimum_size = Vector2(150, 44)
	back_btn.pressed.connect(_on_back_pressed)
	bottom_hbox.add_child(back_btn)

	var start_btn: Button = _make_action_btn("⚔  НАЧАТЬ ИГРУ  →", true)
	start_btn.custom_minimum_size = Vector2(240, 44)
	start_btn.pressed.connect(_on_start_pressed)
	bottom_hbox.add_child(start_btn)

	# 5. Модальное окно создания нового мира
	_build_create_modal()

	# 6. Фейд
	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_rect.color = Color(0.02, 0.02, 0.02, 1.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade_rect)


func _make_inner_column() -> PanelContainer:
	var pc: PanelContainer = PanelContainer.new()
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = Color(0.11, 0.11, 0.10, 0.90)
	st.border_color = Color(0.32, 0.30, 0.27, 1.0)
	st.set_border_width_all(2)
	st.set_corner_radius_all(4)
	st.set_content_margin_all(10)
	pc.add_theme_stylebox_override("panel", st)
	return pc


func _make_section_header(text: String) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", Color(0.92, 0.86, 0.72))
	lbl.add_theme_color_override("font_outline_color", Color(0.06, 0.05, 0.04, 1.0))
	lbl.add_theme_constant_override("outline_size", 2)
	return lbl


func _make_card_style(selected: bool, is_wood: bool = false) -> StyleBoxFlat:
	var st: StyleBoxFlat = StyleBoxFlat.new()
	if is_wood:
		st.bg_color = Color(0.30, 0.21, 0.13, 0.96)
	elif selected:
		st.bg_color = Color(0.36, 0.28, 0.12, 0.98)
	else:
		st.bg_color = Color(0.20, 0.20, 0.18, 0.94)
	st.border_color = Color(0.96, 0.76, 0.30, 1.0) if selected else Color(0.42, 0.40, 0.36, 0.95)
	st.set_border_width_all(3 if selected else 2)
	st.set_corner_radius_all(4)
	st.set_content_margin_all(8)
	if selected:
		st.shadow_color = Color(0.95, 0.72, 0.20, 0.32)
		st.shadow_size = 8
	return st


func _make_mode_card(info: Dictionary) -> PanelContainer:
	var pc: PanelContainer = PanelContainer.new()
	pc.custom_minimum_size = Vector2(0, 82)
	pc.mouse_filter = Control.MOUSE_FILTER_STOP
	pc.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	pc.add_theme_stylebox_override("panel", _make_card_style(false))

	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(h)

	var thumb: TextureRect = TextureRect.new()
	thumb.custom_minimum_size = Vector2(92, 64)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(str(info["thumb"])):
		thumb.texture = load(str(info["thumb"]))
	h.add_child(thumb)

	var v: VBoxContainer = VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)

	var t: Label = Label.new()
	t.text = str(info["title"])
	t.add_theme_font_size_override("font_size", 14)
	t.add_theme_color_override("font_color", Color(1.0, 0.94, 0.78))
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(t)

	var sub: Label = Label.new()
	sub.text = str(info["sub"])
	sub.add_theme_font_size_override("font_size", 10)
	sub.add_theme_color_override("font_color", Color(0.84, 0.78, 0.62))
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(sub)

	var desc: Label = Label.new()
	desc.text = str(info["desc"])
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 10)
	desc.add_theme_color_override("font_color", Color(0.76, 0.76, 0.72))
	desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(desc)

	var mode_id: GameState.GameMode = info["id"] as GameState.GameMode
	pc.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_play_click()
			GameState.set_mode(mode_id)
			_refresh_selection_visuals()
	)
	return pc


func _rebuild_world_cards() -> void:
	for c in _worlds_vbox.get_children():
		c.queue_free()
	_world_cards.clear()

	# 1. Зона-01 (Пустошь)
	_add_world_card(
		GameState.WorldId.WASTELAND,
		"ЗОНА-01 (ПУСТОШЬ)",
		"Сложность: СЛОЖНО | День: 1 | Постапокалипсис",
		"Запускается вступительная кат-сцена с переходом к выживанию.",
		"res://assets/textures/ui/wasteland_thumb.jpg"
	)

	# 2. Обычный мир — Королевство KINGKRAFT
	_add_world_card(
		GameState.WorldId.KINGDOM,
		"КОРОЛЕВСТВО KINGKRAFT",
		"Сложность: НОРМАЛЬНО | Стандартная графика",
		"Обычный мир с исходным светом, материалами и замками.",
		"res://assets/textures/ui/menu_bg.jpg"
	)

	# 3. Пользовательские миры
	for cw in GameState.custom_worlds:
		var w_name: String = str(cw.get("name", "Новый мир"))
		var w_mode: int = int(cw.get("mode", 0))
		var m_lbl: String = GameState.get_mode_display_name(w_mode as GameState.GameMode)
		_add_world_card(
			GameState.WorldId.CUSTOM,
			w_name,
			"Режим: %s | День: %d" % [m_lbl, int(cw.get("day", 1))],
			"Создан: %s" % str(cw.get("created", "")),
			"res://assets/textures/ui/loading_bg.jpg"
		)

	# 4. Кнопка «+ СОЗДАТЬ НОВЫЙ МИР»
	var create_btn: Button = Button.new()
	create_btn.text = "+  СОЗДАТЬ НОВЫЙ МИР"
	create_btn.custom_minimum_size = Vector2(0, 62)
	create_btn.focus_mode = Control.FOCUS_NONE
	create_btn.add_theme_font_size_override("font_size", 16)
	create_btn.add_theme_color_override("font_color", Color(0.98, 0.90, 0.70))
	create_btn.add_theme_stylebox_override("normal", _make_card_style(false, true))
	var hover_st: StyleBoxFlat = _make_card_style(true, true)
	create_btn.add_theme_stylebox_override("hover", hover_st)
	create_btn.add_theme_stylebox_override("pressed", hover_st)
	create_btn.pressed.connect(func():
		_play_click()
		_new_world_edit.text = "Мир #%d" % (GameState.custom_worlds.size() + 1)
		_create_modal.visible = true
	)
	_worlds_vbox.add_child(create_btn)


func _add_world_card(world_id: GameState.WorldId, world_name: String, meta: String, desc: String, thumb_path: String) -> void:
	var pc: PanelContainer = PanelContainer.new()
	pc.custom_minimum_size = Vector2(0, 76)
	pc.mouse_filter = Control.MOUSE_FILTER_STOP
	pc.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	pc.add_theme_stylebox_override("panel", _make_card_style(false, true))

	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(h)

	var thumb: TextureRect = TextureRect.new()
	thumb.custom_minimum_size = Vector2(104, 58)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(thumb_path):
		thumb.texture = load(thumb_path)
	h.add_child(thumb)

	var v: VBoxContainer = VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)

	var t: Label = Label.new()
	t.text = "Мир: " + world_name
	t.add_theme_font_size_override("font_size", 14)
	t.add_theme_color_override("font_color", Color(1.0, 0.94, 0.80))
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(t)

	var m_lbl: Label = Label.new()
	m_lbl.text = meta
	m_lbl.add_theme_font_size_override("font_size", 10)
	m_lbl.add_theme_color_override("font_color", Color(0.86, 0.80, 0.66))
	m_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(m_lbl)

	var d_lbl: Label = Label.new()
	d_lbl.text = desc
	d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d_lbl.add_theme_font_size_override("font_size", 10)
	d_lbl.add_theme_color_override("font_color", Color(0.76, 0.72, 0.64))
	d_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(d_lbl)

	pc.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_play_click()
			GameState.set_world(world_id, world_name)
			_refresh_selection_visuals()
	)
	_worlds_vbox.add_child(pc)
	_world_cards.append({"panel": pc, "world_id": world_id, "name": world_name})


func _build_create_modal() -> void:
	_create_modal = ColorRect.new()
	_create_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_create_modal.color = Color(0.0, 0.0, 0.0, 0.72)
	_create_modal.visible = false
	add_child(_create_modal)

	var box: PanelContainer = PanelContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.offset_left = -210
	box.offset_right = 210
	box.offset_top = -95
	box.offset_bottom = 95
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = Color(0.16, 0.15, 0.14, 0.98)
	st.border_color = Color(0.92, 0.74, 0.30, 1.0)
	st.set_border_width_all(3)
	st.set_corner_radius_all(6)
	st.set_content_margin_all(18)
	box.add_theme_stylebox_override("panel", st)
	_create_modal.add_child(box)

	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	box.add_child(v)

	var title: Label = Label.new()
	title.text = "СОЗДАТЬ НОВЫЙ МИР"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(1.0, 0.90, 0.62))
	v.add_child(title)

	_new_world_edit = LineEdit.new()
	_new_world_edit.placeholder_text = "Название мира..."
	_new_world_edit.max_length = 28
	v.add_child(_new_world_edit)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 12)
	v.add_child(hb)

	var cancel_btn: Button = _make_action_btn("ОТМЕНА", false)
	cancel_btn.custom_minimum_size = Vector2(120, 38)
	cancel_btn.pressed.connect(func():
		_play_click()
		_create_modal.visible = false
	)
	hb.add_child(cancel_btn)

	var ok_btn: Button = _make_action_btn("СОЗДАТЬ", true)
	ok_btn.custom_minimum_size = Vector2(140, 38)
	ok_btn.pressed.connect(func():
		_play_click()
		GameState.create_custom_world(_new_world_edit.text, GameState.selected_mode)
		_create_modal.visible = false
		_rebuild_world_cards()
		_refresh_selection_visuals()
	)
	hb.add_child(ok_btn)


func _make_action_btn(label: String, is_primary: bool) -> Button:
	var btn: Button = Button.new()
	btn.text = label
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 17)
	btn.add_theme_color_override("font_color", Color(0.16, 0.10, 0.03) if is_primary else Color(0.96, 0.92, 0.84))
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = Color(0.92, 0.72, 0.24, 1.0) if is_primary else Color(0.24, 0.23, 0.21, 0.96)
	st.border_color = Color(1.0, 0.90, 0.56, 1.0) if is_primary else Color(0.56, 0.52, 0.44, 1.0)
	st.set_border_width_all(3)
	st.set_corner_radius_all(6)
	var hov: StyleBoxFlat = st.duplicate()
	hov.bg_color = st.bg_color.lightened(0.12)
	btn.add_theme_stylebox_override("normal", st)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", st)
	return btn


func _refresh_selection_visuals() -> void:
	for mode_id in _mode_cards.keys():
		var card: PanelContainer = _mode_cards[mode_id]
		card.add_theme_stylebox_override("panel", _make_card_style(mode_id == GameState.selected_mode, false))

	for entry in _world_cards:
		var pc: PanelContainer = entry["panel"]
		var is_sel: bool = (entry["world_id"] == GameState.selected_world and entry["name"] == GameState.selected_world_name)
		pc.add_theme_stylebox_override("panel", _make_card_style(is_sel, true))


func _play_click() -> void:
	if _sound_player and _sound_player.stream and GameSettings.sfx_enabled:
		_sound_player.play()


func _on_back_pressed() -> void:
	if _transitioning:
		return
	_transitioning = true
	_play_click()
	var tw: Tween = create_tween()
	tw.tween_property(_fade_rect, "color:a", 1.0, 0.30)
	tw.tween_callback(func(): get_tree().change_scene_to_file(GameState.SCENE_MAIN_MENU))


func _on_start_pressed() -> void:
	if _transitioning:
		return
	_transitioning = true
	_play_click()
	GameState.save_state()
	var target: String = GameState.get_target_scene_path()
	var tw: Tween = create_tween()
	tw.tween_property(_fade_rect, "color:a", 1.0, 0.35)
	tw.tween_callback(func(): get_tree().change_scene_to_file(target))
