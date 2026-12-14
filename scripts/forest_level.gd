extends Node3D

@onready var forest_holder: Node3D = $ForestMeshHolder

func _ready() -> void:
	var f_scene: PackedScene = load("res://assets/models/forest.glb")
	if f_scene:
		var f := f_scene.instantiate()
		f.position = Vector3(-3.2, -3.15, -48.0)
		forest_holder.add_child(f)
		GameManager.add_static_collisions_recursive(f, true)
