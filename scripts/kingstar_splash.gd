extends Control

@onready var box: Control = $CenterBox

func _ready() -> void:
	Engine.max_fps = 60
	box.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(box, "modulate:a", 1.0, 0.7)
	tw.tween_interval(1.0)
	tw.tween_property(box, "modulate:a", 0.0, 0.55)
	tw.tween_callback(func(): get_tree().change_scene_to_file("res://scenes/LivingRoom.tscn"))
