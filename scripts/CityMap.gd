extends CanvasLayer
# Мини-карта и большая карта: настоящий снимок города сверху
var player: Node3D
var car: Node3D
var touch: CanvasLayer
const AREA := Rect2(-110, -192, 220, 380) # x, z в метрах
const POINTS := [["ДОМОЙ", Vector2(-17, 60), Color(0.3, 1, 0.45)],["ПОЛИЦИЯ",Vector2(8,55),Color("56afff")],["ПРОДУКТЫ",Vector2(-33,55),Color("ffce66")],["ПЕКАРНЯ",Vector2(-24,55),Color("ff9773")],["АПТЕКА",Vector2(-15,55),Color("32e3ca")]]
var _vp: SubViewport
var _ui: Control
var _open := false

func _ready() -> void:
	layer = maxi(touch.layer, 1) + 1
	_vp = SubViewport.new()
	_vp.size = Vector2i(660, 1140)
	_vp.world_3d = get_viewport().find_world_3d()
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = AREA.size.y
	cam.far = 600.0
	var flat := Environment.new()
	flat.background_mode = Environment.BG_COLOR
	flat.background_color = Color(0.08, 0.1, 0.14)
	flat.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	flat.ambient_light_color = Color.WHITE
	cam.environment = flat
	cam.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(AREA.get_center().x, 300, AREA.get_center().y))
	_vp.add_child(cam)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.draw.connect(_draw_map)
	add_child(_ui)
	await get_tree().create_timer(0.3).timeout
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE

func _mini() -> Array:
	var h := _ui.size.y
	return [touch._safe_rect.position + Vector2(h, h) * 0.175, h * 0.138]

func _input(e: InputEvent) -> void:
	if not (e is InputEventScreenTouch and e.pressed):
		return
	var m := _mini()
	if _open:
		_open = false
	elif touch.visible and not player.is_dead and not touch._pause_open and not touch._wheel_open and e.position.distance_to(m[0]) <= m[1]:
		_open = true
		player.is_fire_held = false
		player.stick_input = Vector2.ZERO
	else:
		return
	if player.vehicle is RaptorVehicle:
		if _open:
			player.vehicle._reset_controls()
			player.vehicle.set_meta("menu_block",true)
		else:
			player.vehicle.remove_meta("menu_block")
	get_viewport().set_input_as_handled()

func _process(_d: float) -> void:
	_ui.queue_redraw()

func _uv(w: Vector2) -> Vector2:
	return (w - AREA.position) / AREA.size

func _draw_map() -> void:
	var font := ThemeDB.fallback_font
	var who: Node3D = player.vehicle if is_instance_valid(player.vehicle) else player
	var pp := Vector2(who.global_position.x, who.global_position.z)
	var fwd := Vector2(who.global_basis.z.x, who.global_basis.z.z)
	if who == player:
		var b: Basis = player.model_pivot.global_basis
		fwd = Vector2(b.z.x, b.z.z)
	fwd = fwd.normalized()
	var tex := _vp.get_texture()
	if _open:
		_ui.draw_rect(Rect2(Vector2.ZERO, _ui.size), Color(0, 0, 0, 0.88))
		var sz := AREA.size * minf(_ui.size.x * 0.92 / AREA.size.x, _ui.size.y * 0.86 / AREA.size.y)
		var at := (_ui.size - sz) * 0.5
		_ui.draw_texture_rect(tex, Rect2(at, sz), false)
		for i in POINTS.size():
			var p: Array = POINTS[i]
			var q: Vector2 = at + _uv(p[1]) * sz
			var rx := at.x+sz.x+28.0
			var ry := at.y+sz.y*0.38+i*34.0
			_ui.draw_circle(q, 5.5, Color("101a28"))
			_ui.draw_circle(q, 4.0, p[2])
			_ui.draw_circle(Vector2(rx,ry),5.5,p[2])
			_ui.draw_string(font,Vector2(rx+16,ry+5),p[0],HORIZONTAL_ALIGNMENT_LEFT,148,16,p[2])
		_arrow(at + _uv(pp) * sz, fwd, 13.0)
		_ui.draw_string(font, Vector2(20, _ui.size.y - 14), "Коснитесь, чтобы закрыть карту", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
	elif touch.visible and not player.is_dead and not touch._pause_open and not touch._wheel_open:
		var m := _mini()
		var c: Vector2 = m[0]
		var r: float = m[1]
		var pts := PackedVector2Array()
		var uvs := PackedVector2Array()
		for i in 40:
			var d := Vector2.from_angle(TAU * i / 40.0)
			pts.append(c + d * r)
			uvs.append(_uv(pp + d * 45.0))
		_ui.draw_colored_polygon(pts, Color.WHITE, uvs, tex)
		_ui.draw_arc(c, r, 0.0, TAU, 40, Color(1, 1, 1, 0.7), 2.0, true)
		for p in POINTS:
			var off: Vector2 = (p[1] - pp) * (r / 45.0)
			_ui.draw_circle(c + off.limit_length(r - 6.0), 5.0, p[2])
		_arrow(c, fwd, 10.0)

func _arrow(at: Vector2, f: Vector2, s: float) -> void:
	var side := f.orthogonal()
	_ui.draw_colored_polygon(PackedVector2Array([at + f * s, at - f * s * 0.6 + side * s * 0.6, at - f * s * 0.6 - side * s * 0.6]), Color.WHITE)
