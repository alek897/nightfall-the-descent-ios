extends RefCounted
## Общая "физика тела" для копов и ОМОНа: красивое падение, оброненный ствол,
## лужа крови, пинки по телу.

const Ragdoll = preload("res://scripts/combat/Ragdoll.gd")
const CombatVFX = preload("res://scripts/CombatVFX.gd")

var rag = null
var _gun: Node3D = null
var _gun_vel := Vector3.ZERO
var _gun_floor: float = 0.0
var _kick_cd: float = 0.0
var _pool_t: float = -1.0
var _pooled: bool = false

## поворот одной кости вокруг мировой оси (вздрагивание, наклон, скручивание)
static func twist_bone(skel: Skeleton3D, idx: int, axis_world: Vector3, angle: float) -> void:
	if skel == null or idx < 0 or absf(angle) < 0.001 or axis_world.length_squared() < 0.001:
		return
	var axis: Vector3 = (skel.global_basis.inverse() * axis_world).normalized()
	var t: Transform3D = skel.get_bone_global_pose(idx)
	skel.set_bone_global_pose_override(idx, Transform3D(Basis(axis, angle) * t.basis, t.origin), 1.0, true)

func die(cop: CharacterBody3D, skel: Skeleton3D, anim: AnimationPlayer, gun: Node3D, kind: String, dir: Vector3) -> bool:
	var floor_y: float = cop.global_position.y
	var space: PhysicsDirectSpaceState3D = cop.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(cop.global_position + Vector3.UP * 0.6, cop.global_position + Vector3.DOWN * 3.0, 1)
	var hit: Dictionary = space.intersect_ray(q)
	if not hit.is_empty():
		floor_y = (hit["position"] as Vector3).y
	if anim != null:
		anim.pause()
	cop.collision_layer = 0
	cop.collision_mask = 0
	var momentum := cop.velocity
	cop.velocity = Vector3.ZERO

	rag = Ragdoll.new()
	if not rag.setup(skel, floor_y):
		rag = null
		return false
	rag.inherit_motion(momentum)
	rag.push(kind, dir)
	rag.apply()

	if gun != null and gun.visible:
		_gun = gun
		_gun_floor = floor_y + 0.04
		_gun_vel = Vector3(dir.x, 0.0, dir.z) * 1.3 + Vector3(randf_range(-0.8, 0.8), 1.8, randf_range(-0.8, 0.8))
	_pool_t = 1.7
	return true

func update(cop: CharacterBody3D, player: Node3D, delta: float) -> void:
	if rag == null:
		return
	_kick_cd -= delta
	if player != null and _kick_cd <= 0.0:
		var pv: Vector3 = (player as CharacterBody3D).velocity
		pv.y = 0.0
		var d: Vector3 = rag.hip_pos() - player.global_position
		if Vector2(d.x, d.z).length() < 0.75 and pv.length() > 0.8:
			_kick_cd = 0.45
			rag.kick(player.global_position + pv.normalized() * 0.35, pv * 0.55 + Vector3.UP * 0.5)
			AudioManager.play_at("bodyfall", rag.hip_pos(), -9.0, 1.2)

	if not rag.settled:
		rag.step(delta, cop.get_world_3d().direct_space_state)
		var hip: Vector3 = rag.hip_pos()
		cop.global_position = Vector3(hip.x, rag.floor_y, hip.z)
		rag.apply()

	if _gun != null:
		_gun_vel.y -= 12.0 * delta
		var at: Vector3 = _gun.global_position + _gun_vel * delta
		if at.y <= _gun_floor:
			at.y = _gun_floor
			AudioManager.play_at("weapon_drop", at, -4.0)
			_gun.global_transform = Transform3D(Basis(Vector3.UP, randf() * TAU) * Basis(Vector3.FORWARD, PI * 0.5), at)
			_gun = null
		else:
			_gun.global_position = at
			_gun.rotate_x(7.0 * delta)

	if not _pooled and _pool_t > 0.0:
		_pool_t -= delta
		if _pool_t <= 0.0:
			_pooled = true
			CombatVFX.blood_pool(cop.get_parent(), rag.chest_pos())
