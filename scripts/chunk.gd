class_name VoxelChunk
extends Node3D

const SIZE_X := 16
const SIZE_Y := 64
const SIZE_Z := 16

var coord: Vector2i
var data: PackedByteArray
var world: Node3D

var solid_mesh_inst: MeshInstance3D
var trans_mesh_inst: MeshInstance3D
var static_body: StaticBody3D
var col_shape: CollisionShape3D

# Precomputed face definitions (CCW winding looking from outside)
const FACES := [
	{ # +Y (top)
		"dir": Vector3i(0, 1, 0),
		"n": Vector3(0, 1, 0),
		"type": 0,
		"shade": 1.0,
		"verts": [Vector3(0, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, 0), Vector3(0, 1, 0)]
	},
	{ # -Y (bottom)
		"dir": Vector3i(0, -1, 0),
		"n": Vector3(0, -1, 0),
		"type": 1,
		"shade": 0.56,
		"verts": [Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 1), Vector3(0, 0, 1)]
	},
	{ # +Z (front)
		"dir": Vector3i(0, 0, 1),
		"n": Vector3(0, 0, 1),
		"type": 2,
		"shade": 0.86,
		"verts": [Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(1, 1, 1), Vector3(0, 1, 1)]
	},
	{ # -Z (back)
		"dir": Vector3i(0, 0, -1),
		"n": Vector3(0, 0, -1),
		"type": 2,
		"shade": 0.82,
		"verts": [Vector3(1, 0, 0), Vector3(0, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0)]
	},
	{ # +X (right)
		"dir": Vector3i(1, 0, 0),
		"n": Vector3(1, 0, 0),
		"type": 2,
		"shade": 0.74,
		"verts": [Vector3(1, 0, 1), Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(1, 1, 1)]
	},
	{ # -X (left)
		"dir": Vector3i(-1, 0, 0),
		"n": Vector3(-1, 0, 0),
		"type": 2,
		"shade": 0.70,
		"verts": [Vector3(0, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 1), Vector3(0, 1, 0)]
	},
]

func setup(c: Vector2i, w: Node3D, mat_solid: Material, mat_trans: Material) -> void:
	coord = c
	world = w
	position = Vector3(coord.x * SIZE_X, 0, coord.y * SIZE_Z)
	data.resize(SIZE_X * SIZE_Y * SIZE_Z)
	data.fill(Blocks.ID.AIR)

	solid_mesh_inst = MeshInstance3D.new()
	solid_mesh_inst.material_override = mat_solid
	add_child(solid_mesh_inst)

	trans_mesh_inst = MeshInstance3D.new()
	trans_mesh_inst.material_override = mat_trans
	add_child(trans_mesh_inst)

	static_body = StaticBody3D.new()
	col_shape = CollisionShape3D.new()
	static_body.add_child(col_shape)
	add_child(static_body)

static func idx(x: int, y: int, z: int) -> int:
	return x + (z * SIZE_X) + (y * SIZE_X * SIZE_Z)

func get_local(x: int, y: int, z: int) -> int:
	if y < 0 or y >= SIZE_Y:
		return Blocks.ID.AIR
	if x < 0 or x >= SIZE_X or z < 0 or z >= SIZE_Z:
		return world.get_block_world(coord.x * SIZE_X + x, y, coord.y * SIZE_Z + z)
	return data[idx(x, y, z)]

func set_local(x: int, y: int, z: int, id: int) -> void:
	if x < 0 or x >= SIZE_X or y < 0 or y >= SIZE_Y or z < 0 or z >= SIZE_Z:
		return
	data[idx(x, y, z)] = id

func rebuild_mesh() -> void:
	var st_solid := SurfaceTool.new()
	st_solid.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_trans := SurfaceTool.new()
	st_trans.begin(Mesh.PRIMITIVE_TRIANGLES)

	var has_solid := false
	var has_trans := false

	for y in range(SIZE_Y):
		var y_off := y * SIZE_X * SIZE_Z
		for z in range(SIZE_Z):
			var z_off := z * SIZE_X + y_off
			for x in range(SIZE_X):
				var id := data[z_off + x]
				if id == Blocks.ID.AIR:
					continue
				var is_tr := Blocks.is_transparent(id)
				var st := st_trans if is_tr else st_solid
				var base := Vector3(x, y, z)

				for f in FACES:
					var d: Vector3i = f["dir"]
					var n_id := get_local(x + d.x, y + d.y, z + d.z)
					if not is_tr:
						if n_id != Blocks.ID.AIR and not Blocks.is_transparent(n_id):
							continue
					else:
						# For transparent blocks, skip same-type internal faces
						if n_id == id:
							continue
						if id != Blocks.ID.WATER and n_id != Blocks.ID.AIR and not Blocks.is_transparent(n_id):
							continue

					if is_tr:
						has_trans = true
					else:
						has_solid = true

					var tile_idx := Blocks.get_tile_index(id, f["type"])
					var uv_rect := Blocks.get_uv_rect(tile_idx)
					var shade: float = f["shade"]
					var col := Color(shade, shade, shade, 1.0)
					var nrm: Vector3 = f["n"]
					var v: Array = f["verts"]

					var u0 := uv_rect.position.x
					var v0 := uv_rect.position.y
					var u1 := uv_rect.end.x
					var v1 := uv_rect.end.y

					# Water surface drops slightly
					var y_drop := 0.12 if (id == Blocks.ID.WATER and y < SIZE_Y - 1 and get_local(x, y + 1, z) == Blocks.ID.AIR) else 0.0
					var p0 := base + v[0] - (Vector3(0, y_drop, 0) if v[0].y > 0.5 else Vector3.ZERO)
					var p1 := base + v[1] - (Vector3(0, y_drop, 0) if v[1].y > 0.5 else Vector3.ZERO)
					var p2 := base + v[2] - (Vector3(0, y_drop, 0) if v[2].y > 0.5 else Vector3.ZERO)
					var p3 := base + v[3] - (Vector3(0, y_drop, 0) if v[3].y > 0.5 else Vector3.ZERO)

					# Triangle 1: 0, 1, 2
					st.set_color(col)
					st.set_normal(nrm)
					st.set_uv(Vector2(u0, v1))
					st.add_vertex(p0)

					st.set_color(col)
					st.set_normal(nrm)
					st.set_uv(Vector2(u1, v1))
					st.add_vertex(p1)

					st.set_color(col)
					st.set_normal(nrm)
					st.set_uv(Vector2(u1, v0))
					st.add_vertex(p2)

					# Triangle 2: 0, 2, 3
					st.set_color(col)
					st.set_normal(nrm)
					st.set_uv(Vector2(u0, v1))
					st.add_vertex(p0)

					st.set_color(col)
					st.set_normal(nrm)
					st.set_uv(Vector2(u1, v0))
					st.add_vertex(p2)

					st.set_color(col)
					st.set_normal(nrm)
					st.set_uv(Vector2(u0, v0))
					st.add_vertex(p3)

	if has_solid:
		var solid_mesh := st_solid.commit()
		solid_mesh_inst.mesh = solid_mesh
		col_shape.shape = solid_mesh.create_trimesh_shape()
	else:
		solid_mesh_inst.mesh = null
		col_shape.shape = null

	if has_trans:
		trans_mesh_inst.mesh = st_trans.commit()
	else:
		trans_mesh_inst.mesh = null
