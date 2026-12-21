extends Node
class_name MapPhysicsManager

## Applies StaticBody3D / RigidBody3D and automatic collision shapes to placed map objects.

const COLLIDER_TAG := "EditorCollider"

func apply_physics(obj_root: Node3D, enabled: bool, body_type: String = "static", friction: float = 0.85, bounce: float = 0.05) -> void:
	if obj_root == null:
		return
	clear_physics(obj_root)
	if not enabled:
		return

	var meshes := _collect_meshes(obj_root)
	if meshes.is_empty():
		return

	var phys_mat := PhysicsMaterial.new()
	phys_mat.friction = clampf(friction, 0.0, 1.0)
	phys_mat.bounce = clampf(bounce, 0.0, 1.0)

	var body: PhysicsBody3D = null
	if body_type == "rigid":
		var rb := RigidBody3D.new()
		rb.physics_material_override = phys_mat
		body = rb
	else:
		var sb := StaticBody3D.new()
		sb.physics_material_override = phys_mat
		body = sb

	body.name = COLLIDER_TAG
	obj_root.add_child(body)

	var combined_aabb := AABB()
	var first := true
	for mi in meshes:
		var a := mi.get_aabb()
		var xf := obj_root.global_transform.affine_inverse() * mi.global_transform
		var ta := xf * a
		if first:
			combined_aabb = ta
			first = false
		else:
			combined_aabb = combined_aabb.merge(ta)

	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(maxf(0.2, combined_aabb.size.x), maxf(0.2, combined_aabb.size.y), maxf(0.2, combined_aabb.size.z))
	cs.shape = box
	cs.position = combined_aabb.position + combined_aabb.size * 0.5
	body.add_child(cs)

func clear_physics(obj_root: Node3D) -> void:
	var old := obj_root.get_node_or_null(COLLIDER_TAG)
	if old != null:
		old.queue_free()

func _collect_meshes(node: Node) -> Array[MeshInstance3D]:
	var arr: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		arr.append(node as MeshInstance3D)
	for c in node.get_children():
		arr.append_array(_collect_meshes(c))
	return arr
