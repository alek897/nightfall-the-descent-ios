class_name InventoryUI
extends Control

## Полноценный экран инвентаря в стиле KingCraft (1-в-1 с референсом):
## деревянная рамка с золотыми уголками, вкладки Предметы / Снаряжение / Крафт / Статы,
## слоты брони и портрет героя слева, сетка 9×4, фиолетовая карточка характеристик и полоса УР.

signal closed()
signal item_equipped(item_id: int)
signal item_used(item_id: int)
signal ui_clicked()

var inventory: Inventory
var player_hp: float = 100.0
var player_max_hp: float = 100.0

var _selected_slot: int = 0
var _active_tab: int = 0

var _tab_buttons: Array[Button] = []
var _grid_page: Control
var _equip_page: Control
var _craft_page: Control
var _stats_page: Control

var _slot_btns: Array[Button] = []
var _tooltip_panel: PanelContainer
var _tt_title: Label
var _tt_desc: Label
var _tt_action_btn: Button
var _lvl_bar: ProgressBar
var _lvl_label: Label
var _hp_bar: ProgressBar
var _stats_lbl: Label
var _craft_list: VBoxContainer
var _equip_lbl: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build_ui()


func open_ui(inv: Inventory, hp: float, max_hp: float) -> void:
	inventory = inv
	player_hp = hp
	player_max_hp = max_hp
	visible = true
	_refresh_all()
	_select_tab(0)


func close_ui() -> void:
	visible = false
	emit_signal("closed")


func _build_ui() -> void:
	# Тёмное размытие фона
	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.05, 0.04, 0.03, 0.68)
	add_child(dim)

	# Главное деревянное окно с металлической/золотой рамкой
	var frame: PanelContainer = PanelContainer.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	frame.offset_left = -395
	frame.offset_right = 395
	frame.offset_top = -222
	frame.offset_bottom = 222
	var fr_st: StyleBoxFlat = StyleBoxFlat.new()
	fr_st.bg_color = Color(0.36, 0.24, 0.14, 0.98)
	fr_st.border_color = Color(0.68, 0.56, 0.34, 1.0)
	fr_st.set_border_width_all(6)
	fr_st.set_corner_radius_all(10)
	fr_st.set_content_margin_all(12)
	fr_st.shadow_color = Color(0, 0, 0, 0.72)
	fr_st.shadow_size = 18
	frame.add_theme_stylebox_override("panel", fr_st)
	add_child(frame)

	var main_v: VBoxContainer = VBoxContainer.new()
	main_v.add_theme_constant_override("separation", 8)
	frame.add_child(main_v)

	# Золотой заголовок ИНВЕНТАРЬ + красная кнопка X
	var header: Control = Control.new()
	header.custom_minimum_size = Vector2(0, 38)
	main_v.add_child(header)

	var banner: PanelContainer = PanelContainer.new()
	banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	banner.offset_left = -132
	banner.offset_right = 132
	banner.offset_top = -18
	banner.offset_bottom = 18
	var bn_st: StyleBoxFlat = StyleBoxFlat.new()
	bn_st.bg_color = Color(0.46, 0.30, 0.15, 1.0)
	bn_st.border_color = Color(0.95, 0.74, 0.28, 1.0)
	bn_st.set_border_width_all(3)
	bn_st.set_corner_radius_all(6)
	banner.add_theme_stylebox_override("panel", bn_st)
	var b_lbl: Label = Label.new()
	b_lbl.text = "ИНВЕНТАРЬ"
	b_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b_lbl.add_theme_font_size_override("font_size", 20)
	b_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.48))
	b_lbl.add_theme_color_override("font_outline_color", Color(0.16, 0.08, 0.02, 1.0))
	b_lbl.add_theme_constant_override("outline_size", 4)
	banner.add_child(b_lbl)
	header.add_child(banner)

	var close_btn: Button = Button.new()
	close_btn.text = "✕"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	close_btn.offset_left = -36
	close_btn.offset_right = 0
	close_btn.offset_top = -16
	close_btn.offset_bottom = 16
	var cb_st: StyleBoxFlat = StyleBoxFlat.new()
	cb_st.bg_color = Color(0.68, 0.20, 0.18, 1.0)
	cb_st.border_color = Color(0.96, 0.74, 0.34, 1.0)
	cb_st.set_border_width_all(2)
	cb_st.set_corner_radius_all(6)
	close_btn.add_theme_stylebox_override("normal", cb_st)
	close_btn.add_theme_stylebox_override("hover", cb_st)
	close_btn.add_theme_stylebox_override("pressed", cb_st)
	close_btn.add_theme_color_override("font_color", Color(1.0, 0.95, 0.90))
	close_btn.pressed.connect(func():
		emit_signal("ui_clicked")
		close_ui()
	)
	header.add_child(close_btn)

	# 4 вкладки сверху
	var tabs_h: HBoxContainer = HBoxContainer.new()
	tabs_h.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs_h.add_theme_constant_override("separation", 6)
	main_v.add_child(tabs_h)
	var tab_names: Array[String] = ["Предметы", "Снаряжение", "Крафт", "Статы"]
	for i in range(tab_names.size()):
		var tb: Button = Button.new()
		tb.text = tab_names[i]
		tb.focus_mode = Control.FOCUS_NONE
		tb.custom_minimum_size = Vector2(124, 30)
		tb.add_theme_font_size_override("font_size", 13)
		var idx_c: int = i
		tb.pressed.connect(func():
			emit_signal("ui_clicked")
			_select_tab(idx_c)
		)
		tabs_h.add_child(tb)
		_tab_buttons.append(tb)

	# Основная область: слева герой + броня, справа вкладки контента
	var body_h: HBoxContainer = HBoxContainer.new()
	body_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_h.add_theme_constant_override("separation", 10)
	main_v.add_child(body_h)

	# === ЛЕВАЯ ПАНЕЛЬ (броня + портрет + HP/Урон/Защита) ===
	var left_panel: PanelContainer = PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(214, 0)
	var lp_st: StyleBoxFlat = StyleBoxFlat.new()
	lp_st.bg_color = Color(0.28, 0.19, 0.12, 0.96)
	lp_st.border_color = Color(0.82, 0.64, 0.30, 0.95)
	lp_st.set_border_width_all(3)
	lp_st.set_corner_radius_all(8)
	lp_st.set_content_margin_all(8)
	left_panel.add_theme_stylebox_override("panel", lp_st)
	body_h.add_child(left_panel)

	var left_v: VBoxContainer = VBoxContainer.new()
	left_v.add_theme_constant_override("separation", 8)
	left_panel.add_child(left_v)

	var hero_h: HBoxContainer = HBoxContainer.new()
	hero_h.add_theme_constant_override("separation", 6)
	left_v.add_child(hero_h)

	# 4 вертикальных слота брони
	var armor_v: VBoxContainer = VBoxContainer.new()
	armor_v.add_theme_constant_override("separation", 4)
	hero_h.add_child(armor_v)
	var armor_icons: Array[String] = [
		"res://assets/textures/ui/items/armor_helmet.png",
		"res://assets/textures/ui/items/armor_chest.png",
		"res://assets/textures/ui/items/armor_legs.png",
		"res://assets/textures/ui/items/armor_boots.png",
	]
	for ap in armor_icons:
		var slot_p: PanelContainer = PanelContainer.new()
		slot_p.custom_minimum_size = Vector2(40, 40)
		slot_p.add_theme_stylebox_override("panel", _make_slot_style(false))
		var ic: TextureRect = TextureRect.new()
		ic.texture = load(ap)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		slot_p.add_child(ic)
		armor_v.add_child(slot_p)

	# Портрет персонажа в каменной нише
	var niche: PanelContainer = PanelContainer.new()
	niche.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var n_st: StyleBoxFlat = StyleBoxFlat.new()
	n_st.bg_color = Color(0.16, 0.15, 0.14, 1.0)
	n_st.border_color = Color(0.86, 0.68, 0.30, 0.92)
	n_st.set_border_width_all(2)
	n_st.set_corner_radius_all(6)
	niche.add_theme_stylebox_override("panel", n_st)
	var portrait: TextureRect = TextureRect.new()
	portrait.texture = load("res://assets/textures/ui/hero_portrait.png")
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	niche.add_child(portrait)
	hero_h.add_child(niche)

	# Индикаторы здоровья, защиты и атаки
	var hp_lbl: Label = Label.new()
	hp_lbl.text = "♥ ЗДОРОВЬЕ"
	hp_lbl.add_theme_font_size_override("font_size", 11)
	hp_lbl.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45))
	left_v.add_child(hp_lbl)

	_hp_bar = ProgressBar.new()
	_hp_bar.custom_minimum_size = Vector2(0, 14)
	_hp_bar.show_percentage = false
	_hp_bar.add_theme_stylebox_override("background", _make_bar_bg())
	_hp_bar.add_theme_stylebox_override("fill", _make_bar_fill(Color(0.90, 0.24, 0.26)))
	left_v.add_child(_hp_bar)

	var atk_lbl: Label = Label.new()
	atk_lbl.text = "⚔ УРОН: +16   🛡 БРОНЯ: 8"
	atk_lbl.add_theme_font_size_override("font_size", 11)
	atk_lbl.add_theme_color_override("font_color", Color(0.96, 0.90, 0.72))
	left_v.add_child(atk_lbl)

	# === ПРАВАЯ ПАНЕЛЬ (контент вкладок) ===
	var right_panel: PanelContainer = PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rp_st: StyleBoxFlat = StyleBoxFlat.new()
	rp_st.bg_color = Color(0.32, 0.22, 0.13, 0.96)
	rp_st.border_color = Color(0.62, 0.48, 0.28, 0.95)
	rp_st.set_border_width_all(3)
	rp_st.set_corner_radius_all(8)
	rp_st.set_content_margin_all(8)
	right_panel.add_theme_stylebox_override("panel", rp_st)
	body_h.add_child(right_panel)

	var stack: Control = Control.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_panel.add_child(stack)

	# --- Вкладка 0: Предметы (сетка 9×4 + фиолетовый тултип с кнопками ВЗЯТЬ / ИСПОЛЬЗОВАТЬ) ---
	_grid_page = VBoxContainer.new()
	_grid_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	(_grid_page as VBoxContainer).add_theme_constant_override("separation", 6)
	stack.add_child(_grid_page)

	var grid: GridContainer = GridContainer.new()
	grid.columns = 9
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	_grid_page.add_child(grid)

	for i in range(Inventory.SLOT_COUNT):
		var sb: Button = Button.new()
		sb.custom_minimum_size = Vector2(54, 48)
		sb.focus_mode = Control.FOCUS_NONE
		sb.add_theme_stylebox_override("normal", _make_slot_style(false))
		sb.add_theme_stylebox_override("hover", _make_slot_style(true))
		sb.add_theme_stylebox_override("pressed", _make_slot_style(true))
		var idx_c: int = i
		sb.pressed.connect(func():
			emit_signal("ui_clicked")
			_selected_slot = idx_c
			_refresh_grid()
			_refresh_tooltip()
		)
		grid.add_child(sb)
		_slot_btns.append(sb)

	# Фиолетовая карточка выбранного предмета (как на референсе!)
	_tooltip_panel = PanelContainer.new()
	var tt_st: StyleBoxFlat = StyleBoxFlat.new()
	tt_st.bg_color = Color(0.14, 0.08, 0.22, 0.96)
	tt_st.border_color = Color(0.76, 0.42, 0.96, 1.0)
	tt_st.set_border_width_all(2)
	tt_st.set_corner_radius_all(6)
	tt_st.set_content_margin_all(8)
	_tooltip_panel.add_theme_stylebox_override("panel", tt_st)
	_grid_page.add_child(_tooltip_panel)

	var tt_h: HBoxContainer = HBoxContainer.new()
	tt_h.add_theme_constant_override("separation", 10)
	_tooltip_panel.add_child(tt_h)

	var tt_v: VBoxContainer = VBoxContainer.new()
	tt_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tt_h.add_child(tt_v)

	_tt_title = Label.new()
	_tt_title.add_theme_font_size_override("font_size", 14)
	_tt_title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.36))
	tt_v.add_child(_tt_title)

	_tt_desc = Label.new()
	_tt_desc.add_theme_font_size_override("font_size", 12)
	_tt_desc.add_theme_color_override("font_color", Color(0.92, 0.88, 0.98))
	tt_v.add_child(_tt_desc)

	_tt_action_btn = Button.new()
	_tt_action_btn.text = "ВЗЯТЬ"
	_tt_action_btn.custom_minimum_size = Vector2(126, 36)
	_tt_action_btn.focus_mode = Control.FOCUS_NONE
	var ab_st: StyleBoxFlat = StyleBoxFlat.new()
	ab_st.bg_color = Color(0.24, 0.56, 0.32, 1.0)
	ab_st.border_color = Color(0.95, 0.82, 0.38, 1.0)
	ab_st.set_border_width_all(2)
	ab_st.set_corner_radius_all(6)
	_tt_action_btn.add_theme_stylebox_override("normal", ab_st)
	_tt_action_btn.add_theme_stylebox_override("hover", ab_st)
	_tt_action_btn.add_theme_stylebox_override("pressed", ab_st)
	_tt_action_btn.pressed.connect(_on_tooltip_action)
	tt_h.add_child(_tt_action_btn)

	# --- Вкладка 1: Снаряжение ---
	_equip_page = VBoxContainer.new()
	_equip_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_equip_page.visible = false
	stack.add_child(_equip_page)
	_equip_lbl = Label.new()
	_equip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_equip_lbl.add_theme_font_size_override("font_size", 15)
	_equip_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.80))
	_equip_page.add_child(_equip_lbl)

	# --- Вкладка 2: Крафт ---
	_craft_page = ScrollContainer.new()
	_craft_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_craft_page.visible = false
	stack.add_child(_craft_page)
	_craft_list = VBoxContainer.new()
	_craft_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_craft_list.add_theme_constant_override("separation", 6)
	_craft_page.add_child(_craft_list)

	# --- Вкладка 3: Статы ---
	_stats_page = VBoxContainer.new()
	_stats_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stats_page.visible = false
	stack.add_child(_stats_page)
	_stats_lbl = Label.new()
	_stats_lbl.add_theme_font_size_override("font_size", 16)
	_stats_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.82))
	_stats_page.add_child(_stats_lbl)

	# === НИЖНЯЯ ПОЛОСА УРОВНЯ (LVL / УР) ===
	var xp_v: VBoxContainer = VBoxContainer.new()
	xp_v.add_theme_constant_override("separation", 2)
	main_v.add_child(xp_v)

	_lvl_label = Label.new()
	_lvl_label.text = "УР 1"
	_lvl_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lvl_label.add_theme_font_size_override("font_size", 13)
	_lvl_label.add_theme_color_override("font_color", Color(0.58, 1.0, 0.44))
	xp_v.add_child(_lvl_label)

	_lvl_bar = ProgressBar.new()
	_lvl_bar.custom_minimum_size = Vector2(0, 12)
	_lvl_bar.show_percentage = false
	_lvl_bar.add_theme_stylebox_override("background", _make_bar_bg())
	_lvl_bar.add_theme_stylebox_override("fill", _make_bar_fill(Color(0.42, 0.88, 0.24)))
	xp_v.add_child(_lvl_bar)


func _select_tab(idx: int) -> void:
	_active_tab = idx
	_grid_page.visible = (idx == 0)
	_equip_page.visible = (idx == 1)
	_craft_page.visible = (idx == 2)
	_stats_page.visible = (idx == 3)
	for i in range(_tab_buttons.size()):
		var st: StyleBoxFlat = StyleBoxFlat.new()
		st.set_corner_radius_all(6)
		st.set_border_width_all(2)
		if i == idx:
			st.bg_color = Color(0.54, 0.36, 0.18, 1.0)
			st.border_color = Color(0.98, 0.82, 0.34, 1.0)
		else:
			st.bg_color = Color(0.28, 0.19, 0.11, 0.92)
			st.border_color = Color(0.52, 0.38, 0.22, 0.85)
		_tab_buttons[i].add_theme_stylebox_override("normal", st)
		_tab_buttons[i].add_theme_stylebox_override("hover", st)
		_tab_buttons[i].add_theme_stylebox_override("pressed", st)
	_refresh_all()


func _refresh_all() -> void:
	if inventory == null:
		return
	_hp_bar.max_value = player_max_hp
	_hp_bar.value = player_hp
	_lvl_label.text = "УР %d  (%d / %d XP)" % [inventory.level, inventory.xp, inventory.xp_to_next]
	_lvl_bar.max_value = inventory.xp_to_next
	_lvl_bar.value = inventory.xp
	_refresh_grid()
	_refresh_tooltip()
	_refresh_craft()
	_equip_lbl.text = "Активный предмет:\n★ %s\n\n%s\n\nНадет комплект: Кристальная броня (+8 к защите)" % [
		Inventory.get_item_name(inventory.equipped_item_id),
		Inventory.get_item_desc(inventory.equipped_item_id),
	]
	_stats_lbl.text = "Уровень: %d\nЗдоровье: %d / %d\nБроня: %d\nСломано блоков: %d\nПоставлено блоков: %d\nПобеждено Goremor: %d" % [
		inventory.level,
		int(round(player_hp)),
		int(round(player_max_hp)),
		inventory.armor_defense,
		inventory.blocks_broken,
		inventory.blocks_placed,
		inventory.mobs_killed,
	]


func _refresh_grid() -> void:
	for i in range(Inventory.SLOT_COUNT):
		var btn: Button = _slot_btns[i]
		for ch in btn.get_children():
			ch.queue_free()
		var is_sel: bool = (i == _selected_slot)
		btn.add_theme_stylebox_override("normal", _make_slot_style(is_sel))

		var s: Dictionary = inventory.slots[i]
		if s.is_empty():
			continue
		var item_id: int = int(s["id"])
		var cnt: int = int(s["count"])

		var icon_path: String = Inventory.get_item_icon_path(item_id)
		if icon_path != "" and ResourceLoader.exists(icon_path):
			var tr: TextureRect = TextureRect.new()
			tr.texture = load(icon_path)
			tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			tr.offset_left = 7
			tr.offset_top = 5
			tr.offset_right = -7
			tr.offset_bottom = -8
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			btn.add_child(tr)
		else:
			var cr: ColorRect = ColorRect.new()
			cr.color = BlockRegistry.get_swatch_color(item_id)
			cr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			cr.offset_left = 11
			cr.offset_top = 8
			cr.offset_right = -11
			cr.offset_bottom = -11
			cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			btn.add_child(cr)

		if cnt > 1:
			var cl: Label = Label.new()
			cl.text = str(cnt)
			cl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
			cl.offset_left = -28
			cl.offset_top = -18
			cl.offset_right = -3
			cl.offset_bottom = -1
			cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			cl.add_theme_font_size_override("font_size", 11)
			cl.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
			cl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
			cl.add_theme_constant_override("outline_size", 3)
			cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			btn.add_child(cl)


func _refresh_tooltip() -> void:
	var s: Dictionary = inventory.slots[_selected_slot]
	if s.is_empty():
		_tt_title.text = "Пустой слот"
		_tt_desc.text = "Ломайте блоки и побеждайте Goremor, чтобы собирать предметы."
		_tt_action_btn.disabled = true
		_tt_action_btn.text = "ПУСТО"
		return
	var item_id: int = int(s["id"])
	var kind: String = Inventory.get_item_kind(item_id)
	_tt_title.text = "★ " + Inventory.get_item_name(item_id).to_upper()
	_tt_desc.text = Inventory.get_item_desc(item_id)
	_tt_action_btn.disabled = false
	if kind == "consumable":
		_tt_action_btn.text = "ИСПОЛЬЗОВАТЬ"
	else:
		_tt_action_btn.text = "ВЗЯТЬ В РУКУ"


func _on_tooltip_action() -> void:
	if inventory == null:
		return
	var s: Dictionary = inventory.slots[_selected_slot]
	if s.is_empty():
		return
	var item_id: int = int(s["id"])
	var kind: String = Inventory.get_item_kind(item_id)
	emit_signal("ui_clicked")
	if kind == "consumable":
		emit_signal("item_used", item_id)
		_refresh_all()
	else:
		inventory.equipped_item_id = item_id
		emit_signal("item_equipped", item_id)
		_refresh_all()


func _refresh_craft() -> void:
	for ch in _craft_list.get_children():
		ch.queue_free()
	for rec in Inventory.RECIPES:
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var lbl: Label = Label.new()
		lbl.text = str(rec["label"])
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.80))
		row.add_child(lbl)

		var btn: Button = Button.new()
		var ok: bool = inventory.can_craft(rec)
		btn.text = "КРАФТ" if ok else "МАЛО РЕС."
		btn.disabled = not ok
		btn.custom_minimum_size = Vector2(110, 32)
		btn.focus_mode = Control.FOCUS_NONE
		var r_copy: Dictionary = rec
		btn.pressed.connect(func():
			emit_signal("ui_clicked")
			if inventory.craft(r_copy):
				_refresh_all()
		)
		row.add_child(btn)
		_craft_list.add_child(row)


func _make_slot_style(selected: bool) -> StyleBoxFlat:
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = Color(0.46, 0.34, 0.21, 0.95) if selected else Color(0.24, 0.16, 0.10, 0.92)
	st.border_color = Color(1.0, 0.88, 0.34, 1.0) if selected else Color(0.54, 0.40, 0.24, 0.85)
	st.set_border_width_all(3 if selected else 2)
	st.set_corner_radius_all(4)
	return st


func _make_bar_bg() -> StyleBoxFlat:
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = Color(0.10, 0.09, 0.08, 0.90)
	st.set_corner_radius_all(4)
	return st


func _make_bar_fill(col: Color) -> StyleBoxFlat:
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = col
	st.set_corner_radius_all(4)
	return st
