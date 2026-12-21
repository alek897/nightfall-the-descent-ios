extends Node
class_name MapUndoRedoManager

## Wraps Godot 4.3's native UndoRedo for Map Editor transform, spawn, delete, and property actions.

signal history_changed(can_undo: bool, can_redo: bool)

var _ur: UndoRedo = null

func _init() -> void:
	_ur = UndoRedo.new()
	_ur.max_steps = 80

func can_undo() -> bool:
	return _ur.has_undo()

func can_redo() -> bool:
	return _ur.has_redo()

func undo() -> void:
	if _ur.has_undo():
		_ur.undo()
		emit_signal("history_changed", _ur.has_undo(), _ur.has_redo())

func redo() -> void:
	if _ur.has_redo():
		_ur.redo()
		emit_signal("history_changed", _ur.has_undo(), _ur.has_redo())

func clear() -> void:
	_ur.clear_history()
	emit_signal("history_changed", false, false)

func record_transform(obj: Node3D, old_pos: Vector3, old_rot: Vector3, old_scale: Vector3, new_pos: Vector3, new_rot: Vector3, new_scale: Vector3) -> void:
	if obj == null:
		return
	if old_pos.is_equal_approx(new_pos) and old_rot.is_equal_approx(new_rot) and old_scale.is_equal_approx(new_scale):
		return
	_ur.create_action("Transform " + obj.name)
	_ur.add_do_property(obj, "position", new_pos)
	_ur.add_do_property(obj, "rotation_degrees", new_rot)
	_ur.add_do_property(obj, "scale", new_scale)
	_ur.add_undo_property(obj, "position", old_pos)
	_ur.add_undo_property(obj, "rotation_degrees", old_rot)
	_ur.add_undo_property(obj, "scale", old_scale)
	_ur.commit_action()
	emit_signal("history_changed", _ur.has_undo(), _ur.has_redo())

func record_visibility(obj: Node3D, old_vis: bool, new_vis: bool) -> void:
	if obj == null or old_vis == new_vis:
		return
	_ur.create_action("Visibility " + obj.name)
	_ur.add_do_property(obj, "visible", new_vis)
	_ur.add_undo_property(obj, "visible", old_vis)
	_ur.commit_action()
	emit_signal("history_changed", _ur.has_undo(), _ur.has_redo())
