extends RefCounted
## Verlet-ragdoll: не зависит от масштаба скелета и дёшев для iPhone
const BONES: Array[String] = ["Hip", "Spine02", "Head", "L_Upperarm", "L_Forearm", "L_Hand", "R_Upperarm", "R_Forearm", "R_Hand", "L_Thigh", "L_Calf", "L_Foot", "R_Thigh", "R_Calf", "R_Foot"]
const MIXAMO: Array[String] = ["mixamorigHips", "mixamorigSpine2", "mixamorigHead", "mixamorigLeftArm", "mixamorigLeftForeArm", "mixamorigLeftHand", "mixamorigRightArm", "mixamorigRightForeArm", "mixamorigRightHand", "mixamorigLeftUpLeg", "mixamorigLeftLeg", "mixamorigLeftFoot", "mixamorigRightUpLeg", "mixamorigRightLeg", "mixamorigRightFoot"]
const STICKS: Array = [[0,1],[1,2],[1,3],[1,6],[3,6],[0,3],[0,6],[0,9],[0,12],[9,12],[1,9],[1,12],[3,12],[6,9],[3,4],[4,5],[6,7],[7,8],[9,10],[10,11],[12,13],[13,14]]
const MINS: Array = [[0,2,0.92],[2,3,0.8],[2,6,0.8],[3,5,0.45],[6,8,0.45],[9,11,0.55],[12,14,0.55],[10,13,0.7],[1,10,0.6],[1,13,0.6]]

var skel: Skeleton3D
var neck: int = -1
var world: World3D
var pos := PackedVector3Array()
var prev := PackedVector3Array()
var rest := PackedFloat32Array()
var mins := PackedFloat32Array()
var ids := PackedInt32Array()
var floor_y: float = 0.0
var sleeping: bool = false
var support: Dictionary = {}
var _last_dt: float = 1.0 / 60.0
var _age: float = 0.0
var _still: float = 0.0
var _frame0: Basis
var _hip0: Basis

func setup(s: Skeleton3D, w: World3D, ground_y: float, impulse: Vector3, head: bool) -> bool:
	skel = s
	world = w
	var mix: bool = _find("mixamorigHips") >= 0
	neck = _find("mixamorigNeck" if mix else "NeckTwist01")
	var names: Array = MIXAMO if mix else BONES
	for n in names:
		var i: int = _find(n)
		if i < 0:
			return false
		ids.append(i)
		pos.append(_bone(i).origin)
	for c in STICKS:
		rest.append(pos[c[0]].distance_to(pos[c[1]]))
	for c in MINS:
		mins.append(pos[c[0]].distance_to(pos[c[1]]) * float(c[2]))
	var dir: Vector3 = impulse.normalized()
	for i in pos.size():
		var v: Vector3 = impulse * (0.15 if i in [10, 11, 13, 14] else 0.8)
		if i == (2 if head else 1):
			v += dir * (4.5 if head else 2.5) + Vector3.UP * 0.8
		prev.append(pos[i] - v * _last_dt)
	floor_y = ground_y
	var q := PhysicsRayQueryParameters3D.create(pos[0], pos[0] + Vector3.DOWN * 3.0, 1)
	var h: Dictionary = world.direct_space_state.intersect_ray(q)
	if not h.is_empty():
		floor_y = (h["position"] as Vector3).y
	_frame0 = _torso()
	_hip0 = _bone(ids[0]).basis
	return true

func hit(v: Vector3) -> void:
	sleeping = false
	_still = 0.0
	for i in [0, 1, 2]:
		prev[i] -= v * _last_dt

func push(p: Vector3, vel: Vector3) -> void:
	var flat := Vector3(vel.x, 0.0, vel.z)
	if flat.length() < 0.3:
		return
	for i in pos.size():
		if Vector2(pos[i].x - p.x, pos[i].z - p.z).length() < 0.35:
			pos[i] += flat * 0.012 + Vector3.UP * 0.008
			sleeping = false
			_still = 0.0

func step(dt: float) -> void:
	if sleeping or dt <= 0.0:
		return
	dt = minf(dt, 1.0 / 30.0) # без «взрыва» тел при подвисании iPhone
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	var moved: float = 0.0
	for i in pos.size():
		var v: Vector3 = (pos[i] - prev[i]) * (dt / _last_dt) * 0.99
		moved = maxf(moved, v.length())
		prev[i] = pos[i]
		pos[i] += v + Vector3.DOWN * 9.8 * dt * dt
	_last_dt = dt
	for it in 8:
		for k in STICKS.size():
			_solve(STICKS[k][0], STICKS[k][1], rest[k], false)
		for k in MINS.size():
			_solve(MINS[k][0], MINS[k][1], mins[k], true)
		for i in pos.size():
			var base: float = floor_y
			if it == 0: # опора под каждой точкой: диван, стол, капот
				var top := Vector3(pos[i].x, maxf(prev[i].y, pos[i].y) + 0.2, pos[i].z)
				var dq := PhysicsRayQueryParameters3D.create(top, Vector3(top.x, floor_y - 0.2, top.z), 1)
				var dh: Dictionary = space.intersect_ray(dq)
				support[i] = (dh["position"] as Vector3).y if not dh.is_empty() and (dh["normal"] as Vector3).y > 0.5 else floor_y
			base = maxf(floor_y, support.get(i, floor_y))
			var low: float = base + (0.14 if i == 2 else 0.09)
			if pos[i].y < low:
				pos[i].y = low
				prev[i] = prev[i].lerp(Vector3(pos[i].x, prev[i].y, pos[i].z), 0.12)
	for i in pos.size():
		var q := PhysicsRayQueryParameters3D.create(prev[i], pos[i], 1)
		var h: Dictionary = space.intersect_ray(q)
		if not h.is_empty() and (h["normal"] as Vector3).y < 0.7:
			pos[i] = (h["position"] as Vector3) + (h["normal"] as Vector3) * 0.06
			prev[i] = pos[i]
	_age += dt
	_still = _still + dt if moved < 0.004 else 0.0
	sleeping = (_age > 2.0 and _still > 0.6) or _age > 8.0

func apply() -> void:
	var hip: int = ids[0]
	skel.set_bone_pose_position(hip, _parent(hip).affine_inverse() * pos[0])
	_set_basis(hip, _torso() * _frame0.inverse() * _hip0)
	if neck >= 0:
		_aim(neck, ids[2], pos[2] - pos[1], ids[1])
	for c in [[3,4],[4,5],[6,7],[7,8],[9,10],[10,11],[12,13],[13,14]]:
		_aim(ids[c[0]], ids[c[1]], pos[c[1]] - pos[c[0]], ids[c[0]])

func _solve(a: int, b: int, length: float, only_min: bool) -> void:
	var d: Vector3 = pos[b] - pos[a]
	var l: float = d.length()
	if l < 0.0001 or (only_min and l >= length):
		return
	var fix: Vector3 = d * (0.5 * (l - length) / l)
	pos[a] += fix
	pos[b] -= fix

func _torso() -> Basis:
	var up: Vector3 = (pos[1] - pos[0]).normalized()
	var right: Vector3 = pos[12] - pos[9]
	right = (right - up * right.dot(up)).normalized()
	return Basis(right, up, right.cross(up))

func _bone(i: int) -> Transform3D:
	return skel.global_transform * skel.get_bone_global_pose(i)

func _parent(i: int) -> Transform3D:
	var p: int = skel.get_bone_parent(i)
	return _bone(p) if p >= 0 else skel.global_transform

func _set_basis(i: int, b: Basis) -> void:
	skel.set_bone_pose_rotation(i, (_parent(i).basis.inverse() * b).get_rotation_quaternion())

func _aim(bone: int, child: int, want: Vector3, from: int) -> void:
	var cur: Vector3 = (_bone(child).origin - _bone(from).origin).normalized()
	if cur.length() < 0.5 or want.length() < 0.001:
		return
	_set_basis(bone, Basis(Quaternion(cur, want.normalized())) * _bone(bone).basis.orthonormalized())

func _find(n: String) -> int:
	var i := skel.find_bone(n)
	if i >= 0 or not n.begins_with("mixamorig"):
		return i
	for k in skel.get_bone_count():
		if skel.get_bone_name(k).begins_with("mixamorig_" + n.substr(9) + "_"):
			return k
	return -1
