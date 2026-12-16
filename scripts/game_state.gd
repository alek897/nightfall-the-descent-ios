extends Node

const SAVE_PATH: String = "user://profile.cfg"

const AVATAR_PATHS: Array[String] = [
	"res://assets/menu/avatar_1.jpg",
	"res://assets/icons/avatar_cs2.jpg",
	"res://assets/menu/avatar_2.jpg",
	"res://assets/menu/avatar_3.jpg",
	"res://assets/menu/avatar_4.jpg",
	"res://assets/menu/avatar_5.jpg",
	"res://assets/menu/clan_logo.jpg",
]

var player_name: String = "Luc"
var clan_tag: String = "[RGGQD]"
var avatar_index: int = 0
var player_team: String = "CT" # "CT" or "T"
var look_sensitivity: float = 1.15
var sound_volume: float = 1.0
var viewmodel_classic: bool = true
var hud_mode: int = 0 # 0: Включен, 1: Только киллфид, 2: Отключен
var region_name: String = "Швеция, Стокгольм"
var lang_name: String = "Русский"

var silver_coins: int = 6
var gold_coins: float = 6.07
var selected_mode: String = "Командный Бой"
var selected_map: String = "SandYards"
var public_game: bool = true

var equipped_skin: String = "M4 \"Samurai\""
var equipped_knife: String = "Sting \"Arcane Surge\""
var equipped_gloves: String = "Gloves \"Spray\""

var ct_bots: int = 4
var t_bots: int = 4
var match_duration_sec: int = 300

var player_kills: int = 0
var player_deaths: int = 0

func _ready() -> void:
	load_profile()

func get_avatar_path() -> String:
	var idx: int = clampi(avatar_index, 0, AVATAR_PATHS.size() - 1)
	return AVATAR_PATHS[idx]

func load_profile() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		player_name = str(cfg.get_value("profile", "player_name", "Luc"))
		if player_name.strip_edges().is_empty():
			player_name = "Luc"
		avatar_index = clampi(int(cfg.get_value("profile", "avatar_index", 0)), 0, AVATAR_PATHS.size() - 1)
		player_team = str(cfg.get_value("profile", "player_team", "CT"))
		look_sensitivity = float(cfg.get_value("settings", "look_sensitivity", 1.15))
		sound_volume = float(cfg.get_value("settings", "sound_volume", 1.0))
		viewmodel_classic = bool(cfg.get_value("settings", "viewmodel_classic", true))
		hud_mode = int(cfg.get_value("settings", "hud_mode", 0))
		selected_mode = str(cfg.get_value("match", "selected_mode", "Командный Бой"))
		selected_map = str(cfg.get_value("match", "selected_map", "SandYards"))

func save_profile() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("profile", "player_name", player_name)
	cfg.set_value("profile", "avatar_index", avatar_index)
	cfg.set_value("profile", "player_team", player_team)
	cfg.set_value("settings", "look_sensitivity", look_sensitivity)
	cfg.set_value("settings", "sound_volume", sound_volume)
	cfg.set_value("settings", "viewmodel_classic", viewmodel_classic)
	cfg.set_value("settings", "hud_mode", hud_mode)
	cfg.set_value("match", "selected_mode", selected_mode)
	cfg.set_value("match", "selected_map", selected_map)
	cfg.save(SAVE_PATH)

func reset_match_stats() -> void:
	player_kills = 0
	player_deaths = 0
