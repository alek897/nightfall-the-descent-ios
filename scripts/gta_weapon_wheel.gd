extends Control
class_name GTAWeaponWheel

signal weapon_selected(weapon_id: int)
signal wheel_closed()

var selected_id := 0
var current_weapon_id := 0
var ammo_mag := 30
var ammo_res := 150
var _hover_id := -1

const GTA_BLUE := Color(0.294, 0.639, 0.890, 1.0)
const WHEEL_R := 142.0
const INNER_R := 52.0

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP

func open_wheel(cur_id: int, mag: int, res: int) -> void:
	current_weapon_id = cur_id
	selected_id = cur_id
	_hover_id = cur_id
	ammo_mag = mag
	ammo_res = res
	visible = true
	Engine.time_scale = 0.25 # Signature GTA 5 slow-mo weapon wheel!
	queue_redraw()

func close_wheel(confirm: bool = true) -> void:
	if not visible:
		return
	visible = false
	Engine.time_scale = 1.0
	if confirm and _hover_id != -1:
		emit_signal("weapon_selected", _hover_id)
	emit_signal("wheel_closed")

func _gui_input(event: InputEvent) -> void:
	if not visible:
		return
	var center := size * 0.5
	if event is InputEventScreenTouch:
		if event.pressed:
			_update_hover(event.position - center)
		else:
			if (event.position - center).length() <= WHEEL_R + 40.0 and _hover_id != -1:
				close_wheel(true)
			else:
				close_wheel(false)
	elif event is InputEventScreenDrag:
		_update_hover(event.position - center)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_update_hover(event.position - center)
		else:
			if _hover_id != -1:
				close_wheel(true)
			else:
				close_wheel(false)
	elif event is InputEventMouseMotion:
		_update_hover(event.position - center)

func _update_hover(delta: Vector2) -> void:
	if delta.length() < INNER_R * 0.65:
		return
	# Left half = 0 (Fists), Right half = 1 (SG 553)
	_hover_id = 0 if delta.x < 0.0 else 1
	queue_redraw()

func _draw() -> void:
	# Subtle dark backdrop
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, 0.45), true)
	var c := size * 0.5

	# Draw 2 large GTA V radial sectors (Left = Unarmed, Right = SG 553)
	_draw_sector(c, PI * 0.5, PI * 1.5, _hover_id == 0)
	_draw_sector(c, -PI * 0.5, PI * 0.5, _hover_id == 1)

	# Outer & inner GTA V rings
	draw_arc(c, WHEEL_R, 0.0, TAU, 64, Color(1.0, 1.0, 1.0, 0.25), 2.0)
	draw_circle(c, INNER_R, Color(0.04, 0.05, 0.08, 0.94))
	draw_arc(c, INNER_R, 0.0, TAU, 48, GTA_BLUE, 2.5)

	# Left Icon: Fist / Melee
	var lc := c + Vector2(-95, 0)
	_draw_fist_icon(lc, _hover_id == 0)
	draw_string(ThemeDB.fallback_font, lc + Vector2(-32, 34), "КУЛАКИ", HORIZONTAL_ALIGNMENT_CENTER, 64, 12, Color.WHITE)

	# Right Icon: SG 553 Rifle
	var rc := c + Vector2(95, 0)
	_draw_rifle_icon(rc, _hover_id == 1)
	draw_string(ThemeDB.fallback_font, rc + Vector2(-34, 34), "SG 553", HORIZONTAL_ALIGNMENT_CENTER, 68, 12, Color.WHITE)

	# Center Hub Label
	var title := "БЛИЖНИЙ БОЙ" if _hover_id == 0 else "SG 553"
	var sub := "УДАР / КОМБО" if _hover_id == 0 else ("%d / %d" % [ammo_mag, ammo_res])
	draw_string(ThemeDB.fallback_font, c + Vector2(-46, -4), title, HORIZONTAL_ALIGNMENT_CENTER, 92, 12, Color.WHITE)
	draw_string(ThemeDB.fallback_font, c + Vector2(-46, 15), sub, HORIZONTAL_ALIGNMENT_CENTER, 92, 11, GTA_BLUE)

func _draw_sector(c: Vector2, a0: float, a1: float, active: bool) -> void:
	var pts := PackedVector2Array()
	var steps := 28
	for i in range(steps + 1):
		var a := lerpf(a0, a1, float(i) / steps)
		pts.append(c + Vector2(cos(a), sin(a)) * WHEEL_R)
	for i in range(steps, -1, -1):
		var a := lerpf(a0, a1, float(i) / steps)
		pts.append(c + Vector2(cos(a), sin(a)) * INNER_R)
	var fill := Color(0.294, 0.639, 0.890, 0.42) if active else Color(0.05, 0.06, 0.09, 0.80)
	draw_colored_polygon(pts, fill)
	if active:
		draw_arc(c, WHEEL_R - 2.0, a0, a1, 28, GTA_BLUE, 4.0)

func _draw_fist_icon(p: Vector2, active: bool) -> void:
	var col := Color.WHITE if active else Color(0.75, 0.78, 0.85)
	draw_rect(Rect2(p + Vector2(-13, -12), Vector2(26, 20)), col, true)
	draw_rect(Rect2(p + Vector2(-9, 8), Vector2(18, 9)), col, true)
	for i in range(3):
		draw_line(p + Vector2(-7 + i * 7, -12), p + Vector2(-7 + i * 7, -3), Color(0.08, 0.1, 0.14), 1.8)

func _draw_rifle_icon(p: Vector2, active: bool) -> void:
	var col := Color.WHITE if active else Color(0.75, 0.78, 0.85)
	# Silhouette of SG 553 assault rifle
	draw_rect(Rect2(p + Vector2(-28, -5), Vector2(42, 7)), col, true) # receiver & handguard
	draw_rect(Rect2(p + Vector2(14, -3), Vector2(18, 3)), col, true) # barrel
	draw_rect(Rect2(p + Vector2(-36, -4), Vector2(10, 9)), col, true) # stock
	draw_rect(Rect2(p + Vector2(-6, 2), Vector2(6, 13)), col, true)  # magazine
	draw_rect(Rect2(p + Vector2(-17, 2), Vector2(5, 10)), col, true) # grip
	draw_rect(Rect2(p + Vector2(-12, -9), Vector2(14, 4)), col, true) # optic rail
