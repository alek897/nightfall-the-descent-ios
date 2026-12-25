class_name RaptorTouchUI
extends CanvasLayer

## Мобильный HUD для управления Ford F-150 Raptor на iPhone (газ, тормоз, руль, ручник, P-R-N-D, E).

@export var controller: RaptorController
@export var vehicle: RaptorVehicle
var _speed_lbl: Label
var _gear_lbl: Label

func _ready() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_speed_lbl = Label.new()
	_speed_lbl.position = Vector2(28, 22)
	_speed_lbl.add_theme_font_size_override("font_size", 28)
	_speed_lbl.text = "0 км/ч"
	root.add_child(_speed_lbl)

	_gear_lbl = Label.new()
	_gear_lbl.position = Vector2(28, 56)
	_gear_lbl.add_theme_font_size_override("font_size", 18)
	_gear_lbl.text = "P"
	root.add_child(_gear_lbl)

	_make_hold_btn(root, "◀", Rect2(36, 540, 96, 96), func(p): controller.touch_steer = 1.0 if p else 0.0)
	_make_hold_btn(root, "▶", Rect2(148, 540, 96, 96), func(p): controller.touch_steer = -1.0 if p else 0.0)
	_make_hold_btn(root, "ГАЗ", Rect2(1090, 500, 128, 128), func(p): controller.touch_throttle = 1.0 if p else 0.0)
	_make_hold_btn(root, "ТОРМ", Rect2(950, 540, 118, 96), func(p): controller.touch_brake = 1.0 if p else 0.0)
	_make_hold_btn(root, "РУЧ", Rect2(950, 440, 92, 82), func(p): controller.touch_handbrake = p)

	var exit_btn := Button.new()
	exit_btn.text = "ВЫЙТИ (E)"
	exit_btn.position = Vector2(1080, 26)
	exit_btn.size = Vector2(160, 54)
	exit_btn.pressed.connect(func():
		if vehicle != null:
			vehicle.try_exit()
	)
	root.add_child(exit_btn)

	if vehicle != null and vehicle.has_method("toggle_siren"):
		var siren_btn := Button.new()
		siren_btn.text = "СИРЕНА"
		siren_btn.position = Vector2(910, 26)
		siren_btn.size = Vector2(150, 54)
		siren_btn.focus_mode = Control.FOCUS_NONE
		siren_btn.pressed.connect(func():
			vehicle.call("toggle_siren")
		)
		root.add_child(siren_btn)

	if vehicle != null:
		vehicle.speed_changed.connect(func(kmh: float, _rpm: float, g: String):
			_speed_lbl.text = "%d км/ч" % int(round(kmh))
			_gear_lbl.text = g
		)

func _make_hold_btn(parent: Control, txt: String, rect: Rect2, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.position = rect.position
	b.size = rect.size
	b.focus_mode = Control.FOCUS_NONE
	b.button_down.connect(func(): cb.call(true))
	b.button_up.connect(func(): cb.call(false))
	parent.add_child(b)
	return b
