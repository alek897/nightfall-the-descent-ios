extends Node
## Бейсболка: крепится к кости Head, сбивается ударом / пулей / смертью и падает по физике.
const ITEMS := {
	"cap": ["res://assets/models/baseball_cap.glb", Transform3D(Basis(Vector3(-0.00044613, 0.0, -0.00040895), Vector3(-0.00031589, 0.00036538, 0.00034461), Vector3(0.00032202, 0.00060972, -0.00035129)), Vector3(-0.023528, 0.055168, 0.030308))],
	"glasses": ["res://assets/models/glasses.glb", Transform3D(Basis(Vector3(-0.00026047, 0.0, -0.00023877), Vector3(-0.00019555, 0.00021816, 0.00021333), Vector3(0.00014742, 0.00028939, -0.00016081)), Vector3(0.011253, 0.078091, -0.012205))],
}
var item := "cap"
# посадка в локальных координатах кости Head (подогнана по вершинам головы player.glb)

var player: Node3D
var _holder: Node3D
var _dropped: RigidBody3D = null
var _age := 0.0

static func build_on(skel: Skeleton3D, id: String = "cap") -> Node3D:
	if skel == null or skel.find_bone("Head") < 0:
		return null
	var at := BoneAttachment3D.new()
	at.bone_name = "Head"
	skel.add_child(at)
	var holder := Node3D.new()
	holder.transform = ITEMS[id][1]
	at.add_child(holder)
	holder.add_child((load(ITEMS[id][0]) as PackedScene).instantiate())
	return holder

func setup(p: Node3D, skel: Skeleton3D) -> void:
	player = p
	_holder = build_on(skel, item)
	refresh()

func worn() -> bool:
	return _holder != null and _holder.visible

func refresh() -> void:
	if is_instance_valid(_dropped):
		_dropped.queue_free()
	_dropped = null
	if _holder != null:
		_holder.visible = bool(SettingsManager.get("owns_" + item)) and bool(SettingsManager.get("equipped_" + item))

# габариты кепки в мировых координатах относительно holder
func _local_box() -> AABB:
	var box := AABB()
	var first := true
	for mi in _holder.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = _holder.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box

func center() -> Vector3:
	return _holder.global_transform * _local_box().get_center()

## пуля прошла по траектории a -> b
func bullet(a: Vector3, b: Vector3) -> void:
	if not worn() or player.vehicle != null:
		return
	var c := center()
	var near := Geometry3D.get_closest_point_to_segment(c, a, b)
	var head_hit := b.distance_to(c) < 0.3
	if near.distance_to(c) < 0.17 or head_hit:
		knock_off((b - a).normalized() * 3.0)

func knock_off(impulse: Vector3) -> void:
	if not worn():
		return
	var xf := _holder.global_transform
	var box := _local_box()
	var size := box.size * xf.basis.get_scale()
	var body := RigidBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 1
	body.mass = 0.1
	body.linear_damp = 0.4
	body.angular_damp = 1.2
	body.continuous_cd = true
	var mat := PhysicsMaterial.new()
	mat.friction = 0.9
	mat.bounce = 0.12
	body.physics_material_override = mat
	body.transform = Transform3D(xf.basis.orthonormalized(), xf * box.get_center())
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size.abs() * Vector3(0.85, 0.7, 0.85)
	cs.shape = sh
	body.add_child(cs)
	var vis: Node3D = _holder.get_child(0).duplicate()
	var holder_copy := Node3D.new()
	holder_copy.transform = body.transform.affine_inverse() * xf
	holder_copy.add_child(vis)
	body.add_child(holder_copy)
	get_tree().current_scene.add_child(body)
	body.linear_velocity = player.velocity + impulse + Vector3.UP * 1.4
	body.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-4, 4), randf_range(-6, 6))
	_holder.visible = false
	_dropped = body
	var sound: String = item + "_off"
	AudioManager.play_at(sound, xf.origin, 3.0)
	get_tree().create_timer(0.65).timeout.connect(func():
		if is_instance_valid(body):
			AudioManager.play_at(item + "_land", body.global_position, -3.0))
	_age = 0.0

# живой игрок может подобрать кепку, просто подойдя к ней
func _process(delta: float) -> void:
	if not is_instance_valid(_dropped):
		return
	_age += delta
	var d := _dropped.global_position - player.global_position
	if _dropped.global_position.y < -10.0 or (_age > 2.0 and not player.is_dead and player.vehicle == null and Vector2(d.x, d.z).length() < 0.7):
		refresh()
