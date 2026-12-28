class_name CityNav
# Сетка проходимости квартала: пешие бегут по пути в обход домов и деревьев
static var grid: AStarGrid2D

static func build(d: Dictionary) -> void:
	grid = AStarGrid2D.new()
	grid.region = Rect2i(int(d.x0), int(d.z0), int(d.w), int(d.h))
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for i in d.solid:
		grid.set_point_solid(Vector2i(int(d.x0) + int(i) % int(d.w), int(d.z0) + int(i) / int(d.w)))

static func cell(p: Vector3) -> Vector2i:
	var c := Vector2i(floori(p.x), floori(p.z)).clamp(grid.region.position, grid.region.end - Vector2i.ONE)
	if grid.is_point_solid(c):
		for r in range(1, 12):
			for o in [Vector2i(r, 0), Vector2i(-r, 0), Vector2i(0, r), Vector2i(0, -r), Vector2i(r, r), Vector2i(-r, -r), Vector2i(r, -r), Vector2i(-r, r)]:
				if grid.is_in_boundsv(c + o) and not grid.is_point_solid(c + o):
					return c + o
	return c

static func clear_line(a: Vector3, b: Vector3) -> bool:
	var n := int(a.distance_to(b)) + 1
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		var c := Vector2i(floori(p.x), floori(p.z))
		if grid.is_in_boundsv(c) and grid.is_point_solid(c):
			return false
	return true

# dir — куда боец хотел идти; если это к игроку и путь перекрыт, ведём в обход
static func guide(who: Node3D, goal: Vector3, dir: Vector3) -> Vector3:
	if grid == null or not who.get_tree().current_scene.has_meta("kvartal"):
		return dir
	var pos := who.global_position
	var to := goal - pos
	to.y = 0.0
	if dir.dot(to.normalized()) < 0.5 or clear_line(pos, goal):
		return dir
	var now := Time.get_ticks_msec()
	if now >= int(who.get_meta("path_at", 0)):
		who.set_meta("path_at", now + 700 + randi() % 300)
		who.set_meta("path", grid.get_id_path(cell(pos), cell(goal), true))
	var path: Array = who.get_meta("path", [])
	while path.size() > 0:
		var w := Vector3(path[0].x + 0.5, pos.y, path[0].y + 0.5)
		if Vector2(w.x - pos.x, w.z - pos.z).length() > 0.7:
			return (w - pos).normalized()
		path.pop_front()
	return dir
