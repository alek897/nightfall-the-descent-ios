extends Node

const SAVE_PATH := "user://saves.cfg"

var selected_campaign: String = "Leon S. Kennedy [1st Run]"
var selected_difficulty: String = "Standard"
var selected_costume_leon: String = "R.P.D."
var selected_costume_claire: String = "Jacket"
var pending_load_target: String = "res://scenes/main_menu.tscn"
var pending_load_label: String = "Raccoon City — Gas Station"

# Each slot: { "exists": bool, "character": String, "location": String, "time": String, "difficulty": String }
var slots: Array[Dictionary] = []

func _ready() -> void:
    load_all_slots()

func load_all_slots() -> void:
    slots.clear()
    var cfg := ConfigFile.new()
    var loaded := cfg.load(SAVE_PATH) == OK
    for i in range(3):
        var key := "slot_%d" % i
        if loaded and cfg.has_section(key):
            slots.append({
                "exists": bool(cfg.get_value(key, "exists", false)),
                "character": str(cfg.get_value(key, "character", "Leon S. Kennedy")),
                "location": str(cfg.get_value(key, "location", "Gas Station")),
                "time": str(cfg.get_value(key, "time", "00:08:42")),
                "difficulty": str(cfg.get_value(key, "difficulty", "Standard")),
            })
        elif i == 0 and not loaded:
            # Demo slot so Continue & Load Game work immediately on first launch
            slots.append({
                "exists": true,
                "character": "Leon S. Kennedy",
                "location": "Main Hall (R.P.D.)",
                "time": "00:14:27",
                "difficulty": "Standard",
            })
        else:
            slots.append({"exists": false, "character": "", "location": "", "time": "", "difficulty": ""})
    if loaded:
        selected_costume_leon = str(cfg.get_value("costumes", "leon", selected_costume_leon))
        selected_costume_claire = str(cfg.get_value("costumes", "claire", selected_costume_claire))
    else:
        persist()

func persist() -> void:
    var cfg := ConfigFile.new()
    for i in range(slots.size()):
        var key := "slot_%d" % i
        var s := slots[i]
        cfg.set_value(key, "exists", s.get("exists", false))
        cfg.set_value(key, "character", s.get("character", ""))
        cfg.set_value(key, "location", s.get("location", ""))
        cfg.set_value(key, "time", s.get("time", ""))
        cfg.set_value(key, "difficulty", s.get("difficulty", ""))
    cfg.set_value("costumes", "leon", selected_costume_leon)
    cfg.set_value("costumes", "claire", selected_costume_claire)
    cfg.save(SAVE_PATH)

func has_any_save() -> bool:
    for s in slots:
        if s.get("exists", false):
            return true
    return false

func get_latest_save() -> Dictionary:
    for s in slots:
        if s.get("exists", false):
            return s
    return {}

func create_new_save(campaign: String, difficulty: String) -> void:
    selected_campaign = campaign
    selected_difficulty = difficulty
    var char_name := "Leon S. Kennedy" if campaign.begins_with("Leon") else "Claire Redfield"
    slots[0] = {
        "exists": true,
        "character": char_name,
        "location": "MIZOIL Gas Station",
        "time": "00:00:00",
        "difficulty": difficulty,
    }
    persist()

func delete_slot(idx: int) -> void:
    if idx >= 0 and idx < slots.size():
        slots[idx] = {"exists": false, "character": "", "location": "", "time": "", "difficulty": ""}
        persist()
