extends Node
const CopBody := preload("res://scripts/combat/CopBody.gd")
## Хват АК-74 и пистолета: IK без скручивания локтей, ориентация кистей, пальцы,
## доставание / убирание пистолета и перезарядка с настоящим магазином.
const DRAW := 0.6
const HOLSTER := 0.45
var p: Node
var sk: Skeleton3D
var draw_t := 0.0
var holster_t := 0.0
var _last := "fist"
var _mag: Node3D
var _mag_rest: Transform3D
var _dropped := false
var _sling: Node3D
var _round: MeshInstance3D
var _phase := 0.0
var _breath := 0.0

func begin_reload() -> void:
	_dropped = false

func carry() -> void:
	if _sling == null:
		return
	_sling.visible = p.has_ak and not p.has_shotgun and p.equipped_weapon != "ak74" and not p.is_dead and p.vehicle == null
	if not _sling.visible:
		return
	var a := _w(_b("L_Upperarm"))
	var b := _w(_b("R_Upperarm"))
	var side := (a - b).normalized()
	var back := Vector3.UP.cross(side).normalized()
	var drop := (Vector3.DOWN + side * (0.34 + 0.035 * sin(_phase))).normalized()
	var across := drop.cross(back).normalized()
	var rot := Basis(drop, across, drop.cross(across)).orthonormalized()
	_sling.global_transform = Transform3D(rot.scaled(Vector3.ONE * 0.89), (a+b)*0.5 + back*(0.16 if SettingsManager.equipped_hoody or SettingsManager.equipped_uniform else 0.121) + Vector3.DOWN*0.255 - across*0.17)


func setup(player: Node) -> void:
	p = player
	sk = p._skel
	_mag = p._ak74_pivot.find_child("Magazine", true, false)
	if _mag != null:
		_mag_rest = _mag.transform
		_sling = p._ak74_pivot.get_node("AK74Mesh").duplicate() as Node3D
		p.add_child(_sling)
		_sling.visible = false
		_round = MeshInstance3D.new()
		var brass := CapsuleMesh.new()
		brass.radius = 0.005
		brass.height = 0.049
		brass.radial_segments = 8
		brass.rings = 2
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.92,0.62,0.18)
		mat.metallic = 0.55
		brass.material = mat
		_round.mesh = brass
		_round.position = Vector3(-0.023,0.183,0.0)
		_round.rotation.z = PI/2
		_round.visible = false
		_mag.add_child(_round)

func _b(n: String) -> int:
	return sk.find_bone(n)

func _w(i: int) -> Vector3:
	return sk.global_transform * sk.get_bone_global_pose(i).origin

func _pose(i: int, t: Transform3D) -> void:
	sk.set_bone_global_pose_override(i, t, 1.0, true)

## путь по ключам [[время, точка], ...]
func _path(keys: Array, t: float) -> Vector3:
	for i in range(1, keys.size()):
		if t <= keys[i][0]:
			var a: float = smoothstep(keys[i - 1][0], keys[i][0], t)
			return (keys[i - 1][1] as Vector3).lerp(keys[i][1], a)
	return keys[-1][1]

## рука: запястье в target, локоть к pole; fingers/palm — куда смотрят пальцы и ладонь
func arm(s: String, target: Vector3, pole: Vector3, fingers: Vector3, palm: Vector3, curl: float, trigger := false) -> void:
	var u := _b(s + "_Upperarm")
	var f := _b(s + "_Forearm")
	var h := _b(s + "_Hand")
	var inv := sk.global_transform.affine_inverse()
	var tu := sk.get_bone_global_pose(u)
	var tf := sk.get_bone_global_pose(f)
	var th := sk.get_bone_global_pose(h)
	var goal := inv * target
	var l1 := tu.origin.distance_to(tf.origin)
	var l2 := tf.origin.distance_to(th.origin)
	var to := goal - tu.origin
	var d := clampf(to.length(), absf(l1 - l2) + 0.02, (l1 + l2) * 0.985)
	var dir := to.normalized()
	var ca := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var side := inv * pole - tu.origin
	side = (side - dir * side.dot(dir)).normalized()
	var elbow := tu.origin + dir * l1 * ca + side * l1 * sqrt(1.0 - ca * ca)
	var wrist := tu.origin + dir * d
	var q1 := Quaternion((tf.origin - tu.origin).normalized(), (elbow - tu.origin).normalized())
	_pose(u, Transform3D(Basis(q1) * tu.basis, tu.origin))
	# предплечье наследует поворот плеча и только доворачивается — без перекручивания
	var fdir := (wrist - elbow).normalized()
	var q2 := Quaternion((q1 * (th.origin - tf.origin)).normalized(), fdir) * q1
	# ориентация кисти из позы покоя
	var rest := sk.get_bone_global_rest(h)
	var mid := rest.affine_inverse() * sk.get_bone_global_rest(_b(s + "_Mid1")).origin
	var across := rest.affine_inverse() * sk.get_bone_global_rest(_b(s + "_Index1")).origin - rest.affine_inverse() * sk.get_bone_global_rest(_b(s + "_Pinky1")).origin
	var lf := mid.normalized()
	var ln := lf.cross(across).normalized()
	var flip := 1.0
	if (rest.basis * ln).y > 0.0: # в T-позе ладонь смотрит вниз
		flip = -1.0
	ln *= flip
	var wf := (inv.basis * fingers).normalized()
	var wn := inv.basis * palm
	wn = (wn - wf * wn.dot(wf)).normalized()
	var local := Basis(lf, ln, lf.cross(ln))
	var world := Basis(wf, wn, wf.cross(wn))
	var hb := (world * local.inverse()).orthonormalized() * Basis.from_scale(th.basis.get_scale())
	# половину прокрутки запястья берёт на себя предплечье
	var natural := (Basis(q2) * th.basis).get_rotation_quaternion()
	var diff := hb.get_rotation_quaternion() * natural.inverse()
	var proj := fdir * Vector3(diff.x, diff.y, diff.z).dot(fdir)
	var twist := Quaternion(proj.x, proj.y, proj.z, diff.w).normalized()
	var half := Quaternion.IDENTITY.slerp(twist, 0.5)
	_pose(f, Transform3D(Basis(half * q2) * tf.basis, elbow))
	_pose(h, Transform3D(hb, wrist))
	# пальцы обхватывают рукоять
	var axis := (world * Vector3(0, 0, 1)).normalized()
	if axis.cross(wf).dot(wn) < 0.0:
		axis = -axis
	for n in ["Index", "Mid", "Ring", "Pinky"]:
		var c := curl
		if trigger and n == "Index":
			c *= 0.12 if p.is_reloading else (0.47 if p._ak74_kick > 0.009 else 0.30)
		for k in [1, 2, 3]:
			var i := _b("%s_%s%d" % [s, n, k])
			if i < 0:
				continue
			var par := sk.get_bone_parent(i)
			var t := sk.get_bone_global_pose(par) * sk.get_bone_rest(i)
			_pose(i, Transform3D(Basis(axis, c) * t.basis, t.origin))

func _process(delta: float) -> void:
	_phase += delta * clampf(Vector2(p.velocity.x,p.velocity.z).length() * 2.8, 0.0, 17.0)
	_breath += delta * 2.55
	draw_t = maxf(0.0, draw_t - delta)
	holster_t = maxf(0.0, holster_t - delta)

func apply() -> void:
	var w: String = p.equipped_weapon
	carry()
	if _round != null:
		_round.visible = false
	if w != _last:
		if w == "pm" or w == "ak74":
			draw_t = DRAW if w == "pm" else 0.34
			holster_t = 0.0
		elif _last == "pm" and w == "fist":
			holster_t = HOLSTER
		if w == "fist":
			draw_t = 0.0
		_last = w
	if _mag != null:
		_mag.transform = _mag_rest
		_mag.visible = true
	var fwd: Vector3 = p.model_pivot.global_basis.z.normalized().rotated(Vector3.UP, p._twist)
	var right := fwd.cross(Vector3.UP).normalized()
	if w == "pm" or holster_t > 0.0:
		_pistol(fwd, right)
	elif w == "ak74":
		_rifle(fwd, right)

func _pitch() -> float:
	if (p.is_aiming or p.is_fire_held or p._aim_hold > 0.0) and p.camera_rig != null:
		return clampf(p.camera_rig.pitch_rad * 0.55, -0.38, 0.38)
	return 0.0

func _pistol(fwd: Vector3, right: Vector3) -> void:
	var sh := _w(_b("R_Upperarm"))
	var at := func(f: float, r: float, u: float) -> Vector3:
		return sh + fwd * f + right * r + Vector3.UP * u
	var hip: Vector3 = at.call(-0.08, 0.10, -0.40)
	var low: Vector3 = at.call(0.25, 0.07, -0.34)
	var aim_d := fwd.rotated(-right,-_pitch()).normalized()
	var aimed: Vector3 = sh + aim_d * 0.50 - right * 0.02
	var blend: float = p._aim_blend
	var grip: Vector3 = low.lerp(aimed, blend) - aim_d * p._ak74_kick * 0.5
	var z := (fwd * 0.9 - Vector3.UP * 0.42).normalized().slerp(aim_d, blend)
	var out := 1.0
	if p.equipped_weapon != "pm": # убираем: к бедру
		out = holster_t / HOLSTER
		grip = hip.lerp(grip, smoothstep(0.0, 1.0, out))
		z = Vector3.DOWN.slerp(z, out)
	elif draw_t > 0.0:
		out = 1.0 - draw_t / DRAW
		var rest_at: Vector3 = at.call(0.0, 0.06, -0.55)
		grip = _path([[0.0, rest_at], [0.35, hip], [1.0, grip]], out)
		z = Vector3.DOWN.slerp(z.normalized(), smoothstep(0.35, 1.0, out))
	var rl := 0.0
	if p.is_reloading:
		rl = 1.0 - p._reload_timer / p.reload_duration
		var k := smoothstep(0.0, 0.2, rl) * (1.0 - smoothstep(0.8, 1.0, rl))
		grip = grip.lerp(at.call(0.22, -0.10, -0.32), k)
		z = z.slerp((fwd * 0.8 - right * 0.5 + Vector3.UP * 0.2).normalized(), k)
	z = z.normalized()
	var x := Vector3.UP.cross(z).normalized()
	if x.length() < 0.5:
		x = -right
	var y := z.cross(x).normalized()
	var basis := Basis(x, y, z)
	if p._ak74_kick > 0.0005:
		basis = basis * Basis(Vector3.RIGHT, -p._ak74_kick * 2.5)
	p._ak74_pivot.global_transform = Transform3D(basis, grip)
	p._ak74_pivot.visible = out > 0.3 or p.equipped_weapon == "pm" and draw_t <= 0.0
	p._pm_mesh.visible = true
	p._ak74_pivot.get_node("AK74Mesh").visible = false
	arm("R", grip - z * 0.070 - x * 0.025 + y * 0.017, at.call(-0.15, 0.40, -0.45), (z - y * 0.15), x, 1.25, true)
	if rl <= 0.0 and out > 0.0:
		var shoulder := _w(_b("L_Upperarm"))
		var support := grip - z*0.083 + x*0.046 - y*0.014
		var weight := smoothstep(0.28,0.95,out)
		arm("L", (shoulder + Vector3.DOWN * 0.49).lerp(support,weight), shoulder - right*0.25 + Vector3.DOWN*0.45, z - x*0.18, -x, 0.93)
	if rl > 0.0:
		var ls := _w(_b("L_Upperarm"))
		var well := grip - y * 0.10
		var belt := ls + Vector3.DOWN * 0.45 + fwd * 0.08
		
		var hand := _path([[0.0, grip + x*0.05 - y*0.046], [0.2, well], [0.45, belt], [0.7, well], [0.8, grip + y * 0.03], [1.0, grip + x*0.05 - y*0.046]], rl)
		arm("L", hand - fwd * 0.05, ls - right * 0.4 + Vector3.DOWN * 0.3 - fwd * 0.2, fwd + right * 0.5, Vector3.UP, 0.8)

func _rifle(fwd: Vector3, right: Vector3) -> void:
	var blend: float = p._aim_blend
	var elapsed: float = p._since_shot
	var pump := (smoothstep(0.16,0.36,elapsed) - smoothstep(0.39,0.62,elapsed)) if p.has_shotgun else 0.0
	var recoil := sin(PI * clampf(elapsed / 0.24,0.0,1.0)) * exp(-elapsed*6.0)
	CopBody.twist_bone(sk,_b("Spine02"),right,0.064*recoil + 0.035*pump)
	# стойка вполоборота: левое плечо вперёд, голова прижимается к прикладу
	CopBody.twist_bone(sk, _b("Spine01"), Vector3.UP, -0.45)
	CopBody.twist_bone(sk, _b("NeckTwist01"), Vector3.UP, 0.40)
	CopBody.twist_bone(sk, _b("NeckTwist02"), fwd, 0.23 * blend)
	CopBody.twist_bone(sk, _b("Head"), -right, 0.15 * blend)
	var rs := _w(_b("R_Upperarm"))
	var ls := _w(_b("L_Upperarm"))
	var aim_d := fwd.rotated(-right,-_pitch()).normalized()
	var run := clampf(Vector2(p.velocity.x, p.velocity.z).length() / 5.0, 0.0, 1.0)
	var sway := sin(_phase) * run * (1.0 - 0.87 * blend)
	var z := (fwd * 0.75 - right * 0.45 - Vector3.UP * (0.45 - sway * 0.08)).normalized().slerp(aim_d, blend)
	var raise_amount := smoothstep(0.0, 0.34, draw_t)
	z = z.slerp((Vector3.DOWN + fwd * 0.24).normalized(), raise_amount)
	var rl := 0.0
	var k := 0.0
	if p.is_reloading:
		rl = 1.0 - p._reload_timer / p.reload_duration
		k = smoothstep(0.0, 0.15, rl) * (1.0 - smoothstep(0.85, 1.0, rl))
		z = z.slerp((fwd - right * 0.35 + Vector3.UP * 0.12).normalized(), k)
	z = z.normalized()
	var y := (Vector3.UP - z * z.y).normalized()
	var x := y.cross(z).normalized()
	var basis := Basis(x, y, z)
	if k > 0.0:
		basis = Basis(z, 0.35 * k) * basis
	if p._ak74_kick > 0.0005:
		basis = basis * Basis(Vector3.RIGHT, -p._ak74_kick * 0.95)
	var sc := 0.92
	var butt: Vector3 = rs - right * 0.05 + fwd * (0.05 - p._ak74_kick * 0.5) + Vector3.UP * -0.03
	butt += Vector3.UP * (0.092 * blend + 0.004 * sin(_breath) + 0.009 * sway)
	butt += right * (0.014 * run * cos(_phase) + 0.075 * raise_amount) + fwd * 0.12 * raise_amount
	butt += (Vector3.UP * (-0.14 + sway * 0.02) + right * 0.03) * (1.0 - blend)
	butt += (Vector3.UP * -0.10 + fwd * 0.03) * k
	var xf := Transform3D(basis.scaled(Vector3.ONE * sc), butt - basis * (Vector3(0.0, -0.037, -0.451) * sc))
	p._ak74_pivot.global_transform = xf
	var gy := basis.y
	var gz := basis.z
	var gx := basis.x
	var grip := xf * Vector3(0.0, -0.060, -0.185)
	arm("R", grip - gz * 0.065 - gx * 0.028 + gy * 0.005, rs + right * 0.45 + Vector3.DOWN * 0.35 - fwd * 0.1, gz - gy * 0.25, gx, 1.25, true)
	# цевьё: берём самую дальнюю точку, до которой левая рука реально дотягивается
	var reach := (_w(_b("L_Upperarm")).distance_to(_w(_b("L_Forearm"))) + _w(_b("L_Forearm")).distance_to(_w(_b("L_Hand")))) * 0.95
	var hz := 0.16
	var hand := Vector3.ZERO
	while true:
		hand = xf * Vector3(0.0, -0.018, hz) - gy * 0.035 + gx * 0.035
		if hand.distance_to(ls) <= reach or hz <= 0.0:
			break
		hz -= 0.015
	if p.has_shotgun:
		hand = xf * Vector3(0.032,-0.059,0.211-0.104*pump)
		if is_instance_valid(p.pump_slide):
			p.pump_slide.position.x = -0.104*pump
	var fingers := -gx * 0.8 + gz * 0.5
	if rl > 0.0:
		var well := xf * Vector3(0.0, -0.12, -0.075) + gx * 0.044
		var belt := ls + Vector3.DOWN * 0.47 + fwd * 0.17 - right * 0.02
		var free := well - gy * 0.19 + gz * 0.034
		var lever := xf * Vector3(-0.04,0.02,-0.08)
		if p.has_shotgun:
			var port := xf * Vector3(0,-0.072,0.036)
			hand = _path([[0.0,hand],[0.28,belt],[0.54,port-gy*0.07],[0.7,port],[0.83,port+gz*0.04],[1.0,hand]],rl)
		else:
			hand = _path([[0.0,hand],[0.19,well],[0.31,free],[0.46,belt],[0.53,belt],[0.61,free],[0.70,well],[0.78,lever if p.reload_empty else hand],[0.83,lever-gz*0.09 if p.reload_empty else hand],[1.0,hand]],rl)
			_reload_mag(rl, hand, well, xf)
		fingers = fingers.slerp(gz, k).normalized()
	arm("L", hand, ls - right * 0.25 + Vector3.DOWN * 0.55, fingers, gy.slerp(-gx,k*0.86), 1.0 - k*0.20)

func _reload_mag(t: float, hand: Vector3, well: Vector3, xf: Transform3D) -> void:
	if _mag == null:
		return
	var parent := _mag.get_parent() as Node3D
	if t > 0.19 and t < 0.70:
		var shift := hand - well
		_mag.global_transform = Transform3D(parent.global_basis * _mag_rest.basis, parent.global_transform * _mag_rest.origin + shift)
		_mag.visible = t >= 0.51 or (t < 0.46 and (not p.reload_empty or t < 0.31))
		_round.visible = t >= 0.51 or p.ammo_mag > 1
	if not p.reload_empty or t < 0.31 or _dropped:
		return
	_dropped = true
	var body := RigidBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.035, 0.16, 0.09)
	cs.shape = box
	body.add_child(cs)
	var copy := _mag.duplicate() as MeshInstance3D
	body.add_child(copy)
	p.get_parent().add_child(body)
	body.global_transform = Transform3D(xf.basis.orthonormalized(), xf * Vector3(0,-0.29,0.01))
	copy.global_transform = parent.global_transform * _mag_rest
	copy.global_position += xf.basis * Vector3(0,-0.19,0.034)
	copy.visible = true
	copy.get_child(-1).visible = false
	body.linear_velocity = xf.basis * Vector3(0.23,-0.65,0.32) + p.velocity
	body.angular_velocity = Vector3(3.1,1.2,-2.3)
	body.contact_monitor = true
	body.max_contacts_reported = 1
	body.body_entered.connect(func(_other): AudioManager.play_at("weapon_drop",body.global_position,-5.0,1.3),CONNECT_ONE_SHOT)
	get_tree().create_timer(4.0).timeout.connect(body.queue_free)
