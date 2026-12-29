extends RefCounted
## Процедурный ragdoll (Verlet) поверх любого гуманоидного скелета.
## Не использует PhysicalBone3D: не "взрывается", дешёвый для iPhone.

const HIP := 0
const CHEST := 1
const HEAD := 2
const LSH := 3
const RSH := 4
const LEL := 5
const REL := 6
const LHA := 7
const RHA := 8
const LHIP := 9
const RHIP := 10
const LKN := 11
const RKN := 12
const LFT := 13
const RFT := 14

const NAMES: Array = [
	["Hip", "mixamorigHips"], ["Spine02", "mixamorigSpine2"], ["Head", "mixamorigHead"],
	["L_Upperarm", "mixamorigLeftArm"], ["R_Upperarm", "mixamorigRightArm"],
	["L_Forearm", "mixamorigLeftForeArm"], ["R_Forearm", "mixamorigRightForeArm"],
	["L_Hand", "mixamorigLeftHand"], ["R_Hand", "mixamorigRightHand"],
	["L_Thigh", "mixamorigLeftUpLeg"], ["R_Thigh", "mixamorigRightUpLeg"],
	["L_Calf", "mixamorigLeftLeg"], ["R_Calf", "mixamorigRightLeg"],
	["L_Foot", "mixamorigLeftFoot"], ["R_Foot", "mixamorigRightFoot"],
]
const RAD: Array = [0.12, 0.13, 0.11, 0.08, 0.08, 0.055, 0.055, 0.045, 0.045, 0.09, 0.09, 0.07, 0.07, 0.06, 0.06]
const GRAVITY := 9.81
var _ground := PackedFloat32Array()
var _probe := 0

var skel: Skeleton3D = null
var p := PackedVector3Array()
var prev := PackedVector3Array()
var floor_y: float = 0.0
var settled: bool = false
var age: float = 0.0
var thudded: bool = false

var _idx := PackedInt32Array()
var _mid_idx: int = -1
var _mid_t: float = 0.5
var _base: Array[Transform3D] = []
var _mid_base := Transform3D()
var _rest := PackedVector3Array()
var _cons: Array = []
var _muscle: float = 0.0
var _last_dt: float = 1.0 / 60.0
var _still: float = 0.0

func _find(names: Array) -> int:
	for n in names:
		var i: int = skel.find_bone(String(n))
		if i != -1:
			return i
	for n in names:
		for b in skel.get_bone_count():
			if skel.get_bone_name(b).ends_with(String(n)):
				return b
	return -1

func setup(skeleton: Skeleton3D, ground_y: float) -> bool:
	skel = skeleton
	floor_y = ground_y
	if skel == null:
		return false
	_ground.resize(NAMES.size())
	_ground.fill(ground_y)
	_idx.clear()
	for n in NAMES:
		var i: int = _find(n)
		if i == -1:
			return false
		_idx.append(i)
	_mid_idx = _find(["Spine01", "mixamorigSpine1"])

	# Запоминаем текущую позу (вместе с IK), и только потом сбрасываем оверрайды
	_base.clear()
	for i in _idx:
		_base.append(skel.get_bone_global_pose(i))
	if _mid_idx != -1:
		_mid_base = skel.get_bone_global_pose(_mid_idx)
		var a: Vector3 = _base[HIP].origin
		var b: Vector3 = _base[CHEST].origin
		var len_sq: float = maxf(a.distance_squared_to(b), 0.000001)
		_mid_t = clampf((_mid_base.origin - a).dot(b - a) / len_sq, 0.0, 1.0)
	skel.clear_bones_global_pose_override()

	p.clear()
	prev.clear()
	_rest.clear()
	var xf: Transform3D = skel.global_transform
	for k in _base.size():
		var w: Vector3 = xf * _base[k].origin
		w.y = maxf(w.y, floor_y + float(RAD[k]))
		p.append(w)
		prev.append(w)
	for k in p.size():
		_rest.append(p[k] - p[HIP])

	_cons.clear()
	for e in [[HIP, CHEST], [HIP, LHIP], [HIP, RHIP], [LHIP, RHIP], [CHEST, LSH], [CHEST, RSH], [LSH, RSH],
			[LHIP, CHEST], [RHIP, CHEST], [CHEST, HEAD], [LSH, LEL], [LEL, LHA], [RSH, REL], [REL, RHA],
			[LHIP, LKN], [LKN, LFT], [RHIP, RKN], [RKN, RFT]]:
		_add(e[0], e[1], 1.0)
	_add(HIP, LSH, 0.5)
	_add(HIP, RSH, 0.5)
	_add(LSH, LHIP, 0.35)
	_add(RSH, RHIP, 0.35)
	_add(HEAD, LSH, 0.45)
	_add(HEAD, RSH, 0.45)
	_min(LSH, LHA, 0.45, 0.6)
	_min(RSH, RHA, 0.45, 0.6)
	# ноги постепенно вытягиваются (чуть по-разному — так тело лежит живее)
	_min(LHIP, LFT, 0.95, 0.12)
	_min(RHIP, RFT, 0.84, 0.08)
	_min(HIP, HEAD, 0.78, 0.6)
	_min(LKN, RKN, 1.0, 0.6)
	_min(LFT, RFT, 0.9, 0.6)
	_min(CHEST, LKN, 0.55, 0.5)
	_min(CHEST, RKN, 0.55, 0.5)
	return true

func _add(a: int, b: int, stiff: float) -> void:
	_cons.append([a, b, p[a].distance_to(p[b]), stiff, false])

func _min(a: int, b: int, k: float, stiff: float) -> void:
	_cons.append([a, b, p[a].distance_to(p[b]) * k, stiff, true])

func _vel(i: int, v: Vector3) -> void:
	prev[i] = prev[i] - v * _last_dt

## kind: "chest", "head", "gut", "spin", "knees", "throw"
## dir — направление полёта пули (от стрелка к цели)
func push(kind: String, dir: Vector3) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var fwd: Vector3 = _forward()
	match kind:
		"head":
			_vel(HEAD, d * 3.6 + Vector3.UP * 0.4)
			_vel(CHEST, d * 1.1)
			_vel(HIP, Vector3.DOWN * 0.7)
			_vel(LKN, fwd * 0.6)
			_vel(RKN, fwd * 0.5)
		"gut":
			_muscle = 0.35
			_vel(HIP, d * 1.3)
			_vel(CHEST, fwd * 1.4 + Vector3.DOWN * 0.3)
			_vel(HEAD, fwd * 2.4 + Vector3.DOWN * 0.5)
			_vel(LHA, fwd * 1.2)
			_vel(RHA, fwd * 1.2)
			_vel(LKN, fwd * 0.5)
			_vel(RKN, fwd * 0.3)
		"spin":
			_muscle = 0.4
			var side: int = LSH if randf() < 0.5 else RSH
			var other: int = RSH if side == LSH else LSH
			_vel(side, d * 4.0)
			_vel(CHEST, d * 1.6)
			_vel(HEAD, d * 1.8)
			_vel(other, -d * 1.2)
			_vel(HIP, d * 0.6)
		"knees":
			_muscle = 0.9
			_vel(HIP, Vector3.DOWN * 1.3)
			_vel(LKN, Vector3.DOWN * 0.5 + fwd)
			_vel(RKN, Vector3.DOWN * 0.5 + fwd * 0.8)
			_vel(CHEST, Vector3.DOWN * 0.4 + fwd * 1.1)
			_vel(HEAD, fwd * 1.7)
			_vel(LFT, -fwd * 0.5)
			_vel(RFT, -fwd * 0.4)
		"throw":
			for i in p.size():
				_vel(i, d * 2.4 + Vector3.UP * 0.6)
			_vel(HEAD, d * 1.8)
			_vel(CHEST, d * 1.2)
			_vel(LFT, -d * 2.4)
			_vel(RFT, -d * 2.0)
		_:
			_muscle = 0.6
			for i in [CHEST, HEAD, LSH, RSH]:
				_vel(i, d * 2.6)
			_vel(HEAD, Vector3.UP * 0.4)
			_vel(HIP, d)
			_vel(LHA, d * 1.6 + Vector3.UP * 0.8)
			_vel(RHA, d * 1.8 + Vector3.UP * 0.4)
			_vel(LKN, fwd * 0.4)
			_vel(RKN, fwd * 0.2)

func _forward() -> Vector3:
	var right: Vector3 = (p[RHIP] - p[LHIP]).normalized()
	var up: Vector3 = (p[CHEST] - p[HIP]).normalized()
	var f: Vector3 = up.cross(right)
	return f.normalized() if f.length_squared() > 0.0001 else Vector3.FORWARD

## Пинок по телу ногами / попадание в труп
func kick(at: Vector3, v: Vector3) -> void:
	var hit: bool = false
	for i in p.size():
		var d: Vector2 = Vector2(p[i].x - at.x, p[i].z - at.z)
		if d.length() < 0.55:
			_vel(i, v * (1.0 - d.length() / 0.55))
			hit = true
	if hit:
		settled = false
		_still = 0.0
		age = minf(age, 3.0)

func inherit_motion(v: Vector3) -> void:
	var momentum := v.limit_length(7.0)
	for i in p.size():
		_vel(i, momentum * (0.58 if i in [LFT,RFT] else 0.86))

func step(delta: float, space: PhysicsDirectSpaceState3D) -> void:
	if settled or delta <= 0.0: return
	var count := clampi(ceili(delta*60.0-0.0001),1,5)
	for j in count:
		_integrate(minf(delta,5.0/60.0)/count,space)

func _integrate(delta: float, space: PhysicsDirectSpaceState3D) -> void:
	if settled or delta <= 0.0:
		return
	var dt: float = delta
	age += dt
	var ratio: float = dt / _last_dt
	_last_dt = dt
	var before: PackedVector3Array = p.duplicate()
	for i in p.size():
		var v: Vector3 = (p[i] - prev[i]) * ratio * exp(-0.48*dt)
		prev[i] = p[i]
		p[i] = p[i] + v + Vector3.DOWN * GRAVITY * dt * dt

	if _muscle > 0.002:
		for i in [CHEST, HEAD, LSH, RSH]:
			p[i] = p[i] + (p[HIP] + _rest[i] - p[i]) * _muscle * 0.12
		_muscle *= exp(-dt * 7.0)

	# Три опоры за подшаг, чтобы ноги и туловище могли лежать на разных ступенях.
	if space != null:
		for j in 3:
			var i := _probe
			_probe = (_probe+1)%p.size()
			var q := PhysicsRayQueryParameters3D.create(p[i]+Vector3.UP*0.32,p[i]+Vector3.DOWN*3.5,1)
			var hit := space.intersect_ray(q)
			if not hit.is_empty() and hit.normal.y>0.5:
				_ground[i] = hit.position.y
		floor_y = _ground[HIP]
	for _it in 8:
		for c in _cons:
			var a: int = c[0]
			var b: int = c[1]
			var d: Vector3 = p[b] - p[a]
			var l: float = d.length()
			var want: float = c[2]
			if l < 0.000001 or (c[4] and l >= want):
				continue
			var corr: Vector3 = d * (1.0 - want / l) * 0.5 * float(c[3])
			p[a] = p[a] + corr
			p[b] = p[b] - corr
		_bend_limits()
		for i in p.size():
			var min_y: float = _ground[i] + float(RAD[i])
			if p[i].y < min_y:
				p[i] = Vector3(p[i].x, min_y, p[i].z)
				if (i == CHEST or i == HEAD) and not thudded and age > 0.15:
					thudded = true
					AudioManager.play_at("bodyfall", p[i], 2.0)

	# трение о землю (ступни и колени скользят свободнее, тело — нет)
	for i in p.size():
		if p[i].y <= _ground[i] + float(RAD[i]) + 0.004:
			var k: float = 0.07 if i == LFT or i == RFT or i == LKN or i == RKN else 0.3
			k = 1.0-pow(1.0-k,dt*60.0)
			prev[i] = Vector3(lerpf(prev[i].x, p[i].x, k), p[i].y, lerpf(prev[i].z, p[i].z, k))

	if space != null:
		for i in [HIP, CHEST, HEAD,LHA,RHA,LFT,RFT]:
			var move: Vector3 = p[i] - before[i]
			if move.length_squared() < 0.00001:
				continue
			var q := PhysicsRayQueryParameters3D.create(before[i], p[i] + move.normalized() * float(RAD[i]), 1)
			var hit: Dictionary = space.intersect_ray(q)
			if not hit.is_empty():
				var n: Vector3 = hit["normal"]
				if n.y < 0.6:
					p[i] = (hit["position"] as Vector3) + n * float(RAD[i])
					prev[i] = p[i]


	var biggest: float = 0.0
	for i in p.size():
		biggest = maxf(biggest, p[i].distance_to(before[i]))
	_still = _still + dt if biggest < dt*0.20 else 0.0
	if (_still > 0.5 and age > 1.0) or age > 5.0:
		settled = true

# колени сгибаются только вперёд, локти — только назад
func _bend_limits() -> void:
	var fwd: Vector3 = _forward()
	for leg in [[LHIP, LKN, LFT], [RHIP, RKN, RFT]]:
		var d: float = (p[leg[1]] - (p[leg[0]] + p[leg[2]]) * 0.5).dot(fwd)
		if d < 0.0:
			_nudge(leg[1], -fwd * d * 0.12)
	for arm in [[LSH, LEL, LHA], [RSH, REL, RHA]]:
		var d: float = (p[arm[1]] - (p[arm[0]] + p[arm[2]]) * 0.5).dot(fwd)
		if d > 0.0:
			_nudge(arm[1], -fwd * d * 0.1)

# поправка позиции почти без добавления скорости
func _nudge(i: int, c: Vector3) -> void:
	p[i] = p[i] + c
	prev[i] = prev[i] + c * 0.92

func _frame(right: Vector3, up: Vector3) -> Basis:
	var u: Vector3 = up.normalized()
	var r: Vector3 = right - u * right.dot(u)
	if r.length_squared() < 0.000001:
		r = u.cross(Vector3.FORWARD)
	r = r.normalized()
	return Basis(r, u, r.cross(u))

func _arc(from: Vector3, to: Vector3) -> Basis:
	var a: Vector3 = from.normalized()
	var b: Vector3 = to.normalized()
	if a.length_squared() < 0.5 or b.length_squared() < 0.5 or a.dot(b) < -0.999:
		return Basis()
	return Basis(Quaternion(a, b))

func _put(bone: int, basis: Basis, origin: Vector3) -> void:
	skel.set_bone_global_pose_override(bone, Transform3D(basis, origin), 1.0, true)

## Переносим частицы на кости
func apply() -> void:
	if skel == null:
		return
	var inv: Transform3D = skel.global_transform.affine_inverse()
	var P: Array[Vector3] = []
	var S: Array[Vector3] = []
	for k in p.size():
		P.append(inv * p[k])
		S.append(_base[k].origin)

	var dh: Basis = _frame(P[RHIP] - P[LHIP], P[CHEST] - P[HIP]) * _frame(S[RHIP] - S[LHIP], S[CHEST] - S[HIP]).transposed()
	var dc: Basis = _frame(P[RSH] - P[LSH], P[CHEST] - P[HIP]) * _frame(S[RSH] - S[LSH], S[CHEST] - S[HIP]).transposed()
	_put(_idx[HIP], dh * _base[HIP].basis, P[HIP])
	if _mid_idx != -1:
		var qm: Quaternion = dh.get_rotation_quaternion().slerp(dc.get_rotation_quaternion(), 0.5)
		_put(_mid_idx, Basis(qm) * _mid_base.basis, P[HIP].lerp(P[CHEST], _mid_t))
	_put(_idx[CHEST], dc * _base[CHEST].basis, P[CHEST])
	var head_d: Basis = _arc(dc * (S[HEAD] - S[CHEST]), P[HEAD] - P[CHEST]) * dc
	_put(_idx[HEAD], head_d * _base[HEAD].basis, P[HEAD])

	for limb in [[LSH, LEL, LHA, dc], [RSH, REL, RHA, dc], [LHIP, LKN, LFT, dh], [RHIP, RKN, RFT, dh]]:
		var a: int = limb[0]
		var b: int = limb[1]
		var c: int = limb[2]
		var parent: Basis = limb[3]
		var du: Basis = _arc(parent * (S[b] - S[a]), P[b] - P[a]) * parent
		var dl: Basis = _arc(du * (S[c] - S[b]), P[c] - P[b]) * du
		_put(_idx[a], du * _base[a].basis, P[a])
		_put(_idx[b], dl * _base[b].basis, P[b])
		_put(_idx[c], dl * _base[c].basis, P[c])

func hip_pos() -> Vector3:
	return p[HIP]

func chest_pos() -> Vector3:
	return p[CHEST]
