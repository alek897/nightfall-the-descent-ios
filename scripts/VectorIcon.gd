extends Control
class_name VectorIcon

enum IconType {
	PLAY,
	GEAR,
	EXIT,
	COIN,
	SIGNAL,
	BATTERY,
	BACK,
	RESET,
	CHECK,
	BADGE,
	HEART,
	SHIELD,
	STAR,
	POLICE,
	PHONE,
	PAUSE,
	CROUCH,
	WALK,
	SPRINT,
	JUMP,
	PUNCH,
	CAR,
	CROSSHAIR,
	RELOAD,
	COVER,
	MEDKIT,
	VEST,
	MOUSE_LOOK,
	AK47
}

@export var icon_type: IconType = IconType.PLAY : set = set_icon_type
@export var icon_color: Color = Color.WHITE : set = set_icon_color

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func set_icon_type(v: IconType) -> void:
	icon_type = v
	queue_redraw()

func set_icon_color(v: Color) -> void:
	icon_color = v
	queue_redraw()

func _draw() -> void:
	var c := size * 0.5
	var s := minf(size.x, size.y) * 0.42
	match icon_type:
		IconType.PLAY:
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(-s * 0.55, -s * 0.78),
				c + Vector2(s * 0.78, 0.0),
				c + Vector2(-s * 0.55, s * 0.78)
			]), icon_color)
		IconType.GEAR:
			for i in 8:
				var a := TAU * float(i) / 8.0
				draw_line(c + Vector2(cos(a), sin(a)) * (s * 0.58), c + Vector2(cos(a), sin(a)) * (s * 0.96), icon_color, maxf(2.0, s * 0.34), true)
			draw_arc(c, s * 0.56, 0.0, TAU, 24, icon_color, maxf(2.0, s * 0.32), true)
		IconType.EXIT:
			var left := c.x - s * 0.72
			var top := c.y - s * 0.78
			var h := s * 1.56
			var w := s * 0.72
			draw_line(Vector2(left + w, top), Vector2(left, top), icon_color, 2.2, true)
			draw_line(Vector2(left, top), Vector2(left, top + h), icon_color, 2.2, true)
			draw_line(Vector2(left, top + h), Vector2(left + w, top + h), icon_color, 2.2, true)
			draw_line(Vector2(c.x - s * 0.12, c.y), Vector2(c.x + s * 0.78, c.y), icon_color, 2.2, true)
			draw_line(Vector2(c.x + s * 0.42, c.y - s * 0.36), Vector2(c.x + s * 0.80, c.y), icon_color, 2.2, true)
			draw_line(Vector2(c.x + s * 0.42, c.y + s * 0.36), Vector2(c.x + s * 0.80, c.y), icon_color, 2.2, true)
		IconType.COIN:
			draw_circle(c, s * 0.95, Color(0.96, 0.74, 0.20, 1.0))
			draw_arc(c, s * 0.72, 0.0, TAU, 24, Color(1.0, 0.91, 0.55, 1.0), 1.8, true)
			draw_arc(c, s * 0.36, 0.0, TAU, 18, Color(0.75, 0.48, 0.08, 1.0), 1.8, true)
		IconType.SIGNAL:
			var green := Color(0.32, 0.86, 0.38, 1.0)
			var base_y := c.y + s * 0.68
			for i in 4:
				var bx := c.x - s * 0.85 + float(i) * (s * 0.48)
				var bh := s * (0.42 + float(i) * 0.34)
				draw_rect(Rect2(bx, base_y - bh, s * 0.30, bh), green, true)
		IconType.BATTERY:
			var rect := Rect2(c.x - s * 0.92, c.y - s * 0.52, s * 1.62, s * 1.04)
			draw_rect(rect, icon_color, false, 1.8)
			draw_rect(Rect2(rect.position + Vector2(3.0, 3.0), Vector2(rect.size.x * 0.76 - 3.0, rect.size.y - 6.0)), icon_color, true)
			draw_rect(Rect2(rect.end.x + 1.0, c.y - s * 0.24, s * 0.20, s * 0.48), icon_color, true)
		IconType.BACK:
			draw_line(c + Vector2(s * 0.26, -s * 0.58), c + Vector2(-s * 0.34, 0.0), icon_color, 2.4, true)
			draw_line(c + Vector2(-s * 0.34, 0.0), c + Vector2(s * 0.26, s * 0.58), icon_color, 2.4, true)
		IconType.RESET:
			draw_arc(c, s * 0.68, -PI * 0.15, PI * 1.45, 24, icon_color, 2.1, true)
			var tip := c + Vector2(cos(-PI * 0.15), sin(-PI * 0.15)) * (s * 0.68)
			draw_line(tip, tip + Vector2(-s * 0.42, -s * 0.10), icon_color, 2.1, true)
			draw_line(tip, tip + Vector2(-s * 0.06, -s * 0.44), icon_color, 2.1, true)
		IconType.CHECK:
			draw_line(c + Vector2(-s * 0.62, s * 0.05), c + Vector2(-s * 0.14, s * 0.52), icon_color, 2.6, true)
			draw_line(c + Vector2(-s * 0.14, s * 0.52), c + Vector2(s * 0.66, -s * 0.42), icon_color, 2.6, true)
		IconType.BADGE:
			draw_rect(Rect2(c.x - s * 0.85, c.y - s * 0.58, s * 1.70, s * 1.16), icon_color, false, 1.8)
			draw_line(Vector2(c.x - s * 0.42, c.y + s * 0.16), Vector2(c.x + s * 0.42, c.y + s * 0.16), icon_color, 1.8, true)
		IconType.HEART:
			draw_circle(c + Vector2(-s * 0.36, -s * 0.20), s * 0.42, icon_color)
			draw_circle(c + Vector2(s * 0.36, -s * 0.20), s * 0.42, icon_color)
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(-s * 0.74, -s * 0.02),
				c + Vector2(s * 0.74, -s * 0.02),
				c + Vector2(0.0, s * 0.78)
			]), icon_color)
		IconType.SHIELD:
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(0.0, -s * 0.85),
				c + Vector2(s * 0.72, -s * 0.50),
				c + Vector2(s * 0.58, s * 0.24),
				c + Vector2(0.0, s * 0.88),
				c + Vector2(-s * 0.58, s * 0.24),
				c + Vector2(-s * 0.72, -s * 0.50)
			]), icon_color)
		IconType.STAR:
			var pts := PackedVector2Array()
			for i in 10:
				var a := -PI * 0.5 + float(i) * PI / 5.0
				var r := s * 0.92 if (i % 2 == 0) else s * 0.42
				pts.append(c + Vector2(cos(a), sin(a)) * r)
			draw_colored_polygon(pts, icon_color)
		IconType.POLICE:
			draw_arc(c, s * 0.72, 0.0, TAU, 18, icon_color, 2.0, true)
			draw_rect(Rect2(c.x - s * 0.38, c.y - s * 0.38, s * 0.76, s * 0.44), icon_color, true)
			draw_circle(c + Vector2(0.0, s * 0.26), s * 0.30, icon_color)
		IconType.PHONE:
			var rect := Rect2(c.x - s * 0.48, c.y - s * 0.82, s * 0.96, s * 1.64)
			draw_rect(rect, icon_color, false, 2.2)
			draw_circle(Vector2(c.x, rect.end.y - s * 0.22), maxf(1.5, s * 0.10), icon_color)
			draw_line(Vector2(c.x - s * 0.18, rect.position.y + s * 0.18), Vector2(c.x + s * 0.18, rect.position.y + s * 0.18), icon_color, 1.8, true)
		IconType.PAUSE:
			draw_rect(Rect2(c.x - s * 0.52, c.y - s * 0.68, s * 0.34, s * 1.36), icon_color, true)
			draw_rect(Rect2(c.x + s * 0.18, c.y - s * 0.68, s * 0.34, s * 1.36), icon_color, true)
		IconType.CROUCH:
			draw_circle(c + Vector2(s * 0.08, -s * 0.52), s * 0.22, icon_color)
			draw_line(c + Vector2(0.0, -s * 0.28), c + Vector2(-s * 0.22, s * 0.20), icon_color, 3.0, true)
			draw_line(c + Vector2(-s * 0.22, s * 0.20), c + Vector2(s * 0.32, s * 0.30), icon_color, 3.0, true)
			draw_line(c + Vector2(s * 0.32, s * 0.30), c + Vector2(s * 0.22, s * 0.72), icon_color, 3.0, true)
			draw_line(c + Vector2(-s * 0.05, -s * 0.06), c + Vector2(s * 0.34, s * 0.08), icon_color, 2.6, true)
		IconType.WALK:
			draw_circle(c + Vector2(s * 0.06, -s * 0.62), s * 0.21, icon_color)
			draw_line(c + Vector2(0.0, -s * 0.36), c + Vector2(-s * 0.06, s * 0.14), icon_color, 2.8, true)
			draw_line(c + Vector2(-s * 0.06, s * 0.14), c + Vector2(-s * 0.36, s * 0.74), icon_color, 2.8, true)
			draw_line(c + Vector2(-s * 0.06, s * 0.14), c + Vector2(s * 0.34, s * 0.74), icon_color, 2.8, true)
			draw_line(c + Vector2(-s * 0.04, -s * 0.18), c + Vector2(s * 0.38, s * 0.08), icon_color, 2.4, true)
			draw_line(c + Vector2(-s * 0.04, -s * 0.18), c + Vector2(-s * 0.38, s * 0.14), icon_color, 2.4, true)
		IconType.SPRINT:
			draw_circle(c + Vector2(s * 0.24, -s * 0.60), s * 0.21, icon_color)
			draw_line(c + Vector2(s * 0.12, -s * 0.34), c + Vector2(-s * 0.12, s * 0.12), icon_color, 2.8, true)
			draw_line(c + Vector2(-s * 0.12, s * 0.12), c + Vector2(-s * 0.56, s * 0.58), icon_color, 2.8, true)
			draw_line(c + Vector2(-s * 0.12, s * 0.12), c + Vector2(s * 0.42, s * 0.66), icon_color, 2.8, true)
			draw_line(c + Vector2(s * 0.04, -s * 0.16), c + Vector2(s * 0.52, -s * 0.06), icon_color, 2.4, true)
			draw_line(c + Vector2(s * 0.04, -s * 0.16), c + Vector2(-s * 0.46, -s * 0.02), icon_color, 2.4, true)
		IconType.JUMP:
			draw_circle(c + Vector2(0.0, -s * 0.58), s * 0.21, icon_color)
			draw_line(c + Vector2(0.0, -s * 0.32), c + Vector2(0.0, s * 0.18), icon_color, 2.8, true)
			draw_line(c + Vector2(0.0, -s * 0.16), c + Vector2(-s * 0.48, -s * 0.52), icon_color, 2.4, true)
			draw_line(c + Vector2(0.0, -s * 0.16), c + Vector2(s * 0.48, -s * 0.52), icon_color, 2.4, true)
			draw_line(c + Vector2(0.0, s * 0.18), c + Vector2(-s * 0.36, s * 0.66), icon_color, 2.8, true)
			draw_line(c + Vector2(0.0, s * 0.18), c + Vector2(s * 0.40, s * 0.56), icon_color, 2.8, true)
		IconType.PUNCH:
			var fist := Rect2(c.x - s * 0.44, c.y - s * 0.28, s * 0.88, s * 0.68)
			draw_rect(fist, icon_color, true)
			draw_line(c + Vector2(-s * 0.54, -s * 0.46), c + Vector2(-s * 0.28, -s * 0.72), icon_color, 2.2, true)
			draw_line(c + Vector2(s * 0.0, -s * 0.46), c + Vector2(s * 0.0, -s * 0.80), icon_color, 2.2, true)
			draw_line(c + Vector2(s * 0.54, -s * 0.46), c + Vector2(s * 0.28, -s * 0.72), icon_color, 2.2, true)
		IconType.CAR:
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(-s * 0.78, s * 0.08),
				c + Vector2(-s * 0.52, -s * 0.44),
				c + Vector2(s * 0.42, -s * 0.44),
				c + Vector2(s * 0.78, s * 0.08),
				c + Vector2(s * 0.78, s * 0.46),
				c + Vector2(-s * 0.78, s * 0.46)
			]), icon_color)
			draw_circle(c + Vector2(-s * 0.44, s * 0.50), s * 0.22, Color(0.12, 0.12, 0.16, 1.0))
			draw_circle(c + Vector2(s * 0.44, s * 0.50), s * 0.22, Color(0.12, 0.12, 0.16, 1.0))
		IconType.CROSSHAIR:
			draw_arc(c, s * 0.62, 0.0, TAU, 24, icon_color, 2.2, true)
			draw_line(c + Vector2(0, -s * 0.92), c + Vector2(0, -s * 0.36), icon_color, 2.2, true)
			draw_line(c + Vector2(0, s * 0.36), c + Vector2(0, s * 0.92), icon_color, 2.2, true)
			draw_line(c + Vector2(-s * 0.92, 0), c + Vector2(-s * 0.36, 0), icon_color, 2.2, true)
			draw_line(c + Vector2(s * 0.36, 0), c + Vector2(s * 0.92, 0), icon_color, 2.2, true)
		IconType.RELOAD:
			draw_arc(c, s * 0.66, 0.3, PI * 1.75, 24, icon_color, 2.4, true)
			var tip := c + Vector2(cos(0.3), sin(0.3)) * (s * 0.66)
			draw_line(tip, tip + Vector2(-s * 0.36, -s * 0.12), icon_color, 2.4, true)
			draw_line(tip, tip + Vector2(s * 0.06, -s * 0.38), icon_color, 2.4, true)
		IconType.COVER:
			draw_rect(Rect2(c.x - s * 0.72, c.y - s * 0.64, s * 0.44, s * 1.32), icon_color, true)
			draw_circle(c + Vector2(s * 0.28, -s * 0.38), s * 0.22, icon_color)
			draw_line(c + Vector2(s * 0.24, -s * 0.14), c + Vector2(s * 0.12, s * 0.36), icon_color, 2.6, true)
			draw_line(c + Vector2(s * 0.12, s * 0.36), c + Vector2(s * 0.50, s * 0.68), icon_color, 2.6, true)
		IconType.MEDKIT:
			var rect := Rect2(c.x - s * 0.74, c.y - s * 0.52, s * 1.48, s * 1.12)
			draw_rect(rect, icon_color, false, 2.0)
			draw_rect(Rect2(c.x - s * 0.14, c.y - s * 0.28, s * 0.28, s * 0.68), icon_color, true)
			draw_rect(Rect2(c.x - s * 0.34, c.y - s * 0.08, s * 0.68, s * 0.28), icon_color, true)
		IconType.VEST:
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(-s * 0.56, -s * 0.62),
				c + Vector2(-s * 0.20, -s * 0.62),
				c + Vector2(0.0, -s * 0.28),
				c + Vector2(s * 0.20, -s * 0.62),
				c + Vector2(s * 0.56, -s * 0.62),
				c + Vector2(s * 0.68, s * 0.66),
				c + Vector2(-s * 0.68, s * 0.66)
			]), icon_color)
		IconType.MOUSE_LOOK:
			var rect := Rect2(c.x - s * 0.44, c.y - s * 0.74, s * 0.88, s * 1.48)
			draw_rect(rect, icon_color, false, 2.0)
			draw_line(Vector2(c.x, rect.position.y + s * 0.22), Vector2(c.x, rect.position.y + s * 0.56), icon_color, 2.0, true)
		IconType.AK47:
			# Stylized rifle silhouette matching weapon HUD
			draw_rect(Rect2(c.x - s * 1.45, c.y - s * 0.12, s * 2.55, s * 0.24), icon_color, true)
			draw_rect(Rect2(c.x + s * 0.45, c.y - s * 0.28, s * 0.90, s * 0.16), icon_color, true)
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(-s * 0.10, s * 0.12),
				c + Vector2(s * 0.14, s * 0.12),
				c + Vector2(s * 0.02, s * 0.68),
				c + Vector2(-s * 0.20, s * 0.64)
			]), icon_color)
			draw_rect(Rect2(c.x - s * 1.55, c.y - s * 0.08, s * 0.55, s * 0.44), icon_color, true)
