extends Node

## Фасад боевых эффектов. Сами эффекты — в scripts/combat/CombatFXHost.gd.

const HOST_PATH: String = "res://scripts/combat/CombatFXHost.gd"

static func host(root: Node) -> Node3D:
	if root == null:
		return null
	var h: Node = root.get_node_or_null("CombatFXHost")
	if h == null:
		h = (load(HOST_PATH) as GDScript).new()
		h.name = "CombatFXHost"
		root.add_child(h)
	return h as Node3D

## что за поверхность под пулей
static func surface_of(collider: Object, at: Vector3) -> String:
	if collider == null:
		return "concrete"
	if collider.has_meta("surf"):
		return String(collider.get_meta("surf"))
	if collider is VehicleBody3D:
		return "glass" if (collider as Node3D).to_local(at).y > 1.6 else "metal"
	return "concrete"

## луч пули: коробки кузова пропускаются, попадание считается по точной геометрии машины
static func resolve_ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, mask: int, exclude: Array, own_car: Node = null) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, mask | 32)
	var skip: Array[RID] = []
	for r in exclude:
		skip.append(r)
	for i in 10:
		q.exclude = skip
		var res: Dictionary = space.intersect_ray(q)
		if res.is_empty():
			return res
		var col: Object = res["collider"]
		if col is VehicleBody3D or (own_car != null and col.has_meta("car") and col.get_meta("car") == own_car):
			skip.append(res["rid"])
			continue
		return res
	return {}

static func spawn_tracer(root: Node, start_pos: Vector3, end_pos: Vector3) -> void:
	var h = host(root)
	if h != null:
		h.tracer(start_pos, end_pos)

## res — словарь из intersect_ray, dir — направление пули
static func bullet_impact(root: Node, res: Dictionary, dir: Vector3) -> void:
	var h = host(root)
	if h == null or res.is_empty():
		return
	var col: Object = res["collider"]
	var at: Vector3 = res["position"]
	var n: Vector3 = res["normal"]
	if col != null and col.has_meta("car"):
		var car = col.get_meta("car")
		if is_instance_valid(car):
			car.on_bullet(col, at, n, dir.normalized())
		return
	var surf: String = surface_of(col, at)
	h.impact(at, n, dir.normalized(), surf)
	if surf == "glass" and col != null and col.has_meta("pane_box"):
		_damage_pane(h, col as CollisionObject3D)

# небольшие стёкла разбиваются целиком после 4 попаданий
static func _damage_pane(h: Node3D, body: CollisionObject3D) -> void:
	var hits: int = int(body.get_meta("pane_hits", 0)) + 1
	body.set_meta("pane_hits", hits)
	if hits < 4 or body.collision_layer == 0:
		return
	body.collision_layer = 0
	var mi: MeshInstance3D = body.get_meta("pane_mesh")
	var clear := StandardMaterial3D.new()
	clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	clear.albedo_color = Color(1, 1, 1, 0)
	mi.set_surface_override_material(int(body.get_meta("pane_surface")), clear)
	var box: AABB = body.get_meta("pane_box")
	h.shatter(box, box.position.y)

static func muzzle(root: Node, at: Vector3, dir: Vector3, k: float = 1.0) -> void:
	var h = host(root)
	if h != null:
		h.muzzle(at, dir, k)

static func shell(root: Node, at: Vector3, right: Vector3) -> void:
	var h = host(root)
	if h != null:
		h.shell(at, right)

static func barrel_smoke(root: Node, at: Vector3) -> void:
	var h = host(root)
	if h != null:
		h.barrel_smoke(at)

static func spawn_blood_burst(root: Node, pos: Vector3, normal: Vector3, dir: Vector3 = Vector3.ZERO) -> void:
	var h = host(root)
	if h != null:
		var d: Vector3 = dir if dir.length_squared() > 0.01 else -normal
		h.blood(pos, normal.normalized(), d.normalized())

static func blood_pool(root: Node, at: Vector3) -> void:
	var h = host(root)
	if h != null:
		h.blood_pool(at)
