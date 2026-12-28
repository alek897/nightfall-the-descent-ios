extends Node3D
## Киношная камера смерти последнего противника: замедление + чёрные полосы.

var _cam: Camera3D = null
var _prev: Camera3D = null
var _victim: Node3D = null
var _bars: CanvasLayer = null
var _t: float = 0.0
const DURATION: float = 1.35

func start(victim: Node3D, shooter_pos: Vector3) -> void:
	add_to_group("killcam")
	_victim = victim
	_prev = get_viewport().get_camera_3d()
	var focus: Vector3 = victim.global_position + Vector3.UP * 0.9
	var to_v: Vector3 = victim.global_position - shooter_pos
	to_v.y = 0.0
	to_v = to_v.normalized()
	var side: Vector3 = to_v.cross(Vector3.UP)
	if side.length_squared() < 0.01:
		side = Vector3.RIGHT
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var best: Vector3 = focus + side * 2.3 + Vector3.UP * 0.1
	var best_len: float = -1.0
	for off in [side * 2.3 - to_v * 0.6, -side * 2.3 - to_v * 0.6, side * 1.6 + to_v * 1.6, -side * 1.6 + to_v * 1.6]:
		var want: Vector3 = focus + (off as Vector3) + Vector3.UP * 0.1
		var q := PhysicsRayQueryParameters3D.create(focus, want, 1)
		var hit: Dictionary = space.intersect_ray(q)
		var at: Vector3 = want
		if not hit.is_empty():
			at = (hit["position"] as Vector3).lerp(focus, 0.12)
		if focus.distance_to(at) > best_len:
			best_len = focus.distance_to(at)
			best = at
		if best_len > 2.2:
			break
	_cam = Camera3D.new()
	_cam.fov = 42.0
	add_child(_cam)
	_cam.global_position = best
	_cam.look_at(focus, Vector3.UP)
	_cam.make_current()

	_bars = CanvasLayer.new()
	_bars.layer = 5
	add_child(_bars)
	for top in [true, false]:
		var r := ColorRect.new()
		r.color = Color.BLACK
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.anchor_right = 1.0
		r.anchor_top = 0.0 if top else 0.89
		r.anchor_bottom = 0.11 if top else 1.0
		_bars.add_child(r)
	Engine.time_scale = 0.3

func _process(delta: float) -> void:
	if _cam == null:
		return
	var real: float = delta / maxf(Engine.time_scale, 0.05)
	_t += real
	if is_instance_valid(_victim):
		var focus: Vector3 = _victim.global_position + Vector3.UP * lerpf(0.9, 0.35, clampf(_t, 0.0, 1.0))
		var want: Transform3D = _cam.global_transform.looking_at(focus, Vector3.UP)
		_cam.global_transform = _cam.global_transform.interpolate_with(want, 1.0 - exp(-6.0 * real))
	_cam.fov = lerpf(42.0, 36.0, _t / DURATION)
	if _t >= DURATION:
		_finish()

func _finish() -> void:
	Engine.time_scale = 1.0
	if is_instance_valid(_prev):
		_prev.make_current()
	_cam = null
	queue_free()

func _exit_tree() -> void:
	Engine.time_scale = 1.0
