extends Node

## Autoload singleton WantedSystem for New York Crimes (Godot 4.3, Stage 4 + VoiceManager integration).
## Manages crime points, 1-5 Wanted stars, witness reporting timer (5s),
## last-known-position search zone, escape countdown, surrender/arrest, and death reset.

signal stars_changed(stars: int, is_searching: bool)
signal search_zone_updated(pos: Vector3, active: bool)
signal arrest_triggered(fine: int)
signal wanted_cleared()

var config: PoliceConfig = null
var crime_points: int = 0
var stars: int = 0
var is_searching: bool = false
var last_known_pos: Vector3 = Vector3.ZERO
var escape_remaining: float = 0.0
var witness_timer: float = 0.0
var _pending_witness_crime: int = 0
var _pending_witness_pos: Vector3 = Vector3.ZERO
var _last_seen_elapsed: float = 0.0
var _arrest_hold: float = 0.0
var _halved_escape: bool = false

func _ready() -> void:
	config = PoliceConfig.new()

func _voice(line_id: String, force: bool = false) -> void:
	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null and vm.has_method("play_line"):
		vm.play_line(line_id, "global", force)

func _stars_for_points(pts: int) -> int:
	var s := 0
	for i in range(config.star_thresholds.size()):
		if pts >= int(config.star_thresholds[i]):
			s = i + 1
	return clampi(s, 0, 5)

func set_stars(level: int) -> void:
	var prev := stars
	var clamped := clampi(level, 0, 5)
	stars = clamped
	if clamped == 0:
		crime_points = 0
		is_searching = false
		escape_remaining = 0.0
		_arrest_hold = 0.0
		emit_signal("search_zone_updated", Vector3.ZERO, false)
		emit_signal("stars_changed", 0, false)
		emit_signal("wanted_cleared")
		return
	crime_points = int(config.star_thresholds[clamped - 1])
	is_searching = false
	_halved_escape = false
	escape_remaining = float(config.escape_times_s[clamped - 1])
	_last_seen_elapsed = 0.0
	emit_signal("stars_changed", stars, is_searching)
	if clamped > prev:
		_announce_escalation(prev, clamped)

func _announce_escalation(prev: int, cur: int) -> void:
	if cur >= 4 and prev < 4:
		_voice("swat_deploy")
	elif cur == 3 and prev < 3:
		_voice("car_ram")
	elif cur == 2 and prev < 2:
		_voice("backup_unit")
	elif cur == 1 and prev == 0:
		_voice("spot_suspect")

func report_crime(kind: String, pos: Vector3, seen_by_cop: bool, has_witness: bool = true) -> void:
	var pts := 0
	match kind:
		"hit_civilian": pts = config.pts_hit_civilian
		"steal_car": pts = config.pts_steal_car
		"gunshot_city": pts = config.pts_gunshot_city
		"hit_cop": pts = config.pts_hit_cop
		"kill_civilian": pts = config.pts_kill_civilian
		"kill_cop": pts = config.pts_kill_cop
		_: pts = 10

	if seen_by_cop:
		_apply_crime_points(pts, pos)
	elif has_witness:
		_pending_witness_crime += pts
		_pending_witness_pos = pos
		if witness_timer <= 0.0:
			witness_timer = config.witness_call_time_s
			_voice("witness_call")

func stop_witness() -> void:
	witness_timer = 0.0
	_pending_witness_crime = 0

func _apply_crime_points(pts: int, pos: Vector3) -> void:
	var prev := stars
	crime_points += pts
	last_known_pos = pos
	_last_seen_elapsed = 0.0
	is_searching = false
	var new_stars := maxi(stars, _stars_for_points(crime_points))
	stars = clampi(new_stars, 0, 5)
	if stars > 0:
		escape_remaining = float(config.escape_times_s[stars - 1]) * (0.5 if _halved_escape else 1.0)
	emit_signal("search_zone_updated", last_known_pos, false)
	emit_signal("stars_changed", stars, is_searching)
	if stars > prev:
		_announce_escalation(prev, stars)

func notify_player_seen(pos: Vector3) -> void:
	if stars <= 0:
		return
	last_known_pos = pos
	_last_seen_elapsed = 0.0
	if is_searching:
		is_searching = false
		emit_signal("stars_changed", stars, false)
	escape_remaining = float(config.escape_times_s[stars - 1]) * (0.5 if _halved_escape else 1.0)
	emit_signal("search_zone_updated", last_known_pos, false)

func halve_escape_timer() -> void:
	if stars > 0 and is_searching and not _halved_escape:
		_halved_escape = true
		escape_remaining *= 0.5

func can_surrender() -> bool:
	return stars == 1 or stars == 2

func surrender() -> void:
	if not can_surrender():
		return
	var fine := stars * config.arrest_fine_per_star
	GameSettings.money = maxi(0, GameSettings.money - fine)
	_voice("arrest_done", true)
	emit_signal("arrest_triggered", fine)
	set_stars(0)

func report_player_wasted() -> void:
	if stars > 0:
		_voice("player_wasted", true)
	set_stars(0)

func tick_arrest_hold(delta: float, cop_near: bool) -> void:
	if not can_surrender() or not cop_near:
		_arrest_hold = maxf(0.0, _arrest_hold - delta)
		return
	_arrest_hold += delta
	if _arrest_hold >= config.arrest_hold_time_s:
		_arrest_hold = 0.0
		surrender()

func _process(delta: float) -> void:
	if witness_timer > 0.0:
		witness_timer -= delta
		if witness_timer <= 0.0 and _pending_witness_crime > 0:
			var p := _pending_witness_crime
			_pending_witness_crime = 0
			_apply_crime_points(p, _pending_witness_pos)

	if stars <= 0:
		return

	_last_seen_elapsed += delta
	if _last_seen_elapsed >= 3.0 and not is_searching:
		is_searching = true
		_voice("search_area")
		emit_signal("stars_changed", stars, true)
		emit_signal("search_zone_updated", last_known_pos, true)

	if is_searching:
		escape_remaining -= delta
		if escape_remaining <= 0.0:
			_voice("escaped", true)
			set_stars(0)
