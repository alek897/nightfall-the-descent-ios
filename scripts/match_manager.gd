extends Node3D

var _player: PlayerFPS
var _hud: HudSO2
var _time_left: float = 300.0
var _ct_score: int = 0
var _t_score: int = 0

var _ct_spawns: Array[Vector3] = [
	Vector3(-20.0, 0.35, -25.0),
	Vector3(-20.0, 0.35, -30.0),
	Vector3(-15.0, 0.35, -30.0),
	Vector3(-15.0, 0.25, -20.0),
]
var _t_spawns: Array[Vector3] = [
	Vector3(20.0, 0.25, -15.0),
	Vector3(20.0, 0.25, -10.0),
	Vector3(20.0, 0.25, -5.0),
	Vector3(15.0, 0.25, 0.0),
]
var _patrol_points: Array[Vector3] = [
	Vector3(0.0, 0.25, -20.0),
	Vector3(-5.0, 0.25, -25.0),
	Vector3(5.0, 0.25, -15.0),
	Vector3(10.0, 0.25, -15.0),
	Vector3(15.0, 0.45, -5.0),
]

const CT_NAMES: Array[String] = ["Archie", "Ghost", "Viper", "Specter"]
const T_NAMES: Array[String] = ["Zone9", "Kobra", "Reaper", "Vandal"]

func _ready() -> void:
	GameState.reset_match_stats()
	_time_left = float(GameState.match_duration_sec)

	_hud = HudSO2.new()
	add_child(_hud)
	_hud.pause_to_menu.connect(func():
		get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
	)

	# Spawn Player
	_player = PlayerFPS.new()
	_player.add_to_group("combatants")
	var p_spawns: Array[Vector3] = _ct_spawns if GameState.player_team == "CT" else _t_spawns
	var p_yaw: float = -2.35 if GameState.player_team == "CT" else 0.78
	add_child(_player)
	_player.global_position = p_spawns[0]
	_player.rotation.y = p_yaw
	_player.bind_hud(_hud)
	_player.player_died.connect(_on_player_died)
	_player.kill_scored.connect(_on_player_kill)

	# Spawn CT Bots
	var ct_count: int = GameState.ct_bots - (1 if GameState.player_team == "CT" else 0)
	for i in range(maxi(ct_count, 1)):
		_spawn_bot("CT", CT_NAMES[i % CT_NAMES.size()], _ct_spawns[(i + 1) % _ct_spawns.size()])

	# Spawn T Bots
	var t_count: int = GameState.t_bots - (1 if GameState.player_team == "T" else 0)
	for i in range(maxi(t_count, 1)):
		_spawn_bot("T", T_NAMES[i % T_NAMES.size()], _t_spawns[(i + 1) % _t_spawns.size()])

func _spawn_bot(b_team: String, b_name: String, pos: Vector3) -> void:
	var bot := BotAI.new()
	bot.team = b_team
	bot.bot_name = b_name
	bot.waypoints = _patrol_points.duplicate()
	bot.add_to_group("combatants")
	add_child(bot)
	bot.global_position = pos
	bot.bot_killed.connect(_on_bot_killed)

func _process(delta: float) -> void:
	if _time_left > 0.0:
		_time_left = maxf(0.0, _time_left - delta)
		_hud.update_scores(_ct_score, _t_score, int(_time_left))

	if is_instance_valid(_player):
		var dots: Array[Dictionary] = []
		for node in get_tree().get_nodes_in_group("combatants"):
			if node is BotAI:
				var b: BotAI = node as BotAI
				if not b.is_dead:
					dots.append({"pos": b.global_position, "team": b.team})
		_hud.update_minimap(_player.global_position, _player.rotation.y, _player.team, dots)

func _on_player_kill(victim_name: String, victim_team: String, is_headshot: bool) -> void:
	GameState.player_kills += 1
	if GameState.player_team == "CT":
		_ct_score += 1
	else:
		_t_score += 1
	_hud.add_killfeed(_player.player_name, _player.team, victim_name, victim_team, is_headshot)

func _on_player_died(killer_name: String, killer_team: String, is_headshot: bool) -> void:
	GameState.player_deaths += 1
	if killer_team == "CT":
		_ct_score += 1
	else:
		_t_score += 1
	_hud.add_killfeed(killer_name, killer_team, _player.player_name, _player.team, is_headshot)
	get_tree().create_timer(3.0).timeout.connect(func():
		if is_instance_valid(_player):
			var sp: Array[Vector3] = _ct_spawns if _player.team == "CT" else _t_spawns
			_player.respawn_at(sp[randi() % sp.size()], -2.35 if _player.team == "CT" else 0.78)
	)

func _on_bot_killed(killer_name: String, killer_team: String, victim_name: String, victim_team: String, is_headshot: bool) -> void:
	if killer_team == "CT":
		_ct_score += 1
	else:
		_t_score += 1
	if killer_name != _player.player_name:
		_hud.add_killfeed(killer_name, killer_team, victim_name, victim_team, is_headshot)

	# Respawn dead bot after 3.5s
	for node in get_tree().get_nodes_in_group("combatants"):
		if node is BotAI:
			var b: BotAI = node as BotAI
			if b.is_dead and b.bot_name == victim_name:
				get_tree().create_timer(3.5).timeout.connect(func():
					if is_instance_valid(b):
						var sp: Array[Vector3] = _ct_spawns if b.team == "CT" else _t_spawns
						b.respawn_at(sp[randi() % sp.size()])
				)
				break
