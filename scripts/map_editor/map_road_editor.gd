extends Node
class_name MapRoadEditor

## Creates editable straight/curved road segments, sidewalks, crosswalks, and lane markings with collision.

var roads_root: Node3D = null
var segments: Array[Dictionary] = []

func setup(p_root: Node3D) -> void:
	roads_root = p_root

func add_road_segment(pos: Vector3, length: float = 16.0, width: float = 8.0, yaw_deg: float = 0.0, with_sidewalks: bool = true, is_intersection: bool = false) -> Node3D:
	if roads_root == null:
		return null
	var seg := Node3D.new()
	seg.position = Vector3(pos.x, 0.04, pos.z)
	seg.rotation_degrees.y = yaw_deg
	roads_root.add_child(seg)

	var amat := StandardMaterial3D.new()
	amat.albedo_color = Color(0.11, 0.11, 0.13)
	amat.roughness = 0.62

	var road := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(width, 0.08, length)
	bm.material = amat
	road.mesh = bm
	seg.add_child(road)

	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = bm.size
	cs.shape = box
	sb.add_child(cs)
	seg.add_child(sb)

	# Double yellow center line or crosswalk stripes
	var m_mat := StandardMaterial3D.new()
	m_mat.albedo_color = Color(0.95, 0.78, 0.24) if not is_intersection else Color(0.92, 0.92, 0.94)
	if not is_intersection:
		var line := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.18, 0.09, length * 0.96)
		lm.material = m_mat
		line.mesh = lm
		seg.add_child(line)
	else:
		for si in range(-2, 3):
			var cw := MeshInstance3D.new()
			var cm := BoxMesh.new()
			cm.size = Vector3(0.55, 0.095, 2.2)
			cm.material = m_mat
			cw.mesh = cm
			cw.position = Vector3(float(si) * (width * 0.16), 0.0, length * 0.35)
			seg.add_child(cw)

	if with_sidewalks:
		var smat := StandardMaterial3D.new()
		smat.albedo_color = Color(0.45, 0.45, 0.48)
		smat.roughness = 0.85
		for sx in [-1.0, 1.0]:
			var sw := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(1.6, 0.18, length)
			sm.material = smat
			sw.mesh = sm
			sw.position = Vector3(sx * (width * 0.5 + 0.8), 0.05, 0.0)
			seg.add_child(sw)

	segments.append({
		"pos": [pos.x, pos.y, pos.z],
		"length": length,
		"width": width,
		"yaw": yaw_deg,
		"sidewalks": with_sidewalks,
		"intersection": is_intersection,
	})
	return seg

func clear_roads() -> void:
	if roads_root != null:
		for c in roads_root.get_children():
			c.queue_free()
	segments.clear()

func serialize() -> Array:
	return segments.duplicate(true)

func deserialize(arr: Array) -> void:
	clear_roads()
	for d in arr:
		if d is Dictionary:
			var p: Array = d.get("pos", [0, 0, 0])
			add_road_segment(
				Vector3(float(p[0]), float(p[1]), float(p[2])),
				float(d.get("length", 16.0)),
				float(d.get("width", 8.0)),
				float(d.get("yaw", 0.0)),
				bool(d.get("sidewalks", true)),
				bool(d.get("intersection", false))
			)
