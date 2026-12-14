extends Node3D

@onready var forest_holder: Node3D = $ForestMeshHolder
@onready var player: Node3D = $Player
@onready var car: Node3D = $PoliceCar
@onready var stranger: Node3D = $Stranger
@onready var amb_wind: AudioStreamPlayer = $AmbientWind
@onready var amb_forest: AudioStreamPlayer = $AmbientForest

func _ready() -> void:
	var f_scene: PackedScene = load("res://assets/models/forest.glb")
	if f_scene:
		var f := f_scene.instantiate()
		f.position = Vector3(-3.2, -3.15, -48.0)
		forest_holder.add_child(f)
		GameManager.add_static_collisions_recursive(f, true)

	if amb_wind:
		amb_wind.finished.connect(func():
			if GameManager.audio_enabled: amb_wind.play()
		)
	if amb_forest:
		amb_forest.finished.connect(func():
			if GameManager.audio_enabled: amb_forest.play()
		)

	call_deferred("_snap_actors_to_ground")

func _snap_actors_to_ground() -> void:
	var space := get_world_3d().direct_space_state
	for actor in [player, car, stranger]:
		if actor == null:
			continue
		var xz := Vector2(actor.global_position.x, actor.global_position.z)
		var q := PhysicsRayQueryParameters3D.create(Vector3(xz.x, 20.0, xz.y), Vector3(xz.x, -20.0, xz.y))
		q.exclude = [actor]
		var hit := space.intersect_ray(q)
		if hit:
			actor.global_position.y = hit.position.y + 0.02
		else:
			actor.global_position.y = 0.02
