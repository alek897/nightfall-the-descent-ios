class_name Inventory
extends RefCounted

## Реальная система инвентаря KINGCRAFT:
## хранит собранные блоки, оружие, зелья, еду, броню, уровень (XP), статистику и рецепты крафта.

const SLOT_COUNT: int = 36

# Типы особых предметов (ID >= 100, блоки используют ID 1..11 из BlockRegistry)
const ITEM_CRYSTAL_SWORD: int = 101
const ITEM_GOLD_SWORD: int = 102
const ITEM_STONE_SWORD: int = 103
const ITEM_CRYSTAL_PICKAXE: int = 104
const ITEM_HEALTH_POTION: int = 105
const ITEM_GOLDEN_APPLE: int = 106
const ITEM_CRYSTAL_GEM: int = 107
const ITEM_APPLE: int = 108
const ITEM_IRON_PICKAXE: int = 109
const ITEM_IRON_SWORD: int = 110
const ITEM_STICK: int = 111

const ITEM_INFO: Dictionary = {
	BlockRegistry.GRASS: {"name": "Трава", "kind": "block", "desc": "Блок луговой травы", "rarity": 0},
	BlockRegistry.DIRT: {"name": "Земля", "kind": "block", "desc": "Строительный блок земли", "rarity": 0},
	BlockRegistry.STONE: {"name": "Камень", "kind": "block", "desc": "Прочный гранит для стен", "rarity": 0},
	BlockRegistry.SAND: {"name": "Песок", "kind": "block", "desc": "Пляжный золотой песок", "rarity": 0},
	BlockRegistry.WOOD: {"name": "Дерево", "kind": "block", "desc": "Бревно дуба для крафта", "rarity": 0},
	BlockRegistry.PLANKS: {"name": "Доски", "kind": "block", "desc": "Обработанные дубовые доски", "rarity": 1},
	BlockRegistry.BRICK: {"name": "Кирпич", "kind": "block", "desc": "Тёсаный замковый кирпич", "rarity": 1},
	BlockRegistry.LEAVES: {"name": "Листва", "kind": "block", "desc": "Крона дерева", "rarity": 0},
	BlockRegistry.CRYSTAL: {"name": "Кристалл", "kind": "block", "desc": "Светящийся магический блок", "rarity": 2},
	BlockRegistry.LANTERN: {"name": "Фонарь", "kind": "block", "desc": "Тёплый источник света", "rarity": 2},
	BlockRegistry.PEBBLES: {"name": "Камушки", "kind": "block", "desc": "Мелкие квадратные камушки с земли", "rarity": 0},
	BlockRegistry.BUSH: {"name": "Кустарник", "kind": "block", "desc": "Кустарник из палок и листвы", "rarity": 0},
	ITEM_STICK: {"name": "Палка", "kind": "material", "desc": "Добывается из кустарника\nНужна для крафта", "rarity": 0},
	ITEM_CRYSTAL_SWORD: {
		"name": "Кристальный меч",
		"kind": "weapon",
		"damage": 16.0,
		"desc": "Урон: +16\nОстрота V\nПрочность III",
		"icon": "res://assets/textures/ui/items/crystal_sword.png",
		"rarity": 3,
	},
	ITEM_GOLD_SWORD: {
		"name": "Королевский меч",
		"kind": "weapon",
		"damage": 12.0,
		"desc": "Урон: +12\nЗолотой клинок короля",
		"icon": "res://assets/textures/ui/items/gold_sword.png",
		"rarity": 2,
	},
	ITEM_STONE_SWORD: {
		"name": "Каменный меч",
		"kind": "weapon",
		"damage": 9.0,
		"desc": "Урон: +9\nНадёжный базовый клинок",
		"icon": "res://assets/textures/ui/items/stone_sword.png",
		"rarity": 1,
	},
	ITEM_CRYSTAL_PICKAXE: {
		"name": "Кристальная кирка",
		"kind": "tool",
		"mine_mult": 2.2,
		"desc": "Скорость копки: ×2.2\nЛегко ломает камень и кирпич",
		"icon": "res://assets/textures/ui/items/crystal_pickaxe.png",
		"rarity": 3,
	},
	ITEM_HEALTH_POTION: {
		"name": "Зелье здоровья",
		"kind": "consumable",
		"heal": 45.0,
		"desc": "Восстанавливает +45 HP\nНажмите «ИСПОЛЬЗОВАТЬ»",
		"icon": "res://assets/textures/ui/items/health_potion.png",
		"rarity": 2,
	},
	ITEM_GOLDEN_APPLE: {
		"name": "Золотое яблоко",
		"kind": "consumable",
		"heal": 65.0,
		"food": 60.0,
		"desc": "Восстанавливает +65 HP\nПрилив королевских сил",
		"icon": "res://assets/textures/ui/items/golden_apple.png",
		"rarity": 3,
	},
	BlockRegistry.COAL_ORE: {"name": "Угольная руда", "kind": "block", "desc": "Для фонарей", "rarity": 0},
	BlockRegistry.IRON_ORE: {"name": "Железная руда", "kind": "block", "desc": "Для инструментов", "rarity": 1},
	BlockRegistry.GOLD_ORE: {"name": "Золотая руда", "kind": "block", "desc": "Для золотых яблок", "rarity": 2},
	ITEM_IRON_PICKAXE: {"name": "Железная кирка", "kind": "tool", "mine_mult": 1.7, "desc": "Скорость копки: ×1.7", "icon": "res://assets/textures/ui/items/crystal_pickaxe.png", "rarity": 1},
	ITEM_IRON_SWORD: {"name": "Железный меч", "kind": "weapon", "damage": 11.0, "desc": "Урон: +11", "icon": "res://assets/textures/ui/items/stone_sword.png", "rarity": 1},
	ITEM_APPLE: {
		"name": "Яблоко",
		"kind": "consumable",
		"heal": 8.0,
		"food": 25.0,
		"desc": "Еда: +25, здоровье: +8",
		"icon": "res://assets/textures/ui/items/golden_apple.png",
		"rarity": 0,
	},
	ITEM_CRYSTAL_GEM: {
		"name": "Кристальный самоцвет",
		"kind": "material",
		"desc": "Редкий материал для крафта\nВыпадает с кристаллов и Goremor",
		"icon": "res://assets/textures/ui/items/crystal_gem.png",
		"rarity": 2,
	},
}

# Рецепты крафта: inputs -> {id: count}, output -> {id, count}
const RECIPES: Array = [
	{"in": {BlockRegistry.COAL_ORE: 1, BlockRegistry.WOOD: 1}, "out_id": BlockRegistry.LANTERN, "out_cnt": 4, "label": "4× Фонарь из угля и дерева"},
	{"in": {BlockRegistry.IRON_ORE: 3, BlockRegistry.PLANKS: 2}, "out_id": ITEM_IRON_PICKAXE, "out_cnt": 1, "label": "Железная кирка"},
	{"in": {BlockRegistry.IRON_ORE: 2, BlockRegistry.PLANKS: 1}, "out_id": ITEM_IRON_SWORD, "out_cnt": 1, "label": "Железный меч"},
	{"in": {BlockRegistry.GOLD_ORE: 4, ITEM_APPLE: 1}, "out_id": ITEM_GOLDEN_APPLE, "out_cnt": 1, "label": "Золотое яблоко"},
	{"in": {BlockRegistry.WOOD: 1}, "out_id": BlockRegistry.PLANKS, "out_cnt": 4, "label": "4× Доски из 1× Дерева"},
	{"in": {BlockRegistry.STONE: 2}, "out_id": BlockRegistry.BRICK, "out_cnt": 2, "label": "2× Кирпич из 2× Камня"},
	{"in": {BlockRegistry.CRYSTAL: 1, BlockRegistry.WOOD: 1}, "out_id": BlockRegistry.LANTERN, "out_cnt": 2, "label": "2× Фонарь из Кристалла и Дерева"},
	{"in": {ITEM_CRYSTAL_GEM: 2, BlockRegistry.PLANKS: 1}, "out_id": ITEM_CRYSTAL_SWORD, "out_cnt": 1, "label": "Кристальный меч"},
	{"in": {ITEM_CRYSTAL_GEM: 2, BlockRegistry.WOOD: 1}, "out_id": ITEM_CRYSTAL_PICKAXE, "out_cnt": 1, "label": "Кристальная кирка"},
	{"in": {BlockRegistry.PEBBLES: 3}, "out_id": BlockRegistry.STONE, "out_cnt": 1, "label": "1× Камень из 3× Камушков"},
	{"in": {ITEM_STICK: 2, BlockRegistry.COAL_ORE: 1}, "out_id": BlockRegistry.LANTERN, "out_cnt": 4, "label": "4× Фонарь из палок и угля"},
	{"in": {BlockRegistry.STONE: 2, ITEM_STICK: 2}, "out_id": ITEM_STONE_SWORD, "out_cnt": 1, "label": "Каменный меч из камня и палок"},
	{"in": {BlockRegistry.STONE: 2, BlockRegistry.PLANKS: 1}, "out_id": ITEM_STONE_SWORD, "out_cnt": 1, "label": "Каменный меч"},
	{"in": {ITEM_CRYSTAL_GEM: 1, BlockRegistry.LEAVES: 2}, "out_id": ITEM_HEALTH_POTION, "out_cnt": 1, "label": "Зелье здоровья"},
]

# Слоты: каждый элемент Dictionary {"id": int, "count": int} или {}
var slots: Array = []
var equipped_item_id: int = ITEM_CRYSTAL_SWORD
var armor_defense: int = 8

var level: int = 1
var xp: int = 0
var xp_to_next: int = 40
var blocks_broken: int = 0
var blocks_placed: int = 0
var mobs_killed: int = 0


func _init() -> void:
	slots.resize(SLOT_COUNT)
	for i in range(SLOT_COUNT):
		slots[i] = {}
	_give_starter_kit()


func _give_starter_kit() -> void:
	add_item(ITEM_CRYSTAL_SWORD, 1)
	add_item(ITEM_CRYSTAL_PICKAXE, 1)
	add_item(ITEM_STONE_SWORD, 1)
	add_item(ITEM_HEALTH_POTION, 3)
	add_item(ITEM_GOLDEN_APPLE, 2)
	add_item(ITEM_CRYSTAL_GEM, 3)
	add_item(BlockRegistry.PLANKS, 16)
	add_item(BlockRegistry.BRICK, 16)
	add_item(BlockRegistry.LANTERN, 6)
	add_item(BlockRegistry.GRASS, 16)
	add_item(BlockRegistry.STONE, 16)
	add_item(BlockRegistry.WOOD, 12)
	add_item(BlockRegistry.SAND, 12)


func add_item(item_id: int, amount: int = 1) -> int:
	if item_id <= 0 or amount <= 0:
		return 0
	var remaining: int = amount
	var max_stack: int = 64 if is_stackable(item_id) else 1

	# Сначала складываем в существующие стопки
	for i in range(SLOT_COUNT):
		if remaining <= 0:
			break
		var s: Dictionary = slots[i]
		if not s.is_empty() and int(s["id"]) == item_id and int(s["count"]) < max_stack:
			var space: int = max_stack - int(s["count"])
			var take: int = mini(space, remaining)
			s["count"] = int(s["count"]) + take
			remaining -= take

	# Затем в пустые слоты
	for i in range(SLOT_COUNT):
		if remaining <= 0:
			break
		if slots[i].is_empty():
			var take: int = mini(max_stack, remaining)
			slots[i] = {"id": item_id, "count": take}
			remaining -= take

	return amount - remaining


func remove_item(item_id: int, amount: int = 1) -> bool:
	if get_count(item_id) < amount:
		return false
	var need: int = amount
	for i in range(SLOT_COUNT):
		if need <= 0:
			break
		var s: Dictionary = slots[i]
		if not s.is_empty() and int(s["id"]) == item_id:
			var cur: int = int(s["count"])
			if cur <= need:
				need -= cur
				slots[i] = {}
			else:
				s["count"] = cur - need
				need = 0
	return true


func get_count(item_id: int) -> int:
	var total: int = 0
	for s in slots:
		if not s.is_empty() and int(s["id"]) == item_id:
			total += int(s["count"])
	return total


func can_craft(recipe: Dictionary) -> bool:
	var ins: Dictionary = recipe["in"]
	for req_id in ins.keys():
		if get_count(int(req_id)) < int(ins[req_id]):
			return false
	return true


func craft(recipe: Dictionary) -> bool:
	if not can_craft(recipe):
		return false
	var ins: Dictionary = recipe["in"]
	for req_id in ins.keys():
		remove_item(int(req_id), int(ins[req_id]))
	add_item(int(recipe["out_id"]), int(recipe["out_cnt"]))
	add_xp(8)
	return true


func add_xp(amount: int) -> void:
	xp += amount
	while xp >= xp_to_next:
		xp -= xp_to_next
		level += 1
		xp_to_next = int(round(float(xp_to_next) * 1.25))


static func is_stackable(item_id: int) -> bool:
	var info: Dictionary = ITEM_INFO.get(item_id, {})
	var k: String = str(info.get("kind", "block"))
	return k != "weapon" and k != "tool"


static func get_item_name(item_id: int) -> String:
	return str(ITEM_INFO.get(item_id, {}).get("name", "Предмет"))


static func get_item_desc(item_id: int) -> String:
	return str(ITEM_INFO.get(item_id, {}).get("desc", ""))


static func get_item_kind(item_id: int) -> String:
	return str(ITEM_INFO.get(item_id, {}).get("kind", "block"))


static func get_item_damage(item_id: int) -> float:
	return float(ITEM_INFO.get(item_id, {}).get("damage", 6.0))


static func get_item_mine_mult(item_id: int) -> float:
	return float(ITEM_INFO.get(item_id, {}).get("mine_mult", 1.0))


static func get_item_icon_path(item_id: int) -> String:
	return str(ITEM_INFO.get(item_id, {}).get("icon", ""))


static func is_block_item(item_id: int) -> bool:
	return item_id > 0 and item_id < 100
