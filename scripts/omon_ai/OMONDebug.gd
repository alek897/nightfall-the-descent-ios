class_name OMONDebug
extends Node3D

@export var debug: bool = false
var _mesh_inst: MeshInstance3D = null
var _im: ImmediateMesh = null

func _ready() -> void:
	if not debug:
		return
	_im = ImmediateMesh.new()
	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.mesh = _im
	add_child(_mesh_inst)

func draw_los_line(from_pos: Vector3, to_pos: Vector3, color: Color) -> void:
	if not debug or _im == null:
		return
	_im.clear_surfaces()
	_im.surface_begin(Mesh.PRIMITIVE_LINES)
	_im.surface_set_color(color)
	_im.surface_add_vertex(to_local(from_pos))
	_im.surface_add_vertex(to_local(to_pos))
	_im.surface_end()
