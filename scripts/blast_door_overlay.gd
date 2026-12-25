extends Control

## Progress from 0.0 (open, off-screen top & bottom) to 1.0 (slammed shut at center seam)
@export_range(0.0, 1.0) var close_progress: float = 0.0:
	set(value):
		close_progress = clampf(value, 0.0, 1.0)
		_update_doors()

var _hazard_tex: Texture2D = null
var _helmet_tex: Texture2D = null
var _top_door: Control = null
var _bot_door: Control = null

func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hazard_tex = load("res://assets/ui/hazard_stripes.png")
	_helmet_tex = load("res://assets/ui/icon_helmet.png")

	_top_door = Control.new()
	_top_door.name = "TopDoor"
	_top_door.clip_contents = true
	_top_door.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_door.draw.connect(_draw_top_door)
	add_child(_top_door)

	_bot_door = Control.new()
	_bot_door.name = "BottomDoor"
	_bot_door.clip_contents = true
	_bot_door.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bot_door.draw.connect(_draw_bottom_door)
	add_child(_bot_door)

	resized.connect(_update_doors)
	_update_doors()

func _update_doors() -> void:
	if _top_door == null or _bot_door == null:
		return
	var w: float = size.x if size.x > 1.0 else 1920.0
	var h: float = size.y if size.y > 1.0 else 889.0
	var half_h: float = h * 0.5
	var y_top: float = lerpf(-half_h, 0.0, close_progress)
	var y_bot: float = lerpf(h, half_h, close_progress)

	_top_door.position = Vector2(0.0, y_top)
	_top_door.size = Vector2(w, half_h)
	_top_door.queue_redraw()

	_bot_door.position = Vector2(0.0, y_bot)
	_bot_door.size = Vector2(w, half_h)
	_bot_door.queue_redraw()

func _draw_door_half(canvas: Control, is_top: bool) -> void:
	var w: float = canvas.size.x
	var h: float = canvas.size.y
	if w < 10.0 or h < 10.0:
		return

	# Seam Y in local coordinates of this door half
	var seam_y: float = h if is_top else 0.0
	var center := Vector2(w * 0.5, seam_y)

	# 1. Outer dark slate steel bulkhead walls
	var wall_col := Color(0.16, 0.21, 0.27, 1.0)
	var panel_col := Color(0.24, 0.30, 0.37, 1.0)
	canvas.draw_rect(Rect2(0.0, 0.0, w, h), wall_col, true)

	# Subtle vertical seam grooves on outer walls
	var rail_w: float = w * 0.14
	for rx in [rail_w * 0.38, w - rail_w * 0.38]:
		canvas.draw_line(Vector2(rx, 0.0), Vector2(rx, h), Color(0.09, 0.12, 0.16, 0.9), 4.0)

	# 2. Inner brushed silver-steel octagonal blast door
	var inner_l: float = rail_w + 56.0
	var inner_r: float = w - rail_w - 56.0
	var silver_base := Color(0.72, 0.76, 0.80, 1.0) if is_top else Color(0.62, 0.66, 0.71, 1.0)
	var silver_mid := Color(0.84, 0.87, 0.90, 1.0) if is_top else Color(0.70, 0.74, 0.78, 1.0)

	canvas.draw_rect(Rect2(inner_l, 0.0, inner_r - inner_l, h), silver_base, true)
	# Subtle metallic center sheen
	canvas.draw_rect(Rect2(w * 0.32, 0.0, w * 0.36, h), silver_mid, true)

	# Diagonal chamfer lines matching the PUBG blast door
	var bevel_col := Color(0.28, 0.33, 0.39, 0.85)
	var bevel_hi := Color(0.95, 0.97, 1.0, 0.45)
	var diag_dx: float = 210.0
	var diag_dy: float = 210.0
	if is_top:
		canvas.draw_line(Vector2(inner_l + 60.0, 0.0), Vector2(inner_l + 60.0 + diag_dx, diag_dy), bevel_col, 4.0)
		canvas.draw_line(Vector2(inner_r - 60.0, 0.0), Vector2(inner_r - 60.0 - diag_dx, diag_dy), bevel_col, 4.0)
		canvas.draw_line(Vector2(inner_l + 62.0, 0.0), Vector2(inner_l + 62.0 + diag_dx, diag_dy), bevel_hi, 1.5)
		canvas.draw_line(Vector2(inner_r - 62.0, 0.0), Vector2(inner_r - 62.0 - diag_dx, diag_dy), bevel_hi, 1.5)
	else:
		canvas.draw_line(Vector2(inner_l + 60.0, h), Vector2(inner_l + 60.0 + diag_dx, h - diag_dy), bevel_col, 4.0)
		canvas.draw_line(Vector2(inner_r - 60.0, h), Vector2(inner_r - 60.0 - diag_dx, h - diag_dy), bevel_col, 4.0)
		canvas.draw_line(Vector2(inner_l + 62.0, h), Vector2(inner_l + 62.0 + diag_dx, h - diag_dy), bevel_hi, 1.5)
		canvas.draw_line(Vector2(inner_r - 62.0, h), Vector2(inner_r - 62.0 - diag_dx, h - diag_dy), bevel_hi, 1.5)

	# Side steel frame rails (dark slate)
	canvas.draw_rect(Rect2(rail_w - 8.0, 0.0, 64.0, h), panel_col, true)
	canvas.draw_rect(Rect2(w - rail_w - 56.0, 0.0, 64.0, h), panel_col, true)

	# 3. Vertical hazard stripe bands (left & right)
	if _hazard_tex != null:
		var band_w: float = 34.0
		canvas.draw_texture_rect(_hazard_tex, Rect2(rail_w - 4.0, 0.0, band_w, h), true)
		canvas.draw_texture_rect(_hazard_tex, Rect2(w - rail_w - 30.0, 0.0, band_w, h), true)

	# Inner gold/dark frame borders
	var trim_gold := Color(0.76, 0.65, 0.30, 0.85)
	canvas.draw_line(Vector2(inner_l, 0.0), Vector2(inner_l, h), trim_gold, 3.0)
	canvas.draw_line(Vector2(inner_r, 0.0), Vector2(inner_r, h), trim_gold, 3.0)
	canvas.draw_line(Vector2(inner_l - 4.0, 0.0), Vector2(inner_l - 4.0, h), Color(0.08, 0.11, 0.15, 1.0), 4.0)
	canvas.draw_line(Vector2(inner_r + 4.0, 0.0), Vector2(inner_r + 4.0, h), Color(0.08, 0.11, 0.15, 1.0), 4.0)

	# Steel rivets near seam
	var rivet_y: float = seam_y - 36.0 if is_top else seam_y + 36.0
	for rx in [rail_w + 13.0, w - rail_w - 13.0]:
		canvas.draw_circle(Vector2(rx, rivet_y), 9.0, Color(0.14, 0.18, 0.22, 1.0))
		canvas.draw_circle(Vector2(rx - 2.0, rivet_y - 2.0), 5.0, Color(0.75, 0.80, 0.85, 1.0))

	# 4. Center tactical reticle ring + Level-3 helmet emblem (automatically clipped at seam!)
	var ring_col := Color(0.18, 0.24, 0.32, 0.92)
	var start_a: float = PI if is_top else 0.0
	var end_a: float = TAU if is_top else PI
	canvas.draw_arc(center, 152.0, start_a, end_a, 48, ring_col, 5.0, true)
	canvas.draw_arc(center, 174.0, start_a, end_a, 48, Color(0.24, 0.30, 0.38, 0.55), 2.5, true)

	# Outer tick marks
	var tick_count: int = 36
	for i in range(tick_count + 1):
		var a: float = lerpf(start_a, end_a, float(i) / float(tick_count))
		var dir := Vector2(cos(a), sin(a))
		var r_in: float = 192.0
		var r_out: float = 206.0 if (i % 6 != 0) else 224.0
		var lw: float = 2.0 if (i % 6 != 0) else 4.0
		canvas.draw_line(center + dir * r_in, center + dir * r_out, ring_col, lw, true)

	# Helmet emblem centered right on the seam
	if _helmet_tex != null:
		var helm_sz: float = 186.0
		var rect := Rect2(center.x - helm_sz * 0.5, center.y - helm_sz * 0.5, helm_sz, helm_sz)
		canvas.draw_texture_rect(_helmet_tex, rect, false, Color(0.17, 0.22, 0.30, 1.0))

	# 5. Heavy horizontal seam edge bar
	var seam_bar_h: float = 9.0
	var bar_y: float = h - seam_bar_h if is_top else 0.0
	canvas.draw_rect(Rect2(inner_l, bar_y, inner_r - inner_l, seam_bar_h), Color(0.08, 0.10, 0.13, 1.0), true)
	var edge_hi_y: float = h - seam_bar_h - 2.0 if is_top else seam_bar_h + 2.0
	canvas.draw_line(Vector2(inner_l, edge_hi_y), Vector2(inner_r, edge_hi_y), Color(0.95, 0.97, 1.0, 0.65), 2.0)

func _draw_top_door() -> void:
	_draw_door_half(_top_door, true)

func _draw_bottom_door() -> void:
	_draw_door_half(_bot_door, false)
