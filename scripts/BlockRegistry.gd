class_name BlockRegistry
extends RefCounted

## Реестр блоков Кристалии и процедурный атлас стилизованных тёплых текстур.

const AIR: int = 0
const GRASS: int = 1
const DIRT: int = 2
const STONE: int = 3
const WOOD: int = 4
const LEAVES: int = 5
const CRYSTAL: int = 6
const WATER: int = 7

## 6 игровых блоков для хотбара (этап 1).
const HOTBAR_BLOCKS: Array[int] = [GRASS, DIRT, STONE, WOOD, LEAVES, CRYSTAL]

const NAMES: Dictionary = {
	GRASS: "Трава",
	DIRT: "Земля",
	STONE: "Камень",
	WOOD: "Дерево",
	LEAVES: "Листва",
	CRYSTAL: "Кристалл",
	WATER: "Вода",
}

const BREAK_TIMES: Dictionary = {
	GRASS: 0.42,
	DIRT: 0.38,
	STONE: 0.92,
	WOOD: 0.65,
	LEAVES: 0.25,
	CRYSTAL: 0.72,
}

const SWATCH_COLORS: Dictionary = {
	GRASS: Color(0.46, 0.78, 0.38),
	DIRT: Color(0.68, 0.47, 0.32),
	STONE: Color(0.64, 0.62, 0.59),
	WOOD: Color(0.56, 0.37, 0.22),
	LEAVES: Color(0.32, 0.68, 0.36),
	CRYSTAL: Color(0.36, 0.90, 0.96),
}

## Атлас 4x4 тайла по 32x32 px (128x128).
const ATLAS_COLS: int = 4
const TILE_SIZE: int = 32
const ATLAS_SIZE: int = ATLAS_COLS * TILE_SIZE

## Индексы тайлов в атласе (row * 4 + col).
const TILE_GRASS_TOP: int = 0
const TILE_GRASS_SIDE: int = 1
const TILE_DIRT: int = 2
const TILE_STONE: int = 3
const TILE_WOOD_TOP: int = 4
const TILE_WOOD_SIDE: int = 5
const TILE_LEAVES: int = 6
const TILE_CRYSTAL: int = 7

var atlas_texture: ImageTexture
var solid_material: StandardMaterial3D
var foliage_material: ShaderMaterial
var crystal_material: StandardMaterial3D
var water_material: ShaderMaterial
var preview_material: StandardMaterial3D


func _init() -> void:
	atlas_texture = _build_atlas()

	solid_material = StandardMaterial3D.new()
	solid_material.albedo_texture = atlas_texture
	solid_material.vertex_color_use_as_albedo = true
	solid_material.roughness = 0.88
	solid_material.metallic = 0.0
	solid_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	foliage_material = ShaderMaterial.new()
	foliage_material.shader = preload("res://shaders/foliage.gdshader")
	foliage_material.set_shader_parameter("albedo_atlas", atlas_texture)

	crystal_material = StandardMaterial3D.new()
	crystal_material.albedo_texture = atlas_texture
	crystal_material.vertex_color_use_as_albedo = true
	crystal_material.roughness = 0.16
	crystal_material.metallic = 0.32
	crystal_material.emission_enabled = true
	crystal_material.emission = Color(0.28, 0.86, 0.98)
	crystal_material.emission_energy_multiplier = 2.0
	crystal_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	water_material = ShaderMaterial.new()
	water_material.shader = preload("res://shaders/water.gdshader")

	preview_material = StandardMaterial3D.new()
	preview_material.albedo_texture = atlas_texture
	preview_material.roughness = 0.65
	preview_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	preview_material.albedo_color = Color(1.0, 1.0, 1.0, 0.88)


static func is_solid(block_id: int) -> bool:
	return block_id != AIR and block_id != WATER


static func is_opaque_for_ao(block_id: int) -> bool:
	return block_id != AIR and block_id != WATER and block_id != LEAVES


static func is_occluding_face(block_id: int, neighbor_id: int) -> bool:
	if neighbor_id == AIR:
		return false
	if block_id == WATER:
		return neighbor_id == WATER or is_solid(neighbor_id)
	if neighbor_id == WATER:
		return false
	if block_id == LEAVES:
		return neighbor_id == LEAVES or (is_solid(neighbor_id) and neighbor_id != CRYSTAL)
	if block_id == CRYSTAL:
		return neighbor_id == CRYSTAL
	if neighbor_id == LEAVES:
		return false
	return true


static func get_tile_index(block_id: int, face_dir: Vector3i) -> int:
	match block_id:
		GRASS:
			if face_dir.y == 1:
				return TILE_GRASS_TOP
			if face_dir.y == -1:
				return TILE_DIRT
			return TILE_GRASS_SIDE
		DIRT:
			return TILE_DIRT
		STONE:
			return TILE_STONE
		WOOD:
			if face_dir.y != 0:
				return TILE_WOOD_TOP
			return TILE_WOOD_SIDE
		LEAVES:
			return TILE_LEAVES
		CRYSTAL:
			return TILE_CRYSTAL
		_:
			return TILE_STONE


static func get_tile_uv_rect(tile_idx: int) -> Rect2:
	var col: int = tile_idx % ATLAS_COLS
	var row: int = tile_idx / ATLAS_COLS
	var inv: float = 1.0 / float(ATLAS_COLS)
	var pad: float = 1.5 / float(ATLAS_SIZE)
	return Rect2(
		Vector2(float(col) * inv + pad, float(row) * inv + pad),
		Vector2(inv - pad * 2.0, inv - pad * 2.0)
	)


static func get_break_time(block_id: int) -> float:
	return float(BREAK_TIMES.get(block_id, 0.5))


static func get_swatch_color(block_id: int) -> Color:
	return SWATCH_COLORS.get(block_id, Color(0.8, 0.8, 0.8))


static func _hash2(x: int, y: int, seed_val: int) -> float:
	var n: int = (x * 374761393 + y * 668265263 + seed_val * 1442695041) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	n = n ^ (n >> 16)
	return float(n & 0xffff) / 65535.0


static func _smooth_noise(x: float, y: float, scale: float, seed_val: int) -> float:
	var sx: float = x / scale
	var sy: float = y / scale
	var ix: int = int(floor(sx))
	var iy: int = int(floor(sy))
	var fx: float = sx - float(ix)
	var fy: float = sy - float(iy)
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var a: float = _hash2(ix, iy, seed_val)
	var b: float = _hash2(ix + 1, iy, seed_val)
	var c: float = _hash2(ix, iy + 1, seed_val)
	var d: float = _hash2(ix + 1, iy + 1, seed_val)
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fy)


func _build_atlas() -> ImageTexture:
	var img: Image = Image.create(ATLAS_SIZE, ATLAS_SIZE, false, Image.FORMAT_RGBA8)
	for tile_idx in range(8):
		var ox: int = (tile_idx % ATLAS_COLS) * TILE_SIZE
		var oy: int = (tile_idx / ATLAS_COLS) * TILE_SIZE
		for ly in range(TILE_SIZE):
			for lx in range(TILE_SIZE):
				var c: Color = _sample_tile_pixel(tile_idx, lx, ly)
				# Мягкая стилизованная фаска по краю блока для объёма
				var edge: int = mini(mini(lx, ly), mini(TILE_SIZE - 1 - lx, TILE_SIZE - 1 - ly))
				if edge == 0:
					c = c.darkened(0.08)
				elif edge == 1:
					c = c.lightened(0.03)
				img.set_pixel(ox + lx, oy + ly, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _sample_tile_pixel(tile_idx: int, x: int, y: int) -> Color:
	var n1: float = _smooth_noise(float(x), float(y), 6.0, 11 + tile_idx * 7)
	var n2: float = _hash2(x, y, 47 + tile_idx * 13)
	match tile_idx:
		TILE_GRASS_TOP:
			var base: Color = Color(0.41, 0.72, 0.34).lerp(Color(0.56, 0.83, 0.40), n1)
			if n2 > 0.86:
				base = base.lightened(0.10)
			elif n2 < 0.14:
				base = base.darkened(0.08)
			return base
		TILE_GRASS_SIDE:
			var wave: float = _smooth_noise(float(x), 0.0, 5.0, 91) * 5.0
			var grass_depth: float = 6.0 + wave
			if float(y) < grass_depth:
				var g: Color = Color(0.42, 0.73, 0.35).lerp(Color(0.54, 0.82, 0.39), n1)
				if float(y) > grass_depth - 1.6:
					g = g.darkened(0.12)
				return g
			return _sample_tile_pixel(TILE_DIRT, x, y)
		TILE_DIRT:
			var d: Color = Color(0.59, 0.39, 0.26).lerp(Color(0.73, 0.51, 0.34), n1)
			if n2 > 0.90:
				d = Color(0.78, 0.64, 0.48) # мелкая тёплая галька
			elif n2 < 0.12:
				d = d.darkened(0.12)
			return d
		TILE_STONE:
			var facet: float = _smooth_noise(float(x), float(y), 8.0, 211)
			var s: Color = Color(0.54, 0.52, 0.50).lerp(Color(0.72, 0.68, 0.63), facet)
			var vein: float = absf(sin((float(x) + float(y) * 0.7) * 0.35 + facet * 2.4))
			if vein < 0.10:
				s = s.darkened(0.14)
			elif n2 > 0.88:
				s = s.lightened(0.08)
			return s
		TILE_WOOD_TOP:
			var dx: float = float(x) - 15.5
			var dy: float = float(y) - 15.5
			var dist: float = sqrt(dx * dx + dy * dy)
			if dist > 13.0:
				return Color(0.43, 0.28, 0.18).lerp(Color(0.52, 0.34, 0.21), n1)
			var ring: float = 0.5 + 0.5 * sin(dist * 1.45 + n1 * 0.9)
			return Color(0.68, 0.47, 0.29).lerp(Color(0.84, 0.64, 0.42), ring)
		TILE_WOOD_SIDE:
			var bark: float = _smooth_noise(float(x) * 2.1, float(y) * 0.35, 3.0, 307)
			var w: Color = Color(0.44, 0.29, 0.19).lerp(Color(0.64, 0.43, 0.27), bark)
			if bark < 0.24:
				w = w.darkened(0.16)
			return w
		TILE_LEAVES:
			var clump: float = _smooth_noise(float(x), float(y), 4.5, 409)
			var lf: Color = Color(0.24, 0.58, 0.30).lerp(Color(0.46, 0.78, 0.38), clump)
			if n2 > 0.85:
				lf = lf.lightened(0.12)
			elif n2 < 0.12:
				lf = lf.darkened(0.14)
			return lf
		TILE_CRYSTAL:
			var diag: float = absf(sin((float(x) * 0.8 - float(y) * 0.6) * 0.24 + n1 * 1.2))
			var cr: Color = Color(0.18, 0.68, 0.88).lerp(Color(0.62, 0.96, 1.0), n1)
			if diag < 0.18:
				cr = Color(0.90, 1.0, 1.0)
			elif float(x + y) > 38.0 and n2 > 0.75:
				cr = cr.lerp(Color(0.72, 0.58, 1.0), 0.45) # мягкий сиреневый отблеск
			return cr
		_:
			return Color(1.0, 0.0, 1.0)
