class_name Chunk
extends Node3D

## Воксельный чанк 16×64×16 с генерацией и сборкой ArrayMesh вне главного потока.

const SIZE_X: int = 16
const SIZE_Y: int = 64
const SIZE_Z: int = 16
const WATER_LEVEL: int = 18

const FACE_DIRS: Array[Vector3i] = [
	Vector3i(1, 0, 0),
	Vector3i(-1, 0, 0),
	Vector3i(0, 1, 0),
	Vector3i(0, -1, 0),
	Vector3i(0, 0, 1),
	Vector3i(0, 0, -1),
]

## Вершины каждой грани (CCW снаружи в координатах Godot).
const FACE_VERTS: Array = [
	[Vector3(1, 0, 1), Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(1, 1, 1)], # +X
	[Vector3(0, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 1), Vector3(0, 1, 0)], # -X
	[Vector3(0, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, 0), Vector3(0, 1, 0)], # +Y
	[Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 1), Vector3(0, 0, 1)], # -Y
	[Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(1, 1, 1), Vector3(0, 1, 1)], # +Z
	[Vector3(1, 0, 0), Vector3(0, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0)], # -Z
]

const FACE_SHADE: Array[float] = [0.86, 0.78, 1.0, 0.62, 0.92, 0.76]

var coord: Vector2i = Vector2i.ZERO
var voxels: PackedByteArray = PackedByteArray()
var is_dirty: bool = false
var has_collision: bool = false

var _solid_mesh: MeshInstance3D
var _foliage_mesh: MeshInstance3D
var _crystal_mesh: MeshInstance3D
var _lantern_mesh: MeshInstance3D
var _water_mesh: MeshInstance3D
var _static_body: StaticBody3D
var _collision_shape: CollisionShape3D


func setup(chunk_coord: Vector2i) -> void:
	coord = chunk_coord
	position = Vector3(float(coord.x * SIZE_X), 0.0, float(coord.y * SIZE_Z))
	name = "Chunk_%d_%d" % [coord.x, coord.y]

	_solid_mesh = MeshInstance3D.new()
	_solid_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_solid_mesh)

	_foliage_mesh = MeshInstance3D.new()
	_foliage_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_foliage_mesh)

	_crystal_mesh = MeshInstance3D.new()
	_crystal_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_crystal_mesh)

	_lantern_mesh = MeshInstance3D.new()
	_lantern_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_lantern_mesh)

	_water_mesh = MeshInstance3D.new()
	_water_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_water_mesh)

	_static_body = StaticBody3D.new()
	_collision_shape = CollisionShape3D.new()
	_static_body.add_child(_collision_shape)
	add_child(_static_body)


static func idx(x: int, y: int, z: int) -> int:
	return (y * SIZE_Z + z) * SIZE_X + x


func get_voxel(x: int, y: int, z: int) -> int:
	if x < 0 or x >= SIZE_X or y < 0 or y >= SIZE_Y or z < 0 or z >= SIZE_Z:
		return BlockRegistry.AIR
	if voxels.size() != SIZE_X * SIZE_Y * SIZE_Z:
		return BlockRegistry.AIR
	return voxels[idx(x, y, z)]


func set_voxel(x: int, y: int, z: int, block_id: int) -> void:
	if x < 0 or x >= SIZE_X or y < 0 or y >= SIZE_Y or z < 0 or z >= SIZE_Z:
		return
	voxels[idx(x, y, z)] = block_id
	is_dirty = true


## Чистая потокобезопасная генерация вокселей (вызывается в WorkerThreadPool).
static func generate_data_pure(chunk_coord: Vector2i, seed_val: int) -> PackedByteArray:
	var data: PackedByteArray = PackedByteArray()
	data.resize(SIZE_X * SIZE_Y * SIZE_Z)

	var noise_hills: FastNoiseLite = FastNoiseLite.new()
	noise_hills.seed = seed_val
	noise_hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise_hills.frequency = 0.016
	noise_hills.fractal_octaves = 3

	var noise_detail: FastNoiseLite = FastNoiseLite.new()
	noise_detail.seed = seed_val + 97
	noise_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise_detail.frequency = 0.045
	noise_detail.fractal_octaves = 2

	var noise_cave: FastNoiseLite = FastNoiseLite.new()
	noise_cave.seed = seed_val + 401
	noise_cave.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise_cave.frequency = 0.065
	noise_cave.fractal_octaves = 2

	var heights: PackedInt32Array = PackedInt32Array()
	heights.resize(SIZE_X * SIZE_Z)

	var base_wx: int = chunk_coord.x * SIZE_X
	var base_wz: int = chunk_coord.y * SIZE_Z

	for lz in range(SIZE_Z):
		for lx in range(SIZE_X):
			var wx: float = float(base_wx + lx)
			var wz: float = float(base_wz + lz)
			var h_f: float = 20.0 + noise_hills.get_noise_2d(wx, wz) * 10.5 + noise_detail.get_noise_2d(wx, wz) * 3.0
			var h: int = clampi(int(round(h_f)), 8, 42)
			heights[lz * SIZE_X + lx] = h

			for ly in range(SIZE_Y):
				var b: int = BlockRegistry.AIR
				if ly == 0:
					b = BlockRegistry.STONE
				elif ly < h - 3:
					b = BlockRegistry.STONE
				elif ly < h:
					if h <= WATER_LEVEL + 1 and ly >= h - 2:
						b = BlockRegistry.SAND
					else:
						b = BlockRegistry.DIRT
				elif ly == h:
					# Золотистые пляжи у воды, выше — зелёная трава
					if h <= WATER_LEVEL + 1:
						b = BlockRegistry.SAND
					else:
						b = BlockRegistry.GRASS
				elif ly <= WATER_LEVEL:
					b = BlockRegistry.WATER
				# Небольшие пещеры под землёй (не задевая дно и воду)
				if ly >= 3 and ly < h - 4 and ly < WATER_LEVEL - 2 and b == BlockRegistry.STONE:
					var cv: float = noise_cave.get_noise_3d(wx, float(ly) * 1.3, wz)
					if cv > 0.56:
						b = BlockRegistry.AIR
				data[idx(lx, ly, lz)] = b

			# Редкие светящиеся кристаллы на поверхности холмов и в неглубоких низинах
			var cr_hash: int = ((base_wx + lx) * 73856093 ^ (base_wz + lz) * 19349663 ^ seed_val * 83492791) & 0x7fffffff
			if h > WATER_LEVEL + 2 and (cr_hash % 97) == 0 and h + 2 < SIZE_Y:
				data[idx(lx, h + 1, lz)] = BlockRegistry.CRYSTAL
				if (cr_hash % 3) == 0 and h + 2 < SIZE_Y:
					data[idx(lx, h + 2, lz)] = BlockRegistry.CRYSTAL

	# Генерация стилизованных деревьев (строго внутри чанка, чтобы не рвать границы)
	for lz in range(2, SIZE_Z - 2):
		for lx in range(2, SIZE_X - 2):
			var h: int = heights[lz * SIZE_X + lx]
			if h <= WATER_LEVEL + 1 or h > SIZE_Y - 10:
				continue
			var th: int = ((base_wx + lx) * 92821 ^ (base_wz + lz) * 68917 ^ seed_val * 15485863) & 0x7fffffff
			if (th % 53) == 0:
				var trunk_h: int = 4 + (th % 2)
				for ty in range(1, trunk_h + 1):
					data[idx(lx, h + ty, lz)] = BlockRegistry.WOOD
				var crown_y: int = h + trunk_h
				for dy in range(-1, 3):
					var rad: int = 2 if dy <= 0 else 1
					for dz in range(-rad, rad + 1):
						for dx in range(-rad, rad + 1):
							if abs(dx) == rad and abs(dz) == rad and dy >= 1:
								continue
							var tx: int = lx + dx
							var ty2: int = crown_y + dy
							var tz: int = lz + dz
							if tx >= 0 and tx < SIZE_X and ty2 >= 0 and ty2 < SIZE_Y and tz >= 0 and tz < SIZE_Z:
								if data[idx(tx, ty2, tz)] == BlockRegistry.AIR:
									data[idx(tx, ty2, tz)] = BlockRegistry.LEAVES
				# Редкий светящийся кристалл под кроной
				if (th % 4) == 0 and data[idx(lx + 1, h + 1, lz)] == BlockRegistry.AIR:
					data[idx(lx + 1, h + 1, lz)] = BlockRegistry.CRYSTAL

	return data


## Чистая потокобезопасная сборка геометрии ArrayMesh с AO по вершинам.
static func build_mesh_data_pure(
	chunk_coord: Vector2i,
	self_voxels: PackedByteArray,
	nx_pos: PackedByteArray,
	nx_neg: PackedByteArray,
	nz_pos: PackedByteArray,
	nz_neg: PackedByteArray
) -> Dictionary:
	var solid := _new_buf()
	var foliage := _new_buf()
	var crystal := _new_buf()
	var lantern := _new_buf()
	var water := _new_buf()
	var col_faces: PackedVector3Array = PackedVector3Array()

	for ly in range(SIZE_Y):
		for lz in range(SIZE_Z):
			for lx in range(SIZE_X):
				var b: int = self_voxels[idx(lx, ly, lz)]
				if b == BlockRegistry.AIR:
					continue

				for f_idx in range(6):
					var d: Vector3i = FACE_DIRS[f_idx]
					var nb: int = _sample_neighbor(lx + d.x, ly + d.y, lz + d.z, self_voxels, nx_pos, nx_neg, nz_pos, nz_neg)
					if BlockRegistry.is_occluding_face(b, nb):
						continue

					var fv: Array = FACE_VERTS[f_idx]
					var base_pos: Vector3 = Vector3(float(lx), float(ly), float(lz))
					var normal: Vector3 = Vector3(float(d.x), float(d.y), float(d.z))

					if b == BlockRegistry.WATER:
						if f_idx != 2:
							continue # Поверхность воды рисуем только сверху для чистоты и 60 FPS
						var v0: Vector3 = base_pos + fv[0] + Vector3(0, -0.14, 0)
						var v1: Vector3 = base_pos + fv[1] + Vector3(0, -0.14, 0)
						var v2: Vector3 = base_pos + fv[2] + Vector3(0, -0.14, 0)
						var v3: Vector3 = base_pos + fv[3] + Vector3(0, -0.14, 0)
						_push_quad(water, v0, v1, v2, v3, normal, Rect2(0, 0, 1, 1), [1.0, 1.0, 1.0, 1.0], 1.0, false)
						continue

					var tile_idx: int = BlockRegistry.get_tile_index(b, d)
					var uv_rect: Rect2 = BlockRegistry.get_tile_uv_rect(tile_idx)
					var shade: float = FACE_SHADE[f_idx]

					var ao_vals: Array = [1.0, 1.0, 1.0, 1.0]
					if b != BlockRegistry.CRYSTAL and b != BlockRegistry.LANTERN:
						for vi in range(4):
							ao_vals[vi] = _vertex_ao(lx, ly, lz, d, fv[vi], self_voxels, nx_pos, nx_neg, nz_pos, nz_neg)

					var flip_diag: bool = (ao_vals[0] + ao_vals[2]) < (ao_vals[1] + ao_vals[3])

					var p0: Vector3 = base_pos + fv[0]
					var p1: Vector3 = base_pos + fv[1]
					var p2: Vector3 = base_pos + fv[2]
					var p3: Vector3 = base_pos + fv[3]

					# Лёгкая тёплая песчаная тонировка у береговой линии
					var tint: Color = Color(1.0, 1.0, 1.0)
					if b == BlockRegistry.DIRT and ly <= WATER_LEVEL + 1 and d.y == 1:
						tint = Color(1.18, 1.12, 0.86)

					var target: Dictionary = solid
					if b == BlockRegistry.LEAVES:
						target = foliage
					elif b == BlockRegistry.CRYSTAL:
						target = crystal
						shade = 1.0
					elif b == BlockRegistry.LANTERN:
						target = lantern
						shade = 1.0

					_push_quad(target, p0, p1, p2, p3, normal, uv_rect, ao_vals, shade, flip_diag, tint)

					if BlockRegistry.is_solid(b):
						# CW winding for Godot 4.3 front-facing normals & collision
						if flip_diag:
							col_faces.append(p1); col_faces.append(p3); col_faces.append(p2)
							col_faces.append(p1); col_faces.append(p0); col_faces.append(p3)
						else:
							col_faces.append(p0); col_faces.append(p2); col_faces.append(p1)
							col_faces.append(p0); col_faces.append(p3); col_faces.append(p2)

	return {
		"coord": chunk_coord,
		"solid": solid,
		"foliage": foliage,
		"crystal": crystal,
		"lantern": lantern,
		"water": water,
		"col_faces": col_faces,
	}


static func _new_buf() -> Dictionary:
	return {
		"verts": PackedVector3Array(),
		"norms": PackedVector3Array(),
		"uvs": PackedVector2Array(),
		"cols": PackedColorArray(),
		"inds": PackedInt32Array(),
	}


static func _push_quad(
	buf: Dictionary,
	p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3,
	normal: Vector3,
	uv_rect: Rect2,
	ao_vals: Array,
	shade: float,
	flip_diag: bool,
	tint: Color = Color(1.0, 1.0, 1.0)
) -> void:
	var verts: PackedVector3Array = buf["verts"]
	var norms: PackedVector3Array = buf["norms"]
	var uvs: PackedVector2Array = buf["uvs"]
	var cols: PackedColorArray = buf["cols"]
	var inds: PackedInt32Array = buf["inds"]

	var base_i: int = verts.size()
	verts.append(p0); verts.append(p1); verts.append(p2); verts.append(p3)
	norms.append(normal); norms.append(normal); norms.append(normal); norms.append(normal)

	var u0: Vector2 = uv_rect.position + Vector2(0, uv_rect.size.y)
	var u1: Vector2 = uv_rect.position + uv_rect.size
	var u2: Vector2 = uv_rect.position + Vector2(uv_rect.size.x, 0)
	var u3: Vector2 = uv_rect.position
	uvs.append(u0); uvs.append(u1); uvs.append(u2); uvs.append(u3)

	for i in range(4):
		var a: float = float(ao_vals[i]) * shade
		cols.append(Color(tint.r * a, tint.g * a, tint.b * a, 1.0))

	# CW winding for Godot 4.3 front-facing meshes (fixes inside-out/see-through blocks!)
	if flip_diag:
		inds.append(base_i + 1); inds.append(base_i + 3); inds.append(base_i + 2)
		inds.append(base_i + 1); inds.append(base_i + 0); inds.append(base_i + 3)
	else:
		inds.append(base_i + 0); inds.append(base_i + 2); inds.append(base_i + 1)
		inds.append(base_i + 0); inds.append(base_i + 3); inds.append(base_i + 2)


static func _sample_neighbor(
	x: int, y: int, z: int,
	self_v: PackedByteArray,
	nx_pos: PackedByteArray,
	nx_neg: PackedByteArray,
	nz_pos: PackedByteArray,
	nz_neg: PackedByteArray
) -> int:
	if y < 0 or y >= SIZE_Y:
		return BlockRegistry.AIR
	if x >= SIZE_X:
		return nx_pos[idx(x - SIZE_X, y, z)] if nx_pos.size() > 0 else BlockRegistry.AIR
	if x < 0:
		return nx_neg[idx(x + SIZE_X, y, z)] if nx_neg.size() > 0 else BlockRegistry.AIR
	if z >= SIZE_Z:
		return nz_pos[idx(x, y, z - SIZE_Z)] if nz_pos.size() > 0 else BlockRegistry.AIR
	if z < 0:
		return nz_neg[idx(x, y, z + SIZE_Z)] if nz_neg.size() > 0 else BlockRegistry.AIR
	return self_v[idx(x, y, z)]


static func _vertex_ao(
	lx: int, ly: int, lz: int,
	d: Vector3i,
	corner: Vector3,
	self_v: PackedByteArray,
	nx_pos: PackedByteArray,
	nx_neg: PackedByteArray,
	nz_pos: PackedByteArray,
	nz_neg: PackedByteArray
) -> float:
	var sx: int = 1 if corner.x > 0.5 else -1
	var sy: int = 1 if corner.y > 0.5 else -1
	var sz: int = 1 if corner.z > 0.5 else -1

	var side1: bool = false
	var side2: bool = false
	var corner_occ: bool = false

	if d.x != 0:
		side1 = BlockRegistry.is_opaque_for_ao(_sample_neighbor(lx + d.x, ly + sy, lz, self_v, nx_pos, nx_neg, nz_pos, nz_neg))
		side2 = BlockRegistry.is_opaque_for_ao(_sample_neighbor(lx + d.x, ly, lz + sz, self_v, nx_pos, nx_neg, nz_pos, nz_neg))
		corner_occ = BlockRegistry.is_opaque_for_ao(_sample_neighbor(lx + d.x, ly + sy, lz + sz, self_v, nx_pos, nx_neg, nz_pos, nz_neg))
	elif d.y != 0:
		side1 = BlockRegistry.is_opaque_for_ao(_sample_neighbor(lx + sx, ly + d.y, lz, self_v, nx_pos, nx_neg, nz_pos, nz_neg))
		side2 = BlockRegistry.is_opaque_for_ao(_sample_neighbor(lx, ly + d.y, lz + sz, self_v, nx_pos, nx_neg, nz_pos, nz_neg))
		corner_occ = BlockRegistry.is_opaque_for_ao(_sample_neighbor(lx + sx, ly + d.y, lz + sz, self_v, nx_pos, nx_neg, nz_pos, nz_neg))
	else:
		side1 = BlockRegistry.is_opaque_for_ao(_sample_neighbor(lx + sx, ly, lz + d.z, self_v, nx_pos, nx_neg, nz_pos, nz_neg))
		side2 = BlockRegistry.is_opaque_for_ao(_sample_neighbor(lx, ly + sy, lz + d.z, self_v, nx_pos, nx_neg, nz_pos, nz_neg))
		corner_occ = BlockRegistry.is_opaque_for_ao(_sample_neighbor(lx + sx, ly + sy, lz + d.z, self_v, nx_pos, nx_neg, nz_pos, nz_neg))

	var occ: int = 0
	if side1 and side2:
		occ = 3
	else:
		occ = int(side1) + int(side2) + int(corner_occ)

	match occ:
		3: return 0.58
		2: return 0.72
		1: return 0.86
		_: return 1.0


## Применение собранных данных на главном потоке.
func apply_mesh_data(data: Dictionary, reg: BlockRegistry, enable_collision: bool) -> void:
	_solid_mesh.mesh = _build_array_mesh(data["solid"], reg.solid_material)
	_foliage_mesh.mesh = _build_array_mesh(data["foliage"], reg.foliage_material)
	_crystal_mesh.mesh = _build_array_mesh(data["crystal"], reg.crystal_material)
	_lantern_mesh.mesh = _build_array_mesh(data["lantern"], reg.lantern_material)
	_water_mesh.mesh = _build_array_mesh(data["water"], reg.water_material)

	has_collision = enable_collision
	var faces: PackedVector3Array = data["col_faces"]
	if enable_collision and faces.size() >= 3:
		var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		_collision_shape.shape = shape
		_collision_shape.disabled = false
	else:
		_collision_shape.shape = null
		_collision_shape.disabled = true
	is_dirty = false


func set_collision_enabled(enabled: bool, faces_override: PackedVector3Array = PackedVector3Array()) -> void:
	has_collision = enabled
	if not enabled:
		_collision_shape.disabled = true
		return
	if faces_override.size() >= 3:
		var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
		shape.set_faces(faces_override)
		_collision_shape.shape = shape
	_collision_shape.disabled = (_collision_shape.shape == null)


static func _build_array_mesh(buf: Dictionary, mat: Material) -> ArrayMesh:
	var verts: PackedVector3Array = buf["verts"]
	if verts.size() == 0:
		return null
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = buf["norms"]
	arr[Mesh.ARRAY_TEX_UV] = buf["uvs"]
	arr[Mesh.ARRAY_COLOR] = buf["cols"]
	arr[Mesh.ARRAY_INDEX] = buf["inds"]
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, mat)
	return mesh
