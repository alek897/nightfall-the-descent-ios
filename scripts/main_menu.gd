extends Control

func _on_start_prologue_pressed() -> void:
	GameManager.play_sfx("pickup.wav", -6.0)
	GameManager.reset_run(0)
	get_tree().change_scene_to_file("res://scenes/PrologueRoom.tscn")

func _on_start_forest_pressed() -> void:
	GameManager.play_sfx("pickup.wav", -6.0)
	GameManager.reset_run(1)
	get_tree().change_scene_to_file("res://scenes/ForestLevel.tscn")
