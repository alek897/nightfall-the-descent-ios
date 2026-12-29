class_name RaptorTouchUI
extends CanvasLayer
## HUD водителя по макету 1451x671: всё рисуется кодом и масштабируется по высоте.

var vehicle
var controller

var _root: Control
var _fingers: Dictionary = {}   # палец -> id кнопки
var _steer_axis := {}
var _held_zone := {}
var _hint := ""
var _hint_time := 0.0
var _look: Dictionary = {}
var _speed: float = 0.0
var _rpm: float = 780.0
var _gear: String = "P"
var _fuel: float = 1.0
var _nitro: float = 1.0
var _nos: bool = false
var _hazard: bool = false
var _lamps: Array[SpotLight3D] = []
var _blink: Array[OmniLight3D] = []
var _t: float = 0.0

const CYAN := Color(0.45, 0.93, 1.0)
const PINK := Color(0.82, 0.52, 1.0)
const WHITE := Color(0.96, 0.97, 1.0)
const FILL := Color(0.09, 0.09, 0.14, 0.70)
const EDGE := Color(1, 1, 1, 0.34)

func _ready() -> void:
	layer = 5
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.draw.connect(_paint)
	add_child(_root)
	if vehicle != null:
		vehicle.speed_changed.connect(func(kmh: float, rpm: float, g: String):
			_speed = absf(kmh)
			_rpm = rpm
			_gear = g
		)

func hint(message: String) -> void:
	_hint = message
	_hint_time = 1.65

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_PAUSED]:
		_release_all()

func _police() -> bool:
	return vehicle != null and vehicle.has_method("toggle_siren")

func _s() -> float:
	return _root.size.y / 671.0

# side: -1 левый край, 0 центр, 1 правый край
func _pt(x: float, y: float, side: int) -> Vector2:
	var s := _s()
	var px: float = x * s
	if side == 0:
		px = _root.size.x * 0.5 + (x - 725.5) * s
	elif side == 1:
		px = _root.size.x - (1451.0 - x) * s
	return Vector2(px, y * s)

# id -> [центр x, y, полуширина, полувысота, край, подпись]
func _buttons() -> Dictionary:
	var b := {
		"horn": [137, 415, 36, 36, -1, "СИГНАЛ"],
		"left": [161, 544, 60, 60, -1, ""],
		"right": [304, 544, 60, 60, -1, ""],
		"lights": [415, 470, 36, 36, -1, "ФАРЫ"],
		"hazard": [424, 571, 36, 36, -1, "АВАРИЙКА"],
		"handbrake": [1025, 470, 36, 36, 1, "РУЧНИК"],
		"nos": [1187, 415, 36, 36, 1, "NOS"],
		"exit": [1312, 338, 36, 36, 1, "ВЫЙТИ"],
		"brake": [1152, 553, 68, 50, 1, "ТОРМОЗ / НАЗАД"],
		"gas": [1291, 516, 48, 88, 1, "ГАЗ"],
		"camera": [725, 605, 80, 60, 0, ""],
	}
	if vehicle is RaptorVehicle:
		b["rear"] = [725,90,76,27,0,""]
		b["camera"] = [1312,234,36,36,1,"КАМЕРА"]
	if _police():
		b["siren"] = [335, 415, 36, 36, -1, "СИРЕНА"]
	return b

func _hit(pos: Vector2) -> String:
	var b := _buttons()
	for id in b:
		var v: Array = b[id]
		var d: Vector2 = (pos - _pt(v[0], v[1], v[4])).abs()
		if d.x <= v[2] * _s() * 1.08 and d.y <= v[3] * _s() * 1.08:
			return id
	return ""

func _input(event: InputEvent) -> void:
	if not visible or vehicle == null:
		if not _fingers.is_empty(): _release_all()
		return
	if vehicle is RaptorVehicle and (vehicle.drive_state!=RaptorVehicle.DriveState.DRIVING or vehicle.has_meta("menu_block")):
		return
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			var id := _hit(event.position)
			if id == "":
				_look[event.index] = event.position
			else:
				_fingers[event.index] = id
				_held_zone[event.index] = id
				if id in ["left","right"]:
					_steer_axis[event.index] = 1.0 if id=="left" else -1.0
				_tap(id)
		else:
			_look.erase(event.index)
			_steer_axis.erase(event.index)
			_held_zone.erase(event.index)
			_fingers.erase(event.index)
		_apply()
	elif event is InputEventScreenDrag:
		if _look.has(event.index):
			vehicle.cam_drag(event.position - _look[event.index])
			_look[event.index] = event.position
		elif _fingers.has(event.index):
			var id := _hit(event.position)
			var start: String = _held_zone.get(event.index,"")
			if start in ["left","right"] and vehicle is RaptorVehicle:
				var offset: Vector2 = (event.position-_pt(232.5,544,-1))/maxf(_s(),0.01)
				var amount := clampf(-offset.x/72.0,-1.0,1.0) if absf(offset.y)<105.0 else 0.0
				_steer_axis[event.index] = amount if absf(amount)>0.10 else 0.0
				_fingers[event.index] = "left" if amount>0.10 else ("right" if amount< -0.10 else "")
			elif start in ["gas","brake","nos","handbrake"]:
				_fingers[event.index] = id if id in ["gas","brake","nos","handbrake"] else ""
			elif start=="rear":
				_fingers[event.index] = id if id=="rear" else ""
			elif start in ["left","right"] and id in ["left","right"]:
				_fingers[event.index] = id
			_apply()

func _tap(id: String) -> void:
	match id:
		"exit":
			if vehicle.speed_kmh>vehicle.max_exit_speed_kmh:
				hint("СНАЧАЛА ОСТАНОВИТЕСЬ")
			else:
				vehicle.try_exit()
		"camera": hint("КАМЕРА  %d / 3"%vehicle.cycle_camera())
		"siren": vehicle.call("toggle_siren")
		"horn": vehicle.effects.honk()
		"lights": _toggle_lamps()
		"hazard": _toggle_hazard()

func _apply() -> void:
	if controller == null:
		return
	var held := _fingers.values()
	var axis := 0.0
	for value in _steer_axis.values():
		axis += float(value)
	controller.touch_steer = clampf(axis,-1.0,1.0)
	controller.touch_boost = "nos" in held
	vehicle.rear_view = "rear" in held
	controller.touch_throttle = float("gas" in held or "nos" in held)
	controller.touch_brake = float("brake" in held)
	controller.touch_handbrake = "handbrake" in held
	_nos = "nos" in held

func _release_all() -> void:
	_look.clear()
	_steer_axis.clear()
	_held_zone.clear()
	if not _fingers.is_empty():
		_fingers.clear()
		_apply()

func _toggle_lamps() -> void:
	if _lamps.is_empty():
		for x in [-0.75, 0.75]:
			var l := SpotLight3D.new()
			l.position = Vector3(x,0.87,vehicle.target_length_m*0.46)
			l.rotation = Vector3(-0.08,PI,0)
			l.spot_range = 35.0
			l.spot_angle = 30.0
			l.light_energy = 6.0
			l.visible = false
			vehicle.add_child(l)
			_lamps.append(l)
	for l in _lamps:
		l.visible = not l.visible

func _toggle_hazard() -> void:
	_hazard = not _hazard
	if _blink.is_empty():
		for p in [Vector3(-1, 1, 2.7), Vector3(1, 1, 2.7), Vector3(-1, 1, -2.7), Vector3(1, 1, -2.7)]:
			var l := OmniLight3D.new()
			l.position = Vector3(p.x,p.y,signf(p.z)*vehicle.target_length_m*0.45)
			l.light_color = Color(1.0, 0.55, 0.05)
			l.omni_range = 3.0
			l.light_energy = 4.0
			vehicle.add_child(l)
			_blink.append(l)

func _process(delta: float) -> void:
	_t += delta
	var wreck: bool = vehicle == null or vehicle.is_wrecked()
	for l in _blink:
		l.visible = _hazard and not wreck and fmod(_t, 0.8) < 0.4
	if wreck:
		for l in _lamps:
			l.visible = false
	if not visible or wreck:
		return
	_fuel = maxf(0.05, _fuel - delta * _speed * 0.000006)
	_nitro = vehicle.boost_left
	_hint_time = maxf(0.0,_hint_time-delta)
	_root.queue_redraw()

func _text(p: Vector2, txt: String, size: float, col: Color = WHITE) -> void:
	var f := ThemeDB.fallback_font
	var fs := maxi(8, int(size * _s()))
	var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_root.draw_string(f, p + Vector2(-w * 0.5, fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

func _box(r: Rect2, radius: float, fill: Color, edge: Color, bw: float = 2.0) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = edge
	sb.set_border_width_all(maxi(1, int(bw * _s())))
	sb.set_corner_radius_all(int(radius * _s()))
	_root.draw_style_box(sb, r)

func _line(c: Vector2, pts: Array, col: Color, w: float = 3.0) -> void:
	var out := PackedVector2Array()
	for p in pts:
		out.append(c + p * _s())
	_root.draw_polyline(out, col, w * _s(), true)

func _bar(p: Vector2, w: float, val: float) -> void:
	var s := _s()
	_box(Rect2(p, Vector2(w, 7) * s), 3.5, Color(0, 0, 0, 0.6), Color(0, 0, 0, 0))
	var n := 24
	for i in int(n * val):
		_root.draw_rect(Rect2(p + Vector2(i * w / n, 0) * s, Vector2(w / n + 0.6, 7) * s), PINK.lerp(CYAN, float(i) / n))

func _paint() -> void:
	var s := _s()
	var held := _fingers.values()
	var b := _buttons()
	for id in b:
		if id == "camera" and not vehicle is RaptorVehicle:
			continue
		var v: Array = b[id]
		var c := _pt(v[0], v[1], v[4])
		var on: bool = id in held or (id == "lights" and not _lamps.is_empty() and _lamps[0].visible) or (id == "hazard" and _hazard) or (id == "siren" and bool(vehicle.get("siren_on")))
		var fill := Color(0.30, 0.24, 0.45, 0.85) if on else FILL
		if id == "rear":
			_box(Rect2(c-Vector2(76,22)*s,Vector2(152,44)*s),18,fill,CYAN if on else EDGE)
			_text(c,"ВЗГЛЯД НАЗАД",14,CYAN if on else WHITE)
			continue
		if id == "brake" or id == "gas":
			var hw: float = v[2] * s
			var hh: float = v[3] * s
			_box(Rect2(c - Vector2(hw, hh), Vector2(hw, hh) * 2.0), 18, fill, EDGE, 3)
			var iw: float = 46.0 * s if id == "brake" else 27.0 * s
			var ih: float = 26.0 * s if id == "brake" else 62.0 * s
			var top: float = c.y - ih - (8.0 if id == "brake" else 12.0) * s
			for i in 24:
				var k := float(i) / 23.0
				_root.draw_rect(Rect2(c.x - iw, top + k * ih * 1.9, iw * 2.0, ih * 1.9 / 23.0 + 1.0), CYAN.lerp(PINK, k))
			if id == "brake":
				for i in 3:
					_root.draw_rect(Rect2(c.x - iw + 5 * s, top + (10 + i * 13) * s, iw * 2 - 10 * s, 5 * s), FILL)
			else:
				for i in 6:
					for j in 2:
						_root.draw_circle(Vector2(c.x + (j * 18 - 9) * s, top + (14 + i * 17) * s), 4 * s, FILL)
			_text(Vector2(c.x, _pt(0, 618, 0).y), v[5], 13)
			continue
		var r: float = v[2] * s
		_root.draw_circle(c, r, fill)
		_root.draw_arc(c, r, 0, TAU, 48, CYAN if id == "nos" else EDGE, 2.5 * s, true)
		if v[5] != "":
			_text(c + Vector2(0, v[3] + 14) * s, v[5], 12)
		match id:
			"camera":
				_box(Rect2(c-Vector2(18,12)*s,Vector2(36,24)*s),5,FILL,WHITE)
				_root.draw_arc(c,7*s,0,TAU,24,CYAN,2.5*s,true)
				_line(c,[Vector2(-7,-12),Vector2(-4,-17),Vector2(4,-17),Vector2(7,-12)],WHITE,2)
			"left", "right":
				var d: float = -1.0 if id == "left" else 1.0
				_line(c, [Vector2(-10 * d, -26), Vector2(14 * d, 0)], CYAN, 9)
				_line(c, [Vector2(14 * d, 0), Vector2(-10 * d, 26)], PINK, 9)
			"nos": _text(c, "NOS", 19, CYAN)
			"horn": _line(c, [Vector2(-16, -5), Vector2(2, -5), Vector2(17, -13), Vector2(17, 11), Vector2(2, 3), Vector2(-16, 3), Vector2(-16, -5), Vector2(-8, 3), Vector2(-6, 13), Vector2(0, 13), Vector2(-2, 3)], WHITE)
			"siren":
				_line(c, [Vector2(-12, 12), Vector2(-9, -2), Vector2(-4, -8), Vector2(4, -8), Vector2(9, -2), Vector2(12, 12), Vector2(-15, 12)], WHITE)
				for a in [Vector2(0, -1), Vector2(-0.8, -0.6), Vector2(0.8, -0.6)]:
					_line(c, [a * 14.0 + Vector2(0, -1), a * 21.0 + Vector2(0, -1)], WHITE)
			"lights":
				_line(c, [Vector2(0, -13), Vector2(8, -11), Vector2(14, 0), Vector2(8, 11), Vector2(0, 13), Vector2(0, -13)], WHITE)
				for y in [-9, -3, 3, 9]:
					_line(c, [Vector2(-18, y), Vector2(-5, y)], WHITE, 2.5)
			"hazard":
				_line(c, [Vector2(0, -16), Vector2(18, 13), Vector2(-18, 13), Vector2(0, -16)], WHITE)
				_line(c, [Vector2(0, -5), Vector2(8, 8), Vector2(-8, 8), Vector2(0, -5)], WHITE, 2)
			"handbrake":
				_root.draw_arc(c, 13 * s, 0, TAU, 32, WHITE, 2.5 * s, true)
				for a in [0.0, PI]:
					_root.draw_arc(c, 20 * s, a - 0.7, a + 0.7, 16, WHITE, 2.5 * s, true)
				_text(c, "P", 18)
			"exit":
				_line(c, [Vector2(3, -9), Vector2(3, -16), Vector2(-15, -16), Vector2(-15, 16), Vector2(3, 16), Vector2(3, 9)], WHITE)
				_line(c, [Vector2(-6, 0), Vector2(17, 0), Vector2(9, -8)], WHITE)
				_line(c, [Vector2(17, 0), Vector2(9, 8)], WHITE)
	if vehicle is RaptorVehicle:
		var center := _pt(232.5,629,-1)
		_line(center,[Vector2(-76,0),Vector2(76,0)],EDGE,4)
		_root.draw_circle(center-Vector2(controller.touch_steer*76.0*s,0),6*s,CYAN)
		if _hint_time>0.0:
			var msg := _pt(725,480,0)
			_box(Rect2(msg-Vector2(155,22)*s,Vector2(310,44)*s),15,FILL,EDGE)
			_text(msg,_hint,16)
	_paint_cluster()

func _paint_cluster() -> void:
	var s := _s()
	var c := _pt(725, 640, 0)
	var panel := PackedVector2Array()
	for p in [Vector2(480, 671), Vector2(515, 632), Vector2(555, 625), Vector2(580, 583), Vector2(870, 583), Vector2(896, 625), Vector2(936, 632), Vector2(968, 671)]:
		panel.append(_pt(p.x, p.y, 0))
	_root.draw_colored_polygon(panel, Color(0.08, 0.09, 0.15, 0.88))
	_root.draw_circle(c, 88 * s, Color(0.05, 0.06, 0.11, 0.97))
	var a0 := PI * 0.94
	var span := PI * 1.12
	_root.draw_arc(c, 86 * s, a0, a0 + span, 64, Color(1, 1, 1, 0.25), 3 * s, true)
	_root.draw_arc(c, 86 * s, a0, a0 + span * clampf(_rpm / (vehicle.max_rpm if vehicle is RaptorVehicle else 8000.0), 0.0, 1.0), 64, CYAN, 5 * s, true)
	_root.draw_arc(c, 86 * s, a0 + span * 0.8, a0 + span, 24, Color(1.0, 0.3, 0.35), 5 * s, true)
	var ticks := 6 if vehicle is RaptorVehicle else 8
	for i in ticks+1:
		var dir := Vector2.from_angle(a0 + span * i / float(ticks))
		_root.draw_line(c + dir * 76 * s, c + dir * 83 * s, WHITE, 2 * s, true)
		_text(c + dir * 65 * s, str(i), 14, Color(1.0, 0.4, 0.45) if i >= ticks-1 else WHITE)
	_text(_pt(725, 625, 0), str(int(round(_speed)) if _speed>=1.0 else 0), 42, CYAN)
	_text(_pt(725, 652, 0), "КМ/Ч", 13)
	_text(_pt(602, 606, 0), _gear, 28, CYAN)
	_text(_pt(583, 642, 0), "БЕНЗИН: %d%%" % int(_fuel * 100), 12)
	_bar(_pt(532, 652, 0), 100, _fuel)
	_text(_pt(848, 599, 0), "НИТРО", 12)
	_text(_pt(844, 613, 0), "[%d%%]" % int(_nitro * 100), 11)
	var hp: float = clampf(vehicle.health / 100.0, 0.0, 1.0)
	_text(_pt(866, 642, 0), "ПРОЧНОСТЬ: %d%%" % int(hp * 100), 12)
	_bar(_pt(831, 652, 0), 100, hp)
