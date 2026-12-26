extends Control

## Главное меню CRIMINAL RUSSIAN X MOBILE 1в1 по референсу.
## Каждая картинка под текстом игровых режимов вынесена в ОТДЕЛЬНЫЙ файл и ОТДЕЛЬНЫЙ TextureRect,
## чтобы в будущем её можно было заменить простым перезаписыванием файла в assets/textures/menu_cards/.

const SETTINGS_SCENE := "res://scenes/Settings.tscn"
const SHOP_SCENE := "res://scenes/Shop.tscn"
const GAME_SCENE := "res://scenes/Game.tscn"
const CITY_SCENE := "res://scenes/City.tscn"

const MENU_BG_PATH := "res://assets/textures/menu_bg.jpg"

# Отдельные пути к картинкам-объектам режимов (заменяй любые файлы без правки кода)
const CARD_STORY_TEX := "res://assets/textures/menu_cards/card_story.jpg"
const CARD_APOCALYPSE_TEX := "res://assets/textures/menu_cards/card_apocalypse.jpg"
const CARD_ACTIVITIES_TEX := "res://assets/textures/menu_cards/card_activities.jpg"
const CARD_LOAD_TEX := "res://assets/textures/menu_cards/card_load.jpg"
const CARD_SETTINGS_TEX := "res://assets/textures/menu_cards/card_settings.jpg"

var _fade_overlay: ColorRect
var _toast_panel: PanelContainer
var _toast_label: Label
var _toast_tween: Tween
var _clock_lbl: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_build_dark_vignette()
	_build_top_bar()
	_build_cards_grid()
	_build_bottom_nav()
	_build_toast()
	_build_fade_in()

func _process(_delta: float) -> void:
	if _clock_lbl != null:
		var t := Time.get_time_dict_from_system()
		_clock_lbl.text = "%02d:%02d" % [int(t["hour"]), int(t["minute"])]

func _build_background() -> void:
	var bg := ParallaxBackgroundController.new()
	bg.name = "ParallaxBackground"
	bg.background_texture = load(MENU_BG_PATH) as Texture2D
	bg.is_settings_mode = false
	bg.max_shift_px = 18.0
	bg.idle_drift_px = 6.0
	add_child(bg)

func _build_dark_vignette() -> void:
	var vig := ColorRect.new()
	vig.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vig.color = Color(0.05, 0.05, 0.09, 0.42)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vig)

func _build_top_bar() -> void:
	# Верхняя строка: логотип слева, табы по центру, статус-бар и настройки справа
	var top := Control.new()
	top.name = "TopHeader"
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_bottom = 148
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)

	# --- ЛОГОТИП CRIMINAL RUSSIAN X MOBILE ---
	var logo_wrap := HBoxContainer.new()
	logo_wrap.set_anchors_preset(Control.PRESET_TOP_LEFT)
	logo_wrap.offset_left = 44
	logo_wrap.offset_top = 18
	logo_wrap.add_theme_constant_override("separation", 6)
	logo_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(logo_wrap)

	var text_col := VBoxContainer.new()
	text_col.alignment = BoxContainer.ALIGNMENT_CENTER
	text_col.add_theme_constant_override("separation", -8)
	logo_wrap.add_child(text_col)

	var crim_lbl := Label.new()
	crim_lbl.text = "CRIMINAL"
	crim_lbl.add_theme_font_size_override("font_size", 32)
	crim_lbl.add_theme_color_override("font_color", Color(0.98, 0.98, 1.0, 1.0))
	crim_lbl.add_theme_color_override("font_outline_color", Color(0.10, 0.04, 0.14, 1.0))
	crim_lbl.add_theme_constant_override("outline_size", 6)
	text_col.add_child(crim_lbl)

	var rus_lbl := Label.new()
	rus_lbl.text = "RUSSIAN"
	rus_lbl.add_theme_font_size_override("font_size", 36)
	rus_lbl.add_theme_color_override("font_color", Color(0.96, 0.78, 0.42, 1.0))
	rus_lbl.add_theme_color_override("font_outline_color", Color(0.14, 0.05, 0.10, 1.0))
	rus_lbl.add_theme_constant_override("outline_size", 6)
	text_col.add_child(rus_lbl)

	var mob_panel := PanelContainer.new()
	mob_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	mob_panel.add_theme_stylebox_override("panel", _make_box(Color(0.12, 0.08, 0.06, 0.90), Color(0.96, 0.72, 0.30, 0.95), 4, 1, 8, 2))
	var mob_lbl := Label.new()
	mob_lbl.text = "MOBILE"
	mob_lbl.add_theme_font_size_override("font_size", 11)
	mob_lbl.add_theme_color_override("font_color", Color(0.98, 0.88, 0.62, 1.0))
	mob_panel.add_child(mob_lbl)
	text_col.add_child(mob_panel)

	var x_lbl := Label.new()
	x_lbl.text = "X"
	x_lbl.add_theme_font_size_override("font_size", 94)
	x_lbl.add_theme_color_override("font_color", Color(0.98, 0.24, 0.36, 1.0))
	x_lbl.add_theme_color_override("font_outline_color", Color(1.0, 0.72, 0.46, 0.95))
	x_lbl.add_theme_constant_override("outline_size", 5)
	x_lbl.add_theme_color_override("font_shadow_color", Color(0.95, 0.14, 0.34, 0.85))
	x_lbl.add_theme_constant_override("shadow_outline_size", 12)
	logo_wrap.add_child(x_lbl)

	# --- Табы вверху рядом с логотипом: STORY | APOCALYPSE | SETTINGS ---
	var top_tabs := HBoxContainer.new()
	top_tabs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	top_tabs.offset_left = 416
	top_tabs.offset_top = 104
	top_tabs.add_theme_constant_override("separation", 18)
	top.add_child(top_tabs)

	top_tabs.add_child(_make_top_tab("STORY", true, func(): _fade_to(GAME_SCENE)))
	top_tabs.add_child(_make_pipe())
	top_tabs.add_child(_make_top_tab("APOCALYPSE", false, func(): _fade_to(CITY_SCENE)))
	top_tabs.add_child(_make_pipe())
	top_tabs.add_child(_make_top_tab("SETTINGS", false, func(): _fade_to(SETTINGS_SCENE)))

	# --- Правый верхний статус-бар ---
	var sys := HBoxContainer.new()
	sys.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	sys.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	sys.offset_right = -34
	sys.offset_top = 24
	sys.add_theme_constant_override("separation", 12)
	top.add_child(sys)

	var bat := VectorIcon.new()
	bat.icon_type = VectorIcon.IconType.BATTERY
	bat.custom_minimum_size = Vector2(24, 18)
	bat.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sys.add_child(bat)

	var sig := VectorIcon.new()
	sig.icon_type = VectorIcon.IconType.SIGNAL
	sig.custom_minimum_size = Vector2(20, 18)
	sig.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sys.add_child(sig)

	_clock_lbl = Label.new()
	_clock_lbl.text = "12:45"
	_clock_lbl.add_theme_font_size_override("font_size", 18)
	_clock_lbl.add_theme_color_override("font_color", Color(0.98, 0.98, 1.0, 0.95))
	sys.add_child(_clock_lbl)

	var gear_btn := Button.new()
	gear_btn.custom_minimum_size = Vector2(38, 38)
	gear_btn.focus_mode = Control.FOCUS_NONE
	gear_btn.add_theme_stylebox_override("normal", _make_box(Color(0.14, 0.14, 0.20, 0.72), Color(1, 1, 1, 0.22), 19, 1, 0, 0))
	gear_btn.pressed.connect(func(): _fade_to(SETTINGS_SCENE))
	sys.add_child(gear_btn)
	var gear_ic := VectorIcon.new()
	gear_ic.icon_type = VectorIcon.IconType.GEAR
	gear_ic.custom_minimum_size = Vector2(20, 20)
	gear_ic.position = Vector2(9, 9)
	gear_btn.add_child(gear_ic)

	# Жёлтый бейдж R★ справа под статус-баром
	var r_badge := PanelContainer.new()
	r_badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	r_badge.offset_right = -36
	r_badge.offset_left = -82
	r_badge.offset_top = 86
	r_badge.offset_bottom = 132
	r_badge.add_theme_stylebox_override("panel", _make_box(Color(1.0, 0.74, 0.12, 1.0), Color(1.0, 0.92, 0.56, 0.95), 8, 2, 0, 0))
	top.add_child(r_badge)
	var r_lbl := Label.new()
	r_lbl.text = "R★"
	r_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	r_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	r_lbl.add_theme_font_size_override("font_size", 22)
	r_lbl.add_theme_color_override("font_color", Color(0.08, 0.06, 0.04, 1.0))
	r_badge.add_child(r_lbl)

func _build_cards_grid() -> void:
	var grid := HBoxContainer.new()
	grid.name = "ModeCardsGrid"
	grid.set_anchors_preset(Control.PRESET_FULL_RECT)
	grid.offset_left = 40
	grid.offset_right = -36
	grid.offset_top = 156
	grid.offset_bottom = -84
	grid.add_theme_constant_override("separation", 16)
	add_child(grid)

	# --- КОЛОНКА 1: Большая карточка STORY MODE ---
	var story_card := _make_mode_card(
		"Card_Story", "CardImage_Story", CARD_STORY_TEX,
		"STORY MODE", "", true,
		func(): _fade_to(GAME_SCENE),
		"CONTINUE STORY"
	)
	story_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	story_card.size_flags_stretch_ratio = 1.85
	grid.add_child(story_card)

	# --- КОЛОНКА 2: APOCALYPSE + ACTIVITIES & CHALLENGES ---
	var col2 := VBoxContainer.new()
	col2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col2.size_flags_stretch_ratio = 1.0
	col2.add_theme_constant_override("separation", 14)
	grid.add_child(col2)

	var apoc_card := _make_mode_card(
		"Card_Apocalypse", "CardImage_Apocalypse", CARD_APOCALYPSE_TEX,
		"APOCALYPSE", "PLAY APOCALYPSE", false,
		func(): _fade_to(CITY_SCENE)
	)
	apoc_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	apoc_card.size_flags_stretch_ratio = 1.5
	col2.add_child(apoc_card)

	var act_card := _make_mode_card(
		"Card_Activities", "CardImage_Activities", CARD_ACTIVITIES_TEX,
		"ACTIVITIES & CHALLENGES", "", false,
		func(): _show_toast("Задания и испытания скоро будут доступны")
	)
	act_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	act_card.size_flags_stretch_ratio = 1.0
	col2.add_child(act_card)

	# --- КОЛОНКА 3: LOAD GAME / PROGRESS + SETTINGS & CONTROLS ---
	var col3 := VBoxContainer.new()
	col3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col3.size_flags_stretch_ratio = 0.92
	col3.add_theme_constant_override("separation", 14)
	grid.add_child(col3)

	var load_card := _make_mode_card(
		"Card_Load", "CardImage_Load", CARD_LOAD_TEX,
		"LOAD GAME / PROGRESS", "", false,
		func(): _show_toast("Сохранение: " + SettingsManager.format_rubles(SettingsManager.player_money))
	)
	load_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	load_card.size_flags_stretch_ratio = 0.9
	col3.add_child(load_card)

	var set_card := _make_mode_card(
		"Card_Settings", "CardImage_Settings", CARD_SETTINGS_TEX,
		"SETTINGS & CONTROLS", "", false,
		func(): _fade_to(SETTINGS_SCENE)
	)
	set_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	set_card.size_flags_stretch_ratio = 1.25
	col3.add_child(set_card)

## Создаёт карточку режима с ОТДЕЛЬНЫМ объектом TextureRect под текстом для лёгкой замены картинки.
func _make_mode_card(
	card_name: String, img_node_name: String, tex_path: String,
	title_text: String, sub_text: String, is_featured: bool,
	on_press: Callable, cta_text: String = ""
) -> Control:
	var frame := PanelContainer.new()
	frame.name = card_name
	frame.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	var border_col := Color(0.98, 0.78, 0.36, 0.98) if is_featured else Color(1.0, 1.0, 1.0, 0.24)
	frame.add_theme_stylebox_override("panel", _make_box(Color(0.08, 0.08, 0.12, 0.88), border_col, 14, 3 if is_featured else 1, 0, 0))

	# Отдельный объект картинки-фона под текстом
	var img := TextureRect.new()
	img.name = img_node_name
	img.texture = load(tex_path) as Texture2D
	img.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(img)

	# Мягкий тёмный низ под читаемость текста
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	shade.offset_top = -125 if is_featured else -74
	shade.color = Color(0.03, 0.03, 0.06, 0.56)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(shade)

	# Текст и кнопка поверх отдельной картинки
	var text_box := VBoxContainer.new()
	text_box.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	text_box.offset_left = 18
	text_box.offset_right = -18
	text_box.offset_bottom = -16
	text_box.offset_top = -108 if is_featured else -64
	text_box.alignment = BoxContainer.ALIGNMENT_END
	text_box.add_theme_constant_override("separation", 6)
	text_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(text_box)

	var t_lbl := Label.new()
	t_lbl.text = title_text
	t_lbl.add_theme_font_size_override("font_size", 24 if is_featured else 16)
	t_lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 1.0))
	t_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	t_lbl.add_theme_constant_override("shadow_offset_y", 2)
	text_box.add_child(t_lbl)

	if sub_text != "":
		var s_lbl := Label.new()
		s_lbl.text = sub_text
		s_lbl.add_theme_font_size_override("font_size", 12)
		s_lbl.add_theme_color_override("font_color", Color(0.98, 0.78, 0.34, 0.96))
		text_box.add_child(s_lbl)

	if cta_text != "":
		var cta := PanelContainer.new()
		cta.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		cta.add_theme_stylebox_override("panel", _make_box(Color(0.94, 0.74, 0.32, 1.0), Color(1.0, 0.90, 0.62, 0.95), 8, 1, 18, 8))
		var cl := Label.new()
		cl.text = cta_text
		cl.add_theme_font_size_override("font_size", 14)
		cl.add_theme_color_override("font_color", Color(0.08, 0.06, 0.04, 1.0))
		cta.add_child(cl)
		text_box.add_child(cta)

	# Прозрачная кнопка-хитбокс на всю карточку
	var hit := Button.new()
	hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hit.focus_mode = Control.FOCUS_NONE
	hit.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	hit.add_theme_stylebox_override("hover", _make_box(Color(1, 1, 1, 0.08), Color(1, 0.85, 0.45, 0.65), 14, 2, 0, 0))
	hit.add_theme_stylebox_override("pressed", _make_box(Color(0, 0, 0, 0.16), Color(1, 0.85, 0.45, 0.95), 14, 2, 0, 0))
	hit.pressed.connect(on_press)
	frame.add_child(hit)

	return frame

func _build_bottom_nav() -> void:
	var bar_bg := PanelContainer.new()
	bar_bg.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar_bg.offset_top = -62
	bar_bg.add_theme_stylebox_override("panel", _make_box(Color(0.06, 0.06, 0.10, 0.90), Color(1, 1, 1, 0.12), 0, 1, 0, 0))
	add_child(bar_bg)

	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 24
	row.offset_right = -24
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 28)
	bar_bg.add_child(row)

	row.add_child(_make_nav_btn("STORY", true, func(): _fade_to(GAME_SCENE)))
	row.add_child(_make_nav_btn("APOCALYPSE", false, func(): _fade_to(CITY_SCENE)))
	row.add_child(_make_nav_btn("STORE", false, func(): _fade_to(SHOP_SCENE)))
	row.add_child(_make_nav_btn("SOCIAL CLUB", false, func(): _show_toast("Профиль: " + SettingsManager.format_rubles(SettingsManager.player_money))))
	row.add_child(_make_nav_btn("OPTIONS", false, func(): _fade_to(SETTINGS_SCENE)))

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)

	row.add_child(_make_nav_btn("TAP TO PLAY", false, func(): _fade_to(GAME_SCENE)))

func _make_nav_btn(txt: String, active: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(118, 56)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", Color(1, 1, 1, 1) if active else Color(0.76, 0.78, 0.86, 0.82))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.95, 0.74, 0.30, 0.18) if active else Color(0, 0, 0, 0)
	sb.border_color = Color(0.98, 0.78, 0.34, 1.0)
	sb.border_width_top = 3 if active else 0
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", _make_box(Color(1, 1, 1, 0.10), Color(0.98, 0.78, 0.34, 0.7), 6, 1, 0, 0))
	b.pressed.connect(cb)
	return b

func _make_top_tab(txt: String, active: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", Color(1, 1, 1, 1) if active else Color(0.78, 0.80, 0.88, 0.72))
	b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	b.pressed.connect(cb)
	return b

func _make_pipe() -> Label:
	var l := Label.new()
	l.text = "|"
	l.add_theme_font_size_override("font_size", 16)
	l.add_theme_color_override("font_color", Color(1, 1, 1, 0.30))
	return l

func _make_box(bg: Color, border: Color, radius: int, bw: int, pad_x: int, pad_y: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb

func _build_toast() -> void:
	_toast_panel = PanelContainer.new()
	_toast_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_toast_panel.offset_right = -28
	_toast_panel.offset_left = -380
	_toast_panel.offset_bottom = -76
	_toast_panel.offset_top = -124
	_toast_panel.modulate.a = 0.0
	_toast_panel.add_theme_stylebox_override("panel", _make_box(Color(0.10, 0.10, 0.16, 0.90), Color(0.96, 0.76, 0.36, 0.85), 10, 1, 12, 6))
	add_child(_toast_panel)
	_toast_label = Label.new()
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 14)
	_toast_panel.add_child(_toast_label)

func _show_toast(msg: String) -> void:
	AudioManager.play_notification()
	_toast_label.text = msg
	if _toast_tween and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast_panel, "modulate:a", 1.0, 0.16)
	_toast_tween.tween_interval(2.0)
	_toast_tween.tween_property(_toast_panel, "modulate:a", 0.0, 0.32)

func _build_fade_in() -> void:
	_fade_overlay = ColorRect.new()
	_fade_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_overlay.color = Color(0.05, 0.05, 0.09, 1.0)
	_fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade_overlay)
	create_tween().tween_property(_fade_overlay, "modulate:a", 0.0, 0.22)

func _fade_to(scene_path: String) -> void:
	AudioManager.play_ui_apply()
	var tw := create_tween()
	tw.tween_property(_fade_overlay, "modulate:a", 1.0, 0.16)
	tw.tween_callback(func():
		get_tree().change_scene_to_file(scene_path)
	)
