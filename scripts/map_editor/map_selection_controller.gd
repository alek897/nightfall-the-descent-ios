extends Node
class_name MapSelectionController

## Raycast selection, multi-selection, select all, and visual selection highlight ring.

signal selection_changed(selected: Array[Node3D])

var object_mgr: MapObjectManager = null
var selected: Array[Node3D] = []
var multi_mode: bool = false
var _ring: MeshInstance3D = null

func setup(p_obj_mgr: MapObjectManager, world_root: Node3D) -> void:
	object_mgr = p_obj_mgr
	_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.05
	tm.outer_radius = 1.18
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.72, 0.22, 0.92)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.62, 0.16)
	mat.emission_energy_multiplier = 2.5
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.material = mat
	_ring.mesh = tm
	_ring.visible = false
	world_root.add_child(_ring)

func get_primary() -> Node3D:
	return selected[0] if not selected.is_empty() else null

func select_single(node: Node3D) -> void:
	selected.clear()
	if node != null:
		selected.append(node)
	_update_ring()
	emit_signal("selection_changed", selected)

func toggle_select(node: Node3D) -> void:
	if node == null:
		return
	if node in selected:
		selected.erase(node)
	else:
		selected.append(node)
	_update_ring()
	emit_signal("selection_changed", selected)

func select_all() -> void:
	if object_mgr == null:
		return
	selected = object_mgr.get_all_nodes()
	_update_ring()
	emit_signal("selection_changed", selected)

func clear_selection() -> void:
	selected.clear()
	_update_ring()
	emit_signal("selection_changed", selected)

func try_pick_at_screen_pos(cam: Camera3D, screen_pos: Vector2) -> Node3D:
	if cam == null or object_mgr == null:
		return null
	var origin := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	var best: Node3D = null
	var best_dist: float = 9999.0

	for n in object_mgr.get_all_nodes():
		if not n.visible:
			continue
		var m := object_mgr.get_meta_for(n)
		if bool(m.get("locked", false)):
			continue
		var center := n.global_position + Vector3(0.0, 0.9, 0.0)
		var to_c := center - origin
		var proj := to_c.dot(dir)
		if proj < 0.0:
			continue
		var closest := origin + dir * proj
		var perp := closest.distance_to(center)
		var radius := maxf(1.2, maxf(n.scale.x, n.scale.z) * 1.45)
		if perp <= radius and proj < best_dist:
			best_dist = proj
			best = n

	if multi_mode:
		toggle_select(best)
	else:
		select_single(best)
	return best

func _process(_delta: float) -> void:
	_update_ring()

func _update_ring() -> void:
	if _ring == null:
		return
	var p := get_primary()
	if p == null or not is_instance_valid(p):
		_ring.visible = false
		return
	_ring.visible = true
	_ring.global_position = Vector3(p.global_position.x, p.global_position.y + 0.08, p.global_position.z)
	var s := maxf(0.8, maxf(p.scale.x, p.scale.z))
	_ring.scale = Vector3(s, 1.0, s)
