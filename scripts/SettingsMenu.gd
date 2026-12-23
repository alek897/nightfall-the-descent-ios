class_name SettingsMenu
extends Control

## Меню настроек KINGCRAFT (стиль: тёмный резной камень, дерево, бронза, бирюзовые кристаллы)
## Содержит ТОЛЬКО реально существующие функции игры и использует заданный фон замка.

signal closed()
signal applied(settings: Dictionary)
signal ui_clicked()

const RENDER_DIST_OPTIONS: Array[int] = [2, 3, 4]
const SENS_OPTIONS: Array[float] = [0.7, 1.0, 1.4, 1.9]
const VOL_OPTIONS: Array[int] = [0, 25, 50, 75, 100, 125, 150]

const COL_STONE_OUTER: Color = Color(0.24, 0.23, 0.22, 0.98)
const COL_STONE_INNER: Color = Color(0.15, 0.14, 0.13, 0.96)
const COL_WOOD_TRIM: Color = Color(0.42, 0.27, 0.15, 1.0)
const COL_GOLD_TOP: Color = Color(0.92, 0.72, 0.30, 1.0)
const COL_GOLD_BG: Color = Color(0.68, 0.49, 0.18, 0.98)
const COL_CYAN: Color = Color(0.32, 0.88, 0.95, 1.0)
const COL_TEXT: Color = Color(0.96, 0.93, 0.86, 1.0)
const COL_TEXT_DIM: Color = Color(0.82, 0.78, 0.70, 0.92)

var _active_tab: int = 0 # 0: Графика, 1: Звук и музыка, 2: Управление
var _tab_buttons: Array[Button] = []
var _section_title: Label
var _rows_box: VBoxContainer
var _frame_node: Control

# Черновые значения (применяются по кнопке «ПРИМЕНИТЬ»)
var _draft_rd: int = 2
var _draft_night: bool = false
var _draft_sens: float = 1.0
var _draft_vol: int = 125
var _draft_ambient: bool = true
var _draft_sfx: bool = true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	GameSettings.ensure_loaded()
	_sync_from_saved()
	_build_ui()


func open_menu() -> void:
	GameSettings.ensure_loaded()
	_sync_from_saved()
	_active_tab = 0
	_refresh_tabs()
	_rebuild_rows()
	visible = true


func close_menu() -> void:
	visible = false
	emit_signal("closed")


func _sync_from_saved() -> void:
	_draft_rd = GameSettings.render_distance
	_draft_night = GameSettings.is_night
	_draft_sens = GameSettings.sensitivity
	_draft_vol = GameSettings.volume_pct
	_draft_ambient = GameSettings.ambient_enabled
	_draft_sfx = GameSettings.sfx_enabled


func _make_stone_box(bg: Color, border: Color, border_w: int = 2, corner: int = 4) -> StyleBoxFlat:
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
	# 1. Фон с замком и парящими островами (1-в-1 из приложенного фото)
	var bg: TextureRect = TextureRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var bg_path: String = "res://assets/textures/ui/settings_bg.jpg"
	if ResourceLoader.exists(bg_path):
		bg.texture = load(bg_path)
	add_child(bg)

	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.05, 0.05, 0.07, 0.42)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	# 2. Главная каменная рамка по центру экрана
	_frame_node = Control.new()
	_frame_node.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_frame_node.offset_left = -355
	_frame_node.offset_right = 355
	_frame_node.offset_top = -205
	_frame_node.offset_bottom = 215
	add_child(_frame_node)

	# Внешняя каменная рама
	var outer_panel: Panel = Panel.new()
	outer_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer_panel.offset_top = 26
	outer_panel.add_theme_stylebox_override("panel", _make_stone_box(COL_STONE_OUTER, Color(0.11, 0.10, 0.09, 1.0), 4, 6))
	_frame_node.add_child(outer_panel)

	# Внутренняя деревянная обводка (как на референсе)
	var wood_rim: Panel = Panel.new()
	wood_rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wood_rim.offset_left = 10
	wood_rim.offset_right = -10
	wood_rim.offset_top = 36
	wood_rim.offset_bottom = -10
	wood_rim.add_theme_stylebox_override("panel", _make_stone_box(COL_STONE_INNER, COL_WOOD_TRIM, 3, 4))
	_frame_node.add_child(wood_rim)

	# 4 бирюзовых кристалла по углам
	for corner in [Vector2(14, 40), Vector2(696, 40), Vector2(14, 406), Vector2(696, 406)]:
		var gem: Control = Control.new()
		gem.position = corner - Vector2(10, 10)
		gem.size = Vector2(20, 20)
		gem.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gem.draw.connect(func():
			var pts: PackedVector2Array = PackedVector2Array([
				Vector2(10, 1), Vector2(19, 10), Vector2(10, 19), Vector2(1, 10)
			])
			gem.draw_colored_polygon(pts, COL_CYAN)
			gem.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(0.10, 0.25, 0.30, 1.0), 1.8)
			gem.draw_circle(Vector2(10, 8), 2.5, Color(0.88, 1.0, 1.0, 0.9))
		)
		_frame_node.add_child(gem)

	# Логотип KINGCRAFT сверху над табличкой
	var logo_path: String = "res://assets/textures/ui/kingcraft_logo.png"
	if ResourceLoader.exists(logo_path):
		var logo: TextureRect = TextureRect.new()
		logo.texture = load(logo_path)
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.position = Vector2(265, -24)
		logo.size = Vector2(180, 56)
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_frame_node.add_child(logo)

	# Табличка-лента «НАСТРОЙКИ»
	var banner: Panel = Panel.new()
	banner.position = Vector2(195, 16)
	banner.size = Vector2(320, 44)
	banner.add_theme_stylebox_override("panel", _make_stone_box(Color(0.32, 0.22, 0.14, 0.98), Color(0.56, 0.54, 0.50, 1.0), 3, 6))
	_frame_node.add_child(banner)

	var title_lbl: Label = Label.new()
	title_lbl.text = "НАСТРОЙКИ"
	title_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 24)
	title_lbl.add_theme_color_override("font_color", COL_TEXT)
	title_lbl.add_theme_color_override("font_outline_color", Color(0.10, 0.06, 0.03, 1.0))
	title_lbl.add_theme_constant_override("outline_size", 5)
	banner.add_child(title_lbl)

	# 3. Левая колонка вкладок (только существующие разделы!)
	var tabs_col: VBoxContainer = VBoxContainer.new()
	tabs_col.position = Vector2(26, 76)
	tabs_col.size = Vector2(174, 240)
	tabs_col.add_theme_constant_override("separation", 8)
	_frame_node.add_child(tabs_col)

	var tab_defs: Array[String] = ["ГРАФИКА", "ЗВУК И МУЗЫКА", "УПРАВЛЕНИЕ"]
	for i in range(tab_defs.size()):
		var tb: Button = Button.new()
		tb.text = tab_defs[i]
		tb.custom_minimum_size = Vector2(174, 42)
		tb.focus_mode = Control.FOCUS_NONE
		tb.add_theme_font_size_override("font_size", 14)
		var idx_copy: int = i
		tb.pressed.connect(func():
			emit_signal("ui_clicked")
			_active_tab = idx_copy
			_refresh_tabs()
			_rebuild_rows()
		)
		tabs_col.add_child(tb)
		_tab_buttons.append(tb)

	# Разделительная вертикальная линия
	var v_div: ColorRect = ColorRect.new()
	v_div.position = Vector2(212, 72)
	v_div.size = Vector2(2, 276)
	v_div.color = Color(0.38, 0.34, 0.28, 0.85)
	_frame_node.add_child(v_div)

	# 4. Правая область настроек
	var right_panel: Panel = Panel.new()
	right_panel.position = Vector2(226, 72)
	right_panel.size = Vector2(458, 276)
	right_panel.add_theme_stylebox_override("panel", _make_stone_box(Color(0.11, 0.10, 0.10, 0.88), Color(0.32, 0.29, 0.25, 0.90), 2, 4))
	_frame_node.add_child(right_panel)

	_section_title = Label.new()
	_section_title.position = Vector2(18, 12)
	_section_title.size = Vector2(420, 26)
	_section_title.add_theme_font_size_override("font_size", 17)
	_section_title.add_theme_color_override("font_color", COL_GOLD_TOP)
	right_panel.add_child(_section_title)

	var h_div: ColorRect = ColorRect.new()
	h_div.position = Vector2(16, 40)
	h_div.size = Vector2(426, 1)
	h_div.color = Color(0.45, 0.38, 0.28, 0.55)
	right_panel.add_child(h_div)

	_rows_box = VBoxContainer.new()
	_rows_box.position = Vector2(18, 54)
	_rows_box.size = Vector2(422, 206)
	_rows_box.add_theme_constant_override("separation", 12)
	right_panel.add_child(_rows_box)

	# 5. Нижние кнопки: НАЗАД | СБРОСИТЬ | ПРИМЕНИТЬ
	var back_btn: Button = _make_footer_btn("НАЗАД", Color(0.28, 0.26, 0.25, 0.96), Color(0.50, 0.46, 0.40, 1.0), COL_TEXT)
	back_btn.position = Vector2(36, 360)
	back_btn.size = Vector2(142, 38)
	back_btn.pressed.connect(func():
		emit_signal("ui_clicked")
		close_menu()
	)
	_frame_node.add_child(back_btn)

	var reset_btn: Button = _make_footer_btn("СБРОСИТЬ", Color(0.28, 0.26, 0.25, 0.96), Color(0.50, 0.46, 0.40, 1.0), COL_TEXT)
	reset_btn.position = Vector2(414, 360)
	reset_btn.size = Vector2(126, 38)
	reset_btn.pressed.connect(func():
		emit_signal("ui_clicked")
		_draft_rd = GameSettings.DEFAULT_RENDER_DIST
		_draft_night = GameSettings.DEFAULT_IS_NIGHT
		_draft_sens = GameSettings.DEFAULT_SENSITIVITY
		_draft_vol = GameSettings.DEFAULT_VOLUME_PCT
		_draft_ambient = GameSettings.DEFAULT_AMBIENT_ON
		_draft_sfx = GameSettings.DEFAULT_SFX_ON
		_rebuild_rows()
	)
	_frame_node.add_child(reset_btn)

	var apply_btn: Button = _make_footer_btn("ПРИМЕНИТЬ", COL_GOLD_BG, COL_GOLD_TOP, Color(0.14, 0.08, 0.02, 1.0))
	apply_btn.position = Vector2(548, 360)
	apply_btn.size = Vector2(136, 38)
	apply_btn.pressed.connect(_on_apply_pressed)
	_frame_node.add_child(apply_btn)

	_refresh_tabs()
	_rebuild_rows()


func _make_footer_btn(txt: String, bg: Color, border: Color, font_col: Color) -> Button:
	var btn: Button = Button.new()
	btn.text = txt
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_color_override("font_color", font_col)
	var st: StyleBoxFlat = _make_stone_box(bg, border, 2, 4)
	btn.add_theme_stylebox_override("normal", st)
	var hv: StyleBoxFlat = st.duplicate()
	hv.border_color = COL_CYAN
	btn.add_theme_stylebox_override("hover", hv)
	btn.add_theme_stylebox_override("pressed", hv)
	return btn


func _refresh_tabs() -> void:
	for i in range(_tab_buttons.size()):
		var b: Button = _tab_buttons[i]
		var active: bool = (i == _active_tab)
		var st: StyleBoxFlat = _make_stone_box(
			COL_GOLD_BG if active else Color(0.24, 0.22, 0.21, 0.94),
			COL_CYAN if active else Color(0.42, 0.39, 0.35, 0.95),
			2, 4
		)
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_stylebox_override("hover", st)
		b.add_theme_stylebox_override("pressed", st)
		b.add_theme_color_override("font_color", Color(1.0, 0.98, 0.92) if active else COL_TEXT_DIM)


func _rebuild_rows() -> void:
	for ch in _rows_box.get_children():
		ch.queue_free()

	match _active_tab:
		0:
			_section_title.text = "ГРАФИКА"
			_add_stepper_row("Дальность прорисовки", "%d чанка" % _draft_rd, func(dir: int):
				var idx: int = RENDER_DIST_OPTIONS.find(_draft_rd)
				if idx < 0: idx = 0
				idx = (idx + dir + RENDER_DIST_OPTIONS.size()) % RENDER_DIST_OPTIONS.size()
				_draft_rd = RENDER_DIST_OPTIONS[idx]
				_rebuild_rows()
			)
			_add_stepper_row("Время суток", "НОЧЬ" if _draft_night else "ДЕНЬ", func(_dir: int):
				_draft_night = not _draft_night
				_rebuild_rows()
			)
		1:
			_section_title.text = "ЗВУК И МУЗЫКА"
			_add_stepper_row("Громкость (динамик)", "%d%%" % _draft_vol, func(dir: int):
				var idx: int = VOL_OPTIONS.find(_draft_vol)
				if idx < 0: idx = 5
				idx = clampi(idx + dir, 0, VOL_OPTIONS.size() - 1)
				_draft_vol = VOL_OPTIONS[idx]
				GameSettings.volume_pct = _draft_vol
				GameSettings.apply_audio_bus()
				_rebuild_rows()
			)
			_add_stepper_row("Фоновые звуки", "ВКЛ" if _draft_ambient else "ВЫКЛ", func(_dir: int):
				_draft_ambient = not _draft_ambient
				_rebuild_rows()
			)
			_add_stepper_row("Звуковые эффекты", "ВКЛ" if _draft_sfx else "ВЫКЛ", func(_dir: int):
				_draft_sfx = not _draft_sfx
				_rebuild_rows()
			)
		2:
			_section_title.text = "УПРАВЛЕНИЕ"
			_add_stepper_row("Чувствительность камеры", "%.1f" % _draft_sens, func(dir: int):
				var idx: int = SENS_OPTIONS.find(_draft_sens)
				if idx < 0: idx = 1
				idx = clampi(idx + dir, 0, SENS_OPTIONS.size() - 1)
				_draft_sens = SENS_OPTIONS[idx]
				_rebuild_rows()
			)


func _add_stepper_row(label_text: String, value_text: String, on_step: Callable) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.custom_minimum_size = Vector2(422, 34)
	row.add_theme_constant_override("separation", 6)
	_rows_box.add_child(row)

	var lbl: Label = Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", COL_TEXT)
	row.add_child(lbl)

	var prev_btn: Button = _make_arrow_btn("<")
	prev_btn.pressed.connect(func():
		emit_signal("ui_clicked")
		on_step.call(-1)
	)
	row.add_child(prev_btn)

	var val_panel: PanelContainer = PanelContainer.new()
	val_panel.custom_minimum_size = Vector2(142, 30)
	val_panel.add_theme_stylebox_override("panel", _make_stone_box(Color(0.08, 0.08, 0.08, 0.95), Color(0.42, 0.39, 0.34, 0.9), 1, 3))
	var val_lbl: Label = Label.new()
	val_lbl.text = value_text
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	val_lbl.add_theme_font_size_override("font_size", 13)
	val_lbl.add_theme_color_override("font_color", COL_TEXT)
	val_panel.add_child(val_lbl)
	row.add_child(val_panel)

	var next_btn: Button = _make_arrow_btn(">")
	next_btn.pressed.connect(func():
		emit_signal("ui_clicked")
		on_step.call(1)
	)
	row.add_child(next_btn)


func _make_arrow_btn(sym: String) -> Button:
	var btn: Button = Button.new()
	btn.text = sym
	btn.custom_minimum_size = Vector2(28, 30)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_color_override("font_color", COL_TEXT)
	var st: StyleBoxFlat = _make_stone_box(Color(0.22, 0.21, 0.20, 0.96), Color(0.48, 0.44, 0.38, 1.0), 1, 3)
	btn.add_theme_stylebox_override("normal", st)
	var hv: StyleBoxFlat = st.duplicate()
	hv.border_color = COL_GOLD_TOP
	btn.add_theme_stylebox_override("hover", hv)
	btn.add_theme_stylebox_override("pressed", hv)
	return btn


func _on_apply_pressed() -> void:
	emit_signal("ui_clicked")
	GameSettings.render_distance = _draft_rd
	GameSettings.is_night = _draft_night
	GameSettings.sensitivity = _draft_sens
	GameSettings.volume_pct = _draft_vol
	GameSettings.ambient_enabled = _draft_ambient
	GameSettings.sfx_enabled = _draft_sfx
	GameSettings.apply_audio_bus()
	GameSettings.save()
	emit_signal("applied", {
		"render_distance": _draft_rd,
		"is_night": _draft_night,
		"sensitivity": _draft_sens,
		"volume_pct": _draft_vol,
		"ambient_enabled": _draft_ambient,
		"sfx_enabled": _draft_sfx,
	})
	close_menu()
