extends Node

signal money_changed(new_amount: int, delta: int)
signal fridge_changed()
signal stats_changed(char_idx: int)

const SAVE_PATH := "user://nyc_save.cfg"
const STAGE_PATH := "user://crash_stage.txt"
const LOG_PATH := "user://logs/godot.log"

var master_volume: float = 0.85
var cam_sensitivity: float = 1.0
var quality_high: bool = true
var girl_outfit_idx: int = 0
var active_character: int = 0

const ITEM_ORDER := ["water", "monster", "soda", "chocolate", "beer"]
const ITEMS := {
	"water": {
		"name": "ВОДА",
		"price": 15,
		"model": "res://assets/models/plastic_water_bottle.glb",
		"scale": 0.0085,
		"thirst": 45.0,
		"hunger": 0.0,
		"hp": 5.0,
		"stamina": 0.25,
		"speed_boost": 1.0,
		"boost_sec": 0.0,
		"tipsy_sec": 0.0,
		"desc": "+45 Жажда • +Выносливость"
	},
	"monster": {
		"name": "MONSTER ENERGY",
		"price": 25,
		"model": "res://assets/models/black_monster_energy_drink.glb",
		"scale": 1.0,
		"thirst": 22.0,
		"hunger": 0.0,
		"hp": 0.0,
		"stamina": 1.0,
		"speed_boost": 1.38,
		"boost_sec": 22.0,
		"tipsy_sec": 0.0,
		"desc": "+22 Жажда • x1.38 Скорость (22с)"
	},
	"soda": {
		"name": "ГАЗИРОВКА (ПАК)",
		"price": 30,
		"model": "res://assets/models/soda_pack.glb",
		"scale": 0.042,
		"thirst": 35.0,
		"hunger": 12.0,
		"hp": 5.0,
		"stamina": 0.35,
		"speed_boost": 1.0,
		"boost_sec": 0.0,
		"tipsy_sec": 0.0,
		"desc": "+35 Жажда • +12 Сытость"
	},
	"chocolate": {
		"name": "ШОКОЛАД HERSHEY'S",
		"price": 18,
		"model": "res://assets/models/hersheys_chocolate_bar.glb",
		"scale": 0.00022,
		"thirst": -4.0,
		"hunger": 42.0,
		"hp": 20.0,
		"stamina": 0.25,
		"speed_boost": 1.0,
		"boost_sec": 0.0,
		"tipsy_sec": 0.0,
		"desc": "+42 Сытость • +20 HP"
	},
	"beer": {
		"name": "ПИВО",
		"price": 20,
		"model": "res://assets/models/beer_bottle.glb",
		"scale": 1.0,
		"thirst": 30.0,
		"hunger": 5.0,
		"hp": 15.0,
		"stamina": 0.0,
		"speed_boost": 1.0,
		"boost_sec": 0.0,
		"tipsy_sec": 14.0,
		"desc": "+30 Жажда • +15 HP • Хмель (14с)"
	}
}

var fridge_items: Dictionary = {"water": 1}
var char_stats: Array[Dictionary] = [
	{"hunger": 82.0, "thirst": 78.0, "speed_boost": 1.0, "boost_timer": 0.0, "tipsy_timer": 0.0},
	{"hunger": 85.0, "thirst": 80.0, "speed_boost": 1.0, "boost_timer": 0.0, "tipsy_timer": 0.0},
]


var money: int = 2450
var game_minutes: float = 23.0 * 60.0 + 42.0
var collected_pickups: Array[String] = []

var next_scene_path: String = "res://scenes/LivingRoom.tscn"
var pending_crash_report: String = ""
var _stable_timer: float = 0.0
var _needs_ok_mark: bool = false

func _ready() -> void:
	load_game()
	apply_volume(master_volume)
	_check_previous_crash()
	set_stage("App:_ready")

func _check_previous_crash() -> void:
	var prev_stage := ""
	if FileAccess.file_exists(STAGE_PATH):
		var f := FileAccess.open(STAGE_PATH, FileAccess.READ)
		if f:
			prev_stage = f.get_as_text().strip_edges()
			f.close()
	var log_errs := _read_log_errors()
	if (prev_stage != "" and prev_stage != "OK") or log_errs != "":
		var parts: Array[String] = []
		if prev_stage != "" and prev_stage != "OK":
			parts.append("Последний этап перед вылетом: " + prev_stage)
		if log_errs != "":
			parts.append("Ошибки движка:\n" + log_errs)
		pending_crash_report = "\n\n".join(parts)

func _read_log_errors() -> String:
	if not FileAccess.file_exists(LOG_PATH):
		return ""
	var f := FileAccess.open(LOG_PATH, FileAccess.READ)
	if f == null:
		return ""
	var txt := f.get_as_text()
	f.close()
	var lines := txt.split("\n")
	var errs: Array[String] = []
	for i in range(lines.size()):
		var ln := lines[i].strip_edges()
		if "ERROR:" in ln or "SCRIPT ERROR:" in ln or "Parse Error" in ln or "Failed" in ln:
			errs.append(ln)
			if i + 1 < lines.size() and lines[i + 1].strip_edges() != "":
				errs.append("  " + lines[i + 1].strip_edges())
	if errs.size() > 12:
		errs = errs.slice(errs.size() - 12, errs.size())
	var tail := lines.slice(maxi(0, lines.size() - 8), lines.size())
	var tail_txt := "\n".join(tail).strip_edges()
	if errs.is_empty():
		return tail_txt
	return "\n".join(errs) + "\n--- Хвост лога ---\n" + tail_txt

func set_stage(stage: String) -> void:
	var f := FileAccess.open(STAGE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(stage)
		f.flush()
		f.close()
	_needs_ok_mark = (stage != "OK")
	_stable_timer = 0.0

func clear_crash_report() -> void:
	pending_crash_report = ""

func _process(delta: float) -> void:
	game_minutes += delta / 1.5
	if game_minutes >= 1440.0:
		game_minutes -= 1440.0
	if _needs_ok_mark:
		_stable_timer += delta
		if _stable_timer >= 2.0:
			set_stage("OK")
	for i in range(char_stats.size()):
		var st: Dictionary = char_stats[i]
		var bt: float = float(st["boost_timer"])
		if bt > 0.0:
			bt = maxf(0.0, bt - delta)
			st["boost_timer"] = bt
			if bt <= 0.0:
				st["speed_boost"] = 1.0
		var tt: float = float(st["tipsy_timer"])
		if tt > 0.0:
			st["tipsy_timer"] = maxf(0.0, tt - delta)
		if i == active_character:
			st["hunger"] = maxf(0.0, float(st["hunger"]) - delta * 0.14)
			st["thirst"] = maxf(0.0, float(st["thirst"]) - delta * 0.20)

func get_time_string() -> String:
	var total := int(game_minutes) % 1440
	var h := total / 60
	var m := total % 60
	return "%02d:%02d" % [h, m]

func advance_time(mins: float) -> void:
	game_minutes = fmod(game_minutes + mins, 1440.0)
	save_game()

func add_money(amount: int) -> void:
	money += amount
	emit_signal("money_changed", money, amount)
	save_game()

func spend_money(amount: int) -> bool:
	if money < amount:
		return false
	money -= amount
	emit_signal("money_changed", money, -amount)
	save_game()
	return true

func apply_volume(v: float) -> void:
	master_volume = clamp(v, 0.0, 1.0)
	var bus := AudioServer.get_bus_index("Master")
	if bus != -1:
		if master_volume <= 0.01:
			AudioServer.set_bus_mute(bus, true)
		else:
			AudioServer.set_bus_mute(bus, false)
			AudioServer.set_bus_volume_db(bus, linear_to_db(master_volume))

func buy_item(item_id: String) -> bool:
	if not ITEMS.has(item_id):
		return false
	var price: int = int(ITEMS[item_id]["price"])
	if not spend_money(price):
		return false
	fridge_items[item_id] = int(fridge_items.get(item_id, 0)) + 1
	emit_signal("fridge_changed")
	save_game()
	return true

func consume_from_fridge(char_idx: int, item_id: String) -> Dictionary:
	var cnt: int = int(fridge_items.get(item_id, 0))
	if cnt <= 0 or not ITEMS.has(item_id):
		return {}
	var ci: int = clampi(char_idx, 0, char_stats.size() - 1)
	fridge_items[item_id] = cnt - 1
	if int(fridge_items[item_id]) <= 0:
		fridge_items.erase(item_id)
	var it: Dictionary = ITEMS[item_id]
	var st: Dictionary = char_stats[ci]
	st["hunger"] = clampf(float(st["hunger"]) + float(it["hunger"]), 0.0, 100.0)
	st["thirst"] = clampf(float(st["thirst"]) + float(it["thirst"]), 0.0, 100.0)
	if float(it["boost_sec"]) > 0.0:
		st["speed_boost"] = float(it["speed_boost"])
		st["boost_timer"] = float(it["boost_sec"])
	if float(it["tipsy_sec"]) > 0.0:
		st["tipsy_timer"] = float(it["tipsy_sec"])
	emit_signal("fridge_changed")
	emit_signal("stats_changed", ci)
	save_game()
	return it

func get_speed_mult(char_idx: int) -> float:
	var ci: int = clampi(char_idx, 0, char_stats.size() - 1)
	var st: Dictionary = char_stats[ci]
	if float(st["boost_timer"]) > 0.0:
		return float(st["speed_boost"])
	return 1.0

func get_tipsy_timer(char_idx: int) -> float:
	var ci: int = clampi(char_idx, 0, char_stats.size() - 1)
	return float(char_stats[ci]["tipsy_timer"])

func save_game() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("player", "money", money)
	cfg.set_value("player", "game_minutes", game_minutes)
	cfg.set_value("player", "pickups", collected_pickups)
	cfg.set_value("player", "fridge_items", fridge_items)
	cfg.set_value("settings", "volume", master_volume)
	cfg.set_value("settings", "sensitivity", cam_sensitivity)
	cfg.save(SAVE_PATH)

func load_game() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		money = int(cfg.get_value("player", "money", 2450))
		game_minutes = float(cfg.get_value("player", "game_minutes", 23.0 * 60.0 + 42.0))
		var p = cfg.get_value("player", "pickups", [])
		if p is Array:
			collected_pickups.clear()
			for item in p:
				collected_pickups.append(str(item))
		master_volume = float(cfg.get_value("settings", "volume", 0.85))
		cam_sensitivity = float(cfg.get_value("settings", "sensitivity", 1.0))
		var fi = cfg.get_value("player", "fridge_items", {"water": 1})
		if fi is Dictionary:
			fridge_items = fi.duplicate()
