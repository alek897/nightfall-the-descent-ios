class_name LootModal
extends Control

## Неоновое меню обыска трупа + стек уведомлений о подборе предметов 1в1 по референсам GTA 6 / Россия X.

const TEX_BAG := "res://assets/textures/loot_bag.jpg"
const TEX_AMMO := "res://assets/textures/loot_ammo.jpg"
const TEX_MONEY := "res://assets/textures/loot_money.jpg"
const TEX_AK74 := "res://assets/textures/loot_ak74.jpg"
const TEX_PM := "res://assets/textures/loot_pm.jpg"

var _backdrop: ColorRect
var _card: PanelContainer
var _card_border_tw: Tween
var _title_lbl: Label
var _sub_lbl: Label
var _body_row: HBoxContainer
var _left_art: TextureRect
var _right_box: VBoxContainer
var _action_btn: Button
var _back_btn: Button

var _toast_stack: VBoxContainer
var _items: Array[Dictionary] = []
var _selected_idx: int = -1 # -1 = общий список, >= 0 = детальная карточка предмета
var _on_take_item: Callable
var _on_take_all: Callable
var _is_open: bool = false

func _ready() -> void:
	name = "LootModal"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_toast_stack()
	_build_modal()

func _build_toast_stack() -> void:
	_toast_stack = VBoxContainer.new()
	_toast_stack.name = "PickupToastStack"
	_toast_stack.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_toast_stack.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_toast_stack.offset_right = -18
	_toast_stack.offset_left = -318
	_toast_stack.offset_top = 126
	_toast_stack.offset_bottom = 390
	_toast_stack.add_theme_constant_override("separation", 10)
	_toast_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast_stack)

func _build_modal() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.05, 0.02, 0.09, 0.62)
	_backdrop.visible = false
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.add_child(center)

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(740, 420)
	_card.pivot_offset = Vector2(370, 210)
	_card.add_theme_stylebox_override("panel", _make_neon_glass_style(Color(0.09, 0.05, 0.14, 0.90), Color(0.74, 0.30, 1.0, 0.96), 18, 2, 18))
	center.add_child(_card)

	var root_col := VBoxContainer.new()
	root_col.add_theme_constant_override("separation", 14)
	_card.add_child(root_col)

	# Шапка: лупа + ОБЫСК ТРУПА + подзаголовок + крестик
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	root_col.add_child(header)

	var loupe := _make_loupe_icon()
	header.add_child(loupe)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 2)
	header.add_child(title_col)

	_title_lbl = Label.new()
	_title_lbl.text = "ОБЫСК ТРУПА"
	_title_lbl.add_theme_font_size_override("font_size", 24)
	_title_lbl.add_theme_color_override("font_color", Color(0.98, 0.96, 1.0, 1.0))
	title_col.add_child(_title_lbl)

	_sub_lbl = Label.new()
	_sub_lbl.text = "Вы нашли следующие предметы:"
	_sub_lbl.add_theme_font_size_override("font_size", 14)
	_sub_lbl.add_theme_color_override("font_color", Color(0.84, 0.78, 0.94, 0.88))
	title_col.add_child(_sub_lbl)

	_back_btn = Button.new()
	_back_btn.text = "←"
	_back_btn.custom_minimum_size = Vector2(38, 38)
	_back_btn.focus_mode = Control.FOCUS_NONE
	_back_btn.visible = false
	_back_btn.add_theme_font_size_override("font_size", 20)
	_back_btn.add_theme_color_override("font_color", Color(0.86, 0.62, 1.0, 0.95))
	_back_btn.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_back_btn.add_theme_stylebox_override("hover", _make_neon_glass_style(Color(0.28, 0.14, 0.42, 0.55), Color(0.76, 0.34, 1.0, 0.7), 10, 1, 2))
	_back_btn.pressed.connect(func():
		_selected_idx = -1
		_render_state()
	)
	header.add_child(_back_btn)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(40, 40)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_size_override("font_size", 22)
	close_btn.add_theme_color_override("font_color", Color(0.84, 0.46, 1.0, 0.98))
	close_btn.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	close_btn.add_theme_stylebox_override("hover", _make_neon_glass_style(Color(0.32, 0.12, 0.44, 0.55), Color(0.88, 0.38, 1.0, 0.75), 10, 1, 2))
	close_btn.pressed.connect(close_modal)
	header.add_child(close_btn)

	var div := ColorRect.new()
	div.custom_minimum_size = Vector2(0, 1)
	div.color = Color(0.72, 0.36, 0.98, 0.38)
	root_col.add_child(div)

	# Тело: слева арт (сумка или выбранный предмет), справа список или количество
	_body_row = HBoxContainer.new()
	_body_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_row.add_theme_constant_override("separation", 18)
	root_col.add_child(_body_row)

	var art_frame := PanelContainer.new()
	art_frame.custom_minimum_size = Vector2(215, 232)
	art_frame.add_theme_stylebox_override("panel", _make_neon_glass_style(Color(0.11, 0.05, 0.16, 0.75), Color(0.68, 0.28, 0.95, 0.42), 14, 1, 4))
	_body_row.add_child(art_frame)

	_left_art = TextureRect.new()
	_left_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_left_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_left_art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left_art.size_flags_vertical = Control.SIZE_EXPAND_FILL
	art_frame.add_child(_left_art)

	_right_box = VBoxContainer.new()
	_right_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_right_box.add_theme_constant_override("separation", 8)
	_body_row.add_child(_right_box)

	# Нижняя градиентная неоновая кнопка
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	root_col.add_child(btn_row)

	_action_btn = Button.new()
	_action_btn.text = "✓  Забрать всё"
	_action_btn.custom_minimum_size = Vector2(268, 48)
	_action_btn.focus_mode = Control.FOCUS_NONE
	_action_btn.add_theme_font_size_override("font_size", 17)
	_action_btn.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 1.0))
	_action_btn.add_theme_stylebox_override("normal", _make_neon_glass_style(Color(0.66, 0.24, 0.96, 0.94), Color(0.95, 0.68, 1.0, 0.95), 14, 2, 10))
	_action_btn.add_theme_stylebox_override("hover", _make_neon_glass_style(Color(0.76, 0.34, 1.0, 1.0), Color(1.0, 0.80, 1.0, 1.0), 14, 2, 10))
	_action_btn.add_theme_stylebox_override("pressed", _make_neon_glass_style(Color(0.52, 0.16, 0.82, 1.0), Color(0.90, 0.56, 1.0, 1.0), 14, 2, 10))
	_action_btn.pressed.connect(_on_action_pressed)
	btn_row.add_child(_action_btn)

func open_corpse_loot(items: Array[Dictionary], on_take_item: Callable, on_take_all: Callable) -> void:
	if items.is_empty():
		return
	_items = items.duplicate(true)
	_on_take_item = on_take_item
	_on_take_all = on_take_all
	_selected_idx = -1
	_is_open = true
	_backdrop.visible = true
	_backdrop.modulate.a = 0.0
	_card.scale = Vector2(0.88, 0.88)
	_render_state()

	AudioManager.play_ui_apply(-2.0, 1.05)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_backdrop, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_card, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func close_modal() -> void:
	if not _is_open:
		return
	_is_open = false
	AudioManager.play_ui_back()
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_backdrop, "modulate:a", 0.0, 0.16)
	tw.tween_property(_card, "scale", Vector2(0.93, 0.93), 0.16)
	tw.chain().tween_callback(func():
		_backdrop.visible = false
	)

func _render_state() -> void:
	for c in _right_box.get_children():
		c.queue_free()

	if _selected_idx >= 0 and _selected_idx < _items.size():
		var item: Dictionary = _items[_selected_idx]
		_back_btn.visible = true
		_left_art.texture = load(String(item.get("tex", TEX_BAG))) as Texture2D
		_left_art.get_parent().custom_minimum_size = Vector2(360, 236)
		_action_btn.text = "✓  Забрать"

		var info := PanelContainer.new()
		info.custom_minimum_size = Vector2(0, 140)
		info.add_theme_stylebox_override("panel", _make_neon_glass_style(Color(0.14, 0.07, 0.22, 0.82), Color(0.68, 0.30, 0.96, 0.65), 14, 1, 16))
		_right_box.add_child(info)

		var iv := VBoxContainer.new()
		iv.add_theme_constant_override("separation", 10)
		info.add_child(iv)

		var name_row := HBoxContainer.new()
		name_row.add_theme_constant_override("separation", 10)
		iv.add_child(name_row)

		var mini := TextureRect.new()
		mini.texture = load(String(item.get("tex", TEX_BAG))) as Texture2D
		mini.custom_minimum_size = Vector2(44, 44)
		mini.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mini.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		name_row.add_child(mini)

		var n_lbl := Label.new()
		n_lbl.text = String(item.get("name", "Предмет"))
		n_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		n_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n_lbl.add_theme_font_size_override("font_size", 18)
		n_lbl.add_theme_color_override("font_color", Color(0.98, 0.96, 1.0, 1.0))
		name_row.add_child(n_lbl)

		var sep := ColorRect.new()
		sep.custom_minimum_size = Vector2(0, 1)
		sep.color = Color(0.74, 0.36, 1.0, 0.35)
		iv.add_child(sep)

		var cap := Label.new()
		cap.text = "Количество:"
		cap.add_theme_font_size_override("font_size", 13)
		cap.add_theme_color_override("font_color", Color(0.80, 0.72, 0.92, 0.85))
		iv.add_child(cap)

		var q_lbl := Label.new()
		q_lbl.text = String(item.get("qty_text", "x1"))
		q_lbl.add_theme_font_size_override("font_size", 28)
		q_lbl.add_theme_color_override("font_color", Color(0.84, 0.44, 1.0, 1.0))
		iv.add_child(q_lbl)
	else:
		_back_btn.visible = false
		_left_art.texture = load(TEX_BAG) as Texture2D
		_left_art.get_parent().custom_minimum_size = Vector2(215, 232)
		_action_btn.text = "✓  Забрать всё"

		for i in _items.size():
			var item: Dictionary = _items[i]
			var row_btn := Button.new()
			row_btn.custom_minimum_size = Vector2(0, 44)
			row_btn.focus_mode = Control.FOCUS_NONE
			row_btn.add_theme_stylebox_override("normal", _make_neon_glass_style(Color(0.15, 0.08, 0.24, 0.78), Color(0.68, 0.32, 0.96, 0.48), 10, 1, 8))
			row_btn.add_theme_stylebox_override("hover", _make_neon_glass_style(Color(0.28, 0.12, 0.44, 0.88), Color(0.86, 0.46, 1.0, 0.92), 10, 1, 8))
			row_btn.pressed.connect(func(idx := i):
				_selected_idx = idx
				_render_state()
			)

			var h := HBoxContainer.new()
			h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			h.offset_left = 10
			h.offset_right = -12
			h.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_theme_constant_override("separation", 10)
			row_btn.add_child(h)

			var ic := TextureRect.new()
			ic.texture = load(String(item.get("tex", TEX_BAG))) as Texture2D
			ic.custom_minimum_size = Vector2(30, 30)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			h.add_child(ic)

			var nl := Label.new()
			nl.text = String(item.get("name", "Предмет"))
			nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nl.add_theme_font_size_override("font_size", 15)
			nl.add_theme_color_override("font_color", Color(0.96, 0.95, 1.0, 0.96))
			h.add_child(nl)

			var ql := Label.new()
			ql.text = String(item.get("qty_text", "x1"))
			ql.add_theme_font_size_override("font_size", 15)
			ql.add_theme_color_override("font_color", Color(0.84, 0.44, 1.0, 1.0))
			h.add_child(ql)

			row_btn.modulate.a = 0.0
			_right_box.add_child(row_btn)
			var tw := create_tween()
			tw.tween_interval(0.04 * float(i))
			tw.tween_property(row_btn, "modulate:a", 1.0, 0.16)

func _on_action_pressed() -> void:
	if _selected_idx >= 0 and _selected_idx < _items.size():
		var item: Dictionary = _items[_selected_idx]
		if _on_take_item.is_valid():
			_on_take_item.call(item)
		push_pickup_toast(String(item.get("name", "Предмет")), String(item.get("qty_text", "x1")), String(item.get("tex", TEX_BAG)))
		_items.remove_at(_selected_idx)
		_selected_idx = -1
		if _items.is_empty():
			close_modal()
		else:
			_render_state()
	else:
		if _on_take_all.is_valid():
			_on_take_all.call(_items)
		for it in _items:
			push_pickup_toast(String(it.get("name", "Предмет")), String(it.get("qty_text", "x1")), String(it.get("tex", TEX_BAG)))
		_items.clear()
		close_modal()

## Выдвигает неоновое уведомление справа («Вы подобрали: АК-74 ×1 ✓») 1в1 как на референсе
func push_pickup_toast(item_name: String, qty_text: String, tex_path: String = TEX_BAG) -> void:
	if _toast_stack == null:
		return
	while _toast_stack.get_child_count() >= 3:
		var old := _toast_stack.get_child(0)
		_toast_stack.remove_child(old)
		old.queue_free()

	var pill := PanelContainer.new()
	pill.custom_minimum_size = Vector2(288, 60)
	pill.add_theme_stylebox_override("panel", _make_neon_glass_style(Color(0.14, 0.06, 0.24, 0.88), Color(0.76, 0.30, 1.0, 0.94), 12, 2, 10))
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	pill.add_child(row)

	var ic := TextureRect.new()
	ic.texture = load(tex_path) as Texture2D
	ic.custom_minimum_size = Vector2(46, 38)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(ic)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 1)
	row.add_child(col)

	var cap := Label.new()
	cap.text = "Вы подобрали:"
	cap.add_theme_font_size_override("font_size", 11)
	cap.add_theme_color_override("font_color", Color(0.84, 0.76, 0.96, 0.86))
	col.add_child(cap)

	var val := Label.new()
	val.text = "%s %s" % [item_name, qty_text]
	val.add_theme_font_size_override("font_size", 13)
	val.add_theme_color_override("font_color", Color(0.99, 0.98, 1.0, 1.0))
	col.add_child(val)

	var check := PanelContainer.new()
	check.custom_minimum_size = Vector2(26, 26)
	check.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	check.add_theme_stylebox_override("panel", _make_neon_glass_style(Color(0.62, 0.24, 0.96, 0.95), Color(0.92, 0.70, 1.0, 0.95), 13, 1, 2))
	row.add_child(check)

	var ck := Label.new()
	ck.text = "✓"
	ck.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ck.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ck.add_theme_font_size_override("font_size", 14)
	ck.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 1.0))
	check.add_child(ck)

	_toast_stack.add_child(pill)
	pill.modulate.a = 0.0
	pill.position.x = 220.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(pill, "modulate:a", 1.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(pill, "position:x", 0.0, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.chain().tween_interval(2.6)
	tw.chain().tween_property(pill, "modulate:a", 0.0, 0.26)
	tw.chain().tween_callback(func():
		if is_instance_valid(pill):
			pill.queue_free()
	)

func _make_loupe_icon() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(36, 36)
	c.draw.connect(func():
		c.draw_arc(Vector2(15, 15), 10.5, 0.0, TAU, 28, Color(0.96, 0.88, 1.0, 1.0), 3.2, true)
		c.draw_line(Vector2(22.5, 22.5), Vector2(32, 32), Color(0.84, 0.44, 1.0, 1.0), 4.0, true)
	)
	return c

func _make_neon_glass_style(bg: Color, border: Color, radius: int, border_w: int, pad: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	return sb
