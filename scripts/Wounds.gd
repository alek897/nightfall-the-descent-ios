extends Node
## Пулевые отверстия на коже/одежде: держатся на костях, из них течёт кровь.
const MAX_WOUNDS := 14
var skel: Skeleton3D
var _nodes: Array[Node3D] = []
var _hole: StandardMaterial3D
var _streak: StandardMaterial3D

func setup(s: Skeleton3D) -> void:
	skel = s
	_hole = _mat(_tex(64, 64, false))
	_streak = _mat(_tex(32, 128, true))

func _tex(w: int, h: int, streak: bool) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.12
	for y in h:
		for x in w:
			var c := Color(0.32, 0.0, 0.0, 0.0)
			var u := (x + 0.5) / w * 2.0 - 1.0
			var v := (y + 0.5) / h
			if streak:
				var width := 0.45 * (1.0 - v * 0.6) + noise.get_noise_2d(x, y) * 0.35
				if absf(u + noise.get_noise_2d(0, y * 0.5) * 0.4) < width:
					c.a = 0.92 * (1.0 - smoothstep(0.75, 1.0, v))
			else:
				var r := Vector2(u, v * 2.0 - 1.0).length() + noise.get_noise_2d(x, y) * 0.25
				if r < 0.28:
					c = Color(0.02, 0.0, 0.0, 1.0)
				elif r < 0.45:
					c = Color(0.18, 0.0, 0.0, 1.0)
				elif r < 0.9:
					c.a = 0.75
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

func _mat(t: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = t
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.25
	return m

## ближайшая к траектории пули вершина видимой модели, обращённая к стрелку
func _surface(at: Vector3, dir: Vector3) -> Dictionary:
	var inv := skel.global_transform.affine_inverse()
	var o := inv * at
	var d := (inv.basis * dir).normalized()
	var best := {}
	var score := INF
	for node in skel.find_children("*", "MeshInstance3D", false, false):
		var mi := node as MeshInstance3D
		if not mi.visible or mi.skin == null:
			continue
		var skin := mi.skin
		var xf: Array[Transform3D] = []
		var bones: PackedInt32Array = []
		for i in skin.get_bind_count():
			var b := skin.get_bind_bone(i)
			if b < 0:
				b = skel.find_bone(skin.get_bind_name(i))
			bones.append(b)
			xf.append(skel.get_bone_global_pose(b) * skin.get_bind_pose(i))
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var ids: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var ws: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var per := ids.size() / v.size()
			for k in range(0, v.size(), 2):
				var top := k * per
				for j in range(1, per):
					if ws[k * per + j] > ws[top]:
						top = k * per + j
				var t: Transform3D = xf[ids[top]]
				var p: Vector3 = t * v[k]
				var nn: Vector3 = (t.basis * n[k]).normalized()
				if nn.dot(d) > -0.2:
					continue
				var rel := p - o
				var along := rel.dot(d)
				var sc := (rel - d * along).length() + along * 0.05
				if sc < score:
					score = sc
					best = {"bone": bones[ids[top]], "pos": p, "normal": nn}
	return best

func add_wound(at: Vector3, dir: Vector3) -> void:
	if skel == null or not skel.is_inside_tree():
		return
	var hit := _surface(at, dir)
	if hit.is_empty():
		return
	var bone: int = hit["bone"]
	var att := BoneAttachment3D.new()
	att.bone_name = skel.get_bone_name(bone)
	skel.add_child(att)
	att.bone_idx = bone
	var sf := skel.global_transform
	var pos: Vector3 = sf * (hit["pos"] as Vector3)
	var nrm: Vector3 = (sf.basis * (hit["normal"] as Vector3)).normalized()
	var down := Vector3.DOWN - nrm * Vector3.DOWN.dot(nrm)
	down = down.normalized() if down.length() > 0.1 else nrm.cross(Vector3.RIGHT).normalized()
	var basis := Basis(nrm.cross(-down).normalized(), -down, nrm)
	var root := Node3D.new()
	att.add_child(root)
	var bone_world: Transform3D = sf * skel.get_bone_global_pose(bone)
	root.transform = bone_world.affine_inverse() * Transform3D(basis, pos + nrm * 0.008)
	_quad(root, _hole, Vector2(0.065, 0.065), Vector3.ZERO)
	var streak := _quad(root, _streak, Vector2(0.04, 0.22), Vector3(0, -0.11, -0.002))
	var drip_from := Node3D.new()
	drip_from.position.y = 0.11
	streak.position.y = 0.0
	drip_from.position = Vector3(0, -0.005, -0.002)
	root.add_child(drip_from)
	streak.reparent(drip_from, false)
	streak.position = Vector3(0, -0.11, 0)
	drip_from.scale.y = 0.05
	drip_from.create_tween().tween_property(drip_from, "scale:y", 1.0, 3.5).set_ease(Tween.EASE_OUT)
	var p := CPUParticles3D.new()
	var drop := SphereMesh.new()
	drop.radius = 0.007
	drop.height = 0.018
	drop.radial_segments = 6
	drop.rings = 3
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.35, 0.0, 0.0)
	dm.roughness = 0.2
	drop.material = dm
	p.mesh = drop
	p.local_coords = false
	p.amount = 10
	p.lifetime = 0.7
	p.direction = Vector3(0, 0, 1)
	p.spread = 25.0
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.4
	p.gravity = Vector3(0, -6.0, 0)
	root.add_child(p)
	get_tree().create_timer(6.0).timeout.connect(func():
		if is_instance_valid(p):
			p.emitting = false)
	_nodes.append(att)
	if _nodes.size() > MAX_WOUNDS:
		_nodes.pop_front().queue_free()

func _quad(parent: Node3D, m: Material, size: Vector2, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	q.material = m
	mi.mesh = q
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# скелет может быть отмасштабирован — размеры задаём в метрах
	parent.add_child(mi)
	return mi

func clear() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			n.queue_free()
	_nodes.clear()
