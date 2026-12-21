extends Node
class_name MapObjectManager

## Manages placed 3D objects, metadata, duplication, copy/paste, grouping, lock, hide, and serialization.

signal objects_changed()

var objects_root: Node3D = null
var import_mgr: MapImportManager = null
var physics_mgr: MapPhysicsManager = null
var items: Dictionary = {} # instance_name -> metadata dict
var clipboard: Array[Dictionary] = []
var _next_uid: int = 1

func setup(p_root: Node3D, p_import: MapImportManager, p_physics: MapPhysicsManager) -> void:
	objects_root = p_root
	import_mgr = p_import
	physics_mgr = p_physics

func spawn_from_library(entry: Dictionary, world_pos: Vector3 = Vector3.ZERO, meta_override: Dictionary = {}) -> Node3D:
	if objects_root == null or import_mgr == null:
		return null
	var path := String(entry.get("path", ""))
	var model := import_mgr.instantiate_model(path)
	if model == null:
		return null

	var uid := "obj_%d" % _next_uid
	_next_uid += 1
	model.name = uid
	model.position = world_pos
	objects_root.add_child(model)

	var meta := {
		"uid": uid,
		"name": String(meta_override.get("name", entry.get("name", uid))),
		"path": path,
		"category": String(meta_override.get("category", entry.get("category", "Custom"))),
		"group": String(meta_override.get("group", "")),
		"locked": bool(meta_override.get("locked", false)),
		"hidden": bool(meta_override.get("hidden", false)),
		"collision": bool(meta_override.get("collision", true)),
		"body_type": String(meta_override.get("body_type", "static")),
		"friction": float(meta_override.get("friction", 0.85)),
		"bounce": float(meta_override.get("bounce", 0.05)),
	}
	model.visible = not bool(meta["hidden"])
	items[uid] = meta
	if physics_mgr != null:
		physics_mgr.apply_physics(model, bool(meta["collision"]), String(meta["body_type"]), float(meta["friction"]), float(meta["bounce"]))
	emit_signal("objects_changed")
	return model

func get_object_node(uid: String) -> Node3D:
	if objects_root == null:
		return null
	return objects_root.get_node_or_null(uid) as Node3D

func get_meta_for(node: Node3D) -> Dictionary:
	if node == null:
		return {}
	return items.get(node.name, {})

func get_all_nodes() -> Array[Node3D]:
	var arr: Array[Node3D] = []
	if objects_root == null:
		return arr
	for c in objects_root.get_children():
		if c is Node3D and items.has(c.name):
			arr.append(c as Node3D)
	return arr

func duplicate_node(node: Node3D, offset: Vector3 = Vector3(1.8, 0.0, 0.0)) -> Node3D:
	if node == null or not items.has(node.name):
		return null
	var m: Dictionary = items[node.name]
	var dup := spawn_from_library({"path": m["path"], "name": m["name"], "category": m["category"]}, node.position + offset, m)
	if dup != null:
		dup.rotation_degrees = node.rotation_degrees
		dup.scale = node.scale
	return dup

func copy_nodes(nodes: Array[Node3D]) -> void:
	clipboard.clear()
	for n in nodes:
		if n != null and items.has(n.name):
			var d := serialize_node(n)
			clipboard.append(d)

func paste_nodes(offset: Vector3 = Vector3(2.0, 0.0, 2.0)) -> Array[Node3D]:
	var spawned: Array[Node3D] = []
	for d in clipboard:
		var n := deserialize_node(d, offset)
		if n != null:
			spawned.append(n)
	return spawned

func delete_nodes(nodes: Array[Node3D]) -> void:
	for n in nodes:
		if n != null and items.has(n.name):
			items.erase(n.name)
			n.queue_free()
	emit_signal("objects_changed")

func clear_all() -> void:
	if objects_root != null:
		for c in objects_root.get_children():
			c.queue_free()
	items.clear()
	emit_signal("objects_changed")

func set_group(nodes: Array[Node3D], group_name: String) -> void:
	for n in nodes:
		if n != null and items.has(n.name):
			items[n.name]["group"] = group_name
	emit_signal("objects_changed")

func toggle_lock(nodes: Array[Node3D]) -> void:
	for n in nodes:
		if n != null and items.has(n.name):
			items[n.name]["locked"] = not bool(items[n.name]["locked"])
	emit_signal("objects_changed")

func toggle_hide(nodes: Array[Node3D]) -> void:
	for n in nodes:
		if n != null and items.has(n.name):
			var h := not bool(items[n.name]["hidden"])
			items[n.name]["hidden"] = h
			n.visible = not h
	emit_signal("objects_changed")

func serialize_node(n: Node3D) -> Dictionary:
	var m: Dictionary = items.get(n.name, {})
	return {
		"name": String(m.get("name", n.name)),
		"path": String(m.get("path", "")),
		"category": String(m.get("category", "Custom")),
		"group": String(m.get("group", "")),
		"locked": bool(m.get("locked", false)),
		"hidden": bool(m.get("hidden", false)),
		"collision": bool(m.get("collision", true)),
		"body_type": String(m.get("body_type", "static")),
		"friction": float(m.get("friction", 0.85)),
		"bounce": float(m.get("bounce", 0.05)),
		"pos": [n.position.x, n.position.y, n.position.z],
		"rot": [n.rotation_degrees.x, n.rotation_degrees.y, n.rotation_degrees.z],
		"scale": [n.scale.x, n.scale.y, n.scale.z],
	}

func deserialize_node(d: Dictionary, pos_offset: Vector3 = Vector3.ZERO) -> Node3D:
	var p_arr: Array = d.get("pos", [0.0, 0.0, 0.0])
	var r_arr: Array = d.get("rot", [0.0, 0.0, 0.0])
	var s_arr: Array = d.get("scale", [1.0, 1.0, 1.0])
	var pos := Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2])) + pos_offset
	var n := spawn_from_library({"path": String(d.get("path", "")), "name": String(d.get("name", "Obj")), "category": String(d.get("category", "Custom"))}, pos, d)
	if n != null:
		n.rotation_degrees = Vector3(float(r_arr[0]), float(r_arr[1]), float(r_arr[2]))
		n.scale = Vector3(float(s_arr[0]), float(s_arr[1]), float(s_arr[2]))
	return n

func serialize_all() -> Array:
	var arr: Array = []
	for n in get_all_nodes():
		arr.append(serialize_node(n))
	return arr

func load_all(arr: Array) -> void:
	clear_all()
	for d in arr:
		if d is Dictionary:
			deserialize_node(d as Dictionary)
