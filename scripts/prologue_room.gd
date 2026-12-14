extends Node3D

@onready var room_holder: Node3D = $RoomMeshHolder
@onready var player: PlayerController = $Player

func _ready() -> void:
	var r_scene: PackedScene = load("res://assets/models/village_room.glb")
	if r_scene:
		var r := r_scene.instantiate()
		r.scale = Vector3.ONE * 0.78
		r.position = Vector3(2.65, -5.88, -0.45)
		room_holder.add_child(r)
		GameManager.add_static_collisions_recursive(r, false)
	call_deferred("_snap_player")

func _snap_player() -> void:
	if player == null:
		return
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(0.0, 2.5, 0.8), Vector3(0.0, -2.0, 0.8))
	q.exclude = [player]
	var hit := space.intersect_ray(q)
	if hit:
		player.global_position = Vector3(0.0, hit.position.y + 0.05, 0.8)
	else:
		player.global_position = Vector3(0.0, 0.05, 0.8)

func _on_interact_pressed() -> void:
	if not GameManager.has_uniform:
		GameManager.has_uniform = true
		player.dress_timer = 1.0
		player.rebuild_uniform_rig()
		GameManager.play_sfx("pickup.wav", -4.0)
	elif not GameManager.has_gear:
		GameManager.has_gear = true
		player.pickup_timer = 1.3
		GameManager.play_sfx("pickup.wav", -4.0)
	else:
		GameManager.play_sfx("car_door.wav", -4.0)
		GameManager.reset_run(1)
		get_tree().change_scene_to_file("res://scenes/ForestLevel.tscn")
