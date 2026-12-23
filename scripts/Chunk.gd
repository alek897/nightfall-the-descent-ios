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

	var tun_a: FastNoiseLite = FastNoiseLite.new()
	tun_a.seed = seed_val + 733
	tun_a.frequency = 0.028
	var tun_b: FastNoiseLite = FastNoiseLite.new()
	tun_b.seed = seed_val + 977
	tun_b.frequency = 0.028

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
				# Залы и длинные тоннели; на суше тоннели выходят на поверхность
				var dry: bool = h > WATER_LEVEL + 2
				if ly >= 3 and ly <= h and (dry or ly < h - 4):
					var hall: bool = ly < h - 4 and noise_cave.get_noise_3d(wx, float(ly) * 1.3, wz) > 0.42
					var tunnel: bool = absf(tun_a.get_noise_3d(wx, float(ly) * 1.6, wz)) < 0.09 and absf(tun_b.get_noise_3d(wx, float(ly) * 1.6, wz)) < 0.09
					if hall or tunnel:
						b = BlockRegistry.AIR
				# Руда жилами: чем ценнее, тем глубже
				if b == BlockRegistry.STONE and ly > 0:
					var vein: int = (((base_wx + lx) >> 1) * 73856093 ^ (ly >> 1) * 19349663 ^ ((base_wz + lz) >> 1) * 83492791 ^ seed_val) & 0x7fffffff
					var roll: int = (vein ^ (vein >> 11)) % 1000
					if roll < 8 and ly < 10:
						b = BlockRegistry.GOLD_ORE
					elif roll >= 20 and roll < 45 and ly < 18:
						b = BlockRegistry.IRON_ORE
					elif roll >= 60 and roll < 105:
						b = BlockRegistry.COAL_ORE
				data[idx(lx, ly, lz)] = b

			# Редкие светящиеся кристаллы на поверхности холмов и в неглубоких низинах
			var cr_hash: int = ((base_wx + lx) * 73856093 ^ (base_wz + lz) * 19349663 ^ seed_val * 83492791) & 0x7fffffff
			if h > WATER_LEVEL + 2 and (cr_hash % 97) == 0 and h + 2 < SIZE_Y:
				data[idx(lx, h + 1, lz)] = BlockRegistry.CRYSTAL
				if (cr_hash % 3) == 0 and h + 2 < SIZE_Y:
					data[idx(lx, h + 2, lz)] = BlockRegistry.CRYSTAL

	# Генерация деревьев с закруглёнными стволами и пиксельно-круглой кроной
	for lz in range(2, SIZE_Z - 2):
		for lx in range(2, SIZE_X - 2):
			var h: int = heights[lz * SIZE_X + lx]
			if h <= WATER_LEVEL + 1 or h > SIZE_Y - 10 or data[idx(lx, h, lz)] != BlockRegistry.GRASS:
				continue
			var th: int = ((base_wx + lx) * 92821 ^ (base_wz + lz) * 68917 ^ seed_val * 15485863) & 0x7fffffff
			if (th % 53) == 0:
				var trunk_h: int = 4 + (th % 2)
				for ty in range(1, trunk_h + 1):
					data[idx(lx, h + ty, lz)] = BlockRegistry.WOOD
				var crown_y: int = h + trunk_h
				# Пиксельно-круглая сферическая крона
				var r_xz: float = 2.28
				for dy in range(-1, 4):
					for dz in range(-2, 3):
						for dx in range(-2, 3):
							var fy: float = (float(dy) - 0.8) * 1.12
							var dist2: float = float(dx * dx + dz * dz) + fy * fy
							var jitter: float = float(((th + dx * 17 + dz * 31 + dy * 13) & 7)) * 0.045
							if dist2 > r_xz * r_xz + jitter:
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

	# Камни на земле (квадратные блоки и маленькие квадратные камушки) и кустарники (палки)
	for lz in range(1, SIZE_Z - 1):
		for lx in range(1, SIZE_X - 1):
			var h: int = heights[lz * SIZE_X + lx]
			if h <= WATER_LEVEL or h >= SIZE_Y - 3:
				continue
			var ground_b: int = data[idx(lx, h, lz)]
			if ground_b != BlockRegistry.GRASS and ground_b != BlockRegistry.SAND:
				continue
			if data[idx(lx, h + 1, lz)] != BlockRegistry.AIR:
				continue
			var gh: int = ((base_wx + lx) * 19349663 ^ (base_wz + lz) * 83492791 ^ (seed_val + 313) * 73856093) & 0x7fffffff
			var roll: int = gh % 100
			if ground_b == BlockRegistry.GRASS:
				if roll < 2:
					# Квадратный каменный блок на земле (иногда рядом второй)
					data[idx(lx, h + 1, lz)] = BlockRegistry.STONE
					if (gh % 3) == 0 and lx + 1 < SIZE_X - 1:
						var h2: int = heights[lz * SIZE_X + (lx + 1)]
						if h2 == h and data[idx(lx + 1, h2 + 1, lz)] == BlockRegistry.AIR:
							data[idx(lx + 1, h2 + 1, lz)] = BlockRegistry.STONE
				elif roll < 10:
					# Маленькие квадратные камушки на земле
					data[idx(lx, h + 1, lz)] = BlockRegistry.PEBBLES
				elif roll < 16:
					# Кустарник из палок (даёт палки при добыче)
					data[idx(lx, h + 1, lz)] = BlockRegistry.BUSH
			elif ground_b == BlockRegistry.SAND:
				if roll < 6:
					data[idx(lx, h + 1, lz)] = BlockRegistry.PEBBLES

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

				if b == BlockRegistry.WOOD:
					var has_top_wood: bool = _sample_neighbor(lx, ly + 1, lz, self_voxels, nx_pos, nx_neg, nz_pos, nz_neg) == BlockRegistry.WOOD
					var has_bot_wood: bool = _sample_neighbor(lx, ly - 1, lz, self_voxels, nx_pos, nx_neg, nz_pos, nz_neg) == BlockRegistry.WOOD
					_emit_rounded_trunk(solid, col_faces, Vector3(float(lx), float(ly), float(lz)), not has_top_wood, not has_bot_wood)
					continue

				if b == BlockRegistry.PEBBLES:
					var ph: int = ((chunk_coord.x * SIZE_X + lx) * 73856093 ^ (chunk_coord.y * SIZE_Z + lz) * 19349663 ^ ly * 83492791) & 0x7fffffff
					_emit_pebbles(solid, Vector3(float(lx), float(ly), float(lz)), ph)
					continue

				if b == BlockRegistry.BUSH:
					var bh: int = ((chunk_coord.x * SIZE_X + lx) * 92821 ^ (chunk_coord.y * SIZE_Z + lz) * 68917 ^ ly * 15485863) & 0x7fffffff
					_emit_bush(solid, foliage, Vector3(float(lx), float(ly), float(lz)), bh)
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



## Закруглённый (8-гранный кубически-круглый) ствол дерева со сглаженными нормалями.
static func _emit_rounded_trunk(
	buf: Dictionary,
	col_faces: PackedVector3Array,
	base_pos: Vector3,
	draw_top: bool,
	draw_bot: bool
) -> void:
	const SIDES: int = 8
	const RADIUS: float = 0.49
	var cx: float = base_pos.x + 0.5
	var cz: float = base_pos.z + 0.5
	var y0: float = base_pos.y
	var y1: float = base_pos.y + 1.0
	var side_uv: Rect2 = BlockRegistry.get_tile_uv_rect(BlockRegistry.TILE_WOOD_SIDE)
	var top_uv: Rect2 = BlockRegistry.get_tile_uv_rect(BlockRegistry.TILE_WOOD_TOP)

	var verts: PackedVector3Array = buf["verts"]
	var norms: PackedVector3Array = buf["norms"]
	var uvs: PackedVector2Array = buf["uvs"]
	var cols: PackedColorArray = buf["cols"]
	var inds: PackedInt32Array = buf["inds"]

	# Лёгкий поворот на 22.5°, чтобы 4 стороны ствола совпадали со сторонами куба
	var phase: float = PI / float(SIDES)
	for i in range(SIDES):
		var a0: float = phase + float(i) * (TAU / float(SIDES))
		var a1: float = phase + float(i + 1) * (TAU / float(SIDES))
		var n0: Vector3 = Vector3(cos(a0), 0.0, sin(a0))
		var n1: Vector3 = Vector3(cos(a1), 0.0, sin(a1))
		var p0: Vector3 = Vector3(cx + n1.x * RADIUS, y0, cz + n1.z * RADIUS)
		var p1: Vector3 = Vector3(cx + n0.x * RADIUS, y0, cz + n0.z * RADIUS)
		var p2: Vector3 = Vector3(cx + n0.x * RADIUS, y1, cz + n0.z * RADIUS)
		var p3: Vector3 = Vector3(cx + n1.x * RADIUS, y1, cz + n1.z * RADIUS)

		var u_start: float = side_uv.position.x + side_uv.size.x * (float(i) / float(SIDES))
		var u_end: float = side_uv.position.x + side_uv.size.x * (float(i + 1) / float(SIDES))
		var v_bot: float = side_uv.position.y + side_uv.size.y
		var v_top: float = side_uv.position.y

		var mid_a: float = (a0 + a1) * 0.5
		var shade: float = 0.80 + 0.16 * maxf(0.0, cos(mid_a - 0.8))

		var base_i: int = verts.size()
		verts.append(p0); verts.append(p1); verts.append(p2); verts.append(p3)
		norms.append(n1); norms.append(n0); norms.append(n0); norms.append(n1)
		uvs.append(Vector2(u_end, v_bot))
		uvs.append(Vector2(u_start, v_bot))
		uvs.append(Vector2(u_start, v_top))
		uvs.append(Vector2(u_end, v_top))
		var c_side: Color = Color(shade, shade, shade, 1.0)
		cols.append(c_side); cols.append(c_side); cols.append(c_side); cols.append(c_side)
		# CW front-facing winding in Godot 4.3
		inds.append(base_i + 0); inds.append(base_i + 2); inds.append(base_i + 1)
		inds.append(base_i + 0); inds.append(base_i + 3); inds.append(base_i + 2)

		col_faces.append(p0); col_faces.append(p2); col_faces.append(p1)
		col_faces.append(p0); col_faces.append(p3); col_faces.append(p2)

		if draw_top:
			var tc: Vector3 = Vector3(cx, y1, cz)
			var tp0: Vector3 = Vector3(cx + n0.x * RADIUS, y1, cz + n0.z * RADIUS)
			var tp1: Vector3 = Vector3(cx + n1.x * RADIUS, y1, cz + n1.z * RADIUS)
			var uv_c: Vector2 = top_uv.position + top_uv.size * 0.5
			var uv_0: Vector2 = uv_c + Vector2(n0.x, n0.z) * (top_uv.size.x * 0.48)
			var uv_1: Vector2 = uv_c + Vector2(n1.x, n1.z) * (top_uv.size.x * 0.48)
			var bi_t: int = verts.size()
			verts.append(tc); verts.append(tp0); verts.append(tp1)
			norms.append(Vector3.UP); norms.append(Vector3.UP); norms.append(Vector3.UP)
			uvs.append(uv_c); uvs.append(uv_0); uvs.append(uv_1)
			var ct: Color = Color(1.0, 1.0, 1.0, 1.0)
			cols.append(ct); cols.append(ct); cols.append(ct)
			inds.append(bi_t + 0); inds.append(bi_t + 1); inds.append(bi_t + 2)
			col_faces.append(tc); col_faces.append(tp0); col_faces.append(tp1)

		if draw_bot:
			var bc: Vector3 = Vector3(cx, y0, cz)
			var bp0: Vector3 = Vector3(cx + n1.x * RADIUS, y0, cz + n1.z * RADIUS)
			var bp1: Vector3 = Vector3(cx + n0.x * RADIUS, y0, cz + n0.z * RADIUS)
			var uv_c2: Vector2 = top_uv.position + top_uv.size * 0.5
			var uv_b0: Vector2 = uv_c2 + Vector2(n1.x, n1.z) * (top_uv.size.x * 0.48)
			var uv_b1: Vector2 = uv_c2 + Vector2(n0.x, n0.z) * (top_uv.size.x * 0.48)
			var bi_b: int = verts.size()
			verts.append(bc); verts.append(bp0); verts.append(bp1)
			norms.append(Vector3.DOWN); norms.append(Vector3.DOWN); norms.append(Vector3.DOWN)
			uvs.append(uv_c2); uvs.append(uv_b0); uvs.append(uv_b1)
			var cb: Color = Color(0.62, 0.62, 0.62, 1.0)
			cols.append(cb); cols.append(cb); cols.append(cb)
			inds.append(bi_b + 0); inds.append(bi_b + 1); inds.append(bi_b + 2)
			col_faces.append(bc); col_faces.append(bp0); col_faces.append(bp1)


## Маленькие квадратные камушки, лежащие на земле.
static func _emit_pebbles(buf: Dictionary, base_pos: Vector3, hash_val: int) -> void:
	var uv_rect: Rect2 = BlockRegistry.get_tile_uv_rect(BlockRegistry.TILE_PEBBLES)
	var count: int = 3 + (hash_val % 3)
	for i in range(count):
		var sh: int = ((hash_val >> (i * 3)) ^ (i * 92821 + 17)) & 0x7fffffff
		var w: float = 0.14 + float(sh % 13) * 0.011
		var d: float = 0.14 + float((sh >> 4) % 13) * 0.011
		var h: float = 0.07 + float((sh >> 8) % 9) * 0.011
		var ox: float = 0.16 + float((sh >> 2) % 68) * 0.01
		var oz: float = 0.16 + float((sh >> 6) % 68) * 0.01
		var tone: float = 0.84 + float(sh % 22) * 0.01
		var yaw: float = float((sh >> 5) % 6) * 0.52
		var b: Basis = Basis(Vector3.UP, yaw)
		_emit_box_transformed(buf, base_pos + Vector3(ox, h * 0.5, oz), Vector3(w, h, d), b, uv_rect, Color(tone, tone, tone))


## Кустарник из палок (веточек) с небольшими пучками пиксельно-круглой листвы.
static func _emit_bush(solid_buf: Dictionary, foliage_buf: Dictionary, base_pos: Vector3, hash_val: int) -> void:
	var bark_uv: Rect2 = BlockRegistry.get_tile_uv_rect(BlockRegistry.TILE_WOOD_SIDE)
	var leaf_uv: Rect2 = BlockRegistry.get_tile_uv_rect(BlockRegistry.TILE_LEAVES)
	var twig_count: int = 6 + (hash_val % 2)
	for i in range(twig_count):
		var sh: int = ((hash_val >> (i * 2)) ^ (i * 68917 + 41)) & 0x7fffffff
		var yaw: float = float(i) * (TAU / float(twig_count)) + float(sh % 10) * 0.05
		var tilt: float = 0.34 + float((sh >> 3) % 12) * 0.032
		var len_t: float = 0.52 + float((sh >> 5) % 10) * 0.028
		var thick: float = 0.055 + float((sh >> 7) % 3) * 0.008
		var rot: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt)
		var root_off: Vector3 = Vector3(cos(yaw) * 0.05, 0.0, sin(yaw) * 0.05)
		var center: Vector3 = base_pos + Vector3(0.5, 0.0, 0.5) + root_off + rot * Vector3(0.0, len_t * 0.48, 0.0)
		var tint_w: float = 0.86 + float(sh % 20) * 0.01
		_emit_box_transformed(solid_buf, center, Vector3(thick, len_t, thick), rot, bark_uv, Color(tint_w, tint_w * 0.94, tint_w * 0.86))

		# Небольшие пучки пиксельно-круглой листвы на концах палок
		if i % 2 == 0 or (sh % 3) == 0:
			var tip: Vector3 = base_pos + Vector3(0.5, 0.0, 0.5) + root_off + rot * Vector3(0.0, len_t * 0.88, 0.0)
			var ls: float = 0.24 + float((sh >> 4) % 4) * 0.035
			_emit_box_transformed(foliage_buf, tip, Vector3(ls, ls * 0.88, ls), Basis(Vector3.UP, yaw * 0.5), leaf_uv, Color(0.95, 1.0, 0.92))


## Вспомогательный повернутый куб с правильной CW-обводкой граней для Godot 4.3.
static func _emit_box_transformed(
	buf: Dictionary,
	center: Vector3,
	size: Vector3,
	basis: Basis,
	uv_rect: Rect2,
	tint: Color = Color(1.0, 1.0, 1.0)
) -> void:
	for f_idx in range(6):
		var d: Vector3i = FACE_DIRS[f_idx]
		var fv: Array = FACE_VERTS[f_idx]
		var p0: Vector3 = center + basis * ((fv[0] - Vector3(0.5, 0.5, 0.5)) * size)
		var p1: Vector3 = center + basis * ((fv[1] - Vector3(0.5, 0.5, 0.5)) * size)
		var p2: Vector3 = center + basis * ((fv[2] - Vector3(0.5, 0.5, 0.5)) * size)
		var p3: Vector3 = center + basis * ((fv[3] - Vector3(0.5, 0.5, 0.5)) * size)
		var n: Vector3 = (basis * Vector3(float(d.x), float(d.y), float(d.z))).normalized()
		_push_quad(buf, p0, p1, p2, p3, n, uv_rect, [1.0, 1.0, 1.0, 1.0], FACE_SHADE[f_idx], false, tint)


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
