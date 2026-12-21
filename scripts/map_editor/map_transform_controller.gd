extends Node
class_name MapTransformController

## Move / Rotate / Scale controller with visual 3D RGB gizmo axes and Undo/Redo integration.

enum Mode { MOVE, ROTATE, SCALE }

var mode: Mode = Mode.MOVE
var axis_filter: String = "ALL" # "ALL", "X", "Y", "Z"
var uniform_scale: bool = true
var selection: MapSelectionController = null
var object_mgr: MapObjectManager = null
var undo_redo: MapUndoRedoManager = null
var _gizmo: Node3D = null

func setup(p_sel: MapSelectionController, p_obj: MapObjectManager, p_ur: MapUndoRedoManager, world_root: Node3D) -> void:
	selection = p_sel
	object_mgr = p_obj
	undo_redo = p_ur
	_build_gizmo(world_root)

func _build_gizmo(world_root: Node3D) -> void:
	_gizmo = Node3D.new()
	_gizmo.name = "TransformGizmo"
	_gizmo.visible = false
	var axes := [
		[Vector3(1.1, 0, 0), Vector3(2.2, 0.06, 0.06), Color(1.0, 0.24, 0.24)], # X Red
		[Vector3(0, 1.1, 0), Vector3(0.06, 2.2, 0.06), Color(0.24, 0.96, 0.34)], # Y Green
		[Vector3(0, 0, 1.1), Vector3(0.06, 0.06, 2.2), Color(0.24, 0.62, 1.0)], # Z Blue
	]
	for a in axes:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = a[1]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = a[2]
		mat.emission_enabled = true
		mat.emission = a[2]
		mat.emission_energy_multiplier = 1.6
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.material = mat
		mi.mesh = bm
		mi.position = a[0]
		_gizmo.add_child(mi)
	world_root.add_child(_gizmo)

func _process(_delta: float) -> void:
	if _gizmo == null or selection == null:
		return
	var p := selection.get_primary()
	if p == null or not is_instance_valid(p):
		_gizmo.visible = false
		return
	_gizmo.visible = true
	_gizmo.global_position = p.global_position + Vector3(0.0, 0.2, 0.0)

func apply_delta(delta_vec: Vector3) -> void:
	if selection == null:
		return
	for n in selection.selected:
		if n == null or not is_instance_valid(n):
			continue
		if object_mgr != null and bool(object_mgr.get_meta_for(n).get("locked", false)):
			continue
		var old_p := n.position
		var old_r := n.rotation_degrees
		var old_s := n.scale
		var dv := delta_vec
		if axis_filter == "X": dv = Vector3(dv.x, 0, 0)
		elif axis_filter == "Y": dv = Vector3(0, dv.y, 0)
		elif axis_filter == "Z": dv = Vector3(0, 0, dv.z)

		if mode == Mode.MOVE:
			n.position += dv
		elif mode == Mode.ROTATE:
			n.rotation_degrees += dv * 15.0
		elif mode == Mode.SCALE:
			if uniform_scale:
				var f := maxf(0.1, 1.0 + (dv.x + dv.y + dv.z) * 0.25)
				n.scale = (n.scale * f).clamp(Vector3.ONE * 0.1, Vector3.ONE * 20.0)
			else:
				n.scale = (n.scale + dv * 0.25).clamp(Vector3.ONE * 0.1, Vector3.ONE * 20.0)

		if undo_redo != null:
			undo_redo.record_transform(n, old_p, old_r, old_s, n.position, n.rotation_degrees, n.scale)

func nudge_axis(axis: String, amount: float) -> void:
	var old_filter := axis_filter
	axis_filter = axis
	var v := Vector3.ZERO
	if axis == "X": v.x = amount
	elif axis == "Y": v.y = amount
	elif axis == "Z": v.z = amount
	apply_delta(v)
	axis_filter = old_filter
