extends Node

## Central autoload coordinator for the in-game iPhone OS system.
## Unifies PhoneSaveSystem, PhoneNotificationManager, live player activity tracking
## (steps & distance walked), timer/stopwatch, and installed apps state.

signal app_install_changed(app_id: String, installed: bool)
signal timer_finished()

var save_sys: PhoneSaveSystem = null
var notif_mgr: PhoneNotificationManager = null

# Live stopwatch & timer
var stopwatch_running: bool = false
var stopwatch_secs: float = 0.0
var countdown_running: bool = false
var countdown_secs: float = 0.0

# Live player activity tracking
var _last_player_pos: Vector3 = Vector3.ZERO
var _has_last_pos: bool = false
var _dist_accum: float = 0.0
var _save_timer: float = 0.0

func _ready() -> void:
	save_sys = PhoneSaveSystem.new()
	save_sys.name = "PhoneSaveSystem"
	add_child(save_sys)

	notif_mgr = PhoneNotificationManager.new()
	notif_mgr.name = "PhoneNotificationManager"
	add_child(notif_mgr)

	# Seed initial authentic NYC notifications
	notif_mgr.push("Ширли", "Зацени телик над камином и напиши мне 😉", "telegram", "shirley")
	notif_mgr.push("NYC Weather", "Система динамической погоды активна", "weather", "")

func is_app_installed(app_id: String) -> bool:
	var optional := ["wallet", "health", "compass", "voicememos", "files"]
	if app_id not in optional:
		return true
	var arr: Array = save_sys.data.get("installed_apps", optional)
	return app_id in arr

func toggle_app_installed(app_id: String) -> bool:
	var arr: Array = save_sys.data.get("installed_apps", [])
	var installed: bool = false
	if app_id in arr:
		arr.erase(app_id)
		installed = false
	else:
		arr.append(app_id)
		installed = true
	save_sys.data["installed_apps"] = arr
	save_sys.save_state()
	emit_signal("app_install_changed", app_id, installed)
	return installed

func record_wallet_tx(label: String, amount: int) -> void:
	var hist: Array = save_sys.data.get("wallet_history", [])
	hist.push_front({"label": label, "amount": amount, "time": GameSettings.get_time_string()})
	if hist.size() > 12:
		hist.pop_back()
	save_sys.data["wallet_history"] = hist
	save_sys.save_state()

func get_steps() -> int:
	return int(save_sys.data.get("stats", {}).get("steps", 0))

func get_distance_m() -> float:
	return float(save_sys.data.get("stats", {}).get("distance_m", 0.0))

func _process(delta: float) -> void:
	if stopwatch_running:
		stopwatch_secs += delta
	if countdown_running:
		countdown_secs -= delta
		if countdown_secs <= 0.0:
			countdown_secs = 0.0
			countdown_running = false
			if notif_mgr != null:
				notif_mgr.push("Таймер", "Время вышло!", "clock", "")
			emit_signal("timer_finished")

	# Track real player walking distance & step count across scenes
	var sc := get_tree().current_scene
	if sc != null:
		var j := sc.find_child("Jason", true, false)
		if j is Node3D:
			var p: Vector3 = (j as Node3D).global_position
			if _has_last_pos:
				var d: float = Vector2(p.x - _last_player_pos.x, p.z - _last_player_pos.z).length()
				if d > 0.02 and d < 3.0: # ignore teleports/scene switches
					var stats: Dictionary = save_sys.data.get("stats", {"steps": 0, "distance_m": 0.0})
					stats["distance_m"] = float(stats.get("distance_m", 0.0)) + d
					_dist_accum += d
					if _dist_accum >= 0.72:
						var add_steps: int = int(floor(_dist_accum / 0.72))
						stats["steps"] = int(stats.get("steps", 0)) + add_steps
						_dist_accum -= float(add_steps) * 0.72
					save_sys.data["stats"] = stats
			_last_player_pos = p
			_has_last_pos = true

	_save_timer += delta
	if _save_timer >= 20.0:
		_save_timer = 0.0
		if save_sys != null:
			save_sys.save_state()
