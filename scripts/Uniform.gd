extends RefCounted
## Полицейская форма: скинована на кости игрока; тело под тканью заменяется урезанным.
const MODEL := "res://assets/models/police_uniform.glb"

static func set_on(skel: Skeleton3D, on: bool) -> void:
	if skel == null:
		return
	if not skel.has_node("Uniform"):
		if not on:
			return
		var src: Node = (load(MODEL) as PackedScene).instantiate()
		var body: Array = []
		for mi in skel.find_children("*", "MeshInstance3D", false, false):
			body.append(mi)
		skel.set_meta("body_meshes", body)
		for n in ["Uniform", "BodyMasked"]:
			var mi := src.find_child(n, true, false) as MeshInstance3D
			mi.get_parent().remove_child(mi)
			mi.owner = null
			skel.add_child(mi)
			mi.skeleton = NodePath("..")
		src.free()
	for mi in skel.get_meta("body_meshes"):
		mi.visible = not on
	skel.get_node("Uniform").visible = on
	skel.get_node("BodyMasked").visible = on
