extends RefCounted
# поворачивает кость так, чтобы она смотрела в dir (в координатах персонажа, +Z вперёд)
static func aim(sk: Skeleton3D, bone: String, child: String, dir: Vector3, ref: Node3D) -> void:
	if sk.find_bone("L_Thigh")<0:
		var suffix := {"Thigh":"UpLeg","Calf":"Leg","Foot":"Foot","Upperarm":"Arm","Forearm":"ForeArm","Hand":"Hand"}
		var prefix := "mixamorigLeft" if bone.begins_with("L") else "mixamorigRight"
		bone = prefix + str(suffix.get(bone.substr(2),bone))
		child = prefix + str(suffix.get(child.substr(2),child))
	var b := sk.find_bone(bone)
	var c := sk.find_bone(child)
	if b < 0 or c < 0:
		return
	var want := (sk.global_basis.inverse() * (ref.global_basis * dir)).normalized()
	var gp := sk.get_bone_global_pose(b)
	var cur := (sk.get_bone_global_pose(c).origin - gp.origin).normalized()
	var nb := Basis(Quaternion(cur, want)) * gp.basis
	var p := sk.get_bone_parent(b)
	var pb := sk.get_bone_global_pose(p).basis if p >= 0 else Basis.IDENTITY
	sk.set_bone_pose_rotation(b, (pb.inverse() * nb).get_rotation_quaternion())

static func limbs(sk: Skeleton3D, ref: Node3D, thigh: Vector3, calf: Vector3, arm: Vector3, fore: Vector3, spread: float = 0.1) -> void:
	for s in ["L", "R"]:
		var x := Vector3(spread if s == "L" else -spread, 0, 0)
		aim(sk, s + "_Thigh", s + "_Calf", thigh + x * 0.5, ref)
		aim(sk, s + "_Calf", s + "_Foot", calf, ref)
		aim(sk, s + "_Upperarm", s + "_Forearm", arm + x, ref)
		aim(sk, s + "_Forearm", s + "_Hand", fore - x * 0.5, ref)
