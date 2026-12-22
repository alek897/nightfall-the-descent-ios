@tool
extends EditorScript

## One-shot @tool script to rig res://assets/police/gta_cop.glb with 65 Mixamo bones,
## scale to 1.8 m height, align arm rest pose from T-pose to the model's ~57 deg A-pose,
## compute distance-to-segment skin weights (max 4 influences, normalized, L/R isolated),
## generate Skin bind poses, and save res://police/cop_rigged.tscn.
##
## How to run in Godot 4.3 Editor:
## 1. Open this file in the Script Editor.
## 2. Press Ctrl+Shift+X (File -> Run) once.
## 3. Check res://police/cop_rigged.tscn in the FileSystem dock.

const COP_GLB_PATH := "res://assets/police/gta_cop.glb"
const REF_ANIM_PATH := "res://assets/police/Pistol_Aim.fbx"
const OUT_SCENE_PATH := "res://police/cop_rigged.tscn"
const TARGET_HEIGHT_M := 1.8
const RAW_HEIGHT := 234.8
const MODEL_SCALE := TARGET_HEIGHT_M / RAW_HEIGHT

# Raw coordinate table (x, y, z) from Section 1; +X = left side of cop, mirrored for right.
const CENTER_BONES := [
	["mixamorig_Hips", "", Vector3(0.0, 127.0, -2.0)],
	["mixamorig_Spine", "mixamorig_Hips", Vector3(0.0, 141.0, -2.0)],
	["mixamorig_Spine1", "mixamorig_Spine", Vector3(0.0, 155.0, -3.0)],
	["mixamorig_Spine2", "mixamorig_Spine1", Vector3(0.0, 170.0, -4.0)],
	["mixamorig_Neck", "mixamorig_Spine2", Vector3(0.0, 200.0, -4.0)],
	["mixamorig_Head", "mixamorig_Neck", Vector3(0.0, 210.0, -1.0)],
	["mixamorig_HeadTop_End", "mixamorig_Head", Vector3(0.0, 234.0, 0.0)],
]

const LEFT_ARM_BONES := [
	["Shoulder", "mixamorig_Spine2", Vector3(7.0, 188.0, -5.0)],
	["Arm", "Shoulder", Vector3(27.0, 184.0, -6.0)],
	["ForeArm", "Arm", Vector3(46.0, 154.0, -6.0)],
	["Hand", "ForeArm", Vector3(64.0, 126.0, -3.0)],
]

const LEFT_FINGERS := {
	"HandThumb": [Vector3(65.0, 123.0, 0.0), Vector3(66.0, 119.0, 2.0), Vector3(67.0, 116.0, 3.0), Vector3(68.0, 113.0, 4.0)],
	"HandIndex": [Vector3(69.0, 118.0, 0.0), Vector3(71.0, 114.0, 0.0), Vector3(73.0, 111.0, 0.0), Vector3(74.0, 108.0, 0.0)],
	"HandMiddle": [Vector3(70.0, 118.0, -3.0), Vector3(72.0, 114.0, -3.0), Vector3(74.0, 111.0, -3.0), Vector3(75.5, 108.0, -3.0)],
	"HandRing": [Vector3(69.0, 118.0, -5.0), Vector3(71.0, 115.0, -5.0), Vector3(73.0, 112.0, -5.0), Vector3(74.0, 110.0, -5.0)],
	"HandPinky": [Vector3(68.0, 119.0, -7.0), Vector3(70.0, 116.0, -7.0), Vector3(71.0, 114.0, -7.0), Vector3(72.0, 112.0, -7.0)],
}

const LEFT_LEG_BONES := [
	["UpLeg", "mixamorig_Hips", Vector3(13.0, 118.0, -2.0)],
	["Leg", "UpLeg", Vector3(16.0, 65.0, -1.0)],
	["Foot", "Leg", Vector3(18.0, 13.0, -4.0)],
	["ToeBase", "Foot", Vector3(18.0, 3.0, 12.0)],
	["Toe_End", "ToeBase", Vector3(18.0, 3.0, 25.0)],
]

func _run() -> void:
	if not ResourceLoader.exists(COP_GLB_PATH):
		push_error("rig_cop.gd: missing " + COP_GLB_PATH)
		return

	var src_scene := load(COP_GLB_PATH) as PackedScene
	if src_scene == null:
		push_error("rig_cop.gd: failed to load " + COP_GLB_PATH)
		return

	var ref_skel: Skeleton3D = _load_ref_skeleton()
	var src_inst := src_scene.instantiate()

	var root := Node3D.new()
	root.name = "CopRigged"

	var skel := Skeleton3D.new()
	skel.name = "Skeleton3D"
	root.add_child(skel)
	skel.owner = root

	var bone_world_pos: Dictionary = {}
	var bone_defs := _build_65_bone_defs()
	for bd in bone_defs:
		var bn: String = bd[0]
		var parent_name: String = bd[1]
		var world_p: Vector3 = (bd[2] as Vector3) * MODEL_SCALE
		var idx := skel.add_bone(bn)
		var p_idx := -1 if parent_name == "" else skel.find_bone(parent_name)
		if p_idx >= 0:
			skel.set_bone_parent(idx, p_idx)
		var parent_world_p: Vector3 = Vector3.ZERO if parent_name == "" else bone_world_pos.get(parent_name, Vector3.ZERO)
		var local_p := world_p - parent_world_p
		var basis := Basis.IDENTITY
		if ref_skel != null:
			var r_idx := ref_skel.find_bone(bn)
			if r_idx >= 0:
				basis = ref_skel.get_bone_rest(r_idx).basis
		# Rotate arm chains down from T-pose to A-pose (~57 deg) when no ref skeleton overrides it
		if ref_skel == null:
			if bn == "mixamorig_LeftArm":
				basis = Basis.from_euler(Vector3(0.0, 0.0, deg_to_rad(-57.0)))
			elif bn == "mixamorig_RightArm":
				basis = Basis.from_euler(Vector3(0.0, 0.0, deg_to_rad(57.0)))
		skel.set_bone_rest(idx, Transform3D(basis, local_p))
		skel.reset_bone_pose(idx)
		bone_world_pos[bn] = world_p

	# Compute bind poses and build Skin
	var skin := Skin.new()
	var bone_global_xf: Array[Transform3D] = []
	bone_global_xf.resize(skel.get_bone_count())
	for i in range(skel.get_bone_count()):
		var p := skel.get_bone_parent(i)
		var rest := skel.get_bone_rest(i)
		bone_global_xf[i] = rest if p < 0 else (bone_global_xf[p] * rest)
		skin.add_named_bind(skel.get_bone_name(i), bone_global_xf[i].affine_inverse())

	# Build unweighted exclusion set (end bones + finger tip 4)
	var excluded: Dictionary = {}
	for i in range(skel.get_bone_count()):
		var nm := skel.get_bone_name(i)
		if nm.ends_with("_End") or nm.ends_with("4"):
			excluded[i] = true

	# Collect bone segments for distance-to-segment weighting
	var segments: Array[Dictionary] = []
	for i in range(skel.get_bone_count()):
		if excluded.has(i):
			continue
		var bn := skel.get_bone_name(i)
		var p0: Vector3 = bone_world_pos[bn]
		var p1 := p0 + Vector3(0.0, 0.02, 0.0)
		for ci in range(skel.get_bone_count()):
			if skel.get_bone_parent(ci) == i:
				p1 = bone_world_pos[skel.get_bone_name(ci)]
				break
		segments.append({"idx": i, "name": bn, "a": p0, "b": p1})

	# Convert all MeshInstance3D nodes from gta_cop.glb into skinned meshes
	var src_meshes := _collect_meshes(src_inst)
	for sm in src_meshes:
		var out_mi := _create_skinned_mesh(sm, segments, bone_world_pos)
		if out_mi == null:
			continue
		out_mi.name = sm.name
		skel.add_child(out_mi)
		out_mi.owner = root
		out_mi.skin = skin
		out_mi.skeleton = NodePath("..")

	src_inst.queue_free()

	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err == OK:
		err = ResourceSaver.save(packed, OUT_SCENE_PATH)
	if err == OK:
		print("rig_cop.gd: SUCCESS -> saved %s (%d bones, %d meshes)" % [OUT_SCENE_PATH, skel.get_bone_count(), src_meshes.size()])
	else:
		push_error("rig_cop.gd: failed to save " + OUT_SCENE_PATH + " (err %d)" % err)
	root.queue_free()

func _build_65_bone_defs() -> Array:
	var defs: Array = []
	for cb in CENTER_BONES:
		defs.append(cb)
	for side in ["Left", "Right"]:
		var mx: float = 1.0 if side == "Left" else -1.0
		var prefix := "mixamorig_" + side
		for ab in LEFT_ARM_BONES:
			var bn: String = prefix + String(ab[0])
			var pn: String = String(ab[1])
			if not pn.begins_with("mixamorig_"):
				pn = prefix + pn
			var v: Vector3 = ab[2]
			defs.append([bn, pn, Vector3(v.x * mx, v.y, v.z)])
		for fk in LEFT_FINGERS.keys():
			var pts: Array = LEFT_FINGERS[fk]
			for j in range(pts.size()):
				var bn: String = prefix + fk + str(j + 1)
				var pn: String = (prefix + "Hand") if j == 0 else (prefix + fk + str(j))
				var v: Vector3 = pts[j]
				defs.append([bn, pn, Vector3(v.x * mx, v.y, v.z)])
		for lb in LEFT_LEG_BONES:
			var bn: String = prefix + String(lb[0])
			var pn: String = String(lb[1])
			if not pn.begins_with("mixamorig_"):
				pn = prefix + pn
			var v: Vector3 = lb[2]
			defs.append([bn, pn, Vector3(v.x * mx, v.y, v.z)])
	return defs

func _load_ref_skeleton() -> Skeleton3D:
	if not ResourceLoader.exists(REF_ANIM_PATH):
		return null
	var sc := load(REF_ANIM_PATH) as PackedScene
	if sc == null:
		return null
	var inst := sc.instantiate()
	var sk := _find_skeleton(inst)
	var dup: Skeleton3D = null
	if sk != null:
		dup = sk.duplicate() as Skeleton3D
	inst.queue_free()
	return dup

func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n as Skeleton3D
	for c in n.get_children():
		var s := _find_skeleton(c)
		if s != null:
			return s
	return null

func _collect_meshes(n: Node) -> Array[MeshInstance3D]:
	var arr: Array[MeshInstance3D] = []
	if n is MeshInstance3D:
		arr.append(n as MeshInstance3D)
	for c in n.get_children():
		arr.append_array(_collect_meshes(c))
	return arr

func _dist_to_seg(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq < 0.000001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return p.distance_to(a + ab * t)

func _create_skinned_mesh(src: MeshInstance3D, segments: Array[Dictionary], bone_pos: Dictionary) -> MeshInstance3D:
	if src.mesh == null:
		return null
	var out_mesh := ArrayMesh.new()
	var head_y: float = (bone_pos["mixamorig_Head"] as Vector3).y - 0.05

	for si in range(src.mesh.get_surface_count()):
		var arrays := src.mesh.surface_get_arrays(si)
		if arrays.is_empty():
			continue
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var scaled_verts := PackedVector3Array()
		scaled_verts.resize(verts.size())
		var bones_arr := PackedInt32Array()
		bones_arr.resize(verts.size() * 4)
		var weights_arr := PackedFloat32Array()
		weights_arr.resize(verts.size() * 4)

		for vi in range(verts.size()):
			var wp := (src.global_transform * verts[vi]) * MODEL_SCALE
			scaled_verts[vi] = wp

			# Head/cap rigid 100% to mixamorig_Head
			if wp.y >= head_y and absf(wp.x) < 0.16:
				var h_idx := -1
				for seg in segments:
					if seg["name"] == "mixamorig_Head":
						h_idx = int(seg["idx"])
						break
				if h_idx >= 0:
					bones_arr[vi * 4] = h_idx
					weights_arr[vi * 4] = 1.0
					continue

			var scored: Array = []
			for seg in segments:
				var bn: String = seg["name"]
				# Strict L/R isolation
				if wp.x > 0.03 and bn.begins_with("mixamorig_Right"):
					continue
				if wp.x < -0.03 and bn.begins_with("mixamorig_Left"):
					continue
				# Keep arm bones from pulling torso vertices
				if ("Arm" in bn or "Hand" in bn) and absf(wp.x) < 0.17:
					continue
				var d := _dist_to_seg(wp, seg["a"], seg["b"])
				var w := 1.0 / pow(maxf(0.008, d), 2.6)
				scored.append([w, int(seg["idx"])])

			scored.sort_custom(func(a, b) -> bool: return float(a[0]) > float(b[0]))
			var total := 0.0
			var take := mini(4, scored.size())
			for k in range(take):
				total += float(scored[k][0])
			if total <= 0.0:
				total = 1.0
			for k in range(4):
				if k < take:
					bones_arr[vi * 4 + k] = int(scored[k][1])
					weights_arr[vi * 4 + k] = float(scored[k][0]) / total
				else:
					bones_arr[vi * 4 + k] = 0
					weights_arr[vi * 4 + k] = 0.0

		arrays[Mesh.ARRAY_VERTEX] = scaled_verts
		arrays[Mesh.ARRAY_BONES] = bones_arr
		arrays[Mesh.ARRAY_WEIGHTS] = weights_arr
		out_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat := src.get_active_material(si)
		if mat != null:
			out_mesh.surface_set_material(out_mesh.get_surface_count() - 1, mat)

	var mi := MeshInstance3D.new()
	mi.mesh = out_mesh
	return mi
