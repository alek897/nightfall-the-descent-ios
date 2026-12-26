extends Node

const SETTINGS_PATH := "user://settings.cfg"

var sensitivity: float = 0.25
var fov: float = 75.0
var master_volume: float = 0.8
var fps_limit: int = 60
var bot_difficulty: int = 1 # 0 = Easy, 1 = Medium, 2 = Hard
var bot_count: int = 5
var selected_map: String = "Sandstone"
var selected_mode: String = "TDM"


func _ready() -> void:
	load_settings()
	apply_settings()


func apply_settings() -> void:
	Engine.max_fps = fps_limit
	var bus_idx := AudioServer.get_bus_index("Master")
	if bus_idx >= 0:
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(maxf(master_volume, 0.0001)))


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "sensitivity", sensitivity)
	cfg.set_value("video", "fov", fov)
	cfg.set_value("video", "fps_limit", fps_limit)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("match", "bot_difficulty", bot_difficulty)
	cfg.set_value("match", "bot_count", bot_count)
	cfg.set_value("match", "selected_map", selected_map)
	cfg.set_value("match", "selected_mode", selected_mode)
	cfg.save(SETTINGS_PATH)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	sensitivity = float(cfg.get_value("controls", "sensitivity", sensitivity))
	fov = float(cfg.get_value("video", "fov", fov))
	fps_limit = int(cfg.get_value("video", "fps_limit", fps_limit))
	master_volume = float(cfg.get_value("audio", "master_volume", master_volume))
	bot_difficulty = int(cfg.get_value("match", "bot_difficulty", bot_difficulty))
	bot_count = int(cfg.get_value("match", "bot_count", bot_count))
	selected_map = str(cfg.get_value("match", "selected_map", selected_map))
	selected_mode = str(cfg.get_value("match", "selected_mode", selected_mode))
