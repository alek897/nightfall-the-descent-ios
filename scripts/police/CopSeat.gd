extends RefCounted
const Pose = preload("res://scripts/police/Pose.gd")
# x: влево+, y: высота таза, z: вперёд+ (подстройте под кузов)
const SEATS := [Vector3(0.45, 0.90, 0.25), Vector3(-0.45, 0.90, 0.25), Vector3(0.45, 0.90, -0.65), Vector3(-0.45, 0.90, -0.65)]

static func fill(car: Node3D, crew: Array) -> void:
	for i in mini(crew.size(), SEATS.size()):
		_sit(crew[i], car, i)

static func _sit(cop: Node3D, car: Node3D, i: int) -> void:
	var pivot: Node3D = cop.get("_model_pivot")
	var sk: Skeleton3D = cop.get("_skel")
	if pivot == null or sk == null:
		return
	var ap: AnimationPlayer = cop.get("_anim_player")
	if ap != null:
		ap.stop()
	cop.set_meta("seat_xf", pivot.transform)
	pivot.reparent(car, false)
	pivot.transform = Transform3D.IDENTITY
	pivot.scale = Vector3.ONE * 0.83  # голова не пробивает крышу
	sk.reset_bone_poses()
	var driver := i == 0
	Pose.limbs(sk, pivot, Vector3(0, -0.15, 1), Vector3(0, -1, 0.3), Vector3(0, -0.8, 0.45), Vector3(0, 0.1 if driver else -0.45, 1), 0.12)
	var hip := sk.find_bone("Hip")
	var hip_pos := pivot.to_local(sk.to_global(sk.get_bone_global_pose(hip).origin))
	pivot.position = SEATS[i] - hip_pos

static func leave(cop: Node3D) -> void:
	if not cop.has_meta("seat_xf"):
		return
	var pivot: Node3D = cop.get("_model_pivot")
	var from := pivot.global_position
	pivot.reparent(cop, false)
	pivot.transform = cop.get_meta("seat_xf")
	cop.remove_meta("seat_xf")
	var sk: Skeleton3D = cop.get("_skel")
	sk.reset_bone_poses()
	# плавный выход с сиденья на асфальт
	var target := pivot.position
	pivot.global_position = from
	cop.create_tween().tween_property(pivot, "position", target, 0.8).set_trans(Tween.TRANS_SINE)
