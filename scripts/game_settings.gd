extends Node

signal money_changed(new_amount: int, delta: int)

const SAVE_PATH := "user://nyc_save.cfg"
const STAGE_PATH := "user://crash_stage.txt"
const LOG_PATH := "user://logs/godot.log"

var master_volume: float = 0.85
var cam_sensitivity: float = 1.0
var quality_high: bool = true
var girl_outfit_idx: int = 0
var active_character: int = 0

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
