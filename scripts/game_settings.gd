extends Node

signal money_changed(new_amount: int, delta: int)

const SAVE_PATH := "user://nyc_save.cfg"

var master_volume: float = 0.85
var cam_sensitivity: float = 1.0
var quality_high: bool = true

var money: int = 2450
var game_minutes: float = 23.0 * 60.0 + 42.0 # Starts at 23:42
var collected_pickups: Array[String] = []

func _ready() -> void:
	load_game()
	apply_volume(master_volume)

func _process(delta: float) -> void:
	# Real GTA 5 pace: 1 in-game minute = 1.5 real seconds
	game_minutes += delta / 1.5
	if game_minutes >= 1440.0:
		game_minutes -= 1440.0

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

func save_game() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("player", "money", money)
	cfg.set_value("player", "game_minutes", game_minutes)
	cfg.set_value("player", "pickups", collected_pickups)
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
