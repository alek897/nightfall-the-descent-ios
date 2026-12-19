extends Control

## New York Crimes — 1-to-1 Rockstar / GTA V iOS Launcher Main Menu
## Layout, palette (#050507 rail, #FFA600 amber, crisp white bold type,
## golden sunset backdrop, horizontal mode carousel with badges & arrows,
## and smooth Mods / Data / Settings tabs).

const AMBER := Color(1.0, 0.65, 0.0, 1.0)
const BG_RAIL := Color(0.02, 0.02, 0.03, 1.0)
const CARD_DARK := Color(0.08, 0.085, 0.10, 0.90)
const TEXT_MUTED := Color(0.60, 0.62, 0.66, 1.0)

const MODES := [
	{
		"id": "house1",
		"short": "ДОМ #1",
		"title": "Апартаменты • Колонка и ТВ",
		"tag": "АКТИВНО",
		"tag_type": "amber",
		"image": "res://assets/textures/menu/card_house1.jpg",
		"scene": "res://scenes/LivingRoom.tscn",
	},
	{
		"id": "horror",
		"short": "RE4",
		"title": "Хэллоуин • Деревня и босс",
		"tag": "РЕКОМЕНДУЕМ",
		"tag_type": "white",
		"image": "res://assets/textures/menu/card_horror.jpg",
		"scene": "res://scenes/HorrorVillage.tscn",
	},
	{
		"id": "auto",
		"short": "АВТО",
		"title": "Ford F-150 Raptor • Полигон",
		"tag": "",
		"tag_type": "",
		"image": "res://assets/textures/menu/card_auto.jpg",
		"scene": "res://scenes/TestPolygon.tscn",
	},
	{
		"id": "npc",
		"short": "NPC",
		"title": "Военный • M4A4 и стрельба",
		"tag": "",
		"tag_type": "",
		"image": "res://assets/textures/menu/card_npc.jpg",
		"scene": "res://scenes/NpcPolygon.tscn",
	},
	{
		"id": "sweet",
		"short": "SWEET",
		"title": "Дом Sweet • Интерьер HD",
		"tag": "",
		"tag_type": "",
		"image": "res://assets/textures/menu/card_sweet.jpg",
		"scene": "res://scenes/SweetHouse.tscn",
	},
	{
		"id": "store",
		"short": "24/7",
		"title": "Магазин • Интерьер GTA 5",
		"tag": "",
		"tag_type": "",
		"image": "res://assets/textures/menu/card_store.jpg",
		"scene": "res://scenes/GtaStore.tscn",
	},
]

const MOD_ITEMS := [
	{"name": "Ford F-150 Raptor", "cat": "АВТО", "desc": "Пикап с физикой, дверями, фарами и звуком двигателя.", "size": "23 MB"},
	{"name": "Spiky Boss (RE4)", "cat": "ПЕРСОНАЖИ", "desc": "Монстр с ходьбой, бегом, 4 атаками и 4 стадиями смерти.", "size": "7.9 MB"},
	{"name": "RE4 Village Map", "cat": "МИР", "desc": "Хэллоуинская деревня с туманом, стенами и звуками.", "size": "7.7 MB"},
	{"name": "M4A4 Rifle (CS2)", "cat": "ОРУЖИЕ", "desc": "Замена SG у Джейсона и военного + трассеры и перезарядка.", "size": "6.7 MB"},
	{"name": "Колонка Hi-Fi (5 треков)", "cat": "ЗВУК", "desc": "Глубокий бас EQ, реверберация, FFT-пульс и LED.", "size": "21 MB"},
	{"name": "Дом Sweet HD", "cat": "МИР", "desc": "Улучшенные 2x текстуры, сон на кровати и места для посадки.", "size": "7.6 MB"},
]

var ambient_player: AudioStreamPlayer = null
var sfx_select: AudioStreamPlayer = null
var sfx_play: AudioStreamPlayer = null
var sfx_back: AudioStreamPlayer = null

var _bg_tex: TextureRect = null
var _bg_veil: ColorRect = null
var _fade_overlay: ColorRect = null
var _content_pages: Array[Control] = []
var _top_tab_btns: Array[Button] = []
var _rail_bars: Array[ColorRect] = []
var _mode_cards: Array[Control] = []
var _mode_borders: Array[StyleBoxFlat] = []
var _mode_badges: Array[PanelContainer] = []
var _carousel: ScrollContainer = null
var _btn_play: Button = null
var _lbl_sub_cta: Label = null

var _selected_mode := 0
var _active_tab := 0
var _settings_sub := 0
var _mods_filter := "ВСЕ"
var _mods_grid: GridContainer = null
var _settings_right: VBoxContainer = null
var _settings_sub_bars: Array[ColorRect] = []
var _settings_sub_btns: Array[Button] = []

var _launching := false
var _bg_time := 0.0

func _ready() -> void:
	GameSettings.apply_all()
	_setup_audio()
	_build_root_ui()
	_select_tab(0, false)
	_select_mode(0, false)
	# Smooth intro fade-in (starts semi-translucent so it never traps screen black)
	_fade_overlay.color.a = 0.35
	var tw := create_tween()
	tw.tween_property(_fade_overlay, "color:a", 0.0, 0.35)

func _setup_audio() -> void:
	# Music (supports MainMenu.tscn AmbientPlayer OR creates one cleanly)
	ambient_player = get_node_or_null("AmbientPlayer") as AudioStreamPlayer
	if ambient_player == null:
		ambient_player = AudioStreamPlayer.new()
		ambient_player.name = "AmbientPlayer"
		add_child(ambient_player)
	if ResourceLoader.exists("res://assets/audio/menu_music.mp3"):
		var s: AudioStream = load("res://assets/audio/menu_music.mp3")
		if s is AudioStreamMP3:
			(s as AudioStreamMP3).loop = true
		ambient_player.stream = s
		ambient_player.volume_db = -6.0
		ambient_player.play()

	sfx_select = _mk_sfx("res://assets/audio/ui_select.wav", -6.0)
	sfx_play = _mk_sfx("res://assets/audio/ui_play_start.wav", -4.0)
	sfx_back = _mk_sfx("res://assets/audio/ui_back.wav", -6.0)

func _mk_sfx(path: String, vol: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	if ResourceLoader.exists(path):
		p.stream = load(path)
	p.volume_db = vol
	add_child(p)
	return p

func _box(bg: Color, bd: Color = Color(0, 0, 0, 0), bw: int = 0, rad: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = bd
	sb.border_width_left = bw; sb.border_width_right = bw
	sb.border_width_top = bw; sb.border_width_bottom = bw
	sb.corner_radius_top_left = rad; sb.corner_radius_top_right = rad
	sb.corner_radius_bottom_left = rad; sb.corner_radius_bottom_right = rad
	return sb

func _build_root_ui() -> void:
	# Hide any legacy children from MainMenu.tscn so our 1-to-1 launcher owns the viewport
	for ch in get_children():
		if ch is CanvasItem and ch != ambient_player:
			(ch as CanvasItem).visible = false

	# 1. Golden Sunset Full-Bleed Background
	_bg_tex = TextureRect.new()
	_bg_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_tex.pivot_offset = Vector2(480, 270)
	if ResourceLoader.exists("res://assets/textures/menu/bg_sunset.jpg"):
		_bg_tex.texture = load("res://assets/textures/menu/bg_sunset.jpg")
	elif ResourceLoader.exists("res://assets/textures/menu_bg.jpg"):
		_bg_tex.texture = load("res://assets/textures/menu_bg.jpg")
	add_child(_bg_tex)

	# 2. Dynamic Dark Veil (warm-clear on GAMES, deep dark on MODS/DATA/SETTINGS)
	_bg_veil = ColorRect.new()
	_bg_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_veil.color = Color(0.03, 0.025, 0.02, 0.22)
	_bg_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg_veil)

	# Subtle warm left gradient for logo legibility
	var left_grad := ColorRect.new()
	left_grad.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left_grad.offset_left = 58
	left_grad.offset_right = 340
	left_grad.color = Color(0.02, 0.02, 0.02, 0.28)
	left_grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(left_grad)

	# 3. Black Left Sidebar Rail (58px wide — exact 1:1 match!)
	_build_sidebar_rail()

	# 4. Top Right Navigation Tabs (ИГРЫ | МОДЫ | ДАННЫЕ | НАСТРОЙКИ + Circle Badge)
	_build_top_bar()

	# 5. Four Content Pages
	var p_games := _build_games_page()
	var p_mods := _build_mods_page()
	var p_data := _build_data_page()
	var p_settings := _build_settings_page()
	for p in [p_games, p_mods, p_data, p_settings]:
		add_child(p)
		_content_pages.append(p)

	# 6. Fade Overlay
	_fade_overlay = ColorRect.new()
	_fade_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_overlay.color = Color(0, 0, 0, 0)
	_fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade_overlay)

func _build_sidebar_rail() -> void:
	var rail := Panel.new()
	rail.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	rail.offset_right = 58
	rail.add_theme_stylebox_override("panel", _box(BG_RAIL, Color(0, 0, 0, 0), 0, 0))
	add_child(rail)

	# Top Amber-Gold Square Logo (exact Rockstar-style icon -> K★)
	var logo_bg := Panel.new()
	logo_bg.position = Vector2(11, 14)
	logo_bg.size = Vector2(36, 36)
	logo_bg.add_theme_stylebox_override("panel", _box(AMBER, Color(1, 0.88, 0.55, 0.6), 1, 7))
	rail.add_child(logo_bg)

	var logo_lbl := Label.new()
	logo_lbl.text = "N★"
	logo_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	logo_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	logo_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	logo_lbl.add_theme_font_size_override("font_size", 16)
	logo_lbl.add_theme_color_override("font_color", Color(0.05, 0.05, 0.06))
	logo_bg.add_child(logo_lbl)

	# 3 Stacked Mode Badges with vertical amber active bar
	var rail_items := [
		{"txt": "NYC", "bg": Color(0.11, 0.12, 0.14), "mode": 0},
		{"txt": "RE4", "bg": Color(0.24, 0.06, 0.06), "mode": 1},
		{"txt": "CAR", "bg": Color(0.08, 0.15, 0.24), "mode": 2},
	]
	for i in range(rail_items.size()):
		var y := 76 + i * 48
		var bar := ColorRect.new()
		bar.position = Vector2(0, y + 4)
		bar.size = Vector2(3, 28)
		bar.color = AMBER
		bar.visible = (i == 0)
		rail.add_child(bar)
		_rail_bars.append(bar)

		var btn := Button.new()
		btn.text = rail_items[i]["txt"]
		btn.position = Vector2(11, y)
		btn.size = Vector2(36, 36)
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 10)
		btn.add_theme_color_override("font_color", Color.WHITE)
		btn.add_theme_stylebox_override("normal", _box(rail_items[i]["bg"], Color(1, 1, 1, 0.18), 1, 6))
		btn.add_theme_stylebox_override("pressed", _box(AMBER, Color.WHITE, 1, 6))
		var target_mode: int = int(rail_items[i]["mode"])
		btn.pressed.connect(func() -> void:
			_select_tab(0, true)
			_select_mode(target_mode, true)
		)
		rail.add_child(btn)

	# Bottom utility icon buttons (Data / Settings / Refresh)
	var util_defs := [
		{"txt": "●", "y": -118, "tab": 2},
		{"txt": "⚙", "y": -82,  "tab": 3},
		{"txt": "▤", "y": -46,  "tab": 1},
	]
	for u in util_defs:
		var ub := Button.new()
		ub.text = u["txt"]
		ub.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		ub.offset_left = 11; ub.offset_right = 47
		ub.offset_top = u["y"]; ub.offset_bottom = u["y"] + 28
		ub.focus_mode = Control.FOCUS_NONE
		ub.add_theme_font_size_override("font_size", 14)
		ub.add_theme_color_override("font_color", Color(0.75, 0.77, 0.80))
		ub.add_theme_stylebox_override("normal", _box(Color(0, 0, 0, 0)))
		var t_idx: int = u["tab"]
		ub.pressed.connect(func(): _select_tab(t_idx, true))
		rail.add_child(ub)

func _build_top_bar() -> void:
	var hbox := HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	hbox.offset_left = -460
	hbox.offset_right = -24
	hbox.offset_top = 14
	hbox.offset_bottom = 48
	hbox.alignment = BoxContainer.ALIGNMENT_END
	hbox.add_theme_constant_override("separation", 20)
	add_child(hbox)

	var names := ["ИГРЫ", "МОДЫ", "ДАННЫЕ", "НАСТРОЙКИ"]
	for i in range(names.size()):
		var b := Button.new()
		b.text = names[i]
		b.focus_mode = Control.FOCUS_NONE
		b.flat = true
		b.add_theme_font_size_override("font_size", 13)
		b.add_theme_color_override("font_color", Color.WHITE if i == 0 else Color(0.72, 0.74, 0.78))
		var idx := i
		b.pressed.connect(func(): _select_tab(idx, true))
		hbox.add_child(b)
		_top_tab_btns.append(b)

	# Circular NYC emblem on far right
	var circle := Panel.new()
	circle.custom_minimum_size = Vector2(30, 30)
	circle.add_theme_stylebox_override("panel", _box(Color(0.06, 0.06, 0.08, 0.92), Color(1, 1, 1, 0.78), 1, 15))
	hbox.add_child(circle)

	var clbl := Label.new()
	clbl.text = "NYC"
	clbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	clbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	clbl.add_theme_font_size_override("font_size", 8)
	clbl.add_theme_color_override("font_color", Color.WHITE)
	circle.add_child(clbl)

func _build_games_page() -> Control:
	var page := Control.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.offset_left = 58
	page.offset_top = 56

	# --- LEFT COLUMN: Bold Stacked NYC Title + Big Play Button ---
	var left := VBoxContainer.new()
	left.position = Vector2(28, 36)
	left.size = Vector2(236, 390)
	left.add_theme_constant_override("separation", 14)
	page.add_child(left)

	# Stacked bold GTA-style title emblem
	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", -8)
	left.add_child(title_box)

	for line in [["new", 42], ["york", 46], ["crimes", 40]]:
		var l := Label.new()
		l.text = line[0]
		l.add_theme_font_size_override("font_size", line[1])
		l.add_theme_color_override("font_color", Color.WHITE)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
		l.add_theme_constant_override("outline_size", 9)
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
		l.add_theme_constant_override("shadow_offset_x", 2)
		l.add_theme_constant_override("shadow_offset_y", 3)
		title_box.add_child(l)

	# NYC Green/Amber edition pill under title
	var badge := PanelContainer.new()
	badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	badge.add_theme_stylebox_override("panel", _box(Color(0.16, 0.44, 0.14, 0.96), Color.WHITE, 2, 4))
	left.add_child(badge)

	var bl := Label.new()
	bl.text = "  IOS EDITION  "
	bl.add_theme_font_size_override("font_size", 11)
	bl.add_theme_color_override("font_color", Color.WHITE)
	badge.add_child(bl)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 12)
	left.add_child(spacer)

	# Primary solid light CTA button with amber bottom accent line (exact match to screenshot 4!)
	var play_wrap := VBoxContainer.new()
	play_wrap.add_theme_constant_override("separation", 0)
	left.add_child(play_wrap)

	_btn_play = Button.new()
	_btn_play.text = "▶  ИГРАТЬ"
	_btn_play.custom_minimum_size = Vector2(216, 46)
	_btn_play.focus_mode = Control.FOCUS_NONE
	_btn_play.add_theme_font_size_override("font_size", 16)
	_btn_play.add_theme_color_override("font_color", Color(0.08, 0.08, 0.10))
	_btn_play.add_theme_stylebox_override("normal", _box(Color(0.90, 0.90, 0.92, 0.96), Color(1, 1, 1, 0.5), 1, 6))
	_btn_play.add_theme_stylebox_override("pressed", _box(Color(0.75, 0.75, 0.78, 1.0), Color.WHITE, 1, 6))
	_btn_play.pressed.connect(func(): _launch_selected_mode())
	play_wrap.add_child(_btn_play)

	var accent := ColorRect.new()
	accent.custom_minimum_size = Vector2(216, 3)
	accent.color = AMBER
	play_wrap.add_child(accent)

	_lbl_sub_cta = Label.new()
	_lbl_sub_cta.text = "Выбран режим: ДОМ #1 ↗"
	_lbl_sub_cta.add_theme_font_size_override("font_size", 11)
	_lbl_sub_cta.add_theme_color_override("font_color", Color(0.96, 0.96, 0.98))
	_lbl_sub_cta.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	left.add_child(_lbl_sub_cta)

	# --- RIGHT COLUMN: Horizontal Scrollable Mode Card Carousel ---
	_carousel = ScrollContainer.new()
	_carousel.position = Vector2(276, 62)
	_carousel.size = Vector2(620, 290)
	_carousel.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_carousel.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(_carousel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_carousel.add_child(row)

	for i in range(MODES.size()):
		var m: Dictionary = MODES[i]
		var card := _create_mode_card(m, i)
		row.add_child(card)
		_mode_cards.append(card)

	# Floating round arrow buttons (‹ and ›) just like screenshot 4
	var btn_prev := Button.new()
	btn_prev.text = "‹"
	btn_prev.position = Vector2(262, 184)
	btn_prev.size = Vector2(36, 36)
	btn_prev.focus_mode = Control.FOCUS_NONE
	btn_prev.add_theme_font_size_override("font_size", 22)
	btn_prev.add_theme_color_override("font_color", Color.WHITE)
	btn_prev.add_theme_stylebox_override("normal", _box(Color(0.06, 0.06, 0.08, 0.88), Color(1, 1, 1, 0.25), 1, 18))
	btn_prev.pressed.connect(func(): _scroll_carousel(-208))
	page.add_child(btn_prev)

	var btn_next := Button.new()
	btn_next.text = "›"
	btn_next.position = Vector2(860, 184)
	btn_next.size = Vector2(36, 36)
	btn_next.focus_mode = Control.FOCUS_NONE
	btn_next.add_theme_font_size_override("font_size", 22)
	btn_next.add_theme_color_override("font_color", Color.WHITE)
	btn_next.add_theme_stylebox_override("normal", _box(Color(0.06, 0.06, 0.08, 0.88), Color(1, 1, 1, 0.25), 1, 18))
	btn_next.pressed.connect(func(): _scroll_carousel(208))
	page.add_child(btn_next)

	return page

func _create_mode_card(m: Dictionary, idx: int) -> Control:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(196, 266)
	btn.focus_mode = Control.FOCUS_NONE
	btn.pivot_offset = Vector2(98, 133)

	var sb := _box(Color(0.06, 0.06, 0.08), Color(0, 0, 0, 0.0), 3, 4)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	_mode_borders.append(sb)

	# Full artwork
	var img := TextureRect.new()
	img.set_anchors_preset(Control.PRESET_FULL_RECT)
	img.offset_left = 3; img.offset_right = -3; img.offset_top = 3; img.offset_bottom = -34
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(m["image"]):
		img.texture = load(m["image"])
	btn.add_child(img)

	# Subtle bottom dark gradient over artwork
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	shade.offset_left = 3; shade.offset_right = -3
	shade.offset_top = -110; shade.offset_bottom = -34
	shade.color = Color(0.0, 0.0, 0.0, 0.42)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(shade)

	# Big white bold FPS-style mode label inside bottom-left of image
	var big := Label.new()
	big.text = m["short"]
	big.position = Vector2(12, 186)
	big.add_theme_font_size_override("font_size", 32)
	big.add_theme_color_override("font_color", Color.WHITE)
	big.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	big.add_theme_constant_override("shadow_offset_x", 1)
	big.add_theme_constant_override("shadow_offset_y", 2)
	big.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(big)

	# Black footer strip
	var foot := Panel.new()
	foot.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	foot.offset_left = 3; foot.offset_right = -3
	foot.offset_top = -34; foot.offset_bottom = -3
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_theme_stylebox_override("panel", _box(Color(0.04, 0.04, 0.05, 1.0), Color(0,0,0,0), 0, 0))
	btn.add_child(foot)

	var fl := Label.new()
	fl.text = m["title"]
	fl.set_anchors_preset(Control.PRESET_FULL_RECT)
	fl.offset_left = 10; fl.offset_right = -8
	fl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fl.add_theme_font_size_override("font_size", 10)
	fl.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98))
	fl.clip_text = true
	foot.add_child(fl)

	# Top badge (АКТИВНО amber / РЕКОМЕНДУЕМ white)
	var bdg := PanelContainer.new()
	bdg.visible = (m["tag"] != "" or idx == 0)
	bdg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var is_white := (m["tag_type"] == "white")
	bdg.add_theme_stylebox_override("panel", _box(Color.WHITE if is_white else AMBER, Color(0,0,0,0), 0, 2))
	bdg.position = Vector2(90 if is_white else 10, 10)
	var bl := Label.new()
	bl.text = " " + (m["tag"] if m["tag"] != "" else "АКТИВНО") + " "
	bl.add_theme_font_size_override("font_size", 9)
	bl.add_theme_color_override("font_color", Color(0.05, 0.05, 0.06))
	bdg.add_child(bl)
	btn.add_child(bdg)
	_mode_badges.append(bdg)

	var c_idx := idx
	btn.pressed.connect(func():
		if _selected_mode == c_idx:
			_launch_selected_mode()
		else:
			_select_mode(c_idx, true)
	)
	return btn

func _select_mode(idx: int, play_sfx: bool) -> void:
	_selected_mode = clampi(idx, 0, MODES.size() - 1)
	if play_sfx and sfx_select != null:
		sfx_select.play()

	for i in range(_mode_cards.size()):
		var active := (i == _selected_mode)
		var sb := _mode_borders[i]
		sb.border_color = AMBER if active else Color(0, 0, 0, 0)
		var bdg := _mode_badges[i]
		if MODES[i]["tag_type"] == "white":
			bdg.visible = true
		else:
			bdg.visible = active
		var card := _mode_cards[i]
		var tw := create_tween()
		tw.tween_property(card, "scale", Vector2(1.03, 1.03) if active else Vector2(1.0, 1.0), 0.14)

	for i in range(_rail_bars.size()):
		_rail_bars[i].visible = (i == mini(_selected_mode, 2))

	if _lbl_sub_cta != null:
		_lbl_sub_cta.text = "Выбран режим: %s ↗" % MODES[_selected_mode]["short"]

func _scroll_carousel(dx: float) -> void:
	if _carousel == null:
		return
	var target := clampf(_carousel.scroll_horizontal + dx, 0.0, 720.0)
	var tw := create_tween()
	tw.tween_property(_carousel, "scroll_horizontal", int(target), 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _build_mods_page() -> Control:
	var page := VBoxContainer.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.offset_left = 86; page.offset_right = -32
	page.offset_top = 64; page.offset_bottom = -20
	page.add_theme_constant_override("separation", 12)
	page.visible = false

	var hdr := HBoxContainer.new()
	page.add_child(hdr)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(tv)
	var t := Label.new()
	t.text = "Моды"
	t.add_theme_font_size_override("font_size", 24)
	t.add_theme_color_override("font_color", Color.WHITE)
	tv.add_child(t)
	var sub := Label.new()
	sub.text = "Установленные аддоны, транспорт, карты и звук"
	sub.add_theme_font_size_override("font_size", 11)
	sub.add_theme_color_override("font_color", TEXT_MUTED)
	tv.add_child(sub)

	var p_imp := Button.new()
	p_imp.text = "ИМПОРТ МОДА"
	p_imp.focus_mode = Control.FOCUS_NONE
	p_imp.custom_minimum_size = Vector2(126, 32)
	p_imp.add_theme_font_size_override("font_size", 10)
	p_imp.add_theme_color_override("font_color", Color(0.06, 0.06, 0.08))
	p_imp.add_theme_stylebox_override("normal", _box(Color.WHITE, Color(0,0,0,0), 0, 6))
	hdr.add_child(p_imp)

	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 6)
	page.add_child(chips)
	for cat in ["ВСЕ", "АВТО", "ПЕРСОНАЖИ", "МИР", "ОРУЖИЕ", "ЗВУК"]:
		var cb := Button.new()
		cb.text = cat
		cb.focus_mode = Control.FOCUS_NONE
		cb.add_theme_font_size_override("font_size", 10)
		var is_all := (cat == "ВСЕ")
		cb.add_theme_color_override("font_color", Color(0.06, 0.06, 0.08) if is_all else Color.WHITE)
		cb.add_theme_stylebox_override("normal", _box(Color.WHITE if is_all else Color(0.20, 0.21, 0.24, 0.9), Color(0,0,0,0), 0, 5))
		var c_val: String = cat
		cb.pressed.connect(func():
			_mods_filter = c_val
			_rebuild_mods_grid()
			if sfx_select != null: sfx_select.play()
		)
		chips.add_child(cb)

	_mods_grid = GridContainer.new()
	_mods_grid.columns = 2
	_mods_grid.add_theme_constant_override("h_separation", 12)
	_mods_grid.add_theme_constant_override("v_separation", 10)
	page.add_child(_mods_grid)
	_rebuild_mods_grid()

	return page

func _rebuild_mods_grid() -> void:
	if _mods_grid == null:
		return
	for ch in _mods_grid.get_children():
		ch.queue_free()
	for it in MOD_ITEMS:
		if _mods_filter != "ВСЕ" and it["cat"] != _mods_filter:
			continue
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(360, 76)
		card.add_theme_stylebox_override("panel", _box(CARD_DARK, Color(1, 1, 1, 0.08), 1, 8))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		hb.set_anchors_preset(Control.PRESET_FULL_RECT)
		card.add_child(hb)

		var ic := Panel.new()
		ic.custom_minimum_size = Vector2(46, 46)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.add_theme_stylebox_override("panel", _box(Color(0.95, 0.45, 0.14), Color(0,0,0,0), 0, 8))
		hb.add_child(ic)

		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		hb.add_child(vb)
		var nl := Label.new()
		nl.text = it["name"] + "  [" + it["cat"] + "]"
		nl.add_theme_font_size_override("font_size", 13)
		nl.add_theme_color_override("font_color", Color.WHITE)
		vb.add_child(nl)
		var dl := Label.new()
		dl.text = it["desc"]
		dl.add_theme_font_size_override("font_size", 10)
		dl.add_theme_color_override("font_color", TEXT_MUTED)
		vb.add_child(dl)
		var sl := Label.new()
		sl.text = "● Активно • " + it["size"]
		sl.add_theme_font_size_override("font_size", 10)
		sl.add_theme_color_override("font_color", Color(0.28, 0.85, 0.42))
		vb.add_child(sl)
		_mods_grid.add_child(card)

func _build_data_page() -> Control:
	var page := VBoxContainer.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.offset_left = 86; page.offset_right = -32
	page.offset_top = 64; page.offset_bottom = -20
	page.add_theme_constant_override("separation", 14)
	page.visible = false

	var hdr := HBoxContainer.new()
	page.add_child(hdr)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(tv)
	var t := Label.new()
	t.text = "New York Crimes"
	t.add_theme_font_size_override("font_size", 24)
	t.add_theme_color_override("font_color", Color.WHITE)
	tv.add_child(t)
	var sub := Label.new()
	sub.text = "Данные игры, устройство iPhone 11 и сохранения"
	sub.add_theme_font_size_override("font_size", 11)
	sub.add_theme_color_override("font_color", TEXT_MUTED)
	tv.add_child(sub)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 12)
	page.add_child(grid)

	var cards := [
		{"k": "ДАННЫЕ ИГРЫ", "v": "Готово", "vc": AMBER, "s": "107 файлов • Все сцены собраны\nПоддержка iOS Metal • Godot 4.3"},
		{"k": "УСТРОЙСТВО", "v": "iPhone 11 • A13", "vc": Color.WHITE, "s": "4 GB RAM • Цель 60 FPS\nОптимизировано для мобильного экрана"},
		{"k": "ЛОКАЦИИ И СЦЕНЫ", "v": "6 режимов", "vc": AMBER, "s": "Дом #1, Хэллоуин RE4, Авто-полигон,\nПолигон NPC, Дом Sweet HD, Магазин 24/7"},
		{"k": "СОХРАНЕНИЯ", "v": "$%d" % GameSettings.money, "vc": Color.WHITE, "s": "Текущий баланс игрока\nПрогресс сохраняется автоматически"},
		{"k": "ЛОГИ", "v": "Без ошибок", "vc": Color(0.28, 0.85, 0.42), "s": "Стабильная сборка для iPhone"},
	]
	for c in cards:
		var p := PanelContainer.new()
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.custom_minimum_size = Vector2(360, 102)
		p.add_theme_stylebox_override("panel", _box(CARD_DARK, Color(1, 1, 1, 0.08), 1, 10))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		var m := MarginContainer.new()
		m.add_theme_constant_override("margin_left", 16)
		m.add_theme_constant_override("margin_right", 16)
		m.add_theme_constant_override("margin_top", 12)
		m.add_theme_constant_override("margin_bottom", 12)
		m.add_child(vb)
		p.add_child(m)

		var kl := Label.new()
		kl.text = c["k"]
		kl.add_theme_font_size_override("font_size", 10)
		kl.add_theme_color_override("font_color", TEXT_MUTED)
		vb.add_child(kl)
		var vl := Label.new()
		vl.text = c["v"]
		vl.add_theme_font_size_override("font_size", 22)
		vl.add_theme_color_override("font_color", c["vc"])
		vb.add_child(vl)
		var sl := Label.new()
		sl.text = c["s"]
		sl.add_theme_font_size_override("font_size", 10)
		sl.add_theme_color_override("font_color", TEXT_MUTED)
		vb.add_child(sl)
		grid.add_child(p)

	return page

func _build_settings_page() -> Control:
	var hbox := HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	hbox.offset_left = 74; hbox.offset_right = -32
	hbox.offset_top = 64; hbox.offset_bottom = -20
	hbox.add_theme_constant_override("separation", 26)
	hbox.visible = false

	# Left sub-nav
	var sub_nav := VBoxContainer.new()
	sub_nav.custom_minimum_size = Vector2(150, 0)
	sub_nav.add_theme_constant_override("separation", 6)
	hbox.add_child(sub_nav)

	var sh := Label.new()
	sh.text = "НАСТРОЙКИ ИГРЫ"
	sh.add_theme_font_size_override("font_size", 9)
	sh.add_theme_color_override("font_color", TEXT_MUTED)
	sub_nav.add_child(sh)

	var cats := ["Экран", "Графика", "Управление", "Звук", "Язык"]
	for i in range(cats.size()):
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 8)
		sub_nav.add_child(r)
		var bar := ColorRect.new()
		bar.custom_minimum_size = Vector2(3, 24)
		bar.color = AMBER if i == 0 else Color(0, 0, 0, 0)
		r.add_child(bar)
		_settings_sub_bars.append(bar)
		var b := Button.new()
		b.text = cats[i]
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 14)
		b.add_theme_color_override("font_color", Color.WHITE if i == 0 else TEXT_MUTED)
		var ci := i
		b.pressed.connect(func(): _select_settings_sub(ci))
		r.add_child(b)
		_settings_sub_btns.append(b)

	# Right panel
	_settings_right = VBoxContainer.new()
	_settings_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings_right.add_theme_constant_override("separation", 10)
	hbox.add_child(_settings_right)
	_select_settings_sub(0)
	return hbox

func _select_settings_sub(idx: int) -> void:
	_settings_sub = idx
	for i in range(_settings_sub_bars.size()):
		_settings_sub_bars[i].color = AMBER if i == idx else Color(0, 0, 0, 0)
		_settings_sub_btns[i].add_theme_color_override("font_color", Color.WHITE if i == idx else TEXT_MUTED)
	for ch in _settings_right.get_children():
		ch.queue_free()

	var titles := ["Экран", "Графика", "Управление", "Звук", "Язык"]
	var h := Label.new()
	h.text = titles[idx]
	h.add_theme_font_size_override("font_size", 24)
	h.add_theme_color_override("font_color", Color.WHITE)
	_settings_right.add_child(h)

	var rows := [
		[["Разрешение", "Крупный масштаб интерфейса для iPhone", "960 × 540"], ["Соотношение", "Адаптация под полный экран", "16:9 / Full"], ["Частота кадров", "Целевой FPS игры", "60 Hz"]],
		[["Качество теней", "Динамическое освещение сцен", "Среднее"], ["Цветокоррекция", "ACES Tonemap и насыщенность", "Вкл"], ["Дальность прорисовки", "Баланс для Apple A13", "Оптимально"]],
		[["Чувствительность", "Скорость поворота камеры пальцем", "1.0×"], ["Камера от 1-го лица", "Кнопка иконки камеры сверху", "Вкл"], ["Инверсия оси Y", "Для обзора пальцем", "Выкл"]],
		[["Громкость музыки", "Меню и колонка Hi-Fi", "80%"], ["Звуки выстрелов и шагов", "M4A4, двери и монстр RE4", "100%"], ["Бас-буст колонки", "6-полосный EQ + компрессор", "Вкл"]],
		[["Язык интерфейса", "Язык всех меню и подсказок", "Русский"]],
	]
	for r in rows[idx]:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", _box(CARD_DARK, Color(1, 1, 1, 0.06), 1, 8))
		var m := MarginContainer.new()
		m.add_theme_constant_override("margin_left", 16)
		m.add_theme_constant_override("margin_right", 16)
		m.add_theme_constant_override("margin_top", 10)
		m.add_theme_constant_override("margin_bottom", 10)
		var hb := HBoxContainer.new()
		m.add_child(hb)
	p.add_child(m)
		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(vb)
		var tl := Label.new()
		tl.text = r[0]
		tl.add_theme_font_size_override("font_size", 14)
		tl.add_theme_color_override("font_color", Color.WHITE)
		vb.add_child(tl)
		var dl := Label.new()
		dl.text = r[1]
		dl.add_theme_font_size_override("font_size", 10)
		dl.add_theme_color_override("font_color", TEXT_MUTED)
		vb.add_child(dl)

		var pill := PanelContainer.new()
		pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pill.custom_minimum_size = Vector2(138, 30)
		pill.add_theme_stylebox_override("panel", _box(Color(0.16, 0.17, 0.20, 0.96), Color(1, 1, 1, 0.14), 1, 6))
		var vl := Label.new()
		vl.text = "‹   " + r[2] + "   ›"
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		vl.add_theme_font_size_override("font_size", 11)
		vl.add_theme_color_override("font_color", Color.WHITE)
		pill.add_child(vl)
		hb.add_child(pill)
		_settings_right.add_child(p)

func _select_tab(idx: int, play_sfx: bool) -> void:
	_active_tab = idx
	if play_sfx and sfx_select != null:
		sfx_select.play()
	for i in range(_content_pages.size()):
		var show_p := (i == idx)
		_content_pages[i].visible = show_p
		if show_p:
			_content_pages[i].modulate.a = 0.0
			var tw := create_tween()
			tw.tween_property(_content_pages[i], "modulate:a", 1.0, 0.18)
	for i in range(_top_tab_btns.size()):
		_top_tab_btns[i].add_theme_color_override("font_color", Color.WHITE if i == idx else Color(0.68, 0.70, 0.74))
	# Smoothly darken backdrop on Mods / Data / Settings tabs (exact video transition!)
	var target_alpha := 0.18 if idx == 0 else 0.84
	var tw_v := create_tween()
	tw_v.tween_property(_bg_veil, "color:a", target_alpha, 0.25)

func _launch_selected_mode() -> void:
	if _launching:
		return
	_launching = true
	var scene_path: String = MODES[_selected_mode]["scene"]
	GameSettings.next_scene_path = scene_path
	if sfx_play != null:
		sfx_play.play()
	if ambient_player != null:
		var tw_a := create_tween()
		tw_a.tween_property(ambient_player, "volume_db", -45.0, 0.55)
	var tw := create_tween()
	tw.tween_property(_fade_overlay, "color:a", 1.0, 0.45)
	await tw.finished
	get_tree().change_scene_to_file("res://scenes/LoadingScreen.tscn")

func _process(delta: float) -> void:
	_bg_time += delta
	if _bg_tex != null:
		# Subtle breathing parallax zoom on golden sunset backdrop
		var sc := 1.035 + sin(_bg_time * 0.22) * 0.020
		_bg_tex.scale = Vector2(sc, sc)
