extends Node

var player_team: String = "CT" # "CT" or "T"
var selected_map: String = "SandYards"
var ct_bots: int = 3
var t_bots: int = 4
var look_sensitivity: float = 0.24
var match_duration_sec: int = 300

var player_kills: int = 0
var player_deaths: int = 0
var ct_score: int = 0
var t_score: int = 0

func reset_match_stats() -> void:
	player_kills = 0
	player_deaths = 0
	ct_score = 0
	t_score = 0

func get_map_scene_path() -> String:
	if selected_map == "TrainingOutside":
		return "res://scenes/SandYards.tscn"
	return "res://scenes/SandYards.tscn"
