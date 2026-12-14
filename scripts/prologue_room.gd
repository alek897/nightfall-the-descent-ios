extends Node3D

@onready var room_holder: Node3D = $RoomMeshHolder
@onready var player: PlayerController = $Player

func _ready() -> void:
	var r_scene: PackedScene = load("res://assets/models/village_room.glb")
	if r_scene:
		var r := r_scene.instantiate()
		r.scale = Vector3.ONE * 0.78
		room_holder.add_child(r)
		GameManager.add_static_collisions_recursive(r)

func _on_interact_pressed() -> void:
	if not GameManager.has_uniform:
		GameManager.has_uniform = true
		GameManager.play_sfx("pickup.wav", -4.0)
	elif not GameManager.has_gear:
		GameManager.has_gear = true
		GameManager.play_sfx("pickup.wav", -4.0)
	else:
		GameManager.play_sfx("car_door.wav", -4.0)
		GameManager.reset_run(1)
		get_tree().change_scene_to_file("res://scenes/ForestLevel.tscn")
