extends Node3D

@onready var room_holder: Node3D = $RoomMeshHolder
@onready var fireplace_light: OmniLight3D = $Lighting/FireplaceLight
@onready var tv_light: SpotLight3D = $Lighting/TVBounceLight

var _t := 0.0

func _ready() -> void:
	var r_scene: PackedScene = load("res://assets/models/living_room.glb")
	if r_scene:
		var r := r_scene.instantiate()
		room_holder.add_child(r)
		_add_interior_collisions(r)

func _add_interior_collisions(root: Node) -> void:
	for c in root.get_children():
		# Skip exterior skybox dome (Object_0) so it never blocks camera or physics
		if c.name == "Object_0":
			continue
		if c is MeshInstance3D and c.mesh != null:
			if "Object_0" in c.mesh.resource_name:
				continue
			c.create_trimesh_collision()
		_add_interior_collisions(c)

func _process(delta: float) -> void:
	_t += delta
	if fireplace_light:
		fireplace_light.light_energy = 2.35 + sin(_t * 11.3) * 0.22 + sin(_t * 23.7) * 0.14
	if tv_light:
		tv_light.light_energy = 1.25 + sin(_t * 3.8) * 0.18
