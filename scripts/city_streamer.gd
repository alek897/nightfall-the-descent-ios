extends Node3D
class_name CityStreamer

## Lightweight NYC city builder & block streamer optimized for iPhone Mobile (60 FPS).
## Features:
## - District/block streaming by distance around Alex (shows nearby blocks, hides far blocks)
## - MultiMeshInstance3D instancing for streetlamps, hydrants, dumpsters, and lane markings
## - ReflectionProbe (UPDATE_ONCE on time-of-day shift) for glass & wet asphalt reflections
## - Road decals (crosswalks, lane lines, cracks, puddles) + rising manhole steam (CPUParticles3D)
## - GI_MODE_STATIC on static architecture so LightmapGI baking works out of the box in Godot Editor

const BLOCK_LEN := 28.0
const STREAM_RADIUS := 78.0

var follow_target: Node3D = null
var graphics: GraphicsManager = null
var blocks: Array[Node3D] = []
var asphalt_mat: StandardMaterial3D = null
var concrete_mat: StandardMaterial3D = null
var puddle_mat: StandardMaterial3D = null
var metal_mat: StandardMaterial3D = null
var _stream_accum: float = 0.0

func setup(p_target: Node3D, p_gfx: GraphicsManager) -> void:
	follow_target = p_target
	graphics = p_gfx

func _ready() -> void:
	asphalt_mat = NYCMaterials.make_asphalt()
	concrete_mat = NYCMaterials.make_concrete()
	puddle_mat = NYCMaterials.make_puddle()
	metal_mat = NYCMaterials.make_metal()

	if graphics != null:
		graphics.asphalt_mat = asphalt_mat
		graphics.puddle_mat = puddle_mat

	# Box-projected ReflectionProbe for wet asphalt & glass skyscrapers (Mobile-safe)
	var probe := ReflectionProbe.new()
	probe.name = "CityReflectionProbe"
	probe.size = Vector3(54.0, 28.0, 88.0)
	probe.position = Vector3(0.0, 6.0, -8.0)
	probe.box_projection = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.max_distance = 70.0
	add_child(probe)
	if graphics != null:
		graphics.reflection_probe = probe

	# Build 5 city blocks along the avenue (-56m to +56m)
	for bi in range(-2, 3):
		var blk := _build_block(bi)
		blk.position = Vector3(0.0, 0.0, float(bi) * BLOCK_LEN)
		add_child(blk)
		blocks.append(blk)

	_build_multimesh_props()
	_build_steam_vents()

func _add_static_box(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material, vis_end: float = 95.0) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 1
	sb.position = pos

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	mi.visibility_range_end = vis_end
	mi.visibility_range_end_margin = 10.0
	sb.add_child(mi)

	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = sz
	cs.shape = bx
	sb.add_child(cs)
	parent.add_child(sb)
	return sb

func _build_block(bi: int) -> Node3D:
	var blk := Node3D.new()
	blk.name = "NYCBlock_%d" % bi

	# Asphalt street + sidewalks
	_add_static_box(blk, Vector3(0.0, -0.5, 0.0), Vector3(24.0, 1.0, BLOCK_LEN), asphalt_mat, 110.0)
	_add_static_box(blk, Vector3(-14.8, -0.38, 0.0), Vector3(5.6, 1.0, BLOCK_LEN), concrete_mat, 105.0)
	_add_static_box(blk, Vector3(14.8, -0.38, 0.0), Vector3(5.6, 1.0, BLOCK_LEN), concrete_mat, 105.0)

	# Road puddles (flat reflective overlays that shine when raining!)
	for px in [-5.2, 4.4]:
		var pud := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = randf_range(1.6, 2.7)
		pm.bottom_radius = pm.top_radius
		pm.height = 0.012
		pm.material = puddle_mat
		pud.mesh = pm
		pud.position = Vector3(px, 0.008, float((bi * 7) % 10) - 4.0)
		pud.visibility_range_end = 72.0
		blk.add_child(pud)

	# Road center lane stripes & crosswalk decals
	var stripe_mat := StandardMaterial3D.new()
	stripe_mat.albedo_color = Color(0.92, 0.78, 0.24, 0.88)
	stripe_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for sz_off in [-9.0, -3.0, 3.0, 9.0]:
		var st := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.18, 0.01, 2.6)
		sm.material = stripe_mat
		st.mesh = sm
		st.position = Vector3(0.0, 0.01, sz_off)
		st.visibility_range_end = 78.0
		blk.add_child(st)

	# Tall NYC buildings on both sides with brick/glass PBR + emissive night windows + neon signs
	var brick_pal := [Color(0.46, 0.25, 0.20), Color(0.32, 0.28, 0.26), Color(0.38, 0.30, 0.24)]
	var neon_pal := [Color(1.0, 0.22, 0.56), Color(0.18, 0.88, 1.0), Color(1.0, 0.58, 0.14)]
	var win_mat := NYCMaterials.make_window_grid(300 + bi * 19)
	if graphics != null:
		graphics.register_emissive_material(win_mat)

	for side in [-1.0, 1.0]:
		var h := 20.0 + float((abs(bi) * 9 + int(side > 0.0) * 7) % 18)
		var b_mat := NYCMaterials.make_brick(brick_pal[abs(bi + int(side > 0.0)) % brick_pal.size()])
		if abs(bi) % 2 == 1 and side > 0.0:
			b_mat = NYCMaterials.make_glass(Color(0.16, 0.24, 0.34))
		var bx_pos := Vector3(side * 24.5, h * 0.5, 0.0)
		_add_static_box(blk, bx_pos, Vector3(13.8, h, BLOCK_LEN - 2.6), b_mat, 120.0)

		# Window panel facing street
		var wp := MeshInstance3D.new()
		var wm := QuadMesh.new()
		wm.size = Vector2(BLOCK_LEN - 5.0, h - 4.0)
		wm.material = win_mat
		wp.mesh = wm
		wp.position = Vector3(side * 17.56, h * 0.52, 0.0)
		wp.rotation_degrees.y = -90.0 if side > 0.0 else 90.0
		wp.visibility_range_end = 115.0
		blk.add_child(wp)

		# Glowing neon storefront sign
		var nm := NYCMaterials.make_neon(neon_pal[abs(bi * 2 + int(side > 0.0)) % neon_pal.size()])
		if graphics != null:
			graphics.register_emissive_material(nm)
		var sign_mi := MeshInstance3D.new()
		var sbm := BoxMesh.new()
		sbm.size = Vector3(0.25, 0.9, 5.2)
		sbm.material = nm
		sign_mi.mesh = sbm
		sign_mi.position = Vector3(side * 17.42, 4.6, 2.0 * side)
		sign_mi.visibility_range_end = 85.0
		blk.add_child(sign_mi)

		# Streetlight pole + limited night OmniLight (keeps Mobile light count low)
		if abs(bi) <= 1:
			var lamp_light := OmniLight3D.new()
			lamp_light.light_color = Color(1.0, 0.82, 0.56)
			lamp_light.light_energy = 4.2
			lamp_light.omni_range = 14.0
			lamp_light.shadow_enabled = false
			lamp_light.position = Vector3(side * 10.6, 6.2, 0.0)
			blk.add_child(lamp_light)
			if graphics != null:
				graphics.register_night_light(lamp_light)

	return blk

func _build_multimesh_props() -> void:
	# MultiMesh streetlamps (low draw calls!)
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.08
	pole_mesh.bottom_radius = 0.12
	pole_mesh.height = 6.4
	pole_mesh.material = metal_mat

	var mm_poles := MultiMesh.new()
	mm_poles.transform_format = MultiMesh.TRANSFORM_3D
	mm_poles.mesh = pole_mesh
	mm_poles.instance_count = 10
	var idx := 0
	for bi in range(-2, 3):
		for side in [-1.0, 1.0]:
			mm_poles.set_instance_transform(idx, Transform3D(Basis.IDENTITY, Vector3(side * 12.2, 3.2, float(bi) * BLOCK_LEN)))
			idx += 1

	var mmi_poles := MultiMeshInstance3D.new()
	mmi_poles.multimesh = mm_poles
	mmi_poles.visibility_range_end = 100.0
	add_child(mmi_poles)

	# MultiMesh red NYC fire hydrants
	var hyd_mat := StandardMaterial3D.new()
	hyd_mat.albedo_color = Color(0.84, 0.16, 0.14)
	hyd_mat.metallic = 0.55
	hyd_mat.roughness = 0.35
	var hyd_mesh := CylinderMesh.new()
	hyd_mesh.top_radius = 0.14
	hyd_mesh.bottom_radius = 0.18
	hyd_mesh.height = 0.85
	hyd_mesh.material = hyd_mat

	var mm_hyd := MultiMesh.new()
	mm_hyd.transform_format = MultiMesh.TRANSFORM_3D
	mm_hyd.mesh = hyd_mesh
	mm_hyd.instance_count = 10
	idx = 0
	for bi in range(-2, 3):
		for side in [-1.0, 1.0]:
			mm_hyd.set_instance_transform(idx, Transform3D(Basis.IDENTITY, Vector3(side * 12.6, 0.42, float(bi) * BLOCK_LEN + 8.5)))
			idx += 1
	var mmi_hyd := MultiMeshInstance3D.new()
	mmi_hyd.multimesh = mm_hyd
	mmi_hyd.visibility_range_end = 68.0
	add_child(mmi_hyd)

	# MultiMesh dark green dumpsters along sidewalks
	var dump_mat := StandardMaterial3D.new()
	dump_mat.albedo_color = Color(0.14, 0.24, 0.18)
	dump_mat.roughness = 0.65
	var dump_mesh := BoxMesh.new()
	dump_mesh.size = Vector3(1.5, 1.25, 2.2)
	dump_mesh.material = dump_mat

	var mm_dump := MultiMesh.new()
	mm_dump.transform_format = MultiMesh.TRANSFORM_3D
	mm_dump.mesh = dump_mesh
	mm_dump.instance_count = 5
	for i in range(5):
		var bi := i - 2
		var side := 1.0 if (i % 2 == 0) else -1.0
		mm_dump.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(side * 16.0, 0.72, float(bi) * BLOCK_LEN - 6.0)))
	var mmi_dump := MultiMeshInstance3D.new()
	mmi_dump.multimesh = mm_dump
	mmi_dump.visibility_range_end = 70.0
	add_child(mmi_dump)

func _build_steam_vents() -> void:
	# Iconic rising NYC manhole steam plumes (lightweight CPUParticles3D)
	for zp in [-18.0, 6.0]:
		var sp := CPUParticles3D.new()
		sp.position = Vector3(-3.2, 0.05, zp)
		sp.amount = 24
		sp.lifetime = 2.6
		sp.direction = Vector3(0.12, 1.0, 0.05)
		sp.spread = 16.0
		sp.initial_velocity_min = 0.7
		sp.initial_velocity_max = 1.4
		sp.gravity = Vector3.ZERO
		var sm := SphereMesh.new()
		sm.radius = 0.45
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.88, 0.90, 0.95, 0.16)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.material = mat
		sp.mesh = sm
		add_child(sp)

func _process(delta: float) -> void:
	_stream_accum += delta
	if _stream_accum < 0.35 or follow_target == null or not is_instance_valid(follow_target):
		return
	_stream_accum = 0.0
	var pz := follow_target.global_position.z
	for blk in blocks:
		var dist := absf(blk.global_position.z - pz)
		blk.visible = dist <= STREAM_RADIUS
