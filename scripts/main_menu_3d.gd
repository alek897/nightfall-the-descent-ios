extends Node3D

@onready var lobby_root: Node3D = $LobbyRoot
@onready var character_root: Node3D = $CharacterRoot
@onready var weapon_holder: Node3D = $CharacterRoot/WeaponAnchor/WeaponPivot
@onready var weapon_anchor: Node3D = $CharacterRoot/WeaponAnchor
@onready var camera: Camera3D = $Camera3D

var _skeleton: Skeleton3D = null
var _bone_hips: int = -1
var _bone_spine1: int = -1
var _bone_spine2: int = -1
var _bone_head: int = -1
var _bone_r_arm: int = -1
var _bone_r_forearm: int = -1
var _bone_l_arm: int = -1
var _bone_l_forearm: int = -1

var _rest_spine1: Quaternion = Quaternion.IDENTITY
var _rest_spine2: Quaternion = Quaternion.IDENTITY
var _rest_head: Quaternion = Quaternion.IDENTITY
var _rest_r_arm: Quaternion = Quaternion.IDENTITY
var _rest_r_forearm: Quaternion = Quaternion.IDENTITY
var _rest_l_arm: Quaternion = Quaternion.IDENTITY
var _rest_l_forearm: Quaternion = Quaternion.IDENTITY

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
	# Exact metric alignment computed from GLB bounding boxes:
	# Character height: 1.82m, feet at Y=0.0
	# M4 Glacier size: 0.076m x 0.29m x 0.928m, X-center offset +0.116m
	weapon_holder.position = Vector3(-0.116, 0.0, 0.048)

	# Pose weapon diagonally across chest matching the reference screenshot:
	# Buttstock upper viewer-left, muzzle pointing lower viewer-right.
	weapon_anchor.position = Vector3(0.02, 1.24, 0.20)
	weapon_anchor.rotation_degrees = Vector3(-8.0, 108.0, -18.0)
	_base_weapon_pos = weapon_anchor.position
	_base_weapon_rot = weapon_anchor.rotation_degrees

	_skeleton = _find_skeleton(character_root)
	if _skeleton != null:
		_cache_bones()

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

func _find_bone_by_substr(substr: String) -> int:
	if _skeleton == null:
		return -1
	var target := substr.to_lower()
	for i in range(_skeleton.get_bone_count()):
		var bname := _skeleton.get_bone_name(i).to_lower()
		if bname.contains(target):
			return i
	return -1

func _cache_bones() -> void:
	_bone_hips = _find_bone_by_substr("hips")
	_bone_spine1 = _find_bone_by_substr("spine1")
	_bone_spine2 = _find_bone_by_substr("spine2")
	_bone_head = _find_bone_by_substr("head_06")
	if _bone_head == -1:
		_bone_head = _find_bone_by_substr("head")
	_bone_r_arm = _find_bone_by_substr("rightarm")
	_bone_r_forearm = _find_bone_by_substr("rightforearm")
	_bone_l_arm = _find_bone_by_substr("leftarm")
	_bone_l_forearm = _find_bone_by_substr("leftforearm")

	if _bone_spine1 >= 0:
		_rest_spine1 = _skeleton.get_bone_rest(_bone_spine1).basis.get_rotation_quaternion()
	if _bone_spine2 >= 0:
		_rest_spine2 = _skeleton.get_bone_rest(_bone_spine2).basis.get_rotation_quaternion()
	if _bone_head >= 0:
		_rest_head = _skeleton.get_bone_rest(_bone_head).basis.get_rotation_quaternion()
	if _bone_r_arm >= 0:
		_rest_r_arm = _skeleton.get_bone_rest(_bone_r_arm).basis.get_rotation_quaternion()
	if _bone_r_forearm >= 0:
		_rest_r_forearm = _skeleton.get_bone_rest(_bone_r_forearm).basis.get_rotation_quaternion()
	if _bone_l_arm >= 0:
		_rest_l_arm = _skeleton.get_bone_rest(_bone_l_arm).basis.get_rotation_quaternion()
	if _bone_l_forearm >= 0:
		_rest_l_forearm = _skeleton.get_bone_rest(_bone_l_forearm).basis.get_rotation_quaternion()

func _input(event: InputEvent) -> void:
	# Drag character horizontally on screen center to inspect 3D model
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

	# Smooth orbit yaw interpolation
	_current_yaw = lerpf(_current_yaw, _target_yaw, clampf(delta * 8.0, 0.0, 1.0))
	character_root.rotation.y = _current_yaw

	# Gentle cinematic camera sway matching live lobby
	camera.position.x = _base_cam_pos.x + sin(_time * 0.35) * 0.055
	camera.position.y = _base_cam_pos.y + sin(_time * 0.52) * 0.018

	# Breathing & subtle weapon bob
	var breath := sin(_time * 1.9)
	var sway := sin(_time * 0.85)
	weapon_anchor.position = _base_weapon_pos + Vector3(sway * 0.006, breath * 0.011, 0.0)
	weapon_anchor.rotation_degrees = _base_weapon_rot + Vector3(breath * 0.8, sway * 1.0, 0.0)

	# Procedural Mixamo idle animation + rifle-holding arm pose
	if _skeleton != null:
		if _bone_spine1 >= 0:
			var q := _rest_spine1 * Quaternion.from_euler(Vector3(deg_to_rad(breath * 1.2), deg_to_rad(sway * 0.8), 0.0))
			_skeleton.set_bone_pose_rotation(_bone_spine1, q)
		if _bone_spine2 >= 0:
			var q2 := _rest_spine2 * Quaternion.from_euler(Vector3(deg_to_rad(breath * 1.5), deg_to_rad(-sway * 0.6), 0.0))
			_skeleton.set_bone_pose_rotation(_bone_spine2, q2)
		if _bone_head >= 0:
			var qh := _rest_head * Quaternion.from_euler(Vector3(deg_to_rad(-breath * 1.0), deg_to_rad(sway * 2.5), 0.0))
			_skeleton.set_bone_pose_rotation(_bone_head, qh)
		# Arms brought forward to cradle the M4 Glacier diagonally across the torso
		if _bone_r_arm >= 0:
			var qr := _rest_r_arm * Quaternion.from_euler(Vector3(deg_to_rad(42.0 + breath * 1.2), deg_to_rad(14.0), deg_to_rad(52.0)))
			_skeleton.set_bone_pose_rotation(_bone_r_arm, qr)
		if _bone_r_forearm >= 0:
			var qrf := _rest_r_forearm * Quaternion.from_euler(Vector3(deg_to_rad(28.0), deg_to_rad(0.0), deg_to_rad(58.0)))
			_skeleton.set_bone_pose_rotation(_bone_r_forearm, qrf)
		if _bone_l_arm >= 0:
			var ql := _rest_l_arm * Quaternion.from_euler(Vector3(deg_to_rad(46.0 + breath * 1.2), deg_to_rad(-24.0), deg_to_rad(-48.0)))
			_skeleton.set_bone_pose_rotation(_bone_l_arm, ql)
		if _bone_l_forearm >= 0:
			var qlf := _rest_l_forearm * Quaternion.from_euler(Vector3(deg_to_rad(18.0), deg_to_rad(-22.0), deg_to_rad(-48.0)))
			_skeleton.set_bone_pose_rotation(_bone_l_forearm, qlf)
