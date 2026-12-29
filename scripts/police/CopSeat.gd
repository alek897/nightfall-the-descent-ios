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
	if hip < 0: hip = sk.find_bone("mixamorigHips")
	if hip < 0: return
	var hip_pos := pivot.to_local(sk.to_global(sk.get_bone_global_pose(hip).origin))
	pivot.position = SEATS[i] - hip_pos

static func leave(cop: Node3D, out: Vector3) -> void:
	if not cop.has_meta("seat_xf"):
		return
	var pivot: Node3D = cop.get("_model_pivot")
	var sk: Skeleton3D = cop.get("_skel")
	var start := pivot.global_transform
	var dir := out-start.origin
	dir.y = 0.0
	var left := dir.dot(start.basis.x)>0
	pivot.reparent(cop,false)
	pivot.transform = cop.get_meta("seat_xf")
	cop.remove_meta("seat_xf")
	if dir.length_squared()>0.001:
		pivot.rotation.y = atan2(dir.x,dir.z)
	var dest := pivot.global_transform
	dest.origin += out-cop.global_position
	cop.set_meta("egress",[0.0,start,dest,out,left])
	pivot.global_transform = start
	cop.set("_lower",1.0)

static func advance(cop: Node3D, dt: float) -> bool:
	if not cop.has_meta("egress"): return false
	var data: Array = cop.get_meta("egress")
	var pivot: Node3D = cop.get("_model_pivot")
	var t := minf(1.0,float(data[0])+dt/0.86)
	data[0] = t
	var start: Transform3D = data[1]
	var dest: Transform3D = data[2]
	var travel := smoothstep(0.11,0.91,t)
	var pose := start.interpolate_with(dest,smoothstep(0.0,0.65,t))
	pose.origin = start.origin.lerp(dest.origin,travel)
	pose.origin.y -= 0.19 * sin(PI*t)
	cop.global_position = start.origin.lerp(data[3],travel)
	pivot.global_transform = pose
	if t>=1.0:
		cop.remove_meta("egress")
		cop.set("_lower",0.95)
		return false
	return true

static func legs(cop: Node3D) -> void:
	var data: Array = cop.get_meta("egress")
	var t: float = data[0]
	var sk: Skeleton3D = cop.get("_skel")
	var pivot: Node3D = cop.get("_model_pivot")
	for side in ["L","R"]:
		var lead: bool = (side=="L")==data[4]
		var phase := smoothstep(0.13 if lead else 0.38,0.77 if lead else 1.0,t)
		var spread := (1.0 if side=="L" else -1.0) * (0.07+0.32*sin(phase*PI))
		Pose.aim(sk,side+"_Thigh",side+"_Calf",Vector3(spread,-0.15-phase,1.0-phase*0.95),pivot)
		Pose.aim(sk,side+"_Calf",side+"_Foot",Vector3(0,-1,0.3*(1-phase)-0.51*sin(PI*phase)),pivot)
