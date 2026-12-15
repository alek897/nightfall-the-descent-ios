extends Control
class_name GTAMinimap

var player: JasonController = null

const MAP_SCALE := 22.0
const POLY_SCALE := 3.6
const MAP_W := 188.0
const MAP_H := 104.0
var _pulse := 0.0

func _ready() -> void:
	custom_minimum_size = Vector2(MAP_W + 8, MAP_H + 22)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	_pulse += delta * 3.5
	queue_redraw()

func _world_to_map(wx: float, wz: float, px: float, pz: float, rot: float, center: Vector2, sc: float = MAP_SCALE) -> Vector2:
	var dx := (wx - px) * sc
	var dz := (wz - pz) * sc
	var c := cos(rot)
	var s := sin(rot)
	return center + Vector2(dx * c - dz * s, dx * s + dz * c)

func _draw_room_rect(rx1: float, rz1: float, rx2: float, rz2: float, col: Color, border: Color, px: float, pz: float, rot: float, center: Vector2, sc: float = MAP_SCALE) -> void:
	var pts := PackedVector2Array([
		_world_to_map(rx1, rz1, px, pz, rot, center, sc),
		_world_to_map(rx2, rz1, px, pz, rot, center, sc),
		_world_to_map(rx2, rz2, px, pz, rot, center, sc),
		_world_to_map(rx1, rz2, px, pz, rot, center, sc)
	])
	draw_colored_polygon(pts, col)
	if border.a > 0.01:
		var line_pts := PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]])
		draw_polyline(line_pts, border, 1.5, true)

func _draw() -> void:
	var scene := get_parent().get_parent() if get_parent() else get_tree().current_scene
	var wanted := int(scene.get("wanted_level")) if (scene and scene.get("wanted_level") != null) else 0
	var is_poly := scene != null and scene.name == "TestPolygon"

	var frame_rect := Rect2(0, 0, MAP_W + 8, MAP_H + 22)
	draw_rect(frame_rect, Color(0.03, 0.04, 0.06, 0.88), true)

	var border_col := Color(1.0, 1.0, 1.0, 0.24)
	if wanted > 0:
		var red_phase := sin(_pulse * 3.2) > 0.0
		border_col = Color(0.95, 0.16, 0.16, 0.95) if red_phase else Color(0.18, 0.52, 1.0, 0.95)
	elif player and player.is_crouching:
		border_col = Color(0.294, 0.639, 0.890, 0.85)
	draw_rect(frame_rect, border_col, false, 2.0 if wanted > 0 else 1.5)

	var map_rect := Rect2(4, 4, MAP_W, MAP_H)
	draw_rect(map_rect, Color(0.07, 0.09, 0.13, 1.0), true)

	if player == null or not is_instance_valid(player.model_pivot):
		return

	var px := player.global_position.x
	var pz := player.global_position.z
	var rot := player.yaw
	var center := Vector2(4.0 + MAP_W * 0.5, 4.0 + MAP_H * 0.56)

	RenderingServer.canvas_item_set_clip(get_canvas_item(), true)

	if is_poly:
		# GTA 5 Test Polygon Street Map
		_draw_room_rect(-29.0, -29.0, 29.0, 29.0, Color(0.12, 0.14, 0.18, 1.0), Color(0.60, 0.65, 0.72, 0.8), px, pz, rot, center, POLY_SCALE)
		for sx in [[-24.0, -7.0], [7.0, 24.0]]:
			for sz in [[-24.0, -7.0], [7.0, 24.0]]:
				_draw_room_rect(sx[0], sz[0], sx[1], sz[1], Color(0.22, 0.25, 0.30, 1.0), Color(0.38, 0.42, 0.50, 0.6), px, pz, rot, center, POLY_SCALE)
		# Door to apartment
		var dpos := _world_to_map(0.0, -24.5, px, pz, rot, center, POLY_SCALE)
		draw_circle(dpos, 4.5, Color(0.294, 0.639, 0.890, 0.95))

		# Pedestrians
		for ped in get_tree().get_nodes_in_group("pedestrians"):
			if is_instance_valid(ped) and not ped.is_dead:
				var mp := _world_to_map(ped.global_position.x, ped.global_position.z, px, pz, rot, center, POLY_SCALE)
				draw_circle(mp, 2.2, Color(0.85, 0.85, 0.88, 0.85))

		# Police Cars
		for car in get_tree().get_nodes_in_group("police_cars"):
			if is_instance_valid(car):
				var cp := _world_to_map(car.global_position.x, car.global_position.z, px, pz, rot, center, POLY_SCALE)
				var cc := Color(0.95, 0.2, 0.2) if sin(_pulse * 3.2) > 0.0 else Color(0.2, 0.55, 1.0)
				draw_rect(Rect2(cp - Vector2(3.5, 2.5), Vector2(7, 5)), cc, true)

		# Police Officers + Vision Cones
		for cop in get_tree().get_nodes_in_group("police_cops"):
			if is_instance_valid(cop) and not cop.is_dead:
				var cp := _world_to_map(cop.global_position.x, cop.global_position.z, px, pz, rot, center, POLY_SCALE)
				var c_ang := rot - cop.rotation.y
				var cfwd := Vector2(-sin(c_ang), cos(c_ang))
				var cright := Vector2(cfwd.y, -cfwd.x)
				var vcone := PackedVector2Array([
					cp,
					cp + cfwd * 28.0 + cright * 13.0,
					cp + cfwd * 28.0 - cright * 13.0
				])
				draw_colored_polygon(vcone, Color(0.35, 0.65, 1.0, 0.22))
				var cc := Color(0.95, 0.2, 0.2) if sin(_pulse * 3.2) > 0.0 else Color(0.2, 0.55, 1.0)
				draw_circle(cp, 3.2, cc)
	else:
		# Living Room Floor & Furniture Plan
		_draw_room_rect(-2.71, -5.05, 2.93, 4.16, Color(0.16, 0.19, 0.25, 1.0), Color(0.86, 0.90, 0.96, 0.95), px, pz, rot, center)
		_draw_room_rect(-1.40, -3.05, 1.40, -0.55, Color(0.22, 0.25, 0.34, 1.0), Color(0.35, 0.40, 0.52, 0.6), px, pz, rot, center)
		_draw_room_rect(-0.60, -3.09, 0.49, -1.01, Color(0.36, 0.42, 0.54, 1.0), Color(0.70, 0.76, 0.86, 0.8), px, pz, rot, center)
		_draw_room_rect(-2.55, -3.30, -1.55, -0.80, Color(0.34, 0.38, 0.50, 1.0), Color(0.68, 0.74, 0.84, 0.8), px, pz, rot, center)
		_draw_room_rect(-2.55, -0.35, -1.90, 1.35, Color(0.28, 0.33, 0.42, 1.0), Color(0.55, 0.62, 0.72, 0.7), px, pz, rot, center)
		_draw_room_rect(-0.85, -0.40, 0.85, 0.45, Color(0.34, 0.38, 0.50, 1.0), Color(0.68, 0.74, 0.84, 0.8), px, pz, rot, center)
		_draw_room_rect(1.30, -4.20, 2.40, -3.10, Color(0.34, 0.38, 0.50, 1.0), Color(0.68, 0.74, 0.84, 0.8), px, pz, rot, center)
		_draw_room_rect(1.65, -2.45, 2.75, -0.45, Color(0.32, 0.38, 0.52, 1.0), Color(0.60, 0.72, 0.88, 0.8), px, pz, rot, center)
		_draw_room_rect(1.85, 0.15, 2.78, 2.45, Color(0.36, 0.24, 0.48, 1.0), Color(0.75, 0.45, 0.95, 0.9), px, pz, rot, center)
		_draw_room_rect(-0.82, -5.05, 0.82, -4.60, Color(0.95, 0.42, 0.15, 0.95), Color(1.0, 0.72, 0.35, 1.0), px, pz, rot, center)
		var dpos := _world_to_map(2.25, 3.45, px, pz, rot, center)
		draw_circle(dpos, 4.5, Color(0.294, 0.639, 0.890, 0.95))

	# Camera FOV Cone
	var cone := PackedVector2Array([center, center + Vector2(-28, -52), center + Vector2(28, -52)])
	draw_colored_polygon(cone, Color(0.294, 0.639, 0.890, 0.18))

	if player.is_crouching:
		var r_pulse := 12.0 + 4.0 * sin(_pulse)
		draw_arc(center, r_pulse, 0.0, TAU, 24, Color(0.294, 0.639, 0.890, 0.65), 2.0)

	# Player Arrow Blip
	var p_ang := rot - player.model_pivot.rotation.y
	var fwd := Vector2(-sin(p_ang), -cos(p_ang))
	var right := Vector2(fwd.y, -fwd.x)
	var arrow := PackedVector2Array([
		center + fwd * 8.5,
		center - fwd * 5.0 + right * 5.5,
		center - fwd * 2.5,
		center - fwd * 5.0 - right * 5.5
	])
	var arrow_col := Color(0.294, 0.639, 0.890, 1.0) if player.is_crouching else Color(0.98, 0.99, 1.0, 1.0)
	draw_colored_polygon(arrow, arrow_col)
	draw_polyline(PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[3], arrow[0]]), Color(0.05, 0.06, 0.08, 1.0), 1.4, true)

	# North Compass 'N'
	var n_dir := Vector2(sin(rot), -cos(rot))
	var n_pos := center + n_dir * 42.0
	n_pos.x = clampf(n_pos.x, 12.0, MAP_W - 4.0)
	n_pos.y = clampf(n_pos.y, 12.0, MAP_H - 2.0)
	draw_circle(n_pos, 7.0, Color(0.04, 0.05, 0.07, 0.92))
	draw_string(ThemeDB.fallback_font, n_pos + Vector2(-3.5, 3.5), "N", HORIZONTAL_ALIGNMENT_CENTER, -1, 9, Color(0.98, 0.98, 1.0, 1.0))

	# GTA V Health / Armor / Stamina Bars
	var bar_y := MAP_H + 7.0
	var bar_h := 9.0
	var w_hp := (MAP_W - 4.0) * 0.44
	var w_ar := (MAP_W - 4.0) * 0.28
	var w_st := (MAP_W - 4.0) * 0.28
	var hp_ratio := clampf(player.hp / player.max_hp, 0.0, 1.0)

	draw_rect(Rect2(4.0, bar_y, w_hp, bar_h), Color(0.14, 0.24, 0.16, 0.9), true)
	draw_rect(Rect2(4.0, bar_y, w_hp * hp_ratio, bar_h), Color(0.28, 0.72, 0.34, 0.95) if hp_ratio > 0.3 else Color(0.92, 0.22, 0.22, 0.95), true)
	draw_rect(Rect2(4.0 + w_hp + 2.0, bar_y, w_ar, bar_h), Color(0.294, 0.639, 0.890, 0.95), true)
	var st_x := 4.0 + w_hp + w_ar + 4.0
	draw_rect(Rect2(st_x, bar_y, w_st, bar_h), Color(0.25, 0.22, 0.10, 0.9), true)
	draw_rect(Rect2(st_x, bar_y, w_st * clampf(player.stamina, 0.0, 1.0), bar_h), Color(0.95, 0.75, 0.18, 0.95), true)
