class_name Blocks
extends RefCounted

const ATLAS_COLS := 8
const ATLAS_ROWS := 4

enum ID {
	AIR = 0,
	GRASS = 1,
	DIRT = 2,
	STONE = 3,
	COBBLE = 4,
	SAND = 5,
	LOG = 6,
	PLANKS = 7,
	LEAVES = 8,
	WATER = 9,
	GLASS = 10,
	COAL_ORE = 11,
	IRON_ORE = 12,
	GOLD_ORE = 13,
	DIAMOND_ORE = 14,
	BEDROCK = 15,
	SNOW = 16,
	BRICKS = 17,
	GLOWSTONE = 18,
	SANDSTONE = 19,
	BOOKSHELF = 20,
	OBSIDIAN = 21,
}

# face_index: 0=+Y top, 1=-Y bottom, 2=sides
const DATA := {
	ID.GRASS: {"name": "Grass", "tiles": [0, 2, 1], "solid": true, "trans": false, "color": Color(0.36, 0.66, 0.24)},
	ID.DIRT: {"name": "Dirt", "tiles": [2, 2, 2], "solid": true, "trans": false, "color": Color(0.48, 0.34, 0.22)},
	ID.STONE: {"name": "Stone", "tiles": [3, 3, 3], "solid": true, "trans": false, "color": Color(0.50, 0.50, 0.52)},
	ID.COBBLE: {"name": "Cobble", "tiles": [4, 4, 4], "solid": true, "trans": false, "color": Color(0.45, 0.46, 0.48)},
	ID.SAND: {"name": "Sand", "tiles": [5, 5, 5], "solid": true, "trans": false, "color": Color(0.85, 0.80, 0.57)},
	ID.LOG: {"name": "Oak Log", "tiles": [7, 7, 6], "solid": true, "trans": false, "color": Color(0.41, 0.30, 0.19)},
	ID.PLANKS: {"name": "Planks", "tiles": [8, 8, 8], "solid": true, "trans": false, "color": Color(0.70, 0.54, 0.33)},
	ID.LEAVES: {"name": "Leaves", "tiles": [9, 9, 9], "solid": true, "trans": true, "color": Color(0.22, 0.53, 0.17)},
	ID.WATER: {"name": "Water", "tiles": [10, 10, 10], "solid": false, "trans": true, "color": Color(0.19, 0.50, 0.88)},
	ID.GLASS: {"name": "Glass", "tiles": [11, 11, 11], "solid": true, "trans": true, "color": Color(0.74, 0.91, 0.98)},
	ID.COAL_ORE: {"name": "Coal Ore", "tiles": [12, 12, 12], "solid": true, "trans": false, "color": Color(0.32, 0.32, 0.34)},
	ID.IRON_ORE: {"name": "Iron Ore", "tiles": [13, 13, 13], "solid": true, "trans": false, "color": Color(0.72, 0.60, 0.50)},
	ID.GOLD_ORE: {"name": "Gold Ore", "tiles": [14, 14, 14], "solid": true, "trans": false, "color": Color(0.95, 0.80, 0.27)},
	ID.DIAMOND_ORE: {"name": "Diamond", "tiles": [15, 15, 15], "solid": true, "trans": false, "color": Color(0.31, 0.88, 0.91)},
	ID.BEDROCK: {"name": "Bedrock", "tiles": [16, 16, 16], "solid": true, "trans": false, "color": Color(0.19, 0.19, 0.21)},
	ID.SNOW: {"name": "Snow", "tiles": [17, 2, 18], "solid": true, "trans": false, "color": Color(0.94, 0.96, 0.98)},
	ID.BRICKS: {"name": "Bricks", "tiles": [19, 19, 19], "solid": true, "trans": false, "color": Color(0.64, 0.30, 0.24)},
	ID.GLOWSTONE: {"name": "Glowstone", "tiles": [20, 20, 20], "solid": true, "trans": false, "color": Color(0.94, 0.77, 0.36)},
	ID.SANDSTONE: {"name": "Sandstone", "tiles": [21, 21, 21], "solid": true, "trans": false, "color": Color(0.84, 0.76, 0.52)},
	ID.BOOKSHELF: {"name": "Bookshelf", "tiles": [8, 8, 22], "solid": true, "trans": false, "color": Color(0.55, 0.36, 0.24)},
	ID.OBSIDIAN: {"name": "Obsidian", "tiles": [23, 23, 23], "solid": true, "trans": false, "color": Color(0.13, 0.09, 0.19)},
}

const PLACEABLE_ORDER := [
	ID.GRASS, ID.DIRT, ID.STONE, ID.COBBLE, ID.PLANKS, ID.LOG, ID.LEAVES,
	ID.SAND, ID.GLASS, ID.BRICKS, ID.GLOWSTONE, ID.BOOKSHELF, ID.SANDSTONE,
	ID.SNOW, ID.OBSIDIAN, ID.WATER, ID.COAL_ORE, ID.IRON_ORE, ID.GOLD_ORE, ID.DIAMOND_ORE
]

static func is_solid(id: int) -> bool:
	if id == ID.AIR:
		return false
	return DATA.get(id, {}).get("solid", true)

static func is_transparent(id: int) -> bool:
	if id == ID.AIR:
		return true
	return DATA.get(id, {}).get("trans", false)

static func get_tile_index(id: int, face_type: int) -> int:
	var d: Dictionary = DATA.get(id, {})
	if d.is_empty():
		return 3
	return d["tiles"][face_type]

static func get_block_name(id: int) -> String:
	var d: Dictionary = DATA.get(id, {})
	if d.is_empty():
		return "Air"
	return d["name"]

static func get_block_color(id: int) -> Color:
	var d: Dictionary = DATA.get(id, {})
	if d.is_empty():
		return Color.WHITE
	return d["color"]

static func get_uv_rect(tile_idx: int) -> Rect2:
	var col := tile_idx % ATLAS_COLS
	var row := int(tile_idx / ATLAS_COLS)
	var u_step := 1.0 / float(ATLAS_COLS)
	var v_step := 1.0 / float(ATLAS_ROWS)
	# Tiny inset to prevent atlas bleeding on mobile GPUs
	var pad := 0.002
	return Rect2(col * u_step + pad, row * v_step + pad, u_step - pad * 2.0, v_step - pad * 2.0)
