extends Node
class_name MapTerrainEditor

## Editable ArrayMesh heightmap terrain with StaticBody3D ConcavePolygonShape3D collision
## and material presets: grass, sand, dirt, stone.

const GRID_N := 24
const CELL_SIZE := 4.0

var terrain_node: MeshInstance3D = null
var terrain_body: StaticBody3D = null
var terrain_col: CollisionShape3D = null
var heights: PackedFloat32Array = PackedFloat32Array()
var material_kind: String = "grass"

const MAT_COLORS := {
	"grass": Color(0.18, 0.38, 0.16),
	"sand": Color(0.76, 0.66, 0.44),
	"dirt": Color(0.36, 0.25, 0.16),
	"stone": Color(0.42, 0.42, 0.46),
}

func setup(world_root: Node3D) -> void:
	heights.resize((GRID_N + 1) * (GRID_N + 1))
	for i in range(heights.size()):
		heights[i] = 0.0

	terrain_node = MeshInstance3D.new()
	terrain_node.name = "EditorTerrain"
	world_root.add_child(terrain_node)

	terrain_body = StaticBody3D.new()
	terrain_body.name = "TerrainCollider"
	terrain_node.add_child(terrain_body)

	terrain_col = CollisionShape3D.new()
	terrain_body.add_child(terrain_col)
	rebuild_mesh()

func set_material_kind(kind: String) -> void:
	if kind in MAT_COLORS.keys():
		material_kind = kind
		rebuild_mesh()

func sculpt_at(world_pos: Vector3, radius: float = 10.0, delta_h: float = 0.8) -> void:
	var half := float(GRID_N) * CELL_SIZE * 0.5
	for gz in range(GRID_N + 1):
		for gx in range(GRID_N + 1):
			var wx := float(gx) * CELL_SIZE - half
			var wz := float(gz) * CELL_SIZE - half
			var d := Vector2(wx - world_pos.x, wz - world_pos.z).length()
			if d < radius:
				var falloff := 1.0 - (d / radius)
				var idx := gz * (GRID_N + 1) + gx
				heights[idx] = clampf(heights[idx] + delta_h * falloff * falloff, -4.0, 12.0)
	rebuild_mesh()

func flatten_all() -> void:
	for i in range(heights.size()):
		heights[i] = 0.0
	rebuild_mesh()

func rebuild_mesh() -> void:
	if terrain_node == null:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := float(GRID_N) * CELL_SIZE * 0.5

	for gz in range(GRID_N):
		for gx in range(GRID_N):
			var h00 := heights[gz * (GRID_N + 1) + gx]
			var h10 := heights[gz * (GRID_N + 1) + gx + 1]
			var h01 := heights[(gz + 1) * (GRID_N + 1) + gx]
			var h11 := heights[(gz + 1) * (GRID_N + 1) + gx + 1]
			var x0 := float(gx) * CELL_SIZE - half
			var x1 := x0 + CELL_SIZE
			var z0 := float(gz) * CELL_SIZE - half
			var z1 := z0 + CELL_SIZE

			var p00 := Vector3(x0, h00, z0)
			var p10 := Vector3(x1, h10, z0)
			var p01 := Vector3(x0, h01, z1)
			var p11 := Vector3(x1, h11, z1)

			st.add_vertex(p00)
			st.add_vertex(p10)
			st.add_vertex(p11)

			st.add_vertex(p00)
			st.add_vertex(p11)
			st.add_vertex(p01)

	st.generate_normals()
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = MAT_COLORS.get(material_kind, Color(0.18, 0.38, 0.16))
	mat.roughness = 0.88 if material_kind != "stone" else 0.72
	mesh.surface_set_material(0, mat)
	terrain_node.mesh = mesh

	if terrain_col != null:
		terrain_col.shape = mesh.create_trimesh_shape()

func serialize() -> Dictionary:
	var h_arr: Array = []
	for h in heights:
		h_arr.append(snapped(h, 0.01))
	return {"material": material_kind, "heights": h_arr}

func deserialize(d: Dictionary) -> void:
	if d.is_empty():
		return
	material_kind = String(d.get("material", "grass"))
	var h_arr: Array = d.get("heights", [])
	if h_arr.size() == heights.size():
		for i in range(heights.size()):
			heights[i] = float(h_arr[i])
	rebuild_mesh()
