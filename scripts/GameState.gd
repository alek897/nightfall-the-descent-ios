extends Node

## Глобальный синглтон состояния игры KINGCRAFT (Autoload: GameState).
## Хранит выбранный режим, активный мир и список пользовательских миров.

enum GameMode {
	SURVIVAL,
	APOCALYPSE,
	CREATIVE,
}

enum WorldId {
	KINGDOM,
	WASTELAND,
	CUSTOM,
}

const SAVE_PATH: String = "user://gamestate.cfg"

const SCENE_MAIN_MENU: String = "res://scenes/MainMenu.tscn"
const SCENE_WORLD_SELECT: String = "res://scenes/WorldSelectMenu.tscn"
const SCENE_LOADING_KINGDOM: String = "res://scenes/LoadingScreen.tscn"
const SCENE_WASTELAND: String = "res://scenes/WastelandWorld.tscn"
const SCENE_STORY_CUTSCENE: String = "res://scenes/Cutscene.tscn"

signal state_changed()

var selected_mode: GameMode = GameMode.SURVIVAL
var selected_world: WorldId = WorldId.WASTELAND
var selected_world_name: String = "ЗОНА-01 (ПУСТОШЬ)"
var play_wasteland_intro: bool = true
var custom_worlds: Array[Dictionary] = []

# Параметры выживания для пустоши (Зона-01)
var radiation_level: float = 0.0
var is_cutscene_active: bool = false


func _ready() -> void:
	load_state()


func set_mode(mode: GameMode) -> void:
	selected_mode = mode
	save_state()
	state_changed.emit()


func set_world(world_id: WorldId, world_name: String = "") -> void:
	selected_world = world_id
	if not world_name.is_empty():
		selected_world_name = world_name
	elif world_id == WorldId.KINGDOM:
		selected_world_name = "КОРОЛЕВСТВО KINGKRAFT"
	elif world_id == WorldId.WASTELAND:
		selected_world_name = "ЗОНА-01 (ПУСТОШЬ)"
	play_wasteland_intro = (world_id == WorldId.WASTELAND)
	save_state()
	state_changed.emit()


func create_custom_world(world_name: String, mode: GameMode) -> void:
	var clean_name: String = world_name.strip_edges()
	if clean_name.is_empty():
		clean_name = "Новый мир %d" % (custom_worlds.size() + 1)
	var entry: Dictionary = {
		"name": clean_name,
		"mode": int(mode),
		"world_type": int(WorldId.KINGDOM),
		"created": Time.get_datetime_string_from_system(false, true),
		"day": 1,
	}
	custom_worlds.append(entry)
	selected_mode = mode
	selected_world = WorldId.CUSTOM
	selected_world_name = clean_name
	play_wasteland_intro = false
	save_state()
	state_changed.emit()


func is_wasteland() -> bool:
	return selected_world == WorldId.WASTELAND


func get_mode_display_name(mode: GameMode = selected_mode) -> String:
	match mode:
		GameMode.SURVIVAL:
			return "Выживание"
		GameMode.APOCALYPSE:
			return "Апокалипсис (Пустошь)"
		GameMode.CREATIVE:
			return "Творчество"
	return "Выживание"


func get_target_scene_path() -> String:
	if selected_world == WorldId.WASTELAND:
		if play_wasteland_intro and ResourceLoader.exists(SCENE_STORY_CUTSCENE):
			return SCENE_STORY_CUTSCENE
		return SCENE_WASTELAND
	# Для обычного мира «Королевство KINGKRAFT» и новых миров — стандартная загрузка без изменения графики
	return SCENE_LOADING_KINGDOM


func save_state() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("selection", "mode", int(selected_mode))
	cfg.set_value("selection", "world", int(selected_world))
	cfg.set_value("selection", "world_name", selected_world_name)
	cfg.set_value("selection", "play_wasteland_intro", play_wasteland_intro)
	cfg.set_value("worlds", "custom_list", custom_worlds)
	cfg.save(SAVE_PATH)


func load_state() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	selected_mode = int(cfg.get_value("selection", "mode", int(GameMode.SURVIVAL))) as GameMode
	selected_world = int(cfg.get_value("selection", "world", int(WorldId.WASTELAND))) as WorldId
	selected_world_name = str(cfg.get_value("selection", "world_name", "ЗОНА-01 (ПУСТОШЬ)"))
	play_wasteland_intro = bool(cfg.get_value("selection", "play_wasteland_intro", true))
	var saved_list: Variant = cfg.get_value("worlds", "custom_list", [])
	custom_worlds.clear()
	if saved_list is Array:
		for item in saved_list:
			if item is Dictionary:
				custom_worlds.append(item)
