class_name HUD
extends CanvasLayer

## Интерфейс Кристалии с поддержкой safe area (вырез / Dynamic Island),
## анимированным хотбаром, круглой кнопкой прыжка, кольцом прогресса, HP, ДЕНЬ/НОЧЬ и FPS.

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

var selected_slot: int = 0
var _rd_idx: int = 0 # default 2 (iPhone 11)
var _sens_idx: int = 1 # default 1.0

var _fps_label: Label
var _rd_btn: Button
var _sens_btn: Button
var _time_btn: Button
var _save_btn: Button
var _inv_btn: Button
var _inv_ui: InventoryUI
var _inventory_ref: Inventory
var _hp_bar: ProgressBar
var _hp_label: Label
var _damage_flash: ColorRect
var _water_tint: ColorRect
var _toast_label: Label
var _jump_btn: Button
var _block_name_label: Label
var _hotbar_panel: PanelContainer
var _slot_buttons: Array[Button] = []
var _crosshair_node: Control

var _break_progress: float = 0.0
var _is_breaking: bool = false
var _fps_timer: float = 0.0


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
		_fps_label.text = "%d FPS" % Engine.get_frames_per_second()


func set_break_progress(active: bool, progress: float) -> void:
	_is_breaking = active
	_break_progress = clampf(progress, 0.0, 1.0)
	_crosshair_node.queue_redraw()


func set_health(hp: float, max_hp: float) -> void:
	_hp_bar.max_value = max_hp
	_hp_bar.value = hp
	_hp_label.text = "HP %d" % int(round(hp))


func flash_damage() -> void:
	_damage_flash.color = Color(0.85, 0.12, 0.12, 0.38)
	var tw: Tween = create_tween()
	tw.tween_property(_damage_flash, "color", Color(0.85, 0.12, 0.12, 0.0), 0.28)


func set_night_label(is_night: bool) -> void:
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
	return r.grow(8.0)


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

	# Верхняя левая панель: FPS + дальность + чувствительность + день/ночь
	var top_bar: HBoxContainer = HBoxContainer.new()
	top_bar.name = "TopBar"
	top_bar.add_theme_constant_override("separation", 8)
	add_child(top_bar)

	_fps_label = Label.new()
	_fps_label.text = "60 FPS"
	_fps_label.add_theme_font_size_override("font_size", 14)
	_fps_label.add_theme_color_override("font_color", Color(1.0, 0.97, 0.90))
	_fps_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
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

	# Полоска здоровья игрока (справа вверху)
	var hp_box: VBoxContainer = VBoxContainer.new()
	hp_box.name = "HpBox"
	hp_box.add_theme_constant_override("separation", 2)
	add_child(hp_box)

	_hp_label = Label.new()
	_hp_label.text = "HP 100"
	_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hp_label.add_theme_font_size_override("font_size", 12)
	_hp_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.92))
	_hp_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	_hp_label.add_theme_constant_override("shadow_offset_y", 1)
	hp_box.add_child(_hp_label)

	_hp_bar = ProgressBar.new()
	_hp_bar.custom_minimum_size = Vector2(118, 12)
	_hp_bar.min_value = 0
	_hp_bar.max_value = 100
	_hp_bar.value = 100
	_hp_bar.show_percentage = false
	var bg: StyleBoxFlat = StyleBoxFlat.new()
	bg.bg_color = Color(0.10, 0.12, 0.16, 0.58)
	bg.set_corner_radius_all(6)
	var fill: StyleBoxFlat = StyleBoxFlat.new()
	fill.bg_color = Color(0.92, 0.28, 0.30, 0.92)
	fill.set_corner_radius_all(6)
	_hp_bar.add_theme_stylebox_override("background", bg)
	_hp_bar.add_theme_stylebox_override("fill", fill)
	hp_box.add_child(_hp_bar)

	# Центральный прицел + кольцо прогресса разрушения
	_crosshair_node = Control.new()
	_crosshair_node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_crosshair_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair_node.draw.connect(_draw_crosshair)
	add_child(_crosshair_node)

	# Круглая полупрозрачная кнопка прыжка справа
	_jump_btn = Button.new()
	_jump_btn.name = "JumpBtn"
	_jump_btn.text = "ПРЫЖ"
	_jump_btn.custom_minimum_size = Vector2(78, 78)
	_jump_btn.pivot_offset = Vector2(39, 39)
	_jump_btn.focus_mode = Control.FOCUS_NONE
	_jump_btn.add_theme_font_size_override("font_size", 14)
	_jump_btn.add_theme_color_override("font_color", Color(1.0, 0.99, 0.96))
	var jb_style: StyleBoxFlat = StyleBoxFlat.new()
	jb_style.bg_color = Color(0.12, 0.16, 0.22, 0.42)
	jb_style.border_color = Color(1.0, 0.96, 0.88, 0.55)
	jb_style.set_border_width_all(2)
	jb_style.set_corner_radius_all(39)
	_jump_btn.add_theme_stylebox_override("normal", jb_style)
	var jb_pressed: StyleBoxFlat = jb_style.duplicate()
	jb_pressed.bg_color = Color(0.32, 0.82, 0.92, 0.55)
	_jump_btn.add_theme_stylebox_override("pressed", jb_pressed)
	_jump_btn.add_theme_stylebox_override("hover", jb_style)
	_jump_btn.button_down.connect(_on_jump_down)
	_jump_btn.button_up.connect(_on_jump_up)
	add_child(_jump_btn)

	# Подпись выбранного блока над хотбаром
	_block_name_label = Label.new()
	_block_name_label.name = "BlockName"
	_block_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_block_name_label.add_theme_font_size_override("font_size", 14)
	_block_name_label.add_theme_color_override("font_color", Color(1.0, 0.97, 0.90, 0.95))
	_block_name_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	_block_name_label.add_theme_constant_override("shadow_offset_y", 1)
	add_child(_block_name_label)

	# Хотбар снизу (6 блоков Кристалии)
	_hotbar_panel = PanelContainer.new()
	_hotbar_panel.name = "Hotbar"
	var hb_style: StyleBoxFlat = StyleBoxFlat.new()
	hb_style.bg_color = Color(0.08, 0.11, 0.16, 0.50)
	hb_style.border_color = Color(1.0, 0.95, 0.85, 0.28)
	hb_style.set_border_width_all(1)
	hb_style.set_corner_radius_all(18)
	hb_style.set_content_margin_all(7)
	_hotbar_panel.add_theme_stylebox_override("panel", hb_style)
	add_child(_hotbar_panel)

	_toast_label = Label.new()
	_toast_label.name = "ToastLabel"
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.modulate.a = 0.0
	_toast_label.add_theme_font_size_override("font_size", 14)
	_toast_label.add_theme_color_override("font_color", Color(0.86, 1.0, 0.92))
	_toast_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	_toast_label.add_theme_constant_override("shadow_offset_y", 1)
	add_child(_toast_label)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 5)
	_hotbar_panel.add_child(hbox)

	for i in range(BlockRegistry.HOTBAR_BLOCKS.size()):
		var bid: int = BlockRegistry.HOTBAR_BLOCKS[i]
		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(42, 42)
		btn.pivot_offset = Vector2(21, 21)
		btn.focus_mode = Control.FOCUS_NONE
		var swatch: ColorRect = ColorRect.new()
		swatch.color = BlockRegistry.get_swatch_color(bid)
		swatch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		swatch.offset_left = 8
		swatch.offset_top = 8
		swatch.offset_right = -8
		swatch.offset_bottom = -8
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(swatch)

		var idx_copy: int = i
		btn.pressed.connect(func(): _select_slot(idx_copy))
		hbox.add_child(btn)
		_slot_buttons.append(btn)

	_select_slot(0, false)


func _make_pill_button(label_text: String) -> Button:
	var btn: Button = Button.new()
	btn.text = label_text
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 12)
	btn.add_theme_color_override("font_color", Color(1.0, 0.98, 0.92))
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = Color(0.10, 0.14, 0.20, 0.48)
	st.border_color = Color(1.0, 0.96, 0.88, 0.35)
	st.set_border_width_all(1)
	st.set_corner_radius_all(12)
	st.content_margin_left = 10
	st.content_margin_right = 10
	st.content_margin_top = 4
	st.content_margin_bottom = 4
	btn.add_theme_stylebox_override("normal", st)
	btn.add_theme_stylebox_override("hover", st)
	btn.add_theme_stylebox_override("pressed", st)
	return btn


func _select_slot(slot_idx: int, play_feedback: bool = true) -> void:
	selected_slot = clampi(slot_idx, 0, BlockRegistry.HOTBAR_BLOCKS.size() - 1)
	var bid: int = BlockRegistry.HOTBAR_BLOCKS[selected_slot]
	_block_name_label.text = str(BlockRegistry.NAMES.get(bid, ""))

	for i in range(_slot_buttons.size()):
		var b: Button = _slot_buttons[i]
		var st: StyleBoxFlat = StyleBoxFlat.new()
		st.set_corner_radius_all(12)
		if i == selected_slot:
			st.bg_color = Color(0.32, 0.82, 0.92, 0.42)
			st.border_color = Color(1.0, 0.98, 0.92, 0.95)
			st.set_border_width_all(2)
			var tw: Tween = create_tween()
			tw.tween_property(b, "scale", Vector2(1.14, 1.14), 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(b, "scale", Vector2(1.06, 1.06), 0.10)
		else:
			st.bg_color = Color(0.14, 0.18, 0.24, 0.36)
			st.border_color = Color(1.0, 1.0, 1.0, 0.18)
			st.set_border_width_all(1)
			var tw2: Tween = create_tween()
			tw2.tween_property(b, "scale", Vector2(1.0, 1.0), 0.10)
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
	return _inv_ui != null and _inv_ui.visible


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
	var left: float = 20.0
	var right: float = 20.0
	var top: float = 12.0
	var bottom: float = 14.0
	if win.x > 0 and win.y > 0 and sa.size.x > 0 and sa.size.y > 0:
		var sx: float = vp.x / float(win.x)
		var sy: float = vp.y / float(win.y)
		left = clampf(float(sa.position.x) * sx + 8.0, 20.0, 62.0)
		top = clampf(float(sa.position.y) * sy + 8.0, 12.0, 28.0)
		right = clampf(float(maxi(0, win.x - (sa.position.x + sa.size.x))) * sx + 8.0, 20.0, 62.0)
		bottom = clampf(float(maxi(0, win.y - (sa.position.y + sa.size.y))) * sy + 8.0, 14.0, 34.0)

	var top_bar: Control = get_node_or_null("TopBar")
	if top_bar:
		top_bar.position = Vector2(left, top)

	var hp_box: Control = get_node_or_null("HpBox")
	if hp_box:
		hp_box.position = Vector2(vp.x - right - 122.0, top)

	var hb_size: Vector2 = _hotbar_panel.get_combined_minimum_size()
	_hotbar_panel.position = Vector2((vp.x - hb_size.x) * 0.5, vp.y - hb_size.y - bottom)
	_block_name_label.size = Vector2(200, 22)
	_block_name_label.position = Vector2((vp.x - 200.0) * 0.5, _hotbar_panel.position.y - 24.0)
	_toast_label.size = Vector2(240, 24)
	_toast_label.position = Vector2((vp.x - 240.0) * 0.5, top + 34.0)

	_jump_btn.position = Vector2(vp.x - right - 78.0, vp.y - bottom - 96.0)


func _draw_crosshair() -> void:
	var c: Vector2 = _crosshair_node.size * 0.5
	_crosshair_node.draw_circle(c, 3.0, Color(1.0, 0.99, 0.94, 0.85))
	_crosshair_node.draw_arc(c, 4.5, 0.0, TAU, 16, Color(0.0, 0.0, 0.0, 0.35), 1.5, true)
	if _is_breaking and _break_progress > 0.01:
		var end_angle: float = -PI * 0.5 + TAU * _break_progress
		_crosshair_node.draw_arc(c, 19.0, 0.0, TAU, 36, Color(1.0, 1.0, 1.0, 0.22), 3.5, true)
		_crosshair_node.draw_arc(c, 19.0, -PI * 0.5, end_angle, 36, Color(0.36, 0.92, 1.0, 0.95), 4.0, true)
