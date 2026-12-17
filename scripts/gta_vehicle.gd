extends CharacterBody3D
class_name GTAVehicle

@export var is_police := false
@export var max_speed := 22.0
@export var accel := 14.0
@export var reverse_speed := 9.0
@export var turn_speed := 2.45

var driver: Node3D = null
var throttle_input := 0.0
var steer_input := 0.0
var handbrake := false
var speed_fwd := 0.0
var _steer_angle := 0.0
var _cam_yaw := 0.0
var _cam_pitch := -0.18

var body_pivot: Node3D = null
var driver_door_pivot: Node3D = null
var _door_target_ang := 0.0
var _bullet_holes: Array[Node3D] = []
var wheels: Array[Node3D] = []
var brake_lights: Array[MeshInstance3D] = []
var cam_pivot: Node3D = null
var spring_arm: SpringArm3D = null
var camera: Camera3D = null

const GRAVITY := 18.0

func _ready() -> void:
	collision_layer = 1 | 16
	collision_mask = 1
	add_to_group("vehicles")
	_build_collision()
	_build_visual_body()
	_build_chase_camera()
	_build_door_pivot()

func _build_collision() -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.92, 1.38, 4.55)
	cs.shape = box
	cs.position = Vector3(0, 0.72, 0)
	add_child(cs)

func _build_visual_body() -> void:
	body_pivot = Node3D.new()
	add_child(body_pivot)
	if is_police:
		return
	_build_sports_coupe()

func _make_car_mat(col: Color, rough: float = 0.25, metal: float = 0.65, emit_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emit_e
	return m

func _add_part(sz: Vector3, pos: Vector3, mat: StandardMaterial3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	body_pivot.add_child(mi)
	return mi

func _build_sports_coupe() -> void:
	var m_paint := _make_car_mat(Color(0.08, 0.22, 0.48), 0.18, 0.85)
	var m_glass := _make_car_mat(Color(0.06, 0.09, 0.14), 0.08, 0.2)
	var m_trim := _make_car_mat(Color(0.08, 0.09, 0.11), 0.65, 0.3)
	var m_head := _make_car_mat(Color(0.92, 0.96, 1.0), 0.1, 0.0, 3.2)
	var m_tail := _make_car_mat(Color(0.95, 0.12, 0.12), 0.2, 0.0, 1.4)

	# Lower chassis, hood, trunk, cabin, spoiler
	_add_part(Vector3(1.86, 0.50, 4.36), Vector3(0, 0.48, 0), m_paint)
	_add_part(Vector3(1.76, 0.18, 1.45), Vector3(0, 0.76, 1.25), m_paint)
	_add_part(Vector3(1.54, 0.44, 1.95), Vector3(0, 0.92, -0.15), m_glass)
	_add_part(Vector3(1.50, 0.08, 1.45), Vector3(0, 1.15, -0.20), m_paint)
	_add_part(Vector3(1.88, 0.18, 0.24), Vector3(0, 0.30, 2.15), m_trim)
	_add_part(Vector3(1.88, 0.18, 0.24), Vector3(0, 0.30, -2.15), m_trim)
	_add_part(Vector3(1.68, 0.06, 0.22), Vector3(0, 0.84, -2.02), m_trim)

	# Headlights (+Z forward) & Brake lights (-Z rear)
	_add_part(Vector3(0.36, 0.12, 0.06), Vector3(-0.62, 0.56, 2.18), m_head)
	_add_part(Vector3(0.36, 0.12, 0.06), Vector3(0.62, 0.56, 2.18), m_head)
	brake_lights.append(_add_part(Vector3(0.42, 0.12, 0.06), Vector3(-0.60, 0.58, -2.18), m_tail))
	brake_lights.append(_add_part(Vector3(0.42, 0.12, 0.06), Vector3(0.60, 0.58, -2.18), m_tail))

	# 4 Wheels
	var m_tire := _make_car_mat(Color(0.06, 0.06, 0.07), 0.85, 0.1)
	var m_rim := _make_car_mat(Color(0.75, 0.78, 0.82), 0.25, 0.85)
	for wp in [Vector3(-0.88, 0.32, 1.32), Vector3(0.88, 0.32, 1.32), Vector3(-0.88, 0.32, -1.32), Vector3(0.88, 0.32, -1.32)]:
		var w_root := Node3D.new()
		w_root.position = wp
		body_pivot.add_child(w_root)
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.32
		cyl.bottom_radius = 0.32
		cyl.height = 0.24
		cyl.material = m_tire
		var wi := MeshInstance3D.new()
		wi.mesh = cyl
		wi.rotation_degrees.z = 90.0
		w_root.add_child(wi)
		var rim := CylinderMesh.new()
		rim.top_radius = 0.20
		rim.bottom_radius = 0.20
		rim.height = 0.25
		rim.material = m_rim
		var ri := MeshInstance3D.new()
		ri.mesh = rim
		ri.rotation_degrees.z = 90.0
		w_root.add_child(ri)
		wheels.append(w_root)

func _build_door_pivot() -> void:
	driver_door_pivot = Node3D.new()
	driver_door_pivot.position = Vector3(-0.96, 0.65, 0.68)
	add_child(driver_door_pivot)
	if not is_police:
		var panel := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.06, 0.56, 1.08)
		bm.material = _make_car_mat(Color(0.08, 0.22, 0.48), 0.18, 0.85)
		panel.mesh = bm
		panel.position = Vector3(0.0, 0.0, -0.54)
		driver_door_pivot.add_child(panel)

func set_door_open(open: bool) -> void:
	_door_target_ang = 1.02 if open else 0.0

func get_door_approach_position() -> Vector3:
	var left_dir := -global_transform.basis.x.normalized()
	var fwd_dir := global_transform.basis.z.normalized()
	return global_position + left_dir * 1.48 + fwd_dir * 0.15

func add_glass_bullet_hole(world_pos: Vector3, world_normal: Vector3) -> void:
	if _bullet_holes.size() > 28:
		var old = _bullet_holes.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	var hole := Node3D.new()
	add_child(hole)
	hole.global_position = world_pos + world_normal * 0.015
	var n := world_normal.normalized()
	var up_ref := Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT
	hole.look_at(hole.global_position + n, up_ref)

	# Dark bullet puncture core
	var core := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.022
	cm.bottom_radius = 0.022
	cm.height = 0.008
	var cmat := StandardMaterial3D.new()
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.albedo_color = Color(0.04, 0.05, 0.07, 0.95)
	cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cm.material = cmat
	core.mesh = cm
	core.rotation_degrees.x = 90.0
	hole.add_child(core)

	# White cracked glass ring
	var ring := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.062
	rm.bottom_radius = 0.062
	rm.height = 0.004
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color(0.86, 0.92, 0.98, 0.58)
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.material = rmat
	ring.mesh = rm
	ring.rotation_degrees.x = 90.0
	ring.position.z = -0.002
	hole.add_child(ring)

	# 4 radial spiderweb cracks
	for i in range(4):
		var crack := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.007, 0.14 + (i % 2) * 0.05, 0.004)
		bm.material = rmat
		crack.mesh = bm
		crack.rotation.z = float(i) * 0.785 + randf_range(-0.22, 0.22)
		hole.add_child(crack)

	_bullet_holes.append(hole)

func damage_cabin_cop(_world_pos: Vector3, _dmg: float) -> bool:
	return false

func _build_chase_camera() -> void:
	cam_pivot = Node3D.new()
	cam_pivot.position = Vector3(0, 1.85, 0)
	add_child(cam_pivot)

	spring_arm = SpringArm3D.new()
	spring_arm.spring_length = 5.4
	spring_arm.collision_mask = 1
	spring_arm.add_excluded_object(get_rid())
	cam_pivot.add_child(spring_arm)

	camera = Camera3D.new()
	camera.fov = 60.0
	camera.near = 0.1
	camera.far = 180.0
	spring_arm.add_child(camera)

func add_look_delta(dx: float, dy: float) -> void:
	_cam_yaw -= dx * 0.0045
	_cam_pitch = clampf(_cam_pitch - dy * 0.0038, -0.48, 0.18)

func set_driver(p: Node3D) -> void:
	driver = p
	throttle_input = 0.0
	steer_input = 0.0
	handbrake = false
	if driver != null:
		_cam_yaw = 0.0
		_cam_pitch = -0.18
		if camera:
			camera.current = true

func get_exit_position() -> Vector3:
	var left_dir := global_transform.basis.x.normalized()
	return global_position + left_dir * 1.65

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	if driver_door_pivot:
		driver_door_pivot.rotation.y = lerpf(driver_door_pivot.rotation.y, _door_target_ang, delta * 9.0)
	if driver != null:
		_process_driving(delta)
	else:
		speed_fwd = move_toward(speed_fwd, 0.0, 10.0 * delta)
		var fwd := global_transform.basis.z.normalized()
		velocity.x = fwd.x * speed_fwd
		velocity.z = fwd.z * speed_fwd
		move_and_slide()
		if body_pivot:
			body_pivot.rotation.z = lerpf(body_pivot.rotation.z, 0.0, delta * 8.0)
			body_pivot.rotation.x = lerpf(body_pivot.rotation.x, 0.0, delta * 8.0)

func _process_driving(delta: float) -> void:
	var target_steer := -steer_input
	_steer_angle = lerpf(_steer_angle, target_steer, delta * 8.5)

	if handbrake:
		speed_fwd = move_toward(speed_fwd, 0.0, 16.0 * delta)
	elif throttle_input > 0.05:
		speed_fwd = move_toward(speed_fwd, max_speed * throttle_input, accel * delta)
	elif throttle_input < -0.05:
		if speed_fwd > 0.8:
			speed_fwd = move_toward(speed_fwd, 0.0, 22.0 * delta)
		else:
			speed_fwd = move_toward(speed_fwd, -reverse_speed * absf(throttle_input), accel * 0.75 * delta)
	else:
		speed_fwd = move_toward(speed_fwd, 0.0, 5.5 * delta)

	var spd_abs := absf(speed_fwd)
	if spd_abs > 0.35:
		var steer_dir := 1.0 if speed_fwd >= 0.0 else -1.0
		var grip := 1.38 if handbrake else 1.0
		var turn_factor := clampf(spd_abs / 5.5, 0.25, 1.0)
		rotation.y += _steer_angle * turn_speed * grip * turn_factor * steer_dir * delta

	var fwd := global_transform.basis.z.normalized()
	velocity.x = fwd.x * speed_fwd
	velocity.z = fwd.z * speed_fwd
	move_and_slide()

	# Ram pedestrians & cops at speed (GTA 5 vehicle impact)
	if spd_abs > 4.5:
		_check_vehicle_ram(spd_abs)

	# Visual suspension roll/pitch + wheel spin
	if body_pivot:
		var roll_target := -_steer_angle * clampf(spd_abs / 14.0, 0.0, 1.0) * 0.065
		var pitch_target := -throttle_input * 0.032
		body_pivot.rotation.z = lerpf(body_pivot.rotation.z, roll_target, delta * 8.0)
		body_pivot.rotation.x = lerpf(body_pivot.rotation.x, pitch_target, delta * 8.0)
	for w in wheels:
		w.rotation.x += speed_fwd * delta * 2.8

	# Brake lights brighten when braking/reversing
	var braking := (throttle_input < -0.05) or handbrake
	for bl in brake_lights:
		if bl.mesh and bl.mesh.material is StandardMaterial3D:
			var sm: StandardMaterial3D = bl.mesh.material
			sm.emission_energy_multiplier = 4.0 if braking else 1.2

	# GTA 5 dynamic chase camera (auto-centers gently when moving)
	if absf(speed_fwd) > 2.0:
		_cam_yaw = lerp_angle(_cam_yaw, 0.0, delta * 2.2)
	if cam_pivot:
		cam_pivot.rotation = Vector3(_cam_pitch, PI + _cam_yaw, 0.0)
	if spring_arm:
		spring_arm.spring_length = lerpf(spring_arm.spring_length, 5.2 + clampf(spd_abs / max_speed, 0.0, 1.0) * 1.4, delta * 5.0)
	if camera:
		camera.fov = lerpf(camera.fov, 60.0 + clampf(spd_abs / max_speed, 0.0, 1.0) * 12.0, delta * 4.0)

func _check_vehicle_ram(spd_abs: float) -> void:
	for grp in ["pedestrians", "police_cops"]:
		for n in get_tree().get_nodes_in_group(grp):
			if not is_instance_valid(n) or n.get("is_dead") == true or n.get("in_vehicle") == true:
				continue
			if n.global_position.distance_to(global_position) < 2.25:
				if n.has_method("take_damage"):
					n.take_damage(spd_abs * 12.0, global_position, true)
					speed_fwd *= 0.86
