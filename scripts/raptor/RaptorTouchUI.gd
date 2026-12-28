class_name RaptorTouchUI
extends CanvasLayer

## Неоновый стеклянный UI вождения в стиле GTA 6 / Россия X (safe-area под iPhone 11).

@export var controller: RaptorController
@export var vehicle: RaptorVehicle
var _speed_lbl: Label
var _gear_lbl: Label
var _holds: Array = []
var _taps: Array = []
var _fingers: Dictionary = {}
var _look: Dictionary = {}   # палец -> последняя точка (камера)

func _ready() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Стеклянная плашка спидометра (с отступом от выреза iPhone)
	var hud_panel := PanelContainer.new()
	hud_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	hud_panel.offset_left = 48
	hud_panel.offset_top = 24
	hud_panel.offset_right = 220
	hud_panel.offset_bottom = 96
	hud_panel.add_theme_stylebox_override("panel", _glass_style(Color(0.10, 0.06, 0.16, 0.80), Color(0.76, 0.34, 1.0, 0.90), 14, 2))
	root.add_child(hud_panel)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hud_panel.add_child(vbox)

	_speed_lbl = Label.new()
	_speed_lbl.text = "0 КМ/Ч"
	_speed_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speed_lbl.add_theme_font_size_override("font_size", 24)
	_speed_lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 1.0))
	vbox.add_child(_speed_lbl)

	_gear_lbl = Label.new()
	_gear_lbl.text = "P"
	_gear_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gear_lbl.add_theme_font_size_override("font_size", 15)
	_gear_lbl.add_theme_color_override("font_color", Color(0.84, 0.48, 1.0, 1.0))
	vbox.add_child(_gear_lbl)

	# Кнопки руля (слева снизу)
	var left := _make_hold_btn(root, "", Control.PRESET_BOTTOM_LEFT, Vector2(54, -138), Vector2(96, 96), func(p): controller.touch_steer = 1.0 if p else 0.0)
	var right := _make_hold_btn(root, "", Control.PRESET_BOTTOM_LEFT, Vector2(168, -138), Vector2(96, 96), func(p): controller.touch_steer = -1.0 if p else 0.0)
	# стрелки рисуем сами: значков ◀ ▶ нет в шрифте на iPhone
	_add_arrow(left, -1.0)
	_add_arrow(right, 1.0)

	# Педали (справа снизу)
	_make_hold_btn(root, "ГАЗ", Control.PRESET_BOTTOM_RIGHT, Vector2(-178, -162), Vector2(124, 124), func(p): controller.touch_throttle = 1.0 if p else 0.0, Color(0.18, 0.62, 0.42, 0.85))
	_make_hold_btn(root, "ТОРМ", Control.PRESET_BOTTOM_RIGHT, Vector2(-312, -136), Vector2(114, 96), func(p): controller.touch_brake = 1.0 if p else 0.0, Color(0.68, 0.18, 0.28, 0.85))
	_make_hold_btn(root, "РУЧ", Control.PRESET_BOTTOM_RIGHT, Vector2(-302, -234), Vector2(94, 78), func(p): controller.touch_handbrake = p)

	# Верхние правые кнопки: ВЫЙТИ + СИРЕНА
	var exit_btn := _make_tap_btn(root, "ВЫЙТИ", Control.PRESET_TOP_RIGHT, Vector2(-180, 26), Vector2(132, 48), func():
		if vehicle != null:
			vehicle.try_exit()
	)
	if vehicle != null and vehicle.has_method("toggle_siren"):
		_make_tap_btn(root, "СИРЕНА", Control.PRESET_TOP_RIGHT, Vector2(-328, 26), Vector2(132, 48), func():
			vehicle.call("toggle_siren")
		, Color(0.22, 0.34, 0.90, 0.88))

	_make_tap_btn(root, "БАГАЖНИК", Control.PRESET_TOP_RIGHT, Vector2(-328, 84), Vector2(132, 48), func():
		if vehicle != null:
			vehicle.toggle_lid("trunk")
	)
	_make_tap_btn(root, "КАПОТ", Control.PRESET_TOP_RIGHT, Vector2(-180, 84), Vector2(132, 48), func():
		if vehicle != null:
			vehicle.toggle_lid("hood")
	)
	_make_tap_btn(root, "КАМЕРА", Control.PRESET_TOP_LEFT, Vector2(48, 108), Vector2(172, 48), func():
		if vehicle != null:
			vehicle.cycle_camera()
	)

	if vehicle != null:
		vehicle.speed_changed.connect(func(kmh: float, _rpm: float, g: String):
			_speed_lbl.text = "%d КМ/Ч" % int(round(kmh))
			_gear_lbl.text = g
		)

func _input(event: InputEvent) -> void:
	if not visible:
		_release_all()
		return
	if event is InputEventScreenTouch:
		if not event.pressed or event.canceled:
			_look.erase(event.index)
			_set_finger(event.index, Vector2(-1, -1))
			return
		for t in _taps:
			if t[0].get_global_rect().has_point(event.position):
				t[1].call()
				return
		for h in _holds:
			if h[0].get_global_rect().has_point(event.position):
				_set_finger(event.index, event.position)
				return
		_look[event.index] = event.position
	elif event is InputEventScreenDrag:
		if _look.has(event.index):
			if vehicle != null:
				vehicle.cam_drag(event.position - _look[event.index])
			_look[event.index] = event.position
		else:
			_set_finger(event.index, event.position)

func _add_arrow(b: Button, dir: float) -> void:
	var p := Polygon2D.new()
	p.polygon = PackedVector2Array([Vector2(18.0 * dir, 0), Vector2(-12.0 * dir, -20), Vector2(-12.0 * dir, 20)])
	p.position = Vector2(48, 48)
	b.add_child(p)

func _set_finger(idx: int, pos: Vector2) -> void:
	var hit: Array = []
	for h in _holds:
		if h[0].get_global_rect().has_point(pos):
			hit = h
	var old: Array = _fingers.get(idx, [])
	if old == hit:
		return
	if not old.is_empty():
		old[1].call(false)
		old[0].modulate = Color.WHITE
	if hit.is_empty():
		_fingers.erase(idx)
	else:
		_fingers[idx] = hit
		hit[1].call(true)
		hit[0].modulate = Color(1.5, 1.5, 1.5)

func _release_all() -> void:
	_look.clear()
	for idx in _fingers.keys():
		_set_finger(idx, Vector2(-1, -1))

func _make_hold_btn(parent: Control, txt: String, preset: int, off: Vector2, sz: Vector2, cb: Callable, bg: Color = Color(0.12, 0.08, 0.20, 0.78)) -> Button:
	var b := Button.new()
	b.text = txt
	b.set_anchors_preset(preset)
	b.offset_left = off.x
	b.offset_top = off.y
	b.offset_right = off.x + sz.x
	b.offset_bottom = off.y + sz.y
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 18)
	b.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 1.0))
	b.add_theme_stylebox_override("normal", _glass_style(bg, Color(0.84, 0.48, 1.0, 0.82), 18, 2))
	b.add_theme_stylebox_override("pressed", _glass_style(bg.lightened(0.25), Color(1.0, 1.0, 1.0, 1.0), 18, 2))
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_holds.append([b, cb])
	parent.add_child(b)
	return b

func _make_tap_btn(parent: Control, txt: String, preset: int, off: Vector2, sz: Vector2, cb: Callable, bg: Color = Color(0.56, 0.20, 0.86, 0.88)) -> Button:
	var b := Button.new()
	b.text = txt
	b.set_anchors_preset(preset)
	b.offset_left = off.x
	b.offset_top = off.y
	b.offset_right = off.x + sz.x
	b.offset_bottom = off.y + sz.y
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 1.0))
	b.add_theme_stylebox_override("normal", _glass_style(bg, Color(0.92, 0.72, 1.0, 0.90), 14, 2))
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_taps.append([b, cb])
	parent.add_child(b)
	return b

func _glass_style(bg: Color, border: Color, radius: int, bw: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	return sb
