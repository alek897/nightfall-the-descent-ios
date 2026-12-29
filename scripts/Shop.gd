extends Control

const MAIN_MENU_SCENE := "res://scenes/MainMenu.tscn"
const SHOP_BG_PATH := "res://assets/textures/shop_bg.jpg"
const PLAYER_MODEL_PATH := "res://characters/player.glb"
const HOODY_MODEL_PATH := "res://assets/models/hoody.glb"

const HOODY_PRICE: int = 90000
const CAP_PRICE: int = 15000
const CAP_ICON := "res://assets/textures/cap_shop.png"
var _sel := "hoody"
var _title_lbl: Label
var _cap_badge: Label
var _extra_badges := {}
const EXTRA := {
	"glasses": ["Очки", 25000, "Солнцезащитные очки. Слетают от ударов, пуль и смерти.", "res://assets/textures/glasses_shop.png"],
	"uniform": ["Форма полиции", 120000, "Рубашка, брюки и защитный жилет. Повторяет все движения.", "res://assets/textures/uniform_shop.png"],
}
var _preview_cap: Node3D
var _preview_glasses: Node3D
var _preview_skel: Skeleton3D

var _money_lbl: Label
var _status_lbl: Label
var _price_lbl: Label
var _action_btn: Button
var _item_card_btn: Button
var _badge_lbl: Label
var _toast_lbl: Label
var _toast_panel: PanelContainer
var _toast_tw: Tween
var _fade_overlay: ColorRect

# 3D Showcase
var _preview_root: Node3D
var _preview_player: Node3D
var _preview_hoody: Node3D
var _dragging_char: bool = false
var _char_yaw: float = 0.25
var _cat_buttons: Array[Button] = []
var _active_cat: int = 0
var _previewing_hoody: bool = true

func _ready() -> void:
	(func(): preload("res://scripts/police/PlayerSkins.gd").shop_panel(self)).call_deferred()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_previewing_hoody = true
	_build_background()
	_build_3d_showcase()
	_build_top_bar()
	_build_left_categories()
	_build_center_grid()
	_build_right_buy_card()
	_build_bottom_bar()
	_build_toast()
	_refresh_shop_ui()
	_build_fade_in()

func _build_background() -> void:
	var tex_rect := TextureRect.new()
	tex_rect.name = "ShopBackground"
	tex_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tex_rect.texture = load(SHOP_BG_PATH) as Texture2D
	add_child(tex_rect)

	var tint := ColorRect.new()
	tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tint.color = Color(0.06, 0.04, 0.12, 0.28)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tint)

func _build_3d_showcase() -> void:
	var svc := SubViewportContainer.new()
	svc.name = "CharacterShowcase"
	svc.set_anchors_preset(Control.PRESET_FULL_RECT)
	svc.offset_left = 560
	svc.offset_top = 40
	svc.offset_right = -10
	svc.offset_bottom = 0
	svc.stretch = true
	svc.gui_input.connect(_on_showcase_gui_input)
	add_child(svc)

	var sv := SubViewport.new()
	sv.transparent_bg = true
	sv.own_world_3d = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.size = Vector2i(700, 680)
	svc.add_child(sv)

	var world := Node3D.new()
	sv.add_child(world)

	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.72, 0.96, 1.0)
	env.ambient_light_energy = 0.95
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)

	# Студийное освещение под неоновый интерьер магазина
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-18.0, 28.0, 0.0)
	key.light_color = Color(1.0, 0.90, 0.84, 1.0)
	key.light_energy = 1.65
	world.add_child(key)

	var rim_pink := OmniLight3D.new()
	rim_pink.position = Vector3(1.8, 1.8, -0.8)
	rim_pink.light_color = Color(1.0, 0.28, 0.82, 1.0)
	rim_pink.light_energy = 3.6
	rim_pink.omni_range = 6.0
	world.add_child(rim_pink)

	var rim_cyan := OmniLight3D.new()
	rim_cyan.position = Vector3(-1.8, 1.5, 0.9)
	rim_cyan.light_color = Color(0.32, 0.84, 1.0, 1.0)
	rim_cyan.light_energy = 2.0
	rim_cyan.omni_range = 5.5
	world.add_child(rim_cyan)

	var cam := Camera3D.new()
	cam.position = Vector3(0.05, 1.06, 2.75)
	cam.fov = 40.0
	cam.look_at_from_position(cam.position, Vector3(0.05, 0.94, 0.0), Vector3.UP)
	world.add_child(cam)

	_preview_root = Node3D.new()
	_preview_root.rotation.y = _char_yaw
	world.add_child(_preview_root)

	var p_packed: PackedScene = load(PLAYER_MODEL_PATH) as PackedScene
	if p_packed != null:
		_preview_player = p_packed.instantiate() as Node3D
		_preview_root.add_child(_preview_player)
		_scale_node_to_height(_preview_player, 1.80)
		var ap: AnimationPlayer = _find_anim_player(_preview_player)
		if ap != null:
			for an in ap.get_animation_list():
				if "idle" in an.to_lower():
					ap.get_animation(an).loop_mode = Animation.LOOP_LINEAR
					ap.play(an)
					break

	if _preview_player != null:
		var sk := _preview_player.find_children("*", "Skeleton3D", true, false)
		if not sk.is_empty():
			_preview_cap = preload("res://scripts/Cap.gd").build_on(sk[0])
			_preview_glasses = preload("res://scripts/Cap.gd").build_on(sk[0], "glasses")
			_preview_skel = sk[0]

	# Загружаем реальную 3D-модель худи на торс персонажа
	var h_packed: PackedScene = load(HOODY_MODEL_PATH) as PackedScene
	if h_packed != null:
		_preview_hoody = h_packed.instantiate() as Node3D
		_preview_hoody.name = "PreviewHoody"
		_preview_hoody.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		_preview_hoody.scale = Vector3.ONE * 1.04
		_preview_hoody.position = Vector3(0.0, 0.02, 0.0)
		_preview_root.add_child(_preview_hoody)

func _on_showcase_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging_char = mb.pressed
	elif event is InputEventMouseMotion and _dragging_char:
		_char_yaw += (event as InputEventMouseMotion).relative.x * 0.012
		if _preview_root != null:
			_preview_root.rotation.y = _char_yaw
	elif event is InputEventScreenDrag:
		_char_yaw += (event as InputEventScreenDrag).relative.x * 0.012
		if _preview_root != null:
			_preview_root.rotation.y = _char_yaw

func _build_top_bar() -> void:
	# Левый логотип + заголовок МАГАЗИН
	var logo_box := VBoxContainer.new()
	logo_box.set_anchors_preset(Control.PRESET_TOP_LEFT)
	logo_box.offset_left = 36
	logo_box.offset_top = 18
	logo_box.offset_right = 230
	logo_box.offset_bottom = 120
	logo_box.add_theme_constant_override("separation", -4)
	add_child(logo_box)

	var l_top := Label.new()
	l_top.text = "КРИМИНАЛЬНАЯ"
	l_top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l_top.add_theme_font_size_override("font_size", 11)
	l_top.add_theme_color_override("font_color", Color(0.85, 0.90, 1.0, 0.95))
	logo_box.add_child(l_top)

	var l_mid := Label.new()
	l_mid.text = "РОССИЯ"
	l_mid.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l_mid.add_theme_font_size_override("font_size", 28)
	l_mid.add_theme_color_override("font_color", Color(1.0, 0.72, 0.42, 1.0))
	l_mid.add_theme_color_override("font_outline_color", Color(0.24, 0.05, 0.28, 1.0))
	l_mid.add_theme_constant_override("outline_size", 6)
	logo_box.add_child(l_mid)

	var l_vi := Label.new()
	l_vi.text = "VI"
	l_vi.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l_vi.add_theme_font_size_override("font_size", 26)
	l_vi.add_theme_color_override("font_color", Color(1.0, 0.36, 0.80, 1.0))
	l_vi.add_theme_color_override("font_outline_color", Color(0.20, 0.04, 0.24, 1.0))
	l_vi.add_theme_constant_override("outline_size", 5)
	logo_box.add_child(l_vi)

	var l_mob := Label.new()
	l_mob.text = "M O B I L E"
	l_mob.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l_mob.add_theme_font_size_override("font_size", 10)
	l_mob.add_theme_color_override("font_color", Color(0.95, 0.95, 1.0, 0.85))
	logo_box.add_child(l_mob)

	# Вертикальный разделитель
	var sep := ColorRect.new()
	sep.color = Color(1.0, 1.0, 1.0, 0.55)
	sep.position = Vector2(246, 30)
	sep.size = Vector2(2, 62)
	add_child(sep)

	# Иконка корзины + МАГАЗИН
	var cart := Label.new()
	cart.text = "🛒"
	cart.position = Vector2(268, 28)
	cart.add_theme_font_size_override("font_size", 36)
	add_child(cart)

	var title := Label.new()
	title.text = "МАГАЗИН"
	title.position = Vector2(326, 26)
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", Color(1, 1, 1, 0.98))
	add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Стиль. Статус. Возможности."
	subtitle.position = Vector2(328, 66)
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", Color(0.90, 0.88, 0.96, 0.80))
	add_child(subtitle)

	# Правая панель: Уровень, Деньги, Назад
	var bar := HBoxContainer.new()
	bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	bar.offset_left = -490
	bar.offset_right = -24
	bar.offset_top = 24
	bar.offset_bottom = 68
	bar.alignment = BoxContainer.ALIGNMENT_END
	bar.add_theme_constant_override("separation", 10)
	add_child(bar)

	var lv_pill := _make_pill(Color(0.12, 0.11, 0.18, 0.72), Color(1, 1, 1, 0.20), 10)
	lv_pill.custom_minimum_size = Vector2(150, 42)
	bar.add_child(lv_pill)
	var lv_lbl := Label.new()
	lv_lbl.text = "  УР. 22  •  Уровень"
	lv_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lv_lbl.add_theme_font_size_override("font_size", 13)
	lv_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.88, 0.95))
	lv_pill.add_child(lv_lbl)

	var m_pill := _make_pill(Color(0.12, 0.11, 0.18, 0.72), Color(1, 1, 1, 0.20), 10)
	m_pill.custom_minimum_size = Vector2(155, 42)
	bar.add_child(m_pill)
	_money_lbl = Label.new()
	_money_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_money_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_money_lbl.add_theme_font_size_override("font_size", 14)
	_money_lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.82, 0.98))
	m_pill.add_child(_money_lbl)

	var back_btn := Button.new()
	back_btn.text = "← МЕНЮ"
	back_btn.custom_minimum_size = Vector2(96, 42)
	back_btn.focus_mode = Control.FOCUS_NONE
	back_btn.add_theme_stylebox_override("normal", _make_sb(Color(0.14, 0.12, 0.22, 0.78), Color(1, 1, 1, 0.24), 10))
	back_btn.add_theme_stylebox_override("hover", _make_sb(Color(0.26, 0.18, 0.36, 0.88), Color(0.95, 0.42, 0.90, 0.75), 10))
	back_btn.add_theme_font_size_override("font_size", 13)
	back_btn.pressed.connect(_on_back_pressed)
	bar.add_child(back_btn)

func _build_left_categories() -> void:
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_TOP_LEFT)
	col.offset_left = 36
	col.offset_top = 148
	col.offset_right = 242
	col.offset_bottom = 590
	col.add_theme_constant_override("separation", 10)
	add_child(col)

	var cats: Array[String] = ["Одежда", "Обувь", "Аксессуары", "Головные уборы", "Эксклюзив", "Премиум"]
	for i in cats.size():
		var b := Button.new()
		b.text = "   " + cats[i]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(204, 54)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 16)
		b.add_theme_color_override("font_color", Color(0.96, 0.96, 1.0, 0.96))
		var idx: int = i
		b.pressed.connect(func(): _on_category_pressed(idx, cats[idx]))
		col.add_child(b)
		_cat_buttons.append(b)
	_update_category_styles()

func _on_category_pressed(idx: int, label: String) -> void:
	if idx == 3:
		_select("cap")
	if idx == 0:
		_select("hoody")
	if idx == 0 or idx == 3:
		AudioManager.play_ui_apply(-2.0, 1.05)
		_active_cat = idx
		_update_category_styles()
	else:
		AudioManager.play_ui_back(-2.0, 1.0)
		_show_toast(label + ": скоро в обновлении")

func _update_category_styles() -> void:
	for i in _cat_buttons.size():
		var b: Button = _cat_buttons[i]
		if i == _active_cat:
			b.add_theme_stylebox_override("normal", _make_sb(Color(0.36, 0.18, 0.44, 0.88), Color(1.0, 0.56, 0.92, 0.95), 10, 2))
			b.add_theme_stylebox_override("hover", _make_sb(Color(0.42, 0.20, 0.50, 0.94), Color(1.0, 0.68, 0.95, 1.0), 10, 2))
		else:
			b.add_theme_stylebox_override("normal", _make_sb(Color(0.12, 0.11, 0.18, 0.64), Color(1, 1, 1, 0.16), 10, 1))
			b.add_theme_stylebox_override("hover", _make_sb(Color(0.20, 0.16, 0.28, 0.78), Color(0.92, 0.46, 0.88, 0.55), 10, 1))

func _build_center_grid() -> void:
	var frame := PanelContainer.new()
	frame.set_anchors_preset(Control.PRESET_TOP_LEFT)
	frame.offset_left = 266
	frame.offset_top = 128
	frame.offset_right = 688
	frame.offset_bottom = 594
	frame.add_theme_stylebox_override("panel", _make_sb(Color(0.08, 0.07, 0.14, 0.68), Color(1.0, 1.0, 1.0, 0.16), 14, 1))
	add_child(frame)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	frame.add_child(margin)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	margin.add_child(grid)

	# Слот 1: Реальная 3D Худи
	_item_card_btn = Button.new()
	_item_card_btn.custom_minimum_size = Vector2(124, 140)
	_item_card_btn.focus_mode = Control.FOCUS_NONE
	_item_card_btn.add_theme_stylebox_override("normal", _make_sb(Color(0.22, 0.14, 0.30, 0.86), Color(0.86, 0.46, 1.0, 0.96), 10, 2))
	_item_card_btn.add_theme_stylebox_override("hover", _make_sb(Color(0.28, 0.16, 0.38, 0.92), Color(1.0, 0.62, 1.0, 1.0), 10, 2))
	_item_card_btn.pressed.connect(func():
		_select("hoody")
		AudioManager.play_ui_apply(-2.0, 1.08)
	)
	grid.add_child(_item_card_btn)

	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 8
	v.offset_right = -8
	v.offset_top = 8
	v.offset_bottom = -8
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 6)
	_item_card_btn.add_child(v)

	_badge_lbl = Label.new()
	_badge_lbl.text = "★"
	_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_badge_lbl.add_theme_font_size_override("font_size", 14)
	_badge_lbl.add_theme_color_override("font_color", Color(0.88, 0.56, 1.0, 1.0))
	v.add_child(_badge_lbl)

	var ic := Label.new()
	ic.text = "🧥"
	ic.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ic.add_theme_font_size_override("font_size", 42)
	v.add_child(ic)

	var nm := Label.new()
	nm.text = "Худи"
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.add_theme_font_size_override("font_size", 14)
	nm.add_theme_color_override("font_color", Color(1, 1, 1, 0.98))
	v.add_child(nm)

	var pr := Label.new()
	pr.text = "₽ 90,000"
	pr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pr.add_theme_font_size_override("font_size", 12)
	pr.add_theme_color_override("font_color", Color(1.0, 0.84, 0.42, 0.96))
	v.add_child(pr)

	# Слот 2: кепка с картинкой
	var cb := Button.new()
	cb.custom_minimum_size = Vector2(124, 140)
	cb.focus_mode = Control.FOCUS_NONE
	cb.add_theme_stylebox_override("normal", _make_sb(Color(0.22, 0.14, 0.30, 0.86), Color(0.86, 0.46, 1.0, 0.96), 10, 2))
	cb.add_theme_stylebox_override("hover", _make_sb(Color(0.28, 0.16, 0.38, 0.92), Color(1.0, 0.62, 1.0, 1.0), 10, 2))
	cb.pressed.connect(func():
		_select("cap")
		AudioManager.play_ui_apply(-2.0, 1.08)
	)
	grid.add_child(cb)
	var pic := TextureRect.new()
	pic.texture = load(CAP_ICON)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.position = Vector2(8, 14)
	pic.size = Vector2(108, 88)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cb.add_child(pic)
	var cl := Label.new()
	cl.text = "Бейсболка\n₽ 15,000"
	cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cl.position = Vector2(0, 102)
	cl.size = Vector2(124, 36)
	cl.add_theme_font_size_override("font_size", 12)
	cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cb.add_child(cl)
	_cap_badge = Label.new()
	_cap_badge.position = Vector2(104, 4)
	cb.add_child(_cap_badge)

	for id in EXTRA:
		var b := Button.new()
		b.custom_minimum_size = Vector2(124, 140)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_stylebox_override("normal", _make_sb(Color(0.22, 0.14, 0.30, 0.86), Color(0.86, 0.46, 1.0, 0.96), 10, 2))
		b.pressed.connect(func():
			_select(id)
			AudioManager.play_ui_apply(-2.0, 1.08))
		grid.add_child(b)
		var ti := TextureRect.new()
		ti.texture = load(EXTRA[id][3])
		ti.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ti.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ti.position = Vector2(8, 10)
		ti.size = Vector2(108, 90)
		ti.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(ti)
		var tl := Label.new()
		tl.text = "%s\n₽ %s" % [EXTRA[id][0], _fmt_money(EXTRA[id][1])]
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tl.position = Vector2(0, 102)
		tl.size = Vector2(124, 36)
		tl.add_theme_font_size_override("font_size", 12)
		b.add_child(tl)
		var badge := Label.new()
		badge.position = Vector2(104, 4)
		b.add_child(badge)
		_extra_badges[id] = badge

	# Слоты 3–9: аккуратные заглушки «Скоро»
	for i in range(5):
		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(124, 140)
		slot.add_theme_stylebox_override("panel", _make_sb(Color(0.11, 0.10, 0.17, 0.50), Color(1, 1, 1, 0.10), 10, 1))
		grid.add_child(slot)
		var sl := Label.new()
		sl.text = "СКОРО"
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		sl.add_theme_font_size_override("font_size", 11)
		sl.add_theme_color_override("font_color", Color(0.75, 0.76, 0.86, 0.36))
		slot.add_child(sl)

func _build_right_buy_card() -> void:
	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	card.offset_right = -24
	card.offset_left = -268
	card.offset_bottom = -34
	card.offset_top = -222
	card.add_theme_stylebox_override("panel", _make_sb(Color(0.09, 0.08, 0.16, 0.84), Color(1, 1, 1, 0.18), 14, 1))
	add_child(card)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 16)
	m.add_theme_constant_override("margin_right", 16)
	m.add_theme_constant_override("margin_top", 14)
	m.add_theme_constant_override("margin_bottom", 14)
	card.add_child(m)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	m.add_child(v)

	var t := Label.new()
	_title_lbl = t
	t.text = "Худи"
	t.add_theme_font_size_override("font_size", 20)
	t.add_theme_color_override("font_color", Color(1, 1, 1, 0.98))
	v.add_child(t)

	_status_lbl = Label.new()
	_status_lbl.text = "Стильная уличная худи для города."
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.add_theme_font_size_override("font_size", 12)
	_status_lbl.add_theme_color_override("font_color", Color(0.84, 0.84, 0.94, 0.82))
	v.add_child(_status_lbl)

	_price_lbl = Label.new()
	_price_lbl.text = "₽ 90,000"
	_price_lbl.add_theme_font_size_override("font_size", 17)
	_price_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.42, 0.98))
	v.add_child(_price_lbl)

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)

	_action_btn = Button.new()
	_action_btn.text = "Купить"
	_action_btn.custom_minimum_size = Vector2(0, 48)
	_action_btn.focus_mode = Control.FOCUS_NONE
	_action_btn.add_theme_font_size_override("font_size", 17)
	_action_btn.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	_action_btn.add_theme_stylebox_override("normal", _make_sb(Color(0.58, 0.24, 0.86, 0.96), Color(1.0, 0.62, 1.0, 0.95), 10, 2))
	_action_btn.add_theme_stylebox_override("hover", _make_sb(Color(0.68, 0.30, 0.96, 1.0), Color(1, 0.80, 1, 1), 10, 2))
	_action_btn.pressed.connect(_on_action_pressed)
	v.add_child(_action_btn)

func _select(item: String) -> void:
	_sel = item
	_previewing_hoody = item == "hoody"
	_refresh_shop_ui()

func _cap_action() -> void:
	if not SettingsManager.owns_cap:
		if SettingsManager.player_money < CAP_PRICE:
			AudioManager.play_ui_back()
			_show_toast("Не хватает ₽ " + _fmt_money(CAP_PRICE - SettingsManager.player_money))
			return
		SettingsManager.player_money -= CAP_PRICE
		SettingsManager.owns_cap = true
		SettingsManager.equipped_cap = true
		_show_toast("КЕПКА КУПЛЕНА И НАДЕТА!")
	else:
		SettingsManager.equipped_cap = not SettingsManager.equipped_cap
		_show_toast("КЕПКА НАДЕТА" if SettingsManager.equipped_cap else "КЕПКА СНЯТА")
	SettingsManager.save_settings()
	AudioManager.play_ui_apply()

func _on_action_pressed() -> void:
	if EXTRA.has(_sel):
		_extra_action(_sel)
		return
	if _sel == "cap":
		_cap_action()
		_refresh_shop_ui()
		return
	if not SettingsManager.owns_hoody:
		if SettingsManager.player_money >= HOODY_PRICE:
			SettingsManager.player_money -= HOODY_PRICE
			SettingsManager.owns_hoody = true
			SettingsManager.equipped_hoody = true
			SettingsManager.equipped_uniform = false
			SettingsManager.save_settings()
			AudioManager.play_ui_apply()
			_show_toast("ХУДИ КУПЛЕНА И НАДЕТА!")
		else:
			AudioManager.play_ui_back()
			_show_toast("Не хватает ₽ " + _fmt_money(HOODY_PRICE - SettingsManager.player_money))
	elif not SettingsManager.equipped_hoody:
		SettingsManager.equipped_hoody = true
		SettingsManager.equipped_uniform = false
		SettingsManager.save_settings()
		AudioManager.play_ui_apply(-1.0, 1.06)
		_show_toast("ХУДИ НАДЕТА")
	else:
		SettingsManager.equipped_hoody = false
		SettingsManager.save_settings()
		AudioManager.play_ui_back(-1.0, 1.0)
		_show_toast("ХУДИ СНЯТА")
	_refresh_shop_ui()

func _refresh_shop_ui() -> void:
	_refresh_hoody_ui()
	var own := SettingsManager.owns_cap
	var on := own and SettingsManager.equipped_cap
	_cap_badge.text = "✓" if on else ("●" if own else "★")
	if _preview_cap != null:
		_preview_cap.visible = on or (not own and _sel == "cap")
	_title_lbl.text = "Бейсболка" if _sel == "cap" else "Худи"
	_status_lbl.text = "Серая кепка. Слетает от удара, пули и смерти." if _sel == "cap" else "Стильная уличная худи для города."
	if _sel == "cap":
		_price_lbl.text = "НАДЕТО" if on else ("КУПЛЕНО" if own else "₽ 15,000")
		_action_btn.text = "Снять" if on else ("Надеть" if own else "🛒  Купить")
	_refresh_extra()

func _refresh_hoody_ui() -> void:
	_money_lbl.text = "₽ " + _fmt_money(SettingsManager.player_money)
	if not SettingsManager.owns_hoody:
		_price_lbl.text = "₽ 90,000"
		_action_btn.text = "🛒  Купить"
		_badge_lbl.text = "★"
		if _preview_hoody != null:
			_preview_hoody.visible = _previewing_hoody
	elif SettingsManager.equipped_hoody:
		_price_lbl.text = "НАДЕТО"
		_action_btn.text = "Снять"
		_badge_lbl.text = "✓"
		if _preview_hoody != null:
			_preview_hoody.visible = true
	else:
		_price_lbl.text = "КУПЛЕНО"
		_action_btn.text = "Надеть"
		_badge_lbl.text = "●"
		if _preview_hoody != null:
			_preview_hoody.visible = false

func _build_bottom_bar() -> void:
	var bar := PanelContainer.new()
	bar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bar.offset_left = 36
	bar.offset_right = 688
	bar.offset_bottom = -22
	bar.offset_top = -66
	bar.add_theme_stylebox_override("panel", _make_sb(Color(0.08, 0.08, 0.14, 0.72), Color(1, 1, 1, 0.14), 10, 1))
	add_child(bar)
	var lbl := Label.new()
	lbl.text = "  ⓘ  Стиль — это сила.  (Вращайте персонажа свайпом)"
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color(0.88, 0.88, 0.96, 0.86))
	bar.add_child(lbl)

func _build_toast() -> void:
	_toast_panel = _make_pill(Color(0.12, 0.10, 0.22, 0.92), Color(0.95, 0.45, 0.95, 0.85), 10)
	_toast_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_panel.offset_left = -190
	_toast_panel.offset_right = 190
	_toast_panel.offset_top = 86
	_toast_panel.offset_bottom = 128
	_toast_panel.modulate.a = 0.0
	add_child(_toast_panel)
	_toast_lbl = Label.new()
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_size_override("font_size", 14)
	_toast_panel.add_child(_toast_lbl)

func _show_toast(msg: String) -> void:
	_toast_lbl.text = msg
	if _toast_tw and _toast_tw.is_valid():
		_toast_tw.kill()
	_toast_tw = create_tween()
	_toast_tw.tween_property(_toast_panel, "modulate:a", 1.0, 0.16)
	_toast_tw.tween_interval(1.8)
	_toast_tw.tween_property(_toast_panel, "modulate:a", 0.0, 0.30)

func _build_fade_in() -> void:
	_fade_overlay = ColorRect.new()
	_fade_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_overlay.color = Color(0.05, 0.04, 0.10, 1.0)
	_fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade_overlay)
	create_tween().tween_property(_fade_overlay, "modulate:a", 0.0, 0.20)

func _on_back_pressed() -> void:
	AudioManager.play_ui_back()
	var tw := create_tween()
	tw.tween_property(_fade_overlay, "modulate:a", 1.0, 0.16)
	tw.tween_callback(func(): get_tree().change_scene_to_file(MAIN_MENU_SCENE))

func _scale_node_to_height(node: Node3D, target_h: float) -> void:
	var aabb := _compute_aabb(node)
	if aabb.size.y > 0.05:
		var sc: float = target_h / aabb.size.y
		node.scale = Vector3.ONE * sc
		node.position = Vector3(0.0, -aabb.position.y * sc, 0.0)

func _compute_aabb(node: Node) -> AABB:
	var res := AABB()
	var has := false
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		res = (node as MeshInstance3D).mesh.get_aabb()
		has = true
	for ch in node.get_children():
		var sub := _compute_aabb(ch)
		if sub.size.length_squared() > 0.0001:
			res = res.merge(sub) if has else sub
			has = true
	return res

func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for ch in node.get_children():
		var f := _find_anim_player(ch)
		if f != null:
			return f
	return null

func _make_pill(bg: Color, border: Color, radius: int) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _make_sb(bg, border, radius, 1))
	return p

func _make_sb(bg: Color, border: Color, radius: int, bw: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	return sb

func _fmt_money(v: int) -> String:
	var s: String = str(v)
	var out: String = ""
	var n: int = s.length()
	for i in n:
		if i > 0 and (n - i) % 3 == 0:
			out += ","
		out += s[i]
	return out

func _extra_action(id: String) -> void:
	var price: int = EXTRA[id][1]
	if not bool(SettingsManager.get("owns_" + id)):
		if SettingsManager.player_money < price:
			AudioManager.play_ui_back()
			_show_toast("Не хватает ₽ " + _fmt_money(price - SettingsManager.player_money))
			return
		SettingsManager.player_money -= price
		SettingsManager.set("owns_" + id, true)
		SettingsManager.set("equipped_" + id, true)
		_show_toast("КУПЛЕНО И НАДЕТО!")
	else:
		SettingsManager.set("equipped_" + id, not bool(SettingsManager.get("equipped_" + id)))
		_show_toast("НАДЕТО" if bool(SettingsManager.get("equipped_" + id)) else "СНЯТО")
	if id == "uniform" and SettingsManager.equipped_uniform:
		SettingsManager.equipped_hoody = false
	SettingsManager.save_settings()
	AudioManager.play_ui_apply()
	_refresh_shop_ui()

func _refresh_extra() -> void:
	for id in EXTRA:
		var own := bool(SettingsManager.get("owns_" + id))
		var on := own and bool(SettingsManager.get("equipped_" + id))
		_extra_badges[id].text = "✓" if on else ("●" if own else "★")
		var show: bool = on or (not own and _sel == id)
		if id == "glasses" and _preview_glasses != null:
			_preview_glasses.visible = show
		if id == "uniform" and _preview_skel != null:
			preload("res://scripts/Uniform.gd").set_on(_preview_skel, show)
			if show and _preview_hoody != null:
				_preview_hoody.visible = false
		if _sel == id:
			_title_lbl.text = EXTRA[id][0]
			_status_lbl.text = EXTRA[id][2]
			_price_lbl.text = "НАДЕТО" if on else ("КУПЛЕНО" if own else "₽ " + _fmt_money(EXTRA[id][1]))
			_action_btn.text = "Снять" if on else ("Надеть" if own else "Купить")
