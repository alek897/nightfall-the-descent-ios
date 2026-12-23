class_name BlockRegistry
extends RefCounted

## Реестр блоков KINGCRAFT (реалистичный PBR):
## процедурные 64×64 текстуры + карта нормалей (Normal Map) + карта шероховатости (Roughness Map).

const AIR: int = 0
const GRASS: int = 1
const DIRT: int = 2
const STONE: int = 3
const WOOD: int = 4
const LEAVES: int = 5
const CRYSTAL: int = 6
const WATER: int = 7
const SAND: int = 8
const PLANKS: int = 9
const BRICK: int = 10
const LANTERN: int = 11
const COAL_ORE: int = 12
const IRON_ORE: int = 13
const GOLD_ORE: int = 14
const PEBBLES: int = 15
const BUSH: int = 16

const HOTBAR_BLOCKS: Array[int] = [GRASS, DIRT, STONE, SAND, WOOD, PLANKS, BRICK, LEAVES, CRYSTAL, LANTERN]

const NAMES: Dictionary = {
	GRASS: "Трава",
	DIRT: "Земля",
	STONE: "Камень",
	WOOD: "Дерево",
	LEAVES: "Листва",
	CRYSTAL: "Кристалл",
	WATER: "Вода",
	SAND: "Песок",
	PLANKS: "Доски",
	BRICK: "Кирпич",
	LANTERN: "Фонарь",
	COAL_ORE: "Угольная руда",
	IRON_ORE: "Железная руда",
	GOLD_ORE: "Золотая руда",
	PEBBLES: "Камушки",
	BUSH: "Кустарник",
}

const BREAK_TIMES: Dictionary = {
	GRASS: 0.42,
	DIRT: 0.38,
	STONE: 0.92,
	WOOD: 0.65,
	LEAVES: 0.25,
	CRYSTAL: 0.72,
	SAND: 0.34,
	PLANKS: 0.52,
	BRICK: 1.05,
	LANTERN: 0.45,
	COAL_ORE: 1.1,
	IRON_ORE: 1.5,
	GOLD_ORE: 1.8,
	PEBBLES: 0.22,
	BUSH: 0.28,
}

const SWATCH_COLORS: Dictionary = {
	GRASS: Color(0.32, 0.46, 0.23),
	DIRT: Color(0.42, 0.30, 0.20),
	STONE: Color(0.46, 0.45, 0.44),
	WOOD: Color(0.38, 0.26, 0.17),
	LEAVES: Color(0.22, 0.38, 0.19),
	CRYSTAL: Color(0.30, 0.78, 0.88),
	SAND: Color(0.76, 0.67, 0.49),
	PLANKS: Color(0.56, 0.39, 0.24),
	BRICK: Color(0.44, 0.42, 0.41),
	LANTERN: Color(0.98, 0.76, 0.32),
	COAL_ORE: Color(0.18, 0.18, 0.19),
	IRON_ORE: Color(0.72, 0.52, 0.40),
	GOLD_ORE: Color(0.95, 0.78, 0.25),
	PEBBLES: Color(0.52, 0.51, 0.49),
	BUSH: Color(0.36, 0.28, 0.16),
}

## Реалистичный атлас 4×4 тайла по 64×64 px (256×256).
const ATLAS_COLS: int = 4
const TILE_SIZE: int = 64
const ATLAS_SIZE: int = ATLAS_COLS * TILE_SIZE

const TILE_GRASS_TOP: int = 0
const TILE_GRASS_SIDE: int = 1
const TILE_DIRT: int = 2
const TILE_STONE: int = 3
const TILE_WOOD_TOP: int = 4
const TILE_WOOD_SIDE: int = 5
const TILE_LEAVES: int = 6
const TILE_CRYSTAL: int = 7
const TILE_SAND: int = 8
const TILE_PLANKS: int = 9
const TILE_BRICK: int = 10
const TILE_LANTERN: int = 11

const TILE_PEBBLES: int = 15
const TILE_COUNT: int = 16

var atlas_texture: ImageTexture
var atlas_normal: ImageTexture
var atlas_roughness: ImageTexture
var solid_material: StandardMaterial3D
var foliage_material: ShaderMaterial
var crystal_material: StandardMaterial3D
var lantern_material: StandardMaterial3D
var water_material: ShaderMaterial
var preview_material: StandardMaterial3D


func _init() -> void:
	var maps: Dictionary = _build_pbr_atlases()
	atlas_texture = maps["albedo"]
	atlas_normal = maps["normal"]
	atlas_roughness = maps["roughness"]

	solid_material = StandardMaterial3D.new()
	solid_material.albedo_texture = atlas_texture
	solid_material.normal_enabled = true
	solid_material.normal_texture = atlas_normal
	solid_material.normal_scale = 0.78
	solid_material.roughness = 1.0
	solid_material.roughness_texture = atlas_roughness
	solid_material.vertex_color_use_as_albedo = true
	solid_material.metallic = 0.08
	solid_material.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	solid_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS

	foliage_material = ShaderMaterial.new()
	foliage_material.shader = preload("res://shaders/foliage.gdshader")
	foliage_material.set_shader_parameter("albedo_atlas", atlas_texture)

	crystal_material = StandardMaterial3D.new()
	crystal_material.albedo_texture = atlas_texture
	crystal_material.normal_enabled = true
	crystal_material.normal_texture = atlas_normal
	crystal_material.normal_scale = 0.70
	crystal_material.vertex_color_use_as_albedo = true
	crystal_material.roughness = 0.14
	crystal_material.metallic = 0.42
	crystal_material.emission_enabled = true
	crystal_material.emission = Color(0.24, 0.78, 0.92)
	crystal_material.emission_energy_multiplier = 2.2
	crystal_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS

	lantern_material = StandardMaterial3D.new()
	lantern_material.albedo_texture = atlas_texture
	lantern_material.normal_enabled = true
	lantern_material.normal_texture = atlas_normal
	lantern_material.normal_scale = 0.55
	lantern_material.vertex_color_use_as_albedo = true
	lantern_material.roughness = 0.28
	lantern_material.metallic = 0.22
	lantern_material.emission_enabled = true
	lantern_material.emission = Color(1.0, 0.74, 0.26)
	lantern_material.emission_energy_multiplier = 2.6
	lantern_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS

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
	return block_id != AIR and block_id != WATER and block_id != LEAVES and block_id != LANTERN and block_id != CRYSTAL and block_id != WOOD and block_id != PEBBLES and block_id != BUSH


static func is_occluding_face(block_id: int, neighbor_id: int) -> bool:
	if neighbor_id == AIR or neighbor_id == PEBBLES or neighbor_id == BUSH:
		return false
	if block_id == PEBBLES or block_id == BUSH:
		return false
	if block_id == WATER:
		return neighbor_id == WATER or is_solid(neighbor_id)
	if neighbor_id == WATER:
		return false
	if neighbor_id == WOOD and block_id != WOOD:
		return false
	if block_id == WOOD:
		return neighbor_id == WOOD
	if block_id == LEAVES:
		return neighbor_id == LEAVES or (is_solid(neighbor_id) and neighbor_id != CRYSTAL and neighbor_id != LANTERN and neighbor_id != WOOD)
	if block_id == CRYSTAL:
		return neighbor_id == CRYSTAL
	if block_id == LANTERN:
		return neighbor_id == LANTERN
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
		SAND:
			return TILE_SAND
		PLANKS:
			return TILE_PLANKS
		BRICK:
			return TILE_BRICK
		LANTERN:
			return TILE_LANTERN
		COAL_ORE:
			return 12
		IRON_ORE:
			return 13
		GOLD_ORE:
			return 14
		PEBBLES:
			return TILE_PEBBLES
		BUSH:
			return TILE_WOOD_SIDE
		_:
			return TILE_STONE


static func get_tile_uv_rect(tile_idx: int) -> Rect2:
	var col: int = tile_idx % ATLAS_COLS
	var row: int = tile_idx / ATLAS_COLS
	var inv: float = 1.0 / float(ATLAS_COLS)
	var pad: float = 2.0 / float(ATLAS_SIZE)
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


static func _fbm(x: float, y: float, base_scale: float, seed_val: int) -> float:
	var v: float = 0.0
	var amp: float = 0.55
	var sc: float = base_scale
	for oct in range(3):
		v += _smooth_noise(x, y, sc, seed_val + oct * 31) * amp
		sc *= 0.48
		amp *= 0.5
	return clampf(v, 0.0, 1.0)


func _build_pbr_atlases() -> Dictionary:
	var img_albedo: Image = Image.create(ATLAS_SIZE, ATLAS_SIZE, false, Image.FORMAT_RGBA8)
	var img_normal: Image = Image.create(ATLAS_SIZE, ATLAS_SIZE, false, Image.FORMAT_RGBA8)
	var img_rough: Image = Image.create(ATLAS_SIZE, ATLAS_SIZE, false, Image.FORMAT_RGBA8)
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(TILE_SIZE * TILE_SIZE)

	for tile_idx in range(TILE_COUNT):
		var ox: int = (tile_idx % ATLAS_COLS) * TILE_SIZE
		var oy: int = (tile_idx / ATLAS_COLS) * TILE_SIZE

		for ly in range(TILE_SIZE):
			for lx in range(TILE_SIZE):
				var sample: Dictionary = _sample_pbr_pixel(tile_idx, lx, ly)
				var col: Color = sample["col"]
				var h: float = float(sample["h"])
				var r: float = clampf(float(sample["r"]), 0.08, 0.98)

				# Деликатный микрo-рельеф по краям блока для физического стыка
				if col.a > 0.5 and tile_idx != TILE_LEAVES:
					var edge: int = mini(mini(lx, ly), mini(TILE_SIZE - 1 - lx, TILE_SIZE - 1 - ly))
					if edge == 0:
						col = col.darkened(0.11)
						h *= 0.72
					elif edge == 1:
						col = col.lightened(0.02)

				heights[ly * TILE_SIZE + lx] = h
				img_albedo.set_pixel(ox + lx, oy + ly, col)
				img_rough.set_pixel(ox + lx, oy + ly, Color(r, r, r, 1.0))

		# Построение карты нормалей из поля высот тайла (Sobel-подобный градиент)
		var strength: float = 1.35
		for ly in range(TILE_SIZE):
			for lx in range(TILE_SIZE):
				var xl: int = maxi(0, lx - 1)
				var xr: int = mini(TILE_SIZE - 1, lx + 1)
				var yd: int = maxi(0, ly - 1)
				var yu: int = mini(TILE_SIZE - 1, ly + 1)
				var dx: float = (heights[ly * TILE_SIZE + xl] - heights[ly * TILE_SIZE + xr]) * strength
				var dy: float = (heights[yd * TILE_SIZE + lx] - heights[yu * TILE_SIZE + lx]) * strength
				var n: Vector3 = Vector3(dx, dy, 1.0).normalized()
				img_normal.set_pixel(ox + lx, oy + ly, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))

	img_albedo.generate_mipmaps()
	img_normal.generate_mipmaps()
	img_rough.generate_mipmaps()

	return {
		"albedo": ImageTexture.create_from_image(img_albedo),
		"normal": ImageTexture.create_from_image(img_normal),
		"roughness": ImageTexture.create_from_image(img_rough),
	}


func _sample_pbr_pixel(tile_idx: int, x: int, y: int) -> Dictionary:
	var n1: float = _fbm(float(x), float(y), 14.0, 11 + tile_idx * 17)
	var n2: float = _smooth_noise(float(x), float(y), 4.5, 83 + tile_idx * 23)
	var micro: float = _hash2(x, y, 47 + tile_idx * 13)

	match tile_idx:
		TILE_GRASS_TOP:
			# Реалистичный луг: глубокий оливково-зелёный + мягкие травинки и сухие вкрапления
			var blade: float = _smooth_noise(float(x) * 1.4, float(y) * 0.65, 3.0, 105)
			var base: Color = Color(0.24, 0.36, 0.16).lerp(Color(0.39, 0.52, 0.24), n1)
			if blade > 0.72:
				base = base.lightened(0.08)
			elif micro < 0.10:
				base = base.lerp(Color(0.42, 0.38, 0.22), 0.35)
			return {"col": base, "h": 0.45 + blade * 0.45, "r": 0.88 - blade * 0.08}

		TILE_GRASS_SIDE:
			var wave: float = _fbm(float(x), 0.0, 10.0, 91) * 12.0
			var grass_depth: float = 10.0 + wave
			if float(y) < grass_depth:
				var g: Color = Color(0.25, 0.37, 0.17).lerp(Color(0.40, 0.53, 0.24), n1)
				if float(y) > grass_depth - 2.4:
					g = g.darkened(0.22)
				return {"col": g, "h": 0.72 + n2 * 0.24, "r": 0.84}
			return _sample_pbr_pixel(TILE_DIRT, x, y)

		TILE_DIRT:
			# Чистый натуральный суглинок без чёрных точек
			var d: Color = Color(0.39, 0.27, 0.18).lerp(Color(0.54, 0.39, 0.26), n1 * 0.7 + n2 * 0.3)
			var h_d: float = 0.45 + n1 * 0.30
			var r_d: float = 0.90
			if micro > 0.92:
				d = d.lightened(0.08)
				h_d = 0.62
			elif micro < 0.08:
				d = d.darkened(0.07)
			return {"col": d, "h": h_d, "r": r_d}

		TILE_STONE:
			# Чистый слоистый известняк/гранит без резких чёрных точек
			var facet: float = _fbm(float(x), float(y), 16.0, 211)
			var s: Color = Color(0.45, 0.44, 0.42).lerp(Color(0.62, 0.60, 0.57), facet)
			var crack: float = absf(sin((float(x) * 0.35 + float(y) * 0.28) * 0.20 + facet * 2.2))
			var h_s: float = 0.48 + facet * 0.32
			var r_s: float = 0.80 - facet * 0.10
			if crack < 0.06:
				s = s.darkened(0.14)
				h_s = 0.34
			elif micro > 0.92:
				s = s.lightened(0.06)
			return {"col": s, "h": h_s, "r": clampf(r_s - 0.22, 0.40, 0.60)}

		TILE_WOOD_TOP:
			var dx: float = float(x) - 31.5
			var dy: float = float(y) - 31.5
			var dist: float = sqrt(dx * dx + dy * dy)
			if dist > 26.5:
				var bark_t: Color = Color(0.24, 0.17, 0.11).lerp(Color(0.35, 0.25, 0.16), n1)
				return {"col": bark_t, "h": 0.75 + n2 * 0.2, "r": 0.90}
			var ring: float = 0.5 + 0.5 * sin(dist * 0.95 + n1 * 2.2)
			var wc: Color = Color(0.42, 0.29, 0.18).lerp(Color(0.62, 0.46, 0.30), ring)
			return {"col": wc, "h": 0.45 + ring * 0.25, "r": 0.78}

		TILE_WOOD_SIDE:
			# Реалистичная грубая кора дуба с глубокими бороздами
			var bark: float = _fbm(float(x) * 2.6, float(y) * 0.32, 6.0, 307)
			var w: Color = Color(0.23, 0.16, 0.11).lerp(Color(0.41, 0.29, 0.19), bark)
			var h_w: float = bark
			if bark < 0.28:
				w = w.darkened(0.26)
				h_w *= 0.4
			return {"col": w, "h": h_w, "r": 0.80}

		TILE_LEAVES:
			# Пиксельно-круглая листва (сетка 16×16 макропикселей с закруглёнными углами)
			var px: int = x / 4
			var py: int = y / 4
			var dpx: float = float(px) - 7.5
			var dpy: float = float(py) - 7.5
			var pd: float = sqrt(dpx * dpx + dpy * dpy)
			var p_jitter: float = _hash2(px, py, 431)
			var alpha: float = 1.0
			if pd > 8.65 + (p_jitter - 0.5) * 0.9:
				alpha = 0.0
			var clump: float = _fbm(float(px) * 4.0, float(py) * 4.0, 8.0, 409)
			var p_micro: float = _hash2(px, py, 409)
			var lf: Color = Color(0.16, 0.30, 0.13).lerp(Color(0.34, 0.52, 0.22), clump)
			if p_micro > 0.84:
				lf = lf.lightened(0.14)
			elif p_micro < 0.16:
				lf = lf.darkened(0.20)
			# Лёгкая объёмная подсветка круглой кроны к центру
			var rim: float = clampf(1.0 - pd / 9.2, 0.0, 1.0)
			lf = lf.darkened((1.0 - rim) * 0.16)
			lf.a = alpha
			return {"col": lf, "h": 0.38 + clump * 0.55 + rim * 0.12, "r": 0.72}

		TILE_CRYSTAL:
			var diag: float = absf(sin((float(x) * 0.7 - float(y) * 0.5) * 0.16 + n1 * 1.8))
			var cr: Color = Color(0.14, 0.54, 0.74).lerp(Color(0.56, 0.92, 0.98), n1)
			var h_c: float = 0.4 + n1 * 0.4
			if diag < 0.16:
				cr = Color(0.88, 0.98, 1.0)
				h_c = 0.95
			return {"col": cr, "h": h_c, "r": 0.16}

		TILE_SAND:
			# Реалистичная песчаная рябь от ветра и воды
			var ripple: float = 0.5 + 0.5 * sin(float(y) * 0.34 + n1 * 4.5)
			var sn: Color = Color(0.66, 0.57, 0.40).lerp(Color(0.82, 0.73, 0.54), ripple * 0.7 + n2 * 0.3)
			if micro > 0.92:
				sn = sn.lightened(0.08)
			return {"col": sn, "h": 0.3 + ripple * 0.48 + micro * 0.08, "r": 0.86}

		TILE_PLANKS:
			var plank_row: int = y / 16
			var row_seam: bool = (y % 16) == 0
			var v_seam: bool = ((x + plank_row * 23) % 32) == 0
			var grain: float = _fbm(float(x) * 0.32, float(y) * 2.4, 8.0, 503 + plank_row)
			var pl: Color = Color(0.42, 0.29, 0.18).lerp(Color(0.61, 0.44, 0.27), grain)
			var h_p: float = 0.55 + grain * 0.25
			if row_seam or v_seam:
				pl = pl.darkened(0.38)
				h_p = 0.08
			elif (y % 16) == 1:
				pl = pl.lightened(0.08)
			return {"col": pl, "h": h_p, "r": 0.78}

		TILE_BRICK:
			# Тёсаный замковый камень с глубоким раствором
			var b_row: int = y / 16
			var ox_shift: int = 16 if (b_row % 2) == 1 else 0
			var mortar: bool = ((y % 16) <= 1) or (((x + ox_shift) % 32) <= 1)
			if mortar:
				var mc: Color = Color(0.28, 0.27, 0.26).lerp(Color(0.35, 0.34, 0.32), micro)
				return {"col": mc, "h": 0.12, "r": 0.96}
			var br: Color = Color(0.36, 0.34, 0.33).lerp(Color(0.55, 0.52, 0.49), n1)
			if micro > 0.90:
				br = br.lightened(0.07)
			elif micro < 0.12:
				br = br.darkened(0.14)
			return {"col": br, "h": 0.62 + n2 * 0.30, "r": 0.56}

		TILE_LANTERN:
			var border: int = mini(mini(x, y), mini(TILE_SIZE - 1 - x, TILE_SIZE - 1 - y))
			var iron_bar: bool = border < 8 or (x >= 29 and x <= 34 and (y < 12 or y > 51))
			if iron_bar:
				var ir: Color = Color(0.16, 0.14, 0.13).lerp(Color(0.26, 0.23, 0.21), n1)
				return {"col": ir, "h": 0.90, "r": 0.46}
			var dcx: float = (float(x) - 31.5) / 24.0
			var dcy: float = (float(y) - 31.5) / 24.0
			var glow: float = clampf(1.0 - sqrt(dcx * dcx + dcy * dcy), 0.0, 1.0)
			var lc: Color = Color(0.92, 0.52, 0.14).lerp(Color(1.0, 0.94, 0.68), glow * 0.88 + n1 * 0.12)
			return {"col": lc, "h": 0.25, "r": 0.22}

		12, 13, 14:
			var rock: Color = Color(0.42, 0.41, 0.40).lerp(Color(0.58, 0.56, 0.54), n1)
			if _smooth_noise(float(x), float(y), 7.0, 900 + tile_idx) > 0.64:
				var ores: Array[Color] = [Color(0.09, 0.09, 0.10), Color(0.80, 0.55, 0.40), Color(1.0, 0.82, 0.22)]
				return {"col": ores[tile_idx - 12].lightened(micro * 0.15), "h": 0.85, "r": 0.35}
			return {"col": rock, "h": 0.45, "r": 0.85}

		TILE_PEBBLES:
			# Текстура мелких квадратных камушков и щебня
			var pf: float = _fbm(float(x), float(y), 12.0, 619)
			var pc: Color = Color(0.44, 0.43, 0.41).lerp(Color(0.68, 0.66, 0.63), pf)
			if micro > 0.90:
				pc = pc.lightened(0.08)
			elif micro < 0.10:
				pc = pc.darkened(0.10)
			return {"col": pc, "h": 0.50 + pf * 0.32, "r": 0.52}

		_:
			return {"col": Color(1.0, 0.0, 1.0), "h": 0.5, "r": 0.5}
