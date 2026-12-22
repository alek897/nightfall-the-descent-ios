class_name VoxelWorld
extends Node3D

const WATER_LEVEL := 24
const SAVE_PATH := "user://world_save.json"

@export var render_distance := 3
@export var world_seed := 2026

var noise_height := FastNoiseLite.new()
var noise_detail := FastNoiseLite.new()
var noise_biome := FastNoiseLite.new()
var noise_cave := FastNoiseLite.new()

var chunks: Dictionary = {} # Vector2i -> VoxelChunk
var modified_blocks: Dictionary = {} # "x,y,z" -> int

var mat_solid: StandardMaterial3D
var mat_trans: StandardMaterial3D

var last_player_chunk := Vector2i(99999, 99999)
var chunk_queue: Array[Vector2i] = []

func _ready() -> void:
	_setup_noises()
	_setup_materials()
	load_world()

func _setup_noises() -> void:
	noise_height.seed = world_seed
	noise_height.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise_height.frequency = 0.012
	noise_height.fractal_octaves = 4

	noise_detail.seed = world_seed + 17
	noise_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise_detail.frequency = 0.045

	noise_biome.seed = world_seed + 91
	noise_biome.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise_biome.frequency = 0.006

	noise_cave.seed = world_seed + 131
	noise_cave.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise_cave.frequency = 0.055

func _setup_materials() -> void:
	var atlas_tex: Texture2D = load("res://assets/textures/blocks.png")

	mat_solid = StandardMaterial3D.new()
	mat_solid.albedo_texture = atlas_tex
	mat_solid.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat_solid.vertex_color_use_as_albedo = true
	mat_solid.roughness = 0.92
	mat_solid.metallic = 0.0

	mat_trans = StandardMaterial3D.new()
	mat_trans.albedo_texture = atlas_tex
	mat_trans.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat_trans.vertex_color_use_as_albedo = true
	mat_trans.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_trans.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat_trans.roughness = 0.25

func world_to_chunk(wx: int, wz: int) -> Vector2i:
	return Vector2i(floori(float(wx) / 16.0), floori(float(wz) / 16.0))

func get_surface_height(wx: int, wz: int) -> int:
	var n := noise_height.get_noise_2d(wx, wz)
	var d := noise_detail.get_noise_2d(wx, wz)
	var b := noise_biome.get_noise_2d(wx, wz)
	var mountain := maxf(0.0, b - 0.15) * 26.0
	var h := int(26.0 + n * 12.0 + d * 3.0 + mountain)
	return clampi(h, 8, VoxelChunk.SIZE_Y - 12)

func is_desert(wx: int, wz: int) -> bool:
	return noise_biome.get_noise_2d(wx, wz) < -0.22

func get_block_world(wx: int, wy: int, wz: int) -> int:
	if wy < 0 or wy >= VoxelChunk.SIZE_Y:
		return Blocks.ID.AIR
	var c := world_to_chunk(wx, wz)
	if not chunks.has(c):
		var key := "%d,%d,%d" % [wx, wy, wz]
		if modified_blocks.has(key):
			return int(modified_blocks[key])
		return Blocks.ID.AIR
	var lx := posmod(wx, VoxelChunk.SIZE_X)
	var lz := posmod(wz, VoxelChunk.SIZE_Z)
	return chunks[c].data[VoxelChunk.idx(lx, wy, lz)]

func set_block_world(wx: int, wy: int, wz: int, id: int, record := true) -> void:
	if wy <= 0 or wy >= VoxelChunk.SIZE_Y:
		return
	var c := world_to_chunk(wx, wz)
	if not chunks.has(c):
		return
	var lx := posmod(wx, VoxelChunk.SIZE_X)
	var lz := posmod(wz, VoxelChunk.SIZE_Z)
	chunks[c].set_local(lx, wy, lz, id)
	if record:
		modified_blocks["%d,%d,%d" % [wx, wy, wz]] = id
	chunks[c].rebuild_mesh()

	# Rebuild adjacent chunks if on edge
	if lx == 0:
		_rebuild_if_exists(c + Vector2i(-1, 0))
	elif lx == VoxelChunk.SIZE_X - 1:
		_rebuild_if_exists(c + Vector2i(1, 0))
	if lz == 0:
		_rebuild_if_exists(c + Vector2i(0, -1))
	elif lz == VoxelChunk.SIZE_Z - 1:
		_rebuild_if_exists(c + Vector2i(0, 1))

func _rebuild_if_exists(c: Vector2i) -> void:
	if chunks.has(c):
		chunks[c].rebuild_mesh()

func _generate_chunk_data(chunk: VoxelChunk) -> void:
	var base_x := chunk.coord.x * VoxelChunk.SIZE_X
	var base_z := chunk.coord.y * VoxelChunk.SIZE_Z
	var tree_spots: Array[Vector3i] = []

	for lx in range(VoxelChunk.SIZE_X):
		var wx := base_x + lx
		for lz in range(VoxelChunk.SIZE_Z):
			var wz := base_z + lz
			var h := get_surface_height(wx, wz)
			var desert := is_desert(wx, wz)
			var snow_cap := h >= 41

			for y in range(VoxelChunk.SIZE_Y):
				var id := Blocks.ID.AIR
				if y == 0:
					id = Blocks.ID.BEDROCK
				elif y <= h:
					# Simple caves underground
					var is_cave := false
					if y > 2 and y < h - 3:
						var cn := noise_cave.get_noise_3d(wx, y, wz)
						if cn > 0.56:
							is_cave = true

					if not is_cave:
						if y == h:
							if snow_cap:
								id = Blocks.ID.SNOW
							elif desert or h <= WATER_LEVEL + 1:
								id = Blocks.ID.SAND
							else:
								id = Blocks.ID.GRASS
						elif y >= h - 3:
							if desert:
								id = Blocks.ID.SAND if y >= h - 2 else Blocks.ID.SANDSTONE
							else:
								id = Blocks.ID.DIRT
						else:
							id = Blocks.ID.STONE
							# Deterministic ore pockets
							var oh := posmod(wx * 73856093 ^ y * 19349663 ^ wz * 83492791, 1000)
							if y < 14 and oh < 10:
								id = Blocks.ID.DIAMOND_ORE
							elif y < 22 and oh < 24:
								id = Blocks.ID.GOLD_ORE
							elif y < 34 and oh < 46:
								id = Blocks.ID.IRON_ORE
							elif oh < 70:
								id = Blocks.ID.COAL_ORE
				elif y <= WATER_LEVEL:
					id = Blocks.ID.WATER

				chunk.set_local(lx, y, lz, id)

			# Procedural oak trees (keep away from chunk border to avoid cutoffs)
			if not desert and not snow_cap and h > WATER_LEVEL + 2:
				if lx >= 2 and lx <= VoxelChunk.SIZE_X - 3 and lz >= 2 and lz <= VoxelChunk.SIZE_Z - 3:
					var th := posmod(wx * 12347 ^ wz * 54323 + world_seed, 120)
					if th == 1:
						tree_spots.append(Vector3i(lx, h + 1, lz))

	for spot in tree_spots:
		_place_tree(chunk, spot.x, spot.y, spot.z)

	# Apply saved player modifications
	for key in modified_blocks.keys():
		var parts := (key as String).split(",")
		if parts.size() != 3:
			continue
		var wx := int(parts[0])
		var wy := int(parts[1])
		var wz := int(parts[2])
		if world_to_chunk(wx, wz) == chunk.coord:
			chunk.set_local(posmod(wx, 16), wy, posmod(wz, 16), int(modified_blocks[key]))

func _place_tree(chunk: VoxelChunk, lx: int, by: int, lz: int) -> void:
	var height := 4 + posmod((chunk.coord.x * 7 + lx) * 13 + lz, 2)
	for dy in range(height):
		if by + dy < VoxelChunk.SIZE_Y:
			chunk.set_local(lx, by + dy, lz, Blocks.ID.LOG)
	for dy in range(height - 2, height + 2):
		var r := 2 if dy <= height - 1 else 1
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				if abs(dx) == r and abs(dz) == r and dy == height + 1:
					continue
				var nx := lx + dx
				var ny := by + dy
				var nz := lz + dz
				if nx >= 0 and nx < VoxelChunk.SIZE_X and nz >= 0 and nz < VoxelChunk.SIZE_Z and ny >= 0 and ny < VoxelChunk.SIZE_Y:
					if chunk.data[VoxelChunk.idx(nx, ny, nz)] == Blocks.ID.AIR:
						chunk.set_local(nx, ny, nz, Blocks.ID.LEAVES)

func update_chunks_around(player_pos: Vector3) -> void:
	var pc := world_to_chunk(floori(player_pos.x), floori(player_pos.z))
	if pc != last_player_chunk:
		last_player_chunk = pc
		# Queue missing chunks sorted closest-first
		var needed: Array[Vector2i] = []
		for dx in range(-render_distance, render_distance + 1):
			for dz in range(-render_distance, render_distance + 1):
				if dx * dx + dz * dz <= render_distance * render_distance + 1:
					var c := pc + Vector2i(dx, dz)
					if not chunks.has(c) and not chunk_queue.has(c):
						needed.append(c)
		needed.sort_custom(func(a, b): return a.distance_squared_to(pc) < b.distance_squared_to(pc))
		chunk_queue.append_array(needed)

		# Unload distant chunks
		var to_remove: Array[Vector2i] = []
		for c in chunks.keys():
			if abs(c.x - pc.x) > render_distance + 2 or abs(c.y - pc.y) > render_distance + 2:
				to_remove.append(c)
		for c in to_remove:
			chunks[c].queue_free()
			chunks.erase(c)

func process_chunk_queue(max_per_frame := 1) -> void:
	var count := 0
	while not chunk_queue.is_empty() and count < max_per_frame:
		var c: Vector2i = chunk_queue.pop_front()
		if chunks.has(c):
			continue
		var ch := VoxelChunk.new()
		ch.setup(c, self, mat_solid, mat_trans)
		_generate_chunk_data(ch)
		add_child(ch)
		chunks[c] = ch
		ch.rebuild_mesh()
		count += 1

func build_initial_chunks(center_pos: Vector3) -> void:
	last_player_chunk = world_to_chunk(floori(center_pos.x), floori(center_pos.z))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var c := last_player_chunk + Vector2i(dx, dz)
			var ch := VoxelChunk.new()
			ch.setup(c, self, mat_solid, mat_trans)
			_generate_chunk_data(ch)
			add_child(ch)
			chunks[c] = ch
	for c in chunks.keys():
		chunks[c].rebuild_mesh()
	# Force queue of outer ring
	last_player_chunk = Vector2i(99999, 99999)
	update_chunks_around(center_pos)

func save_world(player_pos := Vector3.ZERO, player_yaw := 0.0, time_of_day := 0.28) -> void:
	var payload := {
		"seed": world_seed,
		"blocks": modified_blocks,
		"player": {"x": player_pos.x, "y": player_pos.y, "z": player_pos.z, "yaw": player_yaw},
		"time": time_of_day,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(payload))
		f.close()

func load_world() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not f:
		return {}
	var txt := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if typeof(parsed) == TYPE_DICTIONARY:
		if parsed.has("seed"):
			world_seed = int(parsed["seed"])
			_setup_noises()
		if parsed.has("blocks") and typeof(parsed["blocks"]) == TYPE_DICTIONARY:
			modified_blocks = parsed["blocks"]
		return parsed
	return {}
