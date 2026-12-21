extends CanvasLayer
class_name MapEditorUI

## iPhone-adapted, Safe-Area-aware glassmorphic UI for the embedded 3D Map Editor.
## Top bar, collapsible Library panel (10 categories, search, Import GLB),
## collapsible Inspector/Tools panel (Move/Rotate/Scale, Physics, Terrain, Roads, Environment),
## My Maps modal, FileDialog for real runtime GLB import, and Hide UI toggle.

const BG_GLASS := Color(0.06, 0.06, 0.10, 0.86)
const BORDER := Color(1, 1, 1, 0.16)
const ACCENT := Color(0.96, 0.42, 0.32)

var ed: MapEditorManager = null
var _root: Control = null
var _top_bar: HBoxContainer = null
var _left_panel: PanelContainer = null
var _right_panel: PanelContainer = null
var _status_lbl: Label = null
var _map_name_lbl: Label = null
var _lib_list: VBoxContainer = null
var _search_edit: LineEdit = null
var _cat_filter: String = "All"
var _panels_hidden: bool = false
var _modal: PanelContainer = null
var _file_dialog: FileDialog = null
var _hide_btn: Button = null

func setup(p_ed: MapEditorManager) -> void:
	ed = p_ed
	layer = 25
	_build_ui()
	ed.import_mgr.library_changed.connect(_rebuild_library)
	ed.import_mgr.import_error.connect(func(msg: String) -> void: set_status("Ошибка: " + msg))
	ed.import_mgr.import_warning.connect(func(msg: String) -> void: set_status(msg))
	ed.export_mgr.export_finished.connect(func(_ok: bool, _p: String, msg: String) -> void: set_status(msg))
	_rebuild_library()

func _sb(col: Color = BG_GLASS, r: int = 10, b: Color = BORDER) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.border_color = b
	s.border_width_left = 1
	s.border_width_right = 1
	s.border_width_top = 1
	s.border_width_bottom = 1
	s.corner_radius_top_left = r
	s.corner_radius_top_right = r
	s.corner_radius_bottom_left = r
	s.corner_radius_bottom_right = r
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s

func _safe_x() -> float:
	var s := DisplayServer.get_display_safe_area()
	if s.size.x > 0 and s.position.x > 0:
		return clampf(float(s.position.x) * 0.4 + 14.0, 20.0, 54.0)
	return 14.0

func _btn(txt: String, cb: Callable, col: Color = Color(0.16, 0.17, 0.24, 0.94), min_w: float = 0.0) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 10)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", _sb(col, 8))
	if min_w > 0.0:
		b.custom_minimum_size = Vector2(min_w, 28)
	b.pressed.connect(cb)
	return b

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	var sx := _safe_x()

	# TOP BAR
	var top_bg := PanelContainer.new()
	top_bg.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bg.offset_left = sx
	top_bg.offset_right = -sx
	top_bg.offset_top = 8
	top_bg.offset_bottom = 48
	top_bg.add_theme_stylebox_override("panel", _sb(BG_GLASS, 12))
	_root.add_child(top_bg)

	_top_bar = HBoxContainer.new()
	_top_bar.add_theme_constant_override("separation", 5)
	top_bg.add_child(_top_bar)

	_top_bar.add_child(_btn("← Меню", ed.return_to_main_menu))
	_top_bar.add_child(_btn("Новая", ed.create_new_map))
	_top_bar.add_child(_btn("Карты", _show_maps_modal))
	_top_bar.add_child(_btn("Сохр.", func() -> void: ed.save_current_map(), Color(0.18, 0.44, 0.28)))
	_top_bar.add_child(_btn("Экспорт GLB", func() -> void: ed.export_current_map_glb(), Color(0.22, 0.38, 0.62)))
	_top_bar.add_child(_btn("↶", func() -> void: ed.undo_redo.undo()))
	_top_bar.add_child(_btn("↷", func() -> void: ed.undo_redo.redo()))

	_map_name_lbl = Label.new()
	_map_name_lbl.text = ed.current_map_name
	_map_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_map_name_lbl.add_theme_font_size_override("font_size", 11)
	_map_name_lbl.add_theme_color_override("font_color", Color(0.95, 0.86, 0.72))
	_top_bar.add_child(_map_name_lbl)

	_top_bar.add_child(_btn("▶ PLAY TEST", ed.start_play_test, ACCENT))

	_hide_btn = _btn("👁", _toggle_panels)
	_hide_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_hide_btn.offset_left = -(sx + 38)
	_hide_btn.offset_right = -sx
	_hide_btn.offset_top = 56
	_hide_btn.offset_bottom = 86
	_root.add_child(_hide_btn)

	# LEFT PANEL: Library & GLB Import
	_left_panel = PanelContainer.new()
	_left_panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_left_panel.offset_left = sx
	_left_panel.offset_top = 56
	_left_panel.offset_right = sx + 216
	_left_panel.offset_bottom = -38
	_left_panel.add_theme_stylebox_override("panel", _sb(BG_GLASS, 12))
	_root.add_child(_left_panel)

	var lvb := VBoxContainer.new()
	lvb.add_theme_constant_override("separation", 5)
	_left_panel.add_child(lvb)

	lvb.add_child(_btn("+ Импорт 3D (.GLB)", _open_import_dialog, Color(0.18, 0.48, 0.78)))

	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "Поиск моделей..."
	_search_edit.add_theme_font_size_override("font_size", 10)
	_search_edit.text_changed.connect(func(_t: String) -> void: _rebuild_library())
	lvb.add_child(_search_edit)

	var cat_opt := OptionButton.new()
	cat_opt.add_theme_font_size_override("font_size", 10)
	for c in MapImportManager.CATEGORIES:
		cat_opt.add_item(c)
	cat_opt.item_selected.connect(func(idx: int) -> void:
		_cat_filter = MapImportManager.CATEGORIES[idx]
		_rebuild_library()
	)
	lvb.add_child(cat_opt)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lvb.add_child(scroll)

	_lib_list = VBoxContainer.new()
	_lib_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lib_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_lib_list)

	# RIGHT PANEL: Tools (Transform, Object Actions, Terrain, Road, Environment, Physics)
	_right_panel = PanelContainer.new()
	_right_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_right_panel.offset_left = -(sx + 216)
	_right_panel.offset_right = -sx
	_right_panel.offset_top = 92
	_right_panel.offset_bottom = -38
	_right_panel.add_theme_stylebox_override("panel", _sb(BG_GLASS, 12))
	_root.add_child(_right_panel)

	var rscroll := ScrollContainer.new()
	_right_panel.add_child(rscroll)
	var rvb := VBoxContainer.new()
	rvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rvb.add_theme_constant_override("separation", 5)
	rscroll.add_child(rvb)

	rvb.add_child(_lbl("ТРАНСФОРМАЦИЯ"))
	var t_row := HBoxContainer.new()
	t_row.add_child(_btn("Move", func() -> void: ed.transform_ctrl.mode = MapTransformController.Mode.MOVE))
	t_row.add_child(_btn("Rotate", func() -> void: ed.transform_ctrl.mode = MapTransformController.Mode.ROTATE))
	t_row.add_child(_btn("Scale", func() -> void: ed.transform_ctrl.mode = MapTransformController.Mode.SCALE))
	rvb.add_child(t_row)

	for ax in ["X", "Y", "Z"]:
		var ar := HBoxContainer.new()
		ar.add_child(_btn(ax + " -", func() -> void: ed.transform_ctrl.nudge_axis(ax, -1.0)))
		ar.add_child(_btn(ax + " +", func() -> void: ed.transform_ctrl.nudge_axis(ax, 1.0)))
		rvb.add_child(ar)

	rvb.add_child(_lbl("ОБЪЕКТ"))
	var o1 := HBoxContainer.new()
	o1.add_child(_btn("Дубль", func() -> void:
		var p := ed.selection_ctrl.get_primary()
		if p != null:
			var d := ed.object_mgr.duplicate_node(p)
			ed.selection_ctrl.select_single(d)
	))
	o1.add_child(_btn("Удалить", func() -> void:
		ed.object_mgr.delete_nodes(ed.selection_ctrl.selected)
		ed.selection_ctrl.clear_selection()
	, Color(0.54, 0.16, 0.18)))
	rvb.add_child(o1)

	var o2 := HBoxContainer.new()
	o2.add_child(_btn("Коп.", func() -> void: ed.object_mgr.copy_nodes(ed.selection_ctrl.selected)))
	o2.add_child(_btn("Вст.", func() -> void: ed.object_mgr.paste_nodes()))
	o2.add_child(_btn("Все", func() -> void: ed.selection_ctrl.select_all()))
	rvb.add_child(o2)

	var o3 := HBoxContainer.new()
	o3.add_child(_btn("Замок", func() -> void: ed.object_mgr.toggle_lock(ed.selection_ctrl.selected)))
	o3.add_child(_btn("Скрыть", func() -> void: ed.object_mgr.toggle_hide(ed.selection_ctrl.selected)))
	o3.add_child(_btn("Мульти", func() -> void: ed.selection_ctrl.multi_mode = not ed.selection_ctrl.multi_mode))
	rvb.add_child(o3)

	rvb.add_child(_lbl("ФИЗИКА"))
	var ph := HBoxContainer.new()
	ph.add_child(_btn("Static", func() -> void:
		for n in ed.selection_ctrl.selected:
			ed.physics_mgr.apply_physics(n, true, "static")
	))
	ph.add_child(_btn("Rigid", func() -> void:
		for n in ed.selection_ctrl.selected:
			ed.physics_mgr.apply_physics(n, true, "rigid")
	))
	ph.add_child(_btn("Выкл", func() -> void:
		for n in ed.selection_ctrl.selected:
			ed.physics_mgr.apply_physics(n, false)
	))
	rvb.add_child(ph)

	rvb.add_child(_lbl("РЕЛЬЕФ (TERRAIN)"))
	var tr1 := HBoxContainer.new()
	tr1.add_child(_btn("+ Холм", func() -> void: ed.terrain_ed.sculpt_at(ed.camera_ctrl.target, 12.0, 1.0)))
	tr1.add_child(_btn("- Яма", func() -> void: ed.terrain_ed.sculpt_at(ed.camera_ctrl.target, 12.0, -0.8)))
	tr1.add_child(_btn("Ровно", func() -> void: ed.terrain_ed.flatten_all()))
	rvb.add_child(tr1)
	var tr2 := HBoxContainer.new()
	for mk in ["grass", "sand", "dirt", "stone"]:
		tr2.add_child(_btn(mk.substr(0, 2).to_upper(), func() -> void: ed.terrain_ed.set_material_kind(mk)))
	rvb.add_child(tr2)

	rvb.add_child(_lbl("ДОРОГИ"))
	var rd := HBoxContainer.new()
	rd.add_child(_btn("+ Прямая", func() -> void: ed.road_ed.add_road_segment(ed.camera_ctrl.target, 18.0, 8.0, 0.0, true, false)))
	rd.add_child(_btn("+ Перекр.", func() -> void: ed.road_ed.add_road_segment(ed.camera_ctrl.target, 10.0, 10.0, 0.0, false, true)))
	rvb.add_child(rd)

	rvb.add_child(_lbl("ОКРУЖЕНИЕ"))
	var ev := HBoxContainer.new()
	ev.add_child(_btn("День", func() -> void: ed.set_sky_mood("day")))
	ev.add_child(_btn("Закат", func() -> void: ed.set_sky_mood("sunset")))
	ev.add_child(_btn("Ночь", func() -> void: ed.set_sky_mood("night")))
	rvb.add_child(ev)

	# BOTTOM STATUS BAR
	var sbar := PanelContainer.new()
	sbar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	sbar.offset_left = sx
	sbar.offset_right = -sx
	sbar.offset_top = -32
	sbar.offset_bottom = -6
	sbar.add_theme_stylebox_override("panel", _sb(BG_GLASS, 8))
	_root.add_child(sbar)
	_status_lbl = Label.new()
	_status_lbl.text = "Map Editor готов"
	_status_lbl.add_theme_font_size_override("font_size", 10)
	_status_lbl.add_theme_color_override("font_color", Color(0.86, 0.90, 0.96))
	sbar.add_child(_status_lbl)

	# Real FileDialog for runtime GLB picking
	_file_dialog = FileDialog.new()
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.filters = PackedStringArray(["*.glb, *.gltf ; 3D Models (GLB/GLTF)"])
	_file_dialog.use_native_dialog = true
	_file_dialog.file_selected.connect(func(path: String) -> void:
		var entry := ed.import_mgr.import_glb_file(path, _cat_filter if _cat_filter != "All" else "Custom")
		if not entry.is_empty():
			set_status("Импортировано: " + String(entry["name"]))
	)
	add_child(_file_dialog)

func _lbl(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 9)
	l.add_theme_color_override("font_color", Color(1.0, 0.72, 0.36))
	return l

func refresh_header() -> void:
	if _map_name_lbl != null:
		_map_name_lbl.text = ed.current_map_name

func set_status(txt: String) -> void:
	if _status_lbl != null:
		_status_lbl.text = txt

func _toggle_panels() -> void:
	_panels_hidden = not _panels_hidden
	_left_panel.visible = not _panels_hidden
	_right_panel.visible = not _panels_hidden

func _open_import_dialog() -> void:
	_file_dialog.popup_centered_ratio(0.75)

func _rebuild_library() -> void:
	if _lib_list == null:
		return
	for c in _lib_list.get_children():
		c.queue_free()
	var q := _search_edit.text.strip_edges().to_lower() if _search_edit != null else ""
	for it in ed.import_mgr.library:
		var cat := String(it.get("category", "Custom"))
		var nm := String(it.get("name", "Model"))
		if _cat_filter != "All" and cat != _cat_filter:
			continue
		if q != "" and not (q in nm.to_lower()):
			continue
		var entry: Dictionary = it
		var row := HBoxContainer.new()
		var add_b := _btn("+ " + nm, func() -> void:
			var n := ed.object_mgr.spawn_from_library(entry, ed.camera_ctrl.target)
			if n != null:
				ed.selection_ctrl.select_single(n)
				set_status("Добавлено: " + nm)
		)
		add_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.add_child(add_b)
		if not bool(entry.get("builtin", false)):
			row.add_child(_btn("✕", func() -> void:
				ed.import_mgr.remove_library_item(String(entry.get("id", "")))
			, Color(0.45, 0.16, 0.18)))
		_lib_list.add_child(row)

func _show_maps_modal() -> void:
	if _modal != null and is_instance_valid(_modal):
		_modal.queue_free()
		_modal = null
		return
	_modal = PanelContainer.new()
	_modal.set_anchors_preset(Control.PRESET_CENTER)
	_modal.custom_minimum_size = Vector2(360, 260)
	_modal.add_theme_stylebox_override("panel", _sb(Color(0.06, 0.06, 0.12, 0.96), 14))
	_root.add_child(_modal)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_modal.add_child(vb)

	var hdr := HBoxContainer.new()
	var title := _lbl("МОИ КАРТЫ")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	hdr.add_child(_btn("✕", func() -> void:
		_modal.queue_free()
		_modal = null
	))
	vb.add_child(hdr)

	var maps := ed.save_mgr.list_maps()
	if maps.is_empty():
		vb.add_child(_lbl("Сохранённых карт пока нет"))
	for m in maps:
		var fn := String(m["file"])
		var row := HBoxContainer.new()
		var open_b := _btn("%s (%d об.)" % [String(m["name"]), int(m["objects"])], func() -> void:
			var data := ed.save_mgr.load_map(fn)
			if not data.is_empty():
				ed.apply_map_payload(data)
				set_status("Открыта карта: " + String(m["name"]))
			_modal.queue_free()
			_modal = null
		)
		open_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(open_b)
		row.add_child(_btn("✕", func() -> void:
			ed.save_mgr.delete_map(fn)
			_modal.queue_free()
			_modal = null
			_show_maps_modal()
		, Color(0.45, 0.16, 0.18)))
		vb.add_child(row)
