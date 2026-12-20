extends RefCounted
class_name VectorIcons

class TabIcon extends Control:
	var kind: int = 0
	var icon_color: Color = Color.WHITE

	func _init(k: int, col: Color) -> void:
		kind = k
		icon_color = col
		custom_minimum_size = Vector2(26, 24)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_color(col: Color) -> void:
		icon_color = col
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var w := 2.0
		match kind:
			0: # Сегодня (card icon)
				var r := Rect2(c + Vector2(-7, -9), Vector2(14, 18))
				draw_rect(r, icon_color, false, w)
				draw_line(c + Vector2(-4, -3), c + Vector2(4, -3), icon_color, 1.8)
				draw_line(c + Vector2(-4, 1), c + Vector2(4, 1), icon_color, 1.8)
				draw_line(c + Vector2(-4, 5), c + Vector2(2, 5), icon_color, 1.8)
			1: # Игры (rocket icon)
				var pts := PackedVector2Array([
					c + Vector2(8, -8),
					c + Vector2(2, 2),
					c + Vector2(-4, 4),
					c + Vector2(-2, -2)
				])
				draw_colored_polygon(pts, icon_color)
				draw_line(c + Vector2(-3, 5), c + Vector2(-7, 9), icon_color, 2.2, true)
				draw_line(c + Vector2(-5, 1), c + Vector2(-8, 3), icon_color, 1.8, true)
				draw_line(c + Vector2(-1, 5), c + Vector2(-3, 8), icon_color, 1.8, true)
			2: # Приложения (3 stacked layers)
				for off in [-5.0, 0.0, 5.0]:
					var pts := PackedVector2Array([
						c + Vector2(0, off - 4.0),
						c + Vector2(9, off),
						c + Vector2(0, off + 4.0),
						c + Vector2(-9, off)
					])
					if off == -5.0:
						draw_colored_polygon(pts, icon_color)
					else:
						pts.append(pts[0])
						draw_polyline(pts, icon_color, 1.8, true)
			3: # Arcade (joystick)
				draw_line(c + Vector2(-8, 6), c + Vector2(8, 6), icon_color, 2.6, true)
				draw_rect(Rect2(c + Vector2(-6, 3), Vector2(12, 4)), icon_color, true)
				draw_line(c + Vector2(0, 3), c + Vector2(0, -4), icon_color, 2.2, true)
				draw_circle(c + Vector2(0, -6), 3.6, icon_color)
			4: # Поиск (magnifying glass)
				draw_arc(c + Vector2(-2, -2), 6.5, 0.0, TAU, 32, icon_color, 2.2, true)
				draw_line(c + Vector2(3, 3), c + Vector2(8, 8), icon_color, 2.4, true)

class SpinnerWheel extends Control:
	var _angle: float = 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(36, 36)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_angle += delta * 7.5
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var spokes := 8
		var step := int(floor(_angle))
		for i in range(spokes):
			var a := float(i) / float(spokes) * TAU - PI * 0.5
			var dist := float((spokes - ((i - step) % spokes) + spokes) % spokes) / float(spokes)
			var alpha := lerpf(0.22, 0.95, 1.0 - dist)
			var p1 := c + Vector2(cos(a), sin(a)) * 6.5
			var p2 := c + Vector2(cos(a), sin(a)) * 13.5
			draw_line(p1, p2, Color(1, 1, 1, alpha), 2.8, true)

class BrowseArt extends Control:
	var art_type: String = "podium_star"

	func _init(kind: String) -> void:
		art_type = kind
		custom_minimum_size = Vector2(68, 62)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if art_type == "podium_star" or art_type == "podium_coin":
			# 3D-like translucent podium bars
			draw_rect(Rect2(Vector2(6, 34), Vector2(16, 22)), Color(1, 1, 1, 0.42), true)
			draw_rect(Rect2(Vector2(24, 24), Vector2(16, 32)), Color(1, 1, 1, 0.62), true)
			draw_rect(Rect2(Vector2(42, 38), Vector2(16, 18)), Color(1, 1, 1, 0.36), true)
			if art_type == "podium_star":
				var sc := Vector2(32, 12)
				var pts := PackedVector2Array()
				for i in range(10):
					var ang := float(i) * PI / 5.0 - PI * 0.5
					var r := 10.0 if i % 2 == 0 else 4.5
					pts.append(sc + Vector2(cos(ang), sin(ang)) * r)
				draw_colored_polygon(pts, Color("#FFE066"))
			else:
				draw_circle(Vector2(32, 12), 9.5, Color("#FFD452"))
				draw_circle(Vector2(32, 12), 6.5, Color("#E5A924"))
		elif art_type == "cards":
			draw_rect(Rect2(Vector2(14, 12), Vector2(28, 32)), Color(1, 1, 1, 0.85), true)
			draw_rect(Rect2(Vector2(28, 22), Vector2(28, 32)), Color("#4C1D95"), true)
			draw_arc(Vector2(42, 38), 7.5, 0.0, TAU, 24, Color.WHITE, 2.2, true)
		elif art_type == "bubbles":
			draw_circle(Vector2(28, 24), 14.0, Color("#FF7B72"))
			draw_circle(Vector2(42, 34), 12.0, Color("#4DA3FF"))
			draw_circle(Vector2(36, 30), 10.0, Color(1, 1, 1, 0.25))

class ArcadeGridBg extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var horizon := h * 0.56
		var line_col := Color(0.75, 0.35, 1.0, 0.22)
		# Horizontal perspective lines
		for i in range(7):
			var t := pow(float(i) / 6.0, 1.7)
			var y := lerpf(horizon, h, t)
			draw_line(Vector2(0, y), Vector2(w, y), line_col, 1.2)
		# Vertical radiating lines
		var vanish := Vector2(w * 0.5, horizon - 40.0)
		for i in range(-5, 6):
			var bx := w * 0.5 + float(i) * (w * 0.19)
			draw_line(vanish, Vector2(bx, h), line_col, 1.2)
