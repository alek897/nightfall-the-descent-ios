extends CanvasLayer
# Мини-карта и большая карта: настоящий снимок города сверху
var player: Node3D
var car: Node3D
var touch: CanvasLayer
const AREA := Rect2(-110, -192, 220, 380) # x, z в метрах
const POINTS := [["БОЛЬНИЦА",Vector2(28,55),Color("66d2ec")],["ПУЛЬС",Vector2(-48,55),Color("ff6bbb")],["ДОМОЙ", Vector2(-17, 60), Color(0.3, 1, 0.45)],["ПОЛИЦИЯ",Vector2(8,55),Color("56afff")],["ПРОДУКТЫ",Vector2(-33,55),Color("ffce66")],["ПЕКАРНЯ",Vector2(-24,55),Color("ff9773")],["АПТЕКА",Vector2(-15,55),Color("32e3ca")]]
var _vp: SubViewport
var _ui: Control
var _open := false
var _map_timer := 0.0
var _plan: Array
var _city_only := false

func _in_station() -> bool:
	return player.get_meta("under_roof",false) and player.global_position.x>-.99 and player.global_position.x<17 and player.vehicle==null


func _ready() -> void:
	_plan = JSON.parse_string(FileAccess.get_file_as_string("res://assets/moscow/block.json"))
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
		if _in_station() and e.position.y<_ui.size.y*.155 and e.position.x>_ui.size.x*.68:
			_city_only = not _city_only
			_ui.queue_redraw()
			get_viewport().set_input_as_handled()
			return
		_open = false
	elif touch.visible and not player.is_dead and not touch._pause_open and not touch._wheel_open and e.position.distance_to(m[0]) <= m[1]:
		_open = true
		_city_only=false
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
	_map_timer -= _d
	if _map_timer<=0:
		_map_timer=.05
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
		if _in_station():
			var link := Vector2(_ui.size.x*.76,_ui.size.y*.082)
			_ui.draw_rect(Rect2(link-Vector2(8,23),Vector2(195,36)),Color("23436a"))
			_ui.draw_string(font,link,"ПЛАН ОТДЕЛА" if _city_only else "КАРТА ГОРОДА",HORIZONTAL_ALIGNMENT_CENTER,173,16,Color.WHITE)
			if not _city_only:
				_draw_level(pp,fwd)
				return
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

func _draw_level(pp: Vector2,fwd: Vector2) -> void:
	var scale_m := minf(_ui.size.x*.72/18.0,_ui.size.y*.725/10.8)
	var origin := _ui.size*.5 - Vector2(9,5.4)*scale_m
	var size := Vector2(18,10.8)*scale_m
	var font := ThemeDB.fallback_font
	var upper := player.global_position.y>=3.84
	var plane := 5.3 if upper else 1.25
	var ink := Color("cedaea")
	var title := "БЕРЁЗОВАЯ, 12     /     ЭТАЖ  " + ("2" if upper else "1")
	_ui.draw_string(font,origin-Vector2(0,20),title,HORIZONTAL_ALIGNMENT_LEFT,-1,22,ink)
	_ui.draw_rect(Rect2(origin,size),Color("233748"))
	_ui.draw_rect(Rect2(origin+Vector2(14,2.52)*scale_m,Vector2(3.7,5.98)*scale_m),Color("476479"))
	for k in 15:
		var pt := origin + Vector2(14.1,2.6+.391*k)*scale_m
		_ui.draw_line(pt,pt+Vector2(3.33*scale_m,0),ink,1.0)
	for item in _plan:
		if item[0]<-1 or item[0]>17 or item[2]<44.6 or item[2]>55.4: continue
		if absf(item[1]-plane)>item[4]*.5: continue
		var center := origin+Vector2(item[0]+1,item[2]-44.6)*scale_m
		var extent := Vector2(maxf(2,item[3]*scale_m),maxf(2,item[5]*scale_m))
		_ui.draw_rect(Rect2(center-extent*.5,extent),ink if item[4]>2.3 else Color("608098"))
	var points := [[2.25,2.35,"Архив"],[6.75,2.35,"Служба"],[11.1,2.35,"Дежурный"],[2.25,8.59,"Камера 1"],[6.75,8.59,"Камера 2"],[11.25,8.59,"Кабинет"]] if upper else [[2.13,4.8,"Приём"],[7.66,2.26,"Дежурная часть"],[9.0,9.97,"Выход"]]
	points.append([15.85,5.53,"Вниз" if upper else "Вверх"])
	for item in points:
		var q := origin + Vector2(item[0],item[1])*scale_m
		var fs := clampi(roundi(scale_m*.36),12,18)
		var width := font.get_string_size(item[2],HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
		_ui.draw_rect(Rect2(q-Vector2(width*.5+6,fs*.8),Vector2(width+12,fs*1.6)),Color("13222e"))
		_ui.draw_string(font,q+Vector2(-width*.5,fs*.36),item[2],HORIZONTAL_ALIGNMENT_LEFT,-1,fs,Color.WHITE)
	var point := origin+(pp-Vector2(-1,44.6))*scale_m
	_ui.draw_circle(point,15,Color("288dd5"))
	_arrow(point,fwd,11)
	_ui.draw_string(font,origin+Vector2(0,size.y+30),"Коснитесь, чтобы закрыть карту",HORIZONTAL_ALIGNMENT_LEFT,-1,16,ink)
