extends Node
class_name CombatVFX

static func spawn_tracer(root: Node, p0: Vector3, p1: Vector3) -> void:
	if root == null:
		return
	var dist: float = p0.distance_to(p1)
	if dist < 0.25:
		return
	var mid: Vector3 = (p0 + p1) * 0.5

	# Inner hot white-yellow core streak (1:1 crisp laser-like tracer from video)
	var core := MeshInstance3D.new()
	var cbm := BoxMesh.new()
	cbm.size = Vector3(0.016, 0.016, dist)
	var cmat := StandardMaterial3D.new()
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cmat.albedo_color = Color(1.0, 0.97, 0.80, 0.98)
	cbm.material = cmat
	core.mesh = cbm
	root.add_child(core)
	core.global_position = mid
	if p1.distance_squared_to(mid) > 0.0001:
		var up_v: Vector3 = Vector3.UP if absf((p1 - p0).normalized().dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
		core.look_at(p1, up_v)

	var tw_c := core.create_tween()
	tw_c.tween_property(cmat, "albedo_color:a", 0.0, 0.09)
	tw_c.tween_callback(func():
		if is_instance_valid(core):
			core.queue_free()
	)

	# Soft warm golden outer glow sheath
	var glow := MeshInstance3D.new()
	var gbm := BoxMesh.new()
	gbm.size = Vector3(0.052, 0.052, dist)
	var gmat := StandardMaterial3D.new()
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gmat.albedo_color = Color(1.0, 0.78, 0.28, 0.42)
	gbm.material = gmat
	glow.mesh = gbm
	root.add_child(glow)
	glow.global_position = mid
	if p1.distance_squared_to(mid) > 0.0001:
		var up_g: Vector3 = Vector3.UP if absf((p1 - p0).normalized().dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
		glow.look_at(p1, up_g)

	var tw_g := glow.create_tween()
	tw_g.tween_property(gmat, "albedo_color:a", 0.0, 0.14)
	tw_g.tween_callback(func():
		if is_instance_valid(glow):
			glow.queue_free()
	)

static func spawn_muzzle_flash(root: Node, pos: Vector3, fwd: Vector3) -> void:
	if root == null:
		return
	var dir := fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD

	# Brief bright muzzle light
	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.76, 0.34)
	lt.light_energy = 6.2
	lt.omni_range = 6.0
	lt.shadow_enabled = false
	root.add_child(lt)
	lt.global_position = pos + dir * 0.08
	var tw_l := lt.create_tween()
	tw_l.tween_property(lt, "light_energy", 0.0, 0.065)
	tw_l.tween_callback(func():
		if is_instance_valid(lt):
			lt.queue_free()
	)

	# Starburst flash core
	var holder := Node3D.new()
	root.add_child(holder)
	holder.global_position = pos
	var up_v: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	holder.look_at(pos + dir, up_v)

	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.albedo_color = Color(1.0, 0.88, 0.48, 0.98)

	# Cross spike blades + forward cone spike
	var sizes: Array[Vector3] = [
		Vector3(0.26, 0.055, 0.055),
		Vector3(0.055, 0.26, 0.055),
		Vector3(0.06, 0.06, 0.36),
	]
	for sz in sizes:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = sz
		bm.material = fmat
		mi.mesh = bm
		if sz.z > 0.2:
			mi.position = Vector3(0.0, 0.0, -0.14)
		holder.add_child(mi)

	holder.rotation.z = randf_range(0.0, TAU)
	var tw_f := holder.create_tween()
	tw_f.tween_property(holder, "scale", Vector3.ONE * 1.45, 0.025)
	tw_f.tween_property(fmat, "albedo_color:a", 0.0, 0.055)
	tw_f.tween_callback(func():
		if is_instance_valid(holder):
			holder.queue_free()
	)

	# Drifting white gun-smoke puff from barrel (matches video 00:08-00:11)
	var smoke := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.09
	sm.height = 0.18
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.albedo_color = Color(0.90, 0.90, 0.92, 0.38)
	sm.material = smat
	smoke.mesh = sm
	root.add_child(smoke)
	smoke.global_position = pos + dir * 0.12
	var tw_s := smoke.create_tween().set_parallel(true)
	tw_s.tween_property(smoke, "global_position", pos + dir * 0.52 + Vector3(0.0, 0.26, 0.0), 0.38)
	tw_s.tween_property(smoke, "scale", Vector3.ONE * 3.1, 0.38)
	tw_s.tween_property(smat, "albedo_color:a", 0.0, 0.38)
	tw_s.chain().tween_callback(func():
		if is_instance_valid(smoke):
			smoke.queue_free()
	)

static func spawn_blood_impact(root: Node, pos: Vector3, dir_hint: Vector3 = Vector3.UP) -> void:
	if root == null:
		return
	var d := dir_hint.normalized() if dir_hint.length() > 0.01 else Vector3.UP

	# Crimson mist puff (matches video 00:06)
	var mist := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.14
	sm.height = 0.28
	var mmat := StandardMaterial3D.new()
	mmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mmat.albedo_color = Color(0.56, 0.05, 0.06, 0.72)
	sm.material = mmat
	mist.mesh = sm
	root.add_child(mist)
	mist.global_position = pos
	var tw_m := mist.create_tween().set_parallel(true)
	tw_m.tween_property(mist, "global_position", pos + d * 0.48 + Vector3(0.0, 0.08, 0.0), 0.26)
	tw_m.tween_property(mist, "scale", Vector3.ONE * 2.8, 0.26)
	tw_m.tween_property(mmat, "albedo_color:a", 0.0, 0.26)
	tw_m.chain().tween_callback(func():
		if is_instance_valid(mist):
			mist.queue_free()
	)

	# Outward crimson droplets
	var drop_mat := StandardMaterial3D.new()
	drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop_mat.albedo_color = Color(0.68, 0.06, 0.06, 0.95)
	for i in range(7):
		var dr := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.036, 0.036, 0.055)
		bm.material = drop_mat
		dr.mesh = bm
		root.add_child(dr)
		dr.global_position = pos
		var vel := d * randf_range(0.55, 1.35) + Vector3(randf_range(-0.45, 0.45), randf_range(-0.25, 0.55), randf_range(-0.45, 0.45))
		var tw_d := dr.create_tween().set_parallel(true)
		tw_d.tween_property(dr, "global_position", pos + vel * 0.32 + Vector3(0, -0.25, 0), 0.32)
		tw_d.tween_property(dr, "scale", Vector3.ONE * 0.15, 0.32)
		tw_d.chain().tween_callback(func():
			if is_instance_valid(dr):
				dr.queue_free()
		)

static func spawn_surface_impact(root: Node, pos: Vector3, normal: Vector3 = Vector3.UP) -> void:
	if root == null:
		return
	var n := normal.normalized() if normal.length() > 0.01 else Vector3.UP

	# Concrete / dust smoke cloud (matches video 00:08-00:11)
	for k in range(2):
		var puff := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.13 + k * 0.04
		sm.height = sm.radius * 2.0
		var smat := StandardMaterial3D.new()
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.albedo_color = Color(0.84, 0.82, 0.78, 0.52)
		sm.material = smat
		puff.mesh = sm
		root.add_child(puff)
		puff.global_position = pos + n * 0.06
		var drift := n * randf_range(0.35, 0.85) + Vector3(randf_range(-0.28, 0.28), randf_range(0.18, 0.55), randf_range(-0.28, 0.28))
		var tw_p := puff.create_tween().set_parallel(true)
		tw_p.tween_property(puff, "global_position", pos + drift, 0.48)
		tw_p.tween_property(puff, "scale", Vector3.ONE * 3.4, 0.48)
		tw_p.tween_property(smat, "albedo_color:a", 0.0, 0.48)
		tw_p.chain().tween_callback(func():
			if is_instance_valid(puff):
				puff.queue_free()
		)

	# Bright hot sparks flying off surface
	var sp_mat := StandardMaterial3D.new()
	sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sp_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sp_mat.albedo_color = Color(1.0, 0.84, 0.36, 1.0)
	for i in range(5):
		var sp := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.018, 0.018, 0.14)
		bm.material = sp_mat
		sp.mesh = bm
		root.add_child(sp)
		sp.global_position = pos + n * 0.03
		var v := n * randf_range(0.7, 1.8) + Vector3(randf_range(-0.9, 0.9), randf_range(0.1, 1.1), randf_range(-0.9, 0.9))
		var target := pos + v * 0.22
		var up_v: Vector3 = Vector3.UP if absf(v.normalized().dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
		sp.look_at(target, up_v)
		var tw_s := sp.create_tween().set_parallel(true)
		tw_s.tween_property(sp, "global_position", target + Vector3(0, -0.18, 0), 0.18)
		tw_s.tween_property(sp, "scale", Vector3.ONE * 0.1, 0.18)
		tw_s.chain().tween_callback(func():
			if is_instance_valid(sp):
				sp.queue_free()
		)

	# Dark flying debris chips
	var d_mat := StandardMaterial3D.new()
	d_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	d_mat.albedo_color = Color(0.22, 0.20, 0.18, 0.95)
	for j in range(4):
		var ch := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.04, 0.03, 0.04)
		bm.material = d_mat
		ch.mesh = bm
		root.add_child(ch)
		ch.global_position = pos + n * 0.04
		var v2 := n * randf_range(0.5, 1.2) + Vector3(randf_range(-0.6, 0.6), randf_range(0.3, 0.9), randf_range(-0.6, 0.6))
		var tw_d := ch.create_tween().set_parallel(true)
		tw_d.tween_property(ch, "global_position", pos + v2 * 0.36 + Vector3(0, -0.45, 0), 0.36)
		tw_d.tween_property(ch, "rotation", Vector3(4.0, 6.0, 2.0), 0.36)
		tw_d.chain().tween_callback(func():
			if is_instance_valid(ch):
				ch.queue_free()
		)

static func spawn_shell_casing(root: Node, pos: Vector3, right_dir: Vector3) -> void:
	if root == null:
		return
	var r := right_dir.normalized() if right_dir.length() > 0.01 else Vector3.RIGHT
	var cs := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.008
	cm.bottom_radius = 0.009
	cm.height = 0.052
	cm.radial_segments = 6
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.86, 0.68, 0.24)
	mat.metallic = 0.85
	mat.roughness = 0.28
	cm.material = mat
	cs.mesh = cm
	root.add_child(cs)
	cs.global_position = pos
	var vel := r * randf_range(1.6, 2.5) + Vector3(randf_range(-0.35, 0.35), randf_range(1.2, 1.8), randf_range(-0.35, 0.35))
	var tw := cs.create_tween().set_parallel(true)
	tw.tween_property(cs, "global_position", pos + vel * 0.55 + Vector3(0.0, -1.35, 0.0), 0.62)
	tw.tween_property(cs, "rotation", Vector3(randf_range(8.0, 14.0), randf_range(6.0, 12.0), randf_range(4.0, 9.0)), 0.62)
	tw.chain().tween_callback(func():
		if is_instance_valid(cs):
			cs.queue_free()
	)
