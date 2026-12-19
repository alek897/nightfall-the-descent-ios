extends Node

signal settings_changed

const CFG_PATH := "user://settings.cfg"

var master_volume: float = 0.85
var music_volume: float = 0.72
var sfx_volume: float = 0.88
var graphics_preset: int = 1  # 0=Performance (iPhone 11/12), 1=Balanced (13/14), 2=High
var target_fps: int = 60
var rain_enabled: bool = true
var grain_enabled: bool = true
var language: String = "en"   # "en" or "ru"

func _ready() -> void:
    load_settings()
    apply_settings()

func load_settings() -> void:
    var cfg := ConfigFile.new()
    if cfg.load(CFG_PATH) == OK:
        master_volume = float(cfg.get_value("audio", "master_volume", master_volume))
        music_volume = float(cfg.get_value("audio", "music_volume", music_volume))
        sfx_volume = float(cfg.get_value("audio", "sfx_volume", sfx_volume))
        graphics_preset = int(cfg.get_value("graphics", "preset", graphics_preset))
        target_fps = int(cfg.get_value("graphics", "target_fps", target_fps))
        rain_enabled = bool(cfg.get_value("graphics", "rain_enabled", rain_enabled))
        grain_enabled = bool(cfg.get_value("graphics", "grain_enabled", grain_enabled))
        language = str(cfg.get_value("general", "language", language))

func save_settings() -> void:
    var cfg := ConfigFile.new()
    cfg.set_value("audio", "master_volume", master_volume)
    cfg.set_value("audio", "music_volume", music_volume)
    cfg.set_value("audio", "sfx_volume", sfx_volume)
    cfg.set_value("graphics", "preset", graphics_preset)
    cfg.set_value("graphics", "target_fps", target_fps)
    cfg.set_value("graphics", "rain_enabled", rain_enabled)
    cfg.set_value("graphics", "grain_enabled", grain_enabled)
    cfg.set_value("general", "language", language)
    cfg.save(CFG_PATH)
    apply_settings()

func apply_settings() -> void:
    Engine.max_fps = target_fps
    var master_idx := AudioServer.get_bus_index("Master")
    if master_idx >= 0:
        AudioServer.set_bus_volume_db(master_idx, linear_to_db(max(master_volume, 0.001)))
        AudioServer.set_bus_mute(master_idx, master_volume <= 0.001)
    emit_signal("settings_changed")
