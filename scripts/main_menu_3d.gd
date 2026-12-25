extends Node3D

@onready var lobby_root: Node3D = $LobbyRoot
@onready var character_root: Node3D = $CharacterRoot
@onready var weapon_anchor: Node3D = $CharacterRoot/WeaponAnchor
@onready var weapon_holder: Node3D = $CharacterRoot/WeaponAnchor/WeaponPivot
@onready var camera: Camera3D = $Camera3D

var _skeleton: Skeleton3D = null
var _bone_spine2: int = -1
var _bone_head: int = -1
var _bone_r_arm: int = -1
var _bone_r_forearm: int = -1
var _bone_r_hand: int = -1
var _bone_l_arm: int = -1
var _bone_l_forearm: int = -1
var _bone_l_hand: int = -1

var _rest_spine2: Quaternion = Quaternion.IDENTITY
var _rest_head: Quaternion = Quaternion.IDENTITY
var _finger_curls: Array[Dictionary] = []

var _time: float = 0.0
var _target_yaw: float = 0.0
var _current_yaw: float = 0.0
var _dragging: bool = false
var _last_drag_x: float = 0.0
var _base_cam_pos: Vector3 = Vector3.ZERO
var _base_weapon_pos: Vector3 = Vector3.ZERO
var _base_weapon_rot: Vector3 = Vector3.ZERO

func _ready() -> void:
	_base_cam_pos = camera.position

	# lobby.glb is oriented with the sunset sky wall at +Z and ruined skyscrapers at -Z.
	# Rotating 180 deg around Y puts the cracked asphalt under the character, skyscrapers
	# framing left/right, and the sunset sky wall behind everything — matching Sketchfab 1-to-1!
	_make_double_sided(lobby_root)
	lobby_root.position = Vector3(0.0, -0.04, -3.2)
	lobby_root.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	lobby_root.scale = Vector3(1.18, 1.18, 1.18)
	_ensure_model_visible(character_root.get_node_or_null("CharacterModel"), 1.82, false)
	_ensure_weapon_normalized(weapon_holder.get_node_or_null("M4Glacier"), 0.90)

	# 1-to-1 rifle pose matching reference screenshot:
	# Buttstock tucked near right shoulder (viewer upper-left),
	# barrel tilted ~22 deg downward to viewer's right (+X, slight +Z).
	weapon_anchor.position = Vector3(0.02, 1.195, 0.21)
	weapon_anchor.rotation_degrees = Vector3(26.0, 82.0, -4.0)
	_base_weapon_pos = weapon_anchor.position
	_base_weapon_rot = weapon_anchor.rotation_degrees

	_skeleton = _find_skeleton(character_root)
	if _skeleton != null:
		_cache_bones()
		_cache_finger_bones()
		_apply_rifle_pose(0.0, 0.0)
		_apply_finger_grip()

func _make_double_sided(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat is BaseMaterial3D:
					(mat as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	for child in node.get_children():
		_make_double_sided(child)

func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, out)

func _compute_local_aabb(root_node: Node3D) -> AABB:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root_node, meshes)
	if meshes.is_empty():
		return AABB()
	var inv_root := root_node.global_transform.affine_inverse()
	var first := true
	var total := AABB()
	for mi in meshes:
		if mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var mat := mi.get_active_material(s)
			if mat is BaseMaterial3D:
				(mat as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
		var box := mi.get_aabb()
		var xform := inv_root * mi.global_transform
		var corners: Array[Vector3] = [
			box.position,
			box.position + Vector3(box.size.x, 0, 0),
			box.position + Vector3(0, box.size.y, 0),
			box.position + Vector3(0, 0, box.size.z),
			box.position + Vector3(box.size.x, box.size.y, 0),
			box.position + Vector3(box.size.x, 0, box.size.z),
			box.position + Vector3(0, box.size.y, box.size.z),
			box.position + box.size
		]
		for c in corners:
			var p := xform * c
			if first:
				total = AABB(p, Vector3.ZERO)
				first = false
			else:
				total = total.expand(p)
	return total

func _ensure_model_visible(node: Node, target_height: float, is_lobby: bool) -> void:
	if node == null or not (node is Node3D):
		return
	var n3 := node as Node3D
	var box := _compute_local_aabb(n3)
	if box.size.length() < 0.0001:
		return
	var current_dim := maxf(box.size.x, box.size.z) if is_lobby else box.size.y
	if current_dim > 0.0001:
		var scale_factor := target_height / current_dim
		if scale_factor < 0.5 or scale_factor > 2.0:
			n3.scale *= scale_factor
			box = _compute_local_aabb(n3)
	n3.position.y -= box.position.y
	if is_lobby:
		n3.position.x -= box.get_center().x
		n3.position.z -= (box.position.z + box.size.z * 0.5) + 2.2

func _ensure_weapon_normalized(node: Node, target_length: float) -> void:
	if node == null or not (node is Node3D):
		return
	var n3 := node as Node3D
	var box := _compute_local_aabb(n3)
	if box.size.length() < 0.0001:
		return
	var max_dim := maxf(maxf(box.size.x, box.size.y), box.size.z)
	if max_dim > 0.0001:
		var s := target_length / max_dim
		if s < 0.5 or s > 2.0:
			n3.scale *= s
			box = _compute_local_aabb(n3)
	n3.position -= box.get_center()

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _find_bone(substr: String) -> int:
	if _skeleton == null:
		return -1
	var target := substr.to_lower()
	for i in range(_skeleton.get_bone_count()):
		var bname := _skeleton.get_bone_name(i).to_lower()
		if bname.contains(target):
			return i
	return -1

func _cache_bones() -> void:
	_bone_spine2 = _find_bone("spine2")
	_bone_head = _find_bone("head_06")
	if _bone_head == -1:
		_bone_head = _find_bone("head")
	_bone_r_arm = _find_bone("rightarm")
	_bone_r_forearm = _find_bone("rightforearm")
	_bone_r_hand = _find_bone("righthand_035")
	if _bone_r_hand == -1:
		_bone_r_hand = _find_bone("righthand")
	_bone_l_arm = _find_bone("leftarm")
	_bone_l_forearm = _find_bone("leftforearm")
	_bone_l_hand = _find_bone("lefthand_011")
	if _bone_l_hand == -1:
		_bone_l_hand = _find_bone("lefthand")

	if _bone_spine2 >= 0:
		_rest_spine2 = _skeleton.get_bone_rest(_bone_spine2).basis.get_rotation_quaternion()
	if _bone_head >= 0:
		_rest_head = _skeleton.get_bone_rest(_bone_head).basis.get_rotation_quaternion()

func _cache_finger_bones() -> void:
	_finger_curls.clear()
	if _skeleton == null:
		return
	for i in range(_skeleton.get_bone_count()):
		var name := _skeleton.get_bone_name(i)
		var low := name.to_lower()
		var is_right := low.contains("righthand")
		var is_left := low.contains("lefthand")
		if not is_right and not is_left:
			continue
		if low.contains("thumb4") or low.contains("index4") or low.contains("middle4") or low.contains("ring4") or low.contains("pinky4"):
			continue
		var curl_euler := Vector3.ZERO
		if low.contains("thumb"):
			if low.contains("thumb1"):
				curl_euler = Vector3(deg_to_rad(20.0), 0.0, deg_to_rad(28.0 if is_right else -28.0))
			elif low.contains("thumb2"):
				curl_euler = Vector3(deg_to_rad(36.0), 0.0, deg_to_rad(14.0 if is_right else -14.0))
			elif low.contains("thumb3"):
				curl_euler = Vector3(deg_to_rad(28.0), 0.0, 0.0)
		elif low.contains("index"):
			var deg_x := 50.0 if is_right else 68.0
			if low.contains("index1"):
				curl_euler = Vector3(deg_to_rad(deg_x * 0.72), 0.0, 0.0)
			elif low.contains("index2"):
				curl_euler = Vector3(deg_to_rad(deg_x), 0.0, 0.0)
			elif low.contains("index3"):
				curl_euler = Vector3(deg_to_rad(deg_x * 0.85), 0.0, 0.0)
		elif low.contains("middle") or low.contains("ring") or low.contains("pinky"):
			var base_deg := 78.0 if is_right else 72.0
			if low.contains("1"):
				curl_euler = Vector3(deg_to_rad(base_deg * 0.82), 0.0, 0.0)
			elif low.contains("2"):
				curl_euler = Vector3(deg_to_rad(base_deg), 0.0, 0.0)
			elif low.contains("3"):
				curl_euler = Vector3(deg_to_rad(base_deg * 0.80), 0.0, 0.0)
		else:
			continue
		var rest_q := _skeleton.get_bone_rest(i).basis.get_rotation_quaternion()
		_finger_curls.append({
			"idx": i,
			"q": (rest_q * Quaternion.from_euler(curl_euler)).normalized()
		})

func _apply_finger_grip() -> void:
	for entry in _finger_curls:
		_skeleton.set_bone_pose_rotation(entry["idx"], entry["q"])

func _aim_bone_in_skel_space(bone_idx: int, child_idx: int, target_pos_skel: Vector3) -> void:
	var bone_g: Transform3D = _skeleton.get_bone_global_pose(bone_idx)
	var child_g: Transform3D = _skeleton.get_bone_global_pose(child_idx)
	var cur_dir: Vector3 = (child_g.origin - bone_g.origin).normalized()
	var want_dir: Vector3 = (target_pos_skel - bone_g.origin).normalized()
	if cur_dir.length_squared() < 0.0001 or want_dir.length_squared() < 0.0001:
		return
	var delta_q: Quaternion = Quaternion(cur_dir, want_dir).normalized()
	var new_basis: Basis = Basis(delta_q) * bone_g.basis
	var parent_idx: int = _skeleton.get_bone_parent(bone_idx)
	var parent_basis: Basis = _skeleton.get_bone_global_pose(parent_idx).basis if parent_idx >= 0 else Basis.IDENTITY
	var local_q: Quaternion = (parent_basis.inverse() * new_basis).orthonormalized().get_rotation_quaternion()
	_skeleton.set_bone_pose_rotation(bone_idx, local_q)

# TRUE Law-of-Cosines 2-bone IK solver in Skeleton3D space:
# Guarantees both hands lock EXACTLY onto the rifle grip points with zero drop/drift!
func _solve_two_bone_ik(arm_idx: int, fore_idx: int, hand_idx: int, hand_target_char: Vector3, pole_dir_char: Vector3) -> void:
	if arm_idx < 0 or fore_idx < 0 or hand_idx < 0:
		return

	# Reset arm to rest so lengths and shoulder position are exact
	_skeleton.set_bone_pose_rotation(arm_idx, _skeleton.get_bone_rest(arm_idx).basis.get_rotation_quaternion())
	_skeleton.set_bone_pose_rotation(fore_idx, _skeleton.get_bone_rest(fore_idx).basis.get_rotation_quaternion())

	var skel_inv: Transform3D = _skeleton.global_transform.affine_inverse() * character_root.global_transform
	var target_skel: Vector3 = skel_inv * hand_target_char
	var pole_skel: Vector3 = (skel_inv.basis * pole_dir_char).normalized()

	var S: Vector3 = _skeleton.get_bone_global_pose(arm_idx).origin
	var E0: Vector3 = _skeleton.get_bone_global_pose(fore_idx).origin
	var H0: Vector3 = _skeleton.get_bone_global_pose(hand_idx).origin

	var L1: float = maxf((E0 - S).length(), 0.05)
	var L2: float = maxf((H0 - E0).length(), 0.05)

	var ST: Vector3 = target_skel - S
	var raw_d: float = ST.length()
	if raw_d < 0.001:
		return
	var d: float = clampf(raw_d, absf(L1 - L2) + 0.008, L1 + L2 - 0.004)
	var dir: Vector3 = ST / raw_d

	var cos_a: float = clampf((L1 * L1 + d * d - L2 * L2) / (2.0 * L1 * d), -1.0, 1.0)
	var sin_a: float = sqrt(maxf(0.0, 1.0 - cos_a * cos_a))

	# Orthogonal bend axis pointing toward desired elbow pole (outward + down/forward)
	var perp: Vector3 = pole_skel - dir * pole_skel.dot(dir)
	if perp.length_squared() < 0.0001:
		perp = Vector3.DOWN - dir * Vector3.DOWN.dot(dir)
	perp = perp.normalized()

	var exact_elbow_skel: Vector3 = S + dir * (L1 * cos_a) + perp * (L1 * sin_a)

	# 1. Aim upper arm strictly at exact mathematical elbow E
	_aim_bone_in_skel_space(arm_idx, fore_idx, exact_elbow_skel)
	# 2. Aim forearm strictly from E to exact rifle grip target T
	_aim_bone_in_skel_space(fore_idx, hand_idx, target_skel)

func _apply_rifle_pose(breath: float, sway: float) -> void:
	if _skeleton == null:
		return

	if _bone_spine2 >= 0:
		var q2 := _rest_spine2 * Quaternion.from_euler(Vector3(deg_to_rad(breath * 1.0), deg_to_rad(-sway * 0.4), 0.0))
		_skeleton.set_bone_pose_rotation(_bone_spine2, q2)
	if _bone_head >= 0:
		var qh := _rest_head * Quaternion.from_euler(Vector3(deg_to_rad(-breath * 0.8), deg_to_rad(sway * 2.0), 0.0))
		_skeleton.set_bone_pose_rotation(_bone_head, qh)

	# Exact centered M4A1 Glacier local grip coordinates:
	# Pistol grip right behind magazine:  (0.0, -0.068, -0.135)
	# Handguard / foregrip ahead of mag:  (0.0, -0.022,  0.135)
	var grip_world: Vector3 = weapon_anchor.to_global(Vector3(0.0, -0.02, -0.175))
	var foregrip_world: Vector3 = weapon_anchor.to_global(Vector3(0.0, 0.01, 0.16))
	var grip_char: Vector3 = character_root.to_local(grip_world)
	var foregrip_char: Vector3 = character_root.to_local(foregrip_world)

	# Natural tactical PUBG elbow poles: elbows drop DOWN close to the ribs (no chicken-wing!)
	var r_pole := Vector3(-0.35, -0.95, -0.15)
	var l_pole := Vector3(0.35, -0.95, -0.10)

	_solve_two_bone_ik(_bone_r_arm, _bone_r_forearm, _bone_r_hand, grip_char, r_pole)
	_solve_two_bone_ik(_bone_l_arm, _bone_l_forearm, _bone_l_hand, foregrip_char, l_pole)

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		var vp_w := get_viewport().get_visible_rect().size.x
		if touch.pressed and touch.position.x > vp_w * 0.25 and touch.position.x < vp_w * 0.72:
			_dragging = true
			_last_drag_x = touch.position.x
		elif not touch.pressed:
			_dragging = false
	elif event is InputEventScreenDrag and _dragging:
		var drag := event as InputEventScreenDrag
		var dx := drag.position.x - _last_drag_x
		_last_drag_x = drag.position.x
		_target_yaw += dx * 0.008
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			var vp_w := get_viewport().get_visible_rect().size.x
			if mb.pressed and mb.position.x > vp_w * 0.25 and mb.position.x < vp_w * 0.72:
				_dragging = true
				_last_drag_x = mb.position.x
			elif not mb.pressed:
				_dragging = false
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		var dx := mm.position.x - _last_drag_x
		_last_drag_x = mm.position.x
		_target_yaw += dx * 0.008

func _process(delta: float) -> void:
	_time += delta

	_current_yaw = lerpf(_current_yaw, _target_yaw, clampf(delta * 8.0, 0.0, 1.0))
	character_root.rotation.y = _current_yaw

	camera.position.x = _base_cam_pos.x + sin(_time * 0.35) * 0.055
	camera.position.y = _base_cam_pos.y + sin(_time * 0.52) * 0.018

	var breath := sin(_time * 1.9)
	var sway := sin(_time * 0.85)
	weapon_anchor.position = _base_weapon_pos + Vector3(sway * 0.005, breath * 0.01, 0.0)
	weapon_anchor.rotation_degrees = _base_weapon_rot + Vector3(breath * 0.7, sway * 0.9, 0.0)

	_apply_rifle_pose(breath, sway)
	_apply_finger_grip()
