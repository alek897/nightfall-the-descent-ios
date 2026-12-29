class_name RaptorVehicle
extends VehicleBody3D

## Исправленная физика и визуал Ford F-150 Raptor (Godot 4.3, iOS 60 FPS).
## - Кузов автоматически выравнивается по нижней точке AABB (колёса больше НЕ проваливаются в асфальт!)
## - Вращаются и поворачиваются РЕАЛЬНЫЕ меши колёс из GLB
## - Камера смотрит СЗАДИ за машиной, плавно следуя за движением
## - Поддержка встроенного AnimationPlayer из GLB + правильный поворот двери водителя

enum DriveState { PARKED, ENTERING, DRIVING, EXITING }
enum Gear { P, R, N, D }

signal door_state_changed(door_name: String, is_open: bool)
signal driver_entered(driver: Node3D)
signal driver_exited(driver: Node3D)
signal speed_changed(speed_kmh: float, rpm: float, gear_label: String)

@export_group("Модель")
@export var model_path: String = "res://assets/models/ford_f150_raptor.glb"
@export var target_length_m: float = 6.1

@export_group("Двигатель и КПП (6-ступ. автомат)")
@export var max_engine_force: float = 4070.0  # на каждое из 4 колёс (полный привод)
@export var max_brake_force: float = 102.0
@export var max_handbrake_force: float = 90.0
@export var final_drive_ratio: float = 4.10
@export var gear_ratios: Array[float] = [4.17, 2.34, 1.52, 1.14, 0.86, 0.69]
@export var reverse_ratio: float = 3.40
@export var idle_rpm: float = 780.0
@export var max_rpm: float = 5800.0
@export var max_speed_kmh: float = 165.0

@export_group("Рулевое управление")
@export var max_steer_low_speed_deg: float = 34.0
@export var max_steer_high_speed_deg: float = 7.5
@export var steer_response: float = 1.6

@export_group("Аэродинамика и инерция кузова")
@export var drag_coeff: float = 0.0020
@export var downforce_coeff: float = 0.0022
@export var body_roll_deg: float = 5.0
@export var body_pitch_deg: float = 3.8

@export_group("Посадка / высадка")
@export var interact_distance: float = 3.5

const WHEEL_REST := 0.2
const SUSP_STIFF := 32.0
const CombatVFX = preload("res://scripts/CombatVFX.gd")
@export var max_exit_speed_kmh: float = 4.0

var drive_state: DriveState = DriveState.PARKED
var current_gear: Gear = Gear.P
var auto_gear_index: int = 0
var rpm: float = 780.0
var speed_kmh: float = 0.0

var throttle_input: float = 0.0
var brake_input: float = 0.0
var steer_input: float = 0.0
var handbrake_input: bool = false

var _model_root: Node3D = null
var _body_pivot: Node3D = null
var _anim_player: AnimationPlayer = null
var _steering_wheel: Node3D = null
var _door_fl: Node3D = null
var _door_fr: Node3D = null
var _door_rl: Node3D = null
var _door_rr: Node3D = null
var _bonnet: Node3D = null
var _boot: Node3D = null

var _wheel_meshes_front: Array[Node3D] = []
var _wheel_meshes_rear: Array[Node3D] = []
var _wheel_spin: float = 0.0

var _brake_lights: Array[MeshInstance3D] = []
var _reverse_lights: Array[MeshInstance3D] = []

var _door_fl_rest_rot: Vector3 = Vector3.ZERO
var _steer_wheel_rest_rot: Vector3 = Vector3.ZERO
var _current_steer: float = 0.0
var boost_input := false
var boost_left := 1.0
var _boost := 0.0
var _reverse_hold := 0.0
var _shift_time := 0.0
var _wheelbase := 3.7
var _contacts := 0
var _drift: float = 0.0
var _smooth_roll: float = 0.0
var _smooth_pitch: float = 0.0
var _prev_speed_ms: float = 0.0
var effects := preload("res://scripts/raptor/RoadEffects.gd").new()
var _audio: RaptorAudio = null
var _driver_node: Node3D = null

var _cam_pivot: Node3D = null
var _cam: Camera3D = null


var health: float = 100.0
var panes: Dictionary = {}          # имя узла стекла -> {body, meshes, hits, broken}
var ai_throttle_active: bool = false
var _wheels: Array = []             # {phys, pivot, base_y, front, flat}
var _doors: Dictionary = {}         # "fl"/"fr"/"rl"/"rr" -> {pivot, side}
var _thr: float = 0.0
var _brk: float = 0.0
var _prev_vel: Vector3 = Vector3.ZERO
var _crash_cd: float = 0.0
var _deforms: int = 0
var _smoke: CPUParticles3D = null
var _shake: float = 0.0
var _cam_yaw: float = 0.0
var _ref_r: float = 0.43
var _lids: Dictionary = {}          # "hood"/"trunk" -> {pivot, angle, open}
var _home: Vector3 = Vector3.ZERO
var _look_yaw: float = 0.0
var _look_pitch: float = 0.0
var rear_view := false
var _camera_range := 0.0
var _camera_ball := SphereShape3D.new()
var _look_idle: float = 10.0
var cam_preset: int = 1
const CAM_PRESETS: Array = [[6.4, 1.7], [8.4, 2.3], [10.8, 2.9]]  # дистанция, высота

func _ready() -> void:
	mass = 2500.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 0.18, 0.04)
	angular_damp = 0.82
	linear_damp_mode = DAMP_MODE_REPLACE
	linear_damp = 0.014
	# отдельный слой машин (8): бойцы и игрок упираются в кузов, но не могут его толкнуть и подбросить
	collision_layer = 8
	collision_mask = 1 | 8
	_home = position
	add_to_group("enterable_vehicle")
	add_to_group("car_body")

	_audio = RaptorAudio.new()
	add_child(_audio)
	add_child(effects)

	_build_chassis_collider()
	_load_raptor_model()
	_build_seat_and_camera()
	_build_controls()

func _build_chassis_collider() -> void:
	# нижний корпус и кабина отдельно: по ним считаются столкновения, а пули бьют по точной геометрии
	for d in [[Vector3(1.9, 0.62, 5.15), Vector3(0.0, 0.86, -0.05)], [Vector3(1.74, 0.72, 2.3), Vector3(0.0, 1.52, -0.05)]]:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = d[0]
		col.shape = box
		col.position = d[1]
		add_child(col)

func _make_wheel(pos: Vector3, is_steer: bool) -> VehicleWheel3D:
	var w := VehicleWheel3D.new()
	w.position = pos
	w.use_as_steering = is_steer
	w.use_as_traction = true
	w.wheel_radius = _ref_r
	w.wheel_rest_length = WHEEL_REST
	w.wheel_friction_slip = 3.0
	w.suspension_travel = 0.3
	w.suspension_stiffness = SUSP_STIFF
	w.suspension_max_force = 40000.0
	w.damping_compression = 3.4
	w.damping_relaxation = 4.6
	w.wheel_roll_influence = 0.12
	add_child(w)
	return w

func _load_raptor_model() -> void:
	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	add_child(_body_pivot)

	var packed: PackedScene = load(model_path) as PackedScene
	if packed == null:
		push_warning("RaptorVehicle: модель не найдена — " + model_path)
		visible = false
		set_physics_process(false)
		return

	_model_root = packed.instantiate() as Node3D
	_model_root.name = "FordRaptorGLB"
	_body_pivot.add_child(_model_root)

	var aabb := _calc_aabb(_model_root)
	var scale_f: float = clampf(target_length_m / maxf(aabb.size.z, 0.1), 0.5, 2.0)
	# нос модели смотрит в -Z, а машина едет в +Z — разворачиваем на 180°
	_model_root.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * scale_f), Vector3(0, 0, aabb.get_center().z * scale_f))

	# колёса: ставим кузов так, чтобы шины касались асфальта (одно колесо в модели крупнее остальных)
	var found: Array = []
	_find_wheels(_model_root, found)
	var boxes: Array[AABB] = []
	_ref_r = 10.0
	for n in found:
		var bx := _node_box(n)
		boxes.append(bx)
		_ref_r = minf(_ref_r, bx.size.y * 0.5)
	if found.size() > 0:
		var bottom: float = 0.0
		for bx in boxes:
			if bx.size.y * 0.5 <= _ref_r * 1.05:
				bottom = bx.get_center().y - _ref_r
		_model_root.position.y -= bottom
	var sag: float = 9.8 / (4.0 * SUSP_STIFF)
	for n in found:
		var bx := _node_box(n)
		var c := bx.get_center()
		var pivot := Node3D.new()
		add_child(pivot)
		pivot.position = c
		n.reparent(pivot, true)
		pivot.scale = Vector3.ONE * (_ref_r / maxf(bx.size.y * 0.5, 0.01))
		pivot.position.y = _ref_r
		var phys := _make_wheel(Vector3(c.x, _ref_r + WHEEL_REST - sag, c.z), c.z > 0.0)
		_wheels.append({"phys": phys, "pivot": pivot, "front": c.z > 0.0, "flat": false})

	_build_hit_geometry()
	_build_doors()
	_build_lids()
	_steering_wheel = _find_node(_model_root, "steeringwheel")
	if _steering_wheel != null:
		var sp := _pivot_at(_steering_wheel, _node_box(_steering_wheel).get_center())
		_steering_wheel = sp
	_collect_lights(_model_root, false)

func _find_wheels(n: Node, out: Array) -> void:
	for c in n.get_children():
		var nl: String = c.name.to_lower()
		if c is Node3D and "wheel" in nl and not ("steering" in nl) and (c is MeshInstance3D or not c.find_children("*", "MeshInstance3D", true, false).is_empty()):
			out.append(c)
		else:
			_find_wheels(c, out)

# габариты узла в координатах машины
func _node_box(n: Node) -> AABB:
	var box := AABB()
	var first := true
	var list: Array = n.find_children("*", "MeshInstance3D", true, false)
	if n is MeshInstance3D:
		list.append(n)
	for mi in list:
		if mi.mesh == null:
			continue
		var b: AABB = global_transform.affine_inverse() * mi.global_transform * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box

func _pivot_at(n: Node3D, at: Vector3) -> Node3D:
	var pivot := Node3D.new()
	_body_pivot.add_child(pivot)
	pivot.position = at
	n.reparent(pivot, true)
	return pivot

# геометрия попаданий читается с диска один раз и общая для всех машин этой модели
static var _hit_cache: Dictionary = {}

static func hit_data(path: String) -> Array:
	if _hit_cache.has(path):
		return _hit_cache[path]
	var out: Array = []
	var f := FileAccess.open(path.get_basename() + "_hit.bin", FileAccess.READ)
	if f == null:
		push_warning("RaptorVehicle: нет файла геометрии попаданий")
		return out
	for i in f.get_32():
		var node_name: String = f.get_buffer(f.get_32()).get_string_from_utf8()
		var kind: int = f.get_32()
		var count: int = f.get_32()
		var raw := f.get_buffer(count * 12).to_float32_array()
		var faces := PackedVector3Array()
		faces.resize(count)
		for k in count:
			faces[k] = Vector3(raw[k * 3], raw[k * 3 + 1], raw[k * 3 + 2])
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		out.append([node_name, kind, faces, shape])
	_hit_cache[path] = out
	return out

# лёгкая копия геометрии кузова для точных попаданий: металл, стёкла, шины
func _build_hit_geometry() -> void:
	for entry in hit_data(model_path):
		var node_name: String = entry[0]
		var kind: int = entry[1]
		var faces: PackedVector3Array = entry[2]
		var part: Node3D = _find_node(self, node_name)
		if part == null:
			continue
		var body := StaticBody3D.new()
		body.collision_layer = 32
		body.collision_mask = 0
		body.set_meta("car", self)
		body.set_meta("kind", kind)
		body.set_meta("pane", node_name)
		var cs := CollisionShape3D.new()
		cs.shape = entry[3]
		body.add_child(cs)
		_model_root.add_child(body)
		body.reparent(part, true)
		if kind == 1:
			var meshes: Array = part.find_children("*", "MeshInstance3D", true, false)
			if part is MeshInstance3D:
				meshes.append(part)
			var box := AABB(faces[0], Vector3.ZERO)
			for v in faces:
				box = box.expand(v)
			# габариты самого стекла в координатах его тела
			box = body.global_transform.affine_inverse() * _model_root.global_transform * box
			panes[node_name] = {"body": body, "meshes": meshes, "box": box, "hits": 0, "broken": false}

func _build_doors() -> void:
	# ключ двери, узел двери, узел стекла, который ездит вместе с ней
	for d in [["fl", "door_dside_f", ""], ["fr", "door_pside_f", "window_rf"], ["rl", "door_dside_r", "window_lr"], ["rr", "door_pside_r", "window_rr"]]:
		var door: Node3D = _find_node(_model_root, d[1])
		if door == null:
			continue
		var bx := _node_box(door)
		var side: float = signf(bx.get_center().x)
		var pivot := _pivot_at(door, Vector3(side * 0.9, bx.get_center().y, bx.end.z - 0.04))
		if d[2] != "":
			var win: Node3D = _find_node(_model_root, d[2])
			if win != null:
				win.reparent(pivot, true)
		_doors[d[0]] = {"pivot": pivot, "side": side}

# капот открывается от лобового стекла, задний борт — вниз
func _build_lids() -> void:
	for d in [["hood", "bonnet", -50.0], ["trunk", "boot", -88.0]]:
		var part: Node3D = _find_node(_model_root, d[1])
		if part == null:
			continue
		var bx := _node_box(part)
		var c := bx.get_center()
		var at := Vector3(c.x, bx.end.y - 0.06, bx.position.z) if d[0] == "hood" else Vector3(c.x, bx.position.y + 0.04, c.z)
		_lids[d[0]] = {"pivot": _pivot_at(part, at), "angle": deg_to_rad(d[2]), "open": false}

func toggle_lid(key: String) -> bool:
	if not _lids.has(key):
		return false
	var l: Dictionary = _lids[key]
	l["open"] = not l["open"]
	var tw := create_tween()
	tw.tween_property(l["pivot"], "rotation:x", float(l["angle"]) if l["open"] else 0.0, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_audio.play_door(l["open"])
	return l["open"]

func _close_all_doors() -> void:
	for k in _doors:
		var p: Node3D = _doors[k]["pivot"]
		if absf(p.rotation.y) > 0.05:
			create_tween().tween_property(p, "rotation:y", 0.0, 0.35)

func set_door(key: String, open: bool) -> void:
	if not _doors.has(key):
		return
	var d: Dictionary = _doors[key]
	var p: Node3D = d["pivot"]
	if d.has("motion") and d.motion.is_valid(): d.motion.kill()
	var tw := create_tween()
	d.motion = tw
	tw.tween_property(p, "rotation:y", -float(d["side"]) * deg_to_rad(68.0) if open else 0.0, 0.42).set_trans(Tween.TRANS_BACK if open else Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT if open else Tween.EASE_IN)
	_audio.play_door(open)

func _collect_lights(n: Node, lamp: bool) -> void:
	var nl: String = n.name.to_lower()
	var is_lamp := lamp or "brakelight" in nl or "taillight" in nl
	if is_lamp and n is MeshInstance3D and n.mesh != null:
		for s in n.mesh.get_surface_count():
			var mat = n.get_active_material(s)
			if mat is StandardMaterial3D:
				var dup: StandardMaterial3D = mat.duplicate()
				dup.emission = Color(1.0, 0.05, 0.03)
				dup.emission_enabled = true
				dup.emission_energy_multiplier = 0.0
				n.set_surface_override_material(s, dup)
				_brake_mats.append(dup)
	for c in n.get_children():
		_collect_lights(c, is_lamp)

var _brake_mats: Array[StandardMaterial3D] = []
var _ui: CanvasLayer = null

func _build_controls() -> void:
	var ctrl := RaptorController.new()
	ctrl.name = "RaptorController"
	ctrl.vehicle = self
	add_child(ctrl)
	_ui = RaptorTouchUI.new()
	_ui.name = "RaptorTouchUI"
	_ui.set("controller", ctrl)
	_ui.set("vehicle", self)
	_ui.visible = false
	add_child(_ui)

func _show_ui(on: bool) -> void:
	if _ui != null:
		_ui.visible = on
	var scene := get_tree().current_scene
	if scene != null:
		var touch := scene.get_node_or_null("TouchControls")
		if touch != null:
			touch.visible = true

func _calc_aabb(node: Node3D) -> AABB:
	var result := AABB()
	var first: bool = true
	var stack: Array = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			var mi := cur as MeshInstance3D
			var m_aabb := mi.mesh.get_aabb()
			var rel: Transform3D = node.global_transform.affine_inverse() * mi.global_transform if node.is_inside_tree() else mi.transform
			var tr_aabb := rel * m_aabb
			if first:
				result = tr_aabb
				first = false
			else:
				result = result.merge(tr_aabb)
		for ch in cur.get_children():
			stack.append(ch)
	return result

func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var f := _find_anim_player(c)
		if f != null:
			return f
	return null

func _find_node(root: Node, key: String) -> Node3D:
	var kl: String = key.to_lower()
	for c in root.get_children():
		if c is Node3D and not (c is StaticBody3D) and kl in c.name.to_lower():
			return c as Node3D
		var found := _find_node(c, key)
		if found != null:
			return found
	return null

func _build_seat_and_camera() -> void:
	_cam = Camera3D.new()
	_cam.top_level = true
	_camera_ball.radius = 0.24
	_cam.near = 0.09
	_cam.fov = 62.0
	_cam.current = false
	add_child(_cam)

var _driver_layer: int = 2
var _driver_mask: int = 5
var _flip_time: float = 0.0

func _safe_exit_position() -> Vector3:
	var space := get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.39
	capsule.height = 1.88
	var check := PhysicsShapeQueryParameters3D.new()
	check.shape = capsule
	check.collision_mask = 1 | 4 | 8
	var origin := global_position + Vector3.UP*1.05
	var back := target_length_m*0.5+0.88
	for off in [Vector3(1.86,0,0.34),Vector3(-1.86,0,0.34),Vector3(1.87,0,-1.08),Vector3(-1.87,0,-1.08),Vector3(0,0,-back),Vector3(0,0,back)]:
		var side: Vector3 = origin + Basis(Vector3.UP,global_rotation.y)*off
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(origin,side,1|8,[get_rid()])).is_empty():
			continue
		var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(side,side-Vector3.UP*2.65,1,[get_rid()]))
		if floor_hit.is_empty() or floor_hit.normal.y<0.72:
			continue
		var feet: Vector3 = floor_hit.position + Vector3.UP*0.07
		check.transform = Transform3D(Basis.IDENTITY,feet+Vector3.UP*0.95)
		if space.intersect_shape(check,1).is_empty():
			return feet
	return Vector3.INF

func _reset_controls() -> void:
	throttle_input = 0.0
	brake_input = 0.0
	steer_input = 0.0
	handbrake_input = false
	boost_input = false
	rear_view = false
	_thr = 0.0
	_brk = 0.0
	_boost = 0.0
	_reverse_hold = 0.0
	_shift_time = 0.0
	auto_gear_index = 0
	if _ui != null:
		_ui.call("_release_all")

func _physics_process(delta: float) -> void:
	if _wrecked:
		return
	if drive_state == DriveState.DRIVING and is_instance_valid(_driver_node):
		# водитель едет вместе с машиной: полиция и розыск видят настоящую позицию
		_driver_node.global_position = global_position
		if _driver_node is Player and _driver_node.is_dead:
			_eject_driver()
	_flip_time = _flip_time + delta if global_basis.y.y < 0.3 and linear_velocity.length() < 2.0 else 0.0
	if _flip_time > 2.0:
		_flip_time = 0.0
		global_transform = Transform3D(Basis(Vector3.UP, global_rotation.y), global_position + Vector3.UP * 1.2)
		angular_velocity = Vector3.ZERO

	# страховка: если машину всё же выбросило из мира или раскрутило — гасим и возвращаем
	if not global_position.is_finite() or global_position.y < -15.0 or global_position.y > 25.0:
		var back_to: Vector3 = _home if not global_position.is_finite() else Vector3(global_position.x, _home.y, global_position.z)
		global_transform = Transform3D(Basis.IDENTITY, back_to + Vector3.UP * 0.5)
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		_prev_vel = Vector3.ZERO
	if angular_velocity.length() > 4.0:
		angular_velocity = angular_velocity.limit_length(4.0)
	if linear_velocity.length() > 60.0:
		linear_velocity = linear_velocity.limit_length(60.0)

	var fwd: Vector3 = global_basis.z
	var forward_speed: float = linear_velocity.dot(fwd)
	var speed_ms: float = Vector2(linear_velocity.x,linear_velocity.z).length()
	speed_kmh = speed_ms * 3.6
	_check_crash(delta)
	_run_over(speed_ms)

	_contacts = 0
	for wheel in _wheels:
		if wheel.phys.is_in_contact():
			_contacts += 1
	if speed_ms > 1.0:
		apply_central_force(-linear_velocity * speed_ms * 0.9)
		apply_central_force(Vector3.DOWN * speed_ms * speed_ms * (3.2 if _contacts >= 2 else 0.0))
	# стабилизация: кузов не заваливается в поворотах
	if _contacts >= 1:
		var roll := global_basis.y.cross(Vector3.UP).dot(fwd)
		apply_torque(fwd * mass * (roll*19.0 - angular_velocity.dot(fwd)*5.4))

	_update_wheels(delta, forward_speed)
	if _wrecked:
		engine_force = 0.0
		return

	var active: bool = drive_state == DriveState.DRIVING
	_audio.set_running(active)
	if not active:
		engine_force = 0.0
		brake = max_handbrake_force
		_reverse_hold = 0.0
		_boost = 0.0
		_prev_speed_ms = forward_speed
		if _body_pivot != null:
			_smooth_roll = move_toward(_smooth_roll,0.0,delta*0.3)
			_smooth_pitch = move_toward(_smooth_pitch,0.0,delta*0.3)
			_body_pivot.rotation = Vector3(_smooth_pitch,0,_smooth_roll)
		steering = move_toward(steering, 0.0, delta * 2.0)
		_current_steer = steering
		_thr = 0.0
		_brk = 0.0
		rpm = move_toward(rpm, idle_rpm, delta * 900.0)
		_audio.update_skid(0.0)
		_update_lights()
		return

	# Колёсная база определяет радиус поворота. На скорости ограничиваем поперечное ускорение.
	
	var limit := 10.3 if not handbrake_input else 15.0
	var slow := deg_to_rad(max_steer_low_speed_deg)
	var max_angle := atan(_wheelbase*limit / (forward_speed*forward_speed + _wheelbase*limit/tan(slow)))
	var axis := steer_input * (0.76 + 0.24*absf(steer_input))
	var target := max_angle * axis
	var returning := absf(target)<absf(_current_steer) or target*_current_steer<0.0
	var rate := (14.5 if returning else 7.8) * steer_response/1.6
	_current_steer = lerpf(_current_steer,target,1.0-exp(-rate*delta))
	steering = _current_steer
	if _contacts >= 2 and speed_ms > 2.0:
		var yaw := clampf(forward_speed*tan(steering)/_wheelbase,-1.2,1.2)
		var gain := 2.3 if handbrake_input else 5.2
		apply_torque(global_basis.y * (yaw-angular_velocity.dot(global_basis.y))*mass*gain)

	# Задний ход включается только у игрока после остановки и удержания тормоза.
	var reversing := current_gear == Gear.R
	if not reversing and _driver_node != null and speed_ms < 0.58 and brake_input > 0.55 and throttle_input < 0.08 and not handbrake_input:
		_reverse_hold += delta
		if _reverse_hold >= 0.38:
			current_gear = Gear.R
			auto_gear_index = 0
			_brk = 0.0
			_reverse_hold = 0.0
	elif reversing and throttle_input > 0.05 and forward_speed > -0.52:
		current_gear = Gear.D
		_thr = 0.0
		_reverse_hold = 0.0
	else:
		_reverse_hold = 0.0
	reversing = current_gear == Gear.R
	var gas := brake_input if reversing else throttle_input
	var stop := throttle_input if reversing else brake_input
	if stop > 0.05:
		gas = 0.0
	_thr = move_toward(_thr,gas,delta*(4.5 if gas>_thr else 9.5))
	_brk = move_toward(_brk,stop,delta*(6.8 if stop>_brk else 10.0))
	var power := clampf(0.34+health*0.012,0.34,1.0)
	_shift_time = maxf(0.0,_shift_time-delta)
	var rpm_goal := idle_rpm
	if current_gear == Gear.D:
		const POINTS := [0.0,32.0,57.0,86.0,116.0,149.0,194.0]
		var g := auto_gear_index
		if _shift_time <= 0.0:
			if g<5 and speed_kmh>POINTS[g+1]:
				g+=1
			elif g>0 and speed_kmh<POINTS[g]-6.0:
				g-=1
		if g != auto_gear_index:
			_shift_time = 0.19
			auto_gear_index = g
		var band := clampf((speed_kmh-POINTS[g])/(POINTS[g+1]-POINTS[g]),0.0,1.0)
		rpm_goal = lerpf(idle_rpm if g==0 else 2350.0,5100.0,band)+_thr*520.0
		var v := clampf(speed_kmh/max_speed_kmh,0.0,1.0)
		engine_force = _thr*max_engine_force*power*(1.0-v*v*v)*lerpf(1.0,0.67,v)*(1.0-0.37*sin(_shift_time*PI/0.19))
	elif reversing:
		engine_force = -_thr*max_engine_force*0.55*power*(1.0-smoothstep(24.0,31.0,speed_kmh))
		rpm_goal += speed_kmh*110.0+_thr*625.0
	else:
		engine_force = 0.0
	rpm = lerpf(rpm,rpm_goal,1.0-exp(-10.0*delta))
	brake = _brk*max_brake_force
	if _thr < 0.04 and _brk < 0.04:
		brake = 30.0 if speed_ms<0.6 else 3.6
	if handbrake_input:
		engine_force *= 0.18
		for wheel in _wheels:
			if not wheel.front:
				wheel.phys.brake = maxf(brake,max_handbrake_force)
	var pushing := boost_input and boost_left>0.0 and not reversing and not handbrake_input and stop<0.01 and _contacts>=2 and forward_speed>=0.0
	_boost = move_toward(_boost,1.0 if pushing else 0.0,delta*6.0)
	if pushing:
		boost_left = maxf(0.0,boost_left-delta*0.25)
		apply_central_force(fwd*mass*7.4*_boost*(1.0-smoothstep(155.0,197.0,speed_kmh)))
	elif not boost_input:
		boost_left = minf(1.0,boost_left+delta*0.06)

	if _body_pivot != null:
		var accel: float = (forward_speed - _prev_speed_ms) / maxf(delta, 0.001)
		_smooth_roll = lerpf(_smooth_roll, clampf(angular_velocity.y*forward_speed/11.0,-1.0,1.0)*deg_to_rad(body_roll_deg*0.65), 1.0 - exp(-4.0 * delta))
		_smooth_pitch = lerpf(_smooth_pitch, clampf(-accel * 0.004, -deg_to_rad(body_pitch_deg), deg_to_rad(body_pitch_deg)), 1.0 - exp(-4.0 * delta))
		_body_pivot.rotation = Vector3(_smooth_pitch, 0.0, _smooth_roll)
	_prev_speed_ms = forward_speed

	if _steering_wheel != null:
		_steering_wheel.rotation.z = -_current_steer * 7.0

	var side_slip: float = absf(linear_velocity.dot(global_basis.x))
	var slip: float = clampf((side_slip - 2.0) / 6.0, 0.0, 1.0)
	if handbrake_input and speed_kmh > 15.0:
		slip = maxf(slip, 0.7)
	if _brk > 0.8 and forward_speed > 12.0:
		slip = maxf(slip, 0.45)
	if _driver_node is Player:
		effects.update(self,slip)
	_audio.update_skid(slip)
	_update_lights()
	_audio.update_engine(rpm, max_rpm, _thr)
	speed_changed.emit(speed_kmh, rpm, _get_gear_label())

func _update_wheels(delta: float, forward_speed: float) -> void:
	_wheel_spin += forward_speed / _ref_r * delta
	# занос: газ в повороте на скорости срывает задние колёса
	var want_drift: float = clampf((absf(steer_input) - 0.5) * 2.0, 0.0, 1.0) * clampf(throttle_input, 0.0, 1.0) * clampf((speed_kmh - 35.0) / 40.0, 0.0, 1.0)
	_drift = move_toward(_drift, want_drift, delta * (1.6 if want_drift > _drift else 2.5))
	for w in _wheels:
		var phys: VehicleWheel3D = w["phys"]
		var pivot: Node3D = w["pivot"]
		var y: float = clampf(phys.position.y, _ref_r - 0.11, _ref_r + 0.11)
		if w["flat"]:
			y -= 0.07
		pivot.position.y = lerpf(pivot.position.y, y, 1.0 - exp(-25.0 * delta))
		pivot.rotation = Vector3(_wheel_spin, _current_steer if w["front"] else 0.0, 0.0)
		var grip: float = 1.95
		if not w["front"]:
			grip = 0.76 if handbrake_input else lerpf(2.12, 1.92, _drift)
		if w["flat"]:
			grip *= 0.45
		phys.wheel_friction_slip = lerpf(phys.wheel_friction_slip, grip, 1.0 - exp(-6.0 * delta))

# ---------- аварии и повреждения ----------
func _check_crash(delta: float) -> void:
	_crash_cd -= delta
	var dv: Vector3 = linear_velocity - _prev_vel
	_prev_vel = linear_velocity
	dv.y = 0.0
	var hit: float = dv.length()
	if hit < 2.2 or _crash_cd > 0.0 or global_position.y < -20.0:
		return
	_crash_cd = 0.6
	var d: Vector3 = global_basis.inverse() * (-dv.normalized())
	var at: Vector3 = to_global(Vector3(clampf(d.x * 3.0, -0.95, 0.95), 0.95, clampf(d.z * 4.0, -2.6, 2.6)))
	var hard: float = clampf((hit - 2.2) / 8.0, 0.0, 1.0)
	_audio.play_crash(hard)
	_shake = 0.25 + hard
	apply_damage((hit - 2.0) * 5.5)
	var fx = CombatVFX.host(get_tree().current_scene)
	if fx != null:
		fx.impact(at, (at - global_position).normalized(), -(at - global_position).normalized(), "metal")
	if hit > 3.5:
		_deform(at, -(at - global_position).normalized(), lerpf(0.07, 0.24, hard))
	if hit > 6.0:
		var best := ""
		var bd := 2.6
		for k in panes:
			if not panes[k]["broken"]:
				var dist: float = _pane_box(k).get_center().distance_to(at)
				if dist < bd:
					bd = dist
					best = k
		if best != "":
			break_pane(best)
	if is_instance_valid(_driver_node) and _driver_node is Player and hit > 7.0:
		_driver_node.take_damage((hit - 6.0) * 2.0)

## вмятина: сдвигаем вершины кузова вокруг точки удара
func _deform(at: Vector3, inward: Vector3, depth: float) -> void:
	if _deforms >= 4 or _model_root == null:
		return
	_deforms += 1
	inward.y = 0.0
	inward = inward.normalized()
	# точка удара в координатах машины: она едет, пока вмятина считается по кадрам
	var local_at: Vector3 = to_local(at)
	var local_in: Vector3 = global_basis.inverse() * inward
	for key in ["bodyshell", "bonnet", "boot", "bumper_f", "door_dside_f", "door_pside_f", "door_dside_r", "door_pside_r"]:
		var part: Node3D = _find_node(self, key)
		if part == null:
			continue
		var list: Array = part.find_children("*", "MeshInstance3D", true, false)
		if part is MeshInstance3D:
			list.append(part)
		for mi in list:
			var mesh: Mesh = mi.mesh
			if mesh == null:
				continue
			var inv: Transform3D = mi.global_transform.affine_inverse()
			var p: Vector3 = inv * to_global(local_at)
			var unit: float = mi.global_basis.get_scale().x
			var r: float = 0.8 / unit
			if not mesh.get_aabb().grow(r).has_point(p):
				continue
			# по одной детали за кадр, чтобы авария не подвешивала игру
			await get_tree().process_frame
			if not is_instance_valid(mi) or _wrecked:
				return
			var push: Vector3 = inv.basis * (global_basis * local_in * depth)
			var out := ArrayMesh.new()
			for s in mesh.get_surface_count():
				var arr: Array = mesh.surface_get_arrays(s)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				for i in v.size():
					var dd: float = v[i].distance_to(p)
					if dd < r:
						var k: float = 1.0 - dd / r
						var crumple: float = 0.75 + 0.5 * sin(v[i].x * unit * 23.0) * sin(v[i].z * unit * 19.0)
						v[i] += push * k * k * (3.0 - 2.0 * k) * crumple
				arr[Mesh.ARRAY_VERTEX] = v
				out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
				out.surface_set_material(s, mesh.surface_get_material(s))
			mi.mesh = out

func apply_damage(amount: float) -> void:
	health = maxf(0.0, health - amount)
	if health <= 0.0 and not _wrecked:
		_explode()
	if health < 55.0 and _smoke == null:
		_smoke = CPUParticles3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.55, 0.55)
		q.material = Prewarm.smoke_mat
		_smoke.mesh = q
		_smoke.amount = 14
		_smoke.lifetime = 2.0
		_smoke.local_coords = false
		_smoke.direction = Vector3.UP
		_smoke.spread = 18.0
		_smoke.gravity = Vector3(0, 0.5, 0)
		_smoke.initial_velocity_min = 0.5
		_smoke.initial_velocity_max = 1.1
		_smoke.scale_amount_min = 0.6
		_smoke.scale_amount_max = 1.7
		_smoke.position = Vector3(0.0, 1.3, 2.0)
		add_child(_smoke)
	if _smoke != null:
		_smoke.color = Color(0.75, 0.75, 0.78, 0.35) if health > 25.0 else Color(0.08, 0.08, 0.09, 0.7)

func _pane_box(key: String) -> AABB:
	return panes[key]["body"].global_transform * (panes[key]["box"] as AABB)

func break_pane(key: String) -> void:
	if not panes.has(key) or panes[key]["broken"]:
		return
	var box := _pane_box(key)
	panes[key]["broken"] = true
	panes[key]["body"].collision_layer = 0
	for mi in panes[key]["meshes"]:
		for s in mi.mesh.get_surface_count():
			var mat = mi.mesh.surface_get_material(s)
			if mat != null and mat.resource_name.begins_with("glass"):
				mi.set_surface_override_material(s, Prewarm.clear_mat)
	for c in panes[key]["body"].get_children():
		if c is MeshInstance3D:
			c.visible = false
	var fx = CombatVFX.host(get_tree().current_scene)
	if fx != null:
		fx.shatter(box, global_position.y)

## точное попадание пули по кузову / стеклу / шине
func on_bullet(body: Node3D, at: Vector3, normal: Vector3, dir: Vector3) -> void:
	var fx = CombatVFX.host(get_tree().current_scene)
	if fx == null:
		return
	var kind: int = int(body.get_meta("kind", 0))
	if normal.dot(dir) > 0.0:
		normal = -normal
	if kind == 1:
		var key: String = String(body.get_meta("pane"))
		panes[key]["hits"] += 1
		fx.impact(at, normal, dir, "glass", body)
		if panes[key]["hits"] >= 3:
			break_pane(key)
		return
	if kind == 2:
		AudioManager.play_at("tyre_burst", at, 2.0)
		var nearest = null
		for w in _wheels:
			if nearest == null or w["pivot"].global_position.distance_to(at) < nearest["pivot"].global_position.distance_to(at):
				nearest = w
		if nearest != null:
			nearest["flat"] = true
		fx.impact(at, normal, dir, "dirt")
		return
	fx.impact(at, normal, dir, "metal", body)
	apply_damage(2.2)

## наезд на бойцов: машина не проходит сквозь людей
func _run_over(speed_ms: float) -> void:
	if speed_ms < 3.0:
		return
	var move: float = signf(linear_velocity.dot(global_basis.z))
	for c in get_tree().get_nodes_in_group("police"):
		if not (c is Node3D) or not c.has_method("execute") or float(c.get("hp")) <= 0.0 or not c.visible:
			continue
		var l: Vector3 = to_local(c.global_position)
		if absf(l.x) < 1.25 and l.z * move > 1.2 and l.z * move < 2.7 + speed_ms * 0.08 and absf(l.y) < 1.5:
			AudioManager.play_at("bodyfall", c.global_position, 3.0)
			AudioManager.play_at("car_crash", c.global_position, -8.0, 1.3)
			c.call("execute", linear_velocity.normalized())

## свайп по свободной части экрана крутит камеру вокруг машины
func cam_drag(rel: Vector2) -> void:
	var h: float = maxf(get_viewport().get_visible_rect().size.y, 1.0)
	var sens: float = clampf(SettingsManager.look_sensitivity / 60.0, 0.35, 2.2)
	_look_yaw = wrapf(_look_yaw - rel.x / h * deg_to_rad(195.0) * sens, -PI, PI)
	_look_pitch = clampf(_look_pitch + rel.y / h * deg_to_rad(120.0) * sens, -0.2, 0.9)
	_look_idle = 0.0

func cycle_camera() -> int:
	cam_preset = (cam_preset + 1) % CAM_PRESETS.size()
	_look_yaw = 0.0
	_look_pitch = 0.0
	return cam_preset + 1

func _process(delta: float) -> void:
	if _cam == null or _driver_node == null:
		return
	# камеру могла забрать обратно камера игрока (например, после киношного замедления)
	if not _cam.current:
		if drive_state != DriveState.DRIVING or not (_driver_node is Player):
			return
		if get_viewport().get_camera_3d() != _driver_node.camera_rig.camera:
			return
		_cam.current = true
	var fwd: Vector3 = global_basis.z
	if Vector2(fwd.x, fwd.z).length() > 0.25:
		var goal := atan2(fwd.x,fwd.z)
		if speed_kmh>15.0 and current_gear==Gear.D:
			var course := atan2(linear_velocity.x,linear_velocity.z)
			goal += clampf(angle_difference(goal,course),-0.45,0.45)*0.33
		_cam_yaw = lerp_angle(_cam_yaw,goal,1.0-exp(-5.6*delta))
	_look_idle += delta
	if _look_idle > 2.0 and speed_kmh > 6.0:
		_look_yaw = lerp_angle(_look_yaw, 0.0, 1.0 - exp(-3.0 * delta))
		_look_pitch = lerpf(_look_pitch, 0.0, 1.0 - exp(-3.0 * delta))
	var yaw: float = _cam_yaw + (PI if rear_view else _look_yaw)
	var back := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var focus: Vector3 = global_position + Vector3.UP * (1.40 + 0.18*smoothstep(15.0,100.0,speed_kmh))
	var dist: float = float(CAM_PRESETS[cam_preset][0]) + speed_kmh * 0.012
	var height: float = float(CAM_PRESETS[cam_preset][1])
	var radius: float = Vector2(dist, height).length()
	var elev: float = clampf(atan2(height, dist) + _look_pitch, 0.04, 1.2)
	var direction := back*cos(elev) + Vector3.UP*sin(elev)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _camera_ball
	query.collision_mask = 1 | 8
	query.exclude = [get_rid()]
	query.transform = Transform3D(Basis.IDENTITY,focus)
	query.motion = direction*radius
	var clear := get_world_3d().direct_space_state.cast_motion(query)
	var allowed := radius*clear[0] if not clear.is_empty() else radius
	_camera_range = allowed if _camera_range <= 0.0 else minf(allowed,lerpf(_camera_range,allowed,1.0-exp(-5.5*delta)))
	var want := focus + direction*maxf(0.12,_camera_range)
	_shake = maxf(0.0, _shake - delta * 2.5)
	_cam.global_position = want + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * _shake * 0.18
	_cam.look_at(focus - back * 2.5 - Vector3.UP * 0.3, Vector3.UP)
	_cam.fov = lerpf(_cam.fov, 55.0 + smoothstep(0.0,155.0,speed_kmh)*14.0 + 4.0*_boost, 1.0 - exp(-3.0 * delta))

func _update_lights() -> void:
	var braking: bool = _brk > 0.08 or handbrake_input
	for m in _brake_mats:
		m.emission_energy_multiplier = 3.0 if braking else 0.0

func _get_gear_label() -> String:
	match current_gear:
		Gear.P: return "P"
		Gear.R: return "R"
		Gear.N: return "N"
		Gear.D: return "D%d" % (auto_gear_index + 1)
	return "P"

func toggle_driver_door(open: bool) -> void:
	set_door("fl", open)
	door_state_changed.emit("FL", open)

func try_enter(driver: Node3D) -> bool:
	if _wrecked or drive_state != DriveState.PARKED or driver == null:
		return false
	if global_position.distance_to(driver.global_position) > interact_distance + 2.2:
		return false
	if driver is Player and (driver.is_dead or driver.vehicle != null):
		return false
	if has_method("can_enter") and not call("can_enter",driver):
		return false
	if speed_kmh > 5.0:
		return false
	_reset_controls()
	_camera_range = 0.0
	_driver_node = driver
	drive_state = DriveState.ENTERING
	if driver is Player:
		driver.is_reloading = false
		driver.vehicle = self
		driver.is_fire_held = false
		driver.is_aiming = false
		driver.is_crouching = false
		driver.stick_input = Vector2.ZERO
		driver.velocity = Vector3.ZERO
		driver.camera_rig.is_aiming = false
		driver.camera_rig.is_crouching = false
	toggle_driver_door(true)
	await get_tree().create_timer(0.42).timeout
	if _wrecked or not is_instance_valid(driver):
		return false
	if driver is Player:
		effects.seat()
	driver.visible = false
	driver.set_physics_process(false)
	_driver_layer = driver.collision_layer
	_driver_mask = driver.collision_mask
	driver.collision_layer = 0
	driver.collision_mask = 0
	toggle_driver_door(false)
	await get_tree().create_timer(0.32).timeout
	if _wrecked or not is_instance_valid(driver):
		return false
	drive_state = DriveState.DRIVING
	current_gear = Gear.D
	if _cam != null:
		_cam_yaw = atan2(global_basis.z.x, global_basis.z.z)
		_cam.global_position = global_position - global_basis.z * 7.6 + Vector3.UP * 3.2
		_look_yaw = 0.0
		_look_pitch = 0.0
		_cam.current = true
	_close_all_doors()
	_show_ui(true)
	driver_entered.emit(driver)
	return true

func try_exit() -> bool:
	if drive_state != DriveState.DRIVING or _driver_node == null or speed_kmh > max_exit_speed_kmh:
		return false
	var spot := _safe_exit_position()
	if not spot.is_finite():
		_ui.call("hint","НЕТ МЕСТА ДЛЯ ВЫХОДА")
		return false
	drive_state = DriveState.EXITING
	current_gear = Gear.P
	_reset_controls()
	toggle_driver_door(true)
	await get_tree().create_timer(0.42).timeout
	if _wrecked or drive_state != DriveState.EXITING:
		return false
	if is_instance_valid(_driver_node):
		spot = _safe_exit_position()
		if not spot.is_finite():
			toggle_driver_door(false)
			drive_state = DriveState.DRIVING
			current_gear = Gear.D
			_ui.call("hint","ВЫХОД ЗАБЛОКИРОВАН")
			return false
		effects.unseat()
		_driver_node.global_position = spot
		_driver_node.collision_layer = _driver_layer
		_driver_node.collision_mask = _driver_mask
		if _driver_node is Player:
			_driver_node.vehicle = null
			_driver_node.camera_rig.camera.current = true
		_driver_node.visible = true
		_driver_node.set_physics_process(true)
	toggle_driver_door(false)
	if _cam != null:
		_cam.current = false
	var exited := _driver_node
	_driver_node = null
	drive_state = DriveState.PARKED
	_show_ui(false)
	driver_exited.emit(exited)
	return true

var _wrecked: bool = false

func is_wrecked() -> bool:
	return _wrecked

func _eject_driver() -> void:
	effects.unseat()
	var d := _driver_node
	_driver_node = null
	var was := drive_state
	drive_state = DriveState.PARKED
	if d == null or not is_instance_valid(d):
		return
	if d.collision_layer == 0:
		d.collision_layer = _driver_layer
		d.collision_mask = _driver_mask
	_reset_controls()
	current_gear = Gear.P
	var spot := _safe_exit_position()
	d.global_position = spot if spot.is_finite() else global_position+Vector3.UP*2.5
	d.visible = true
	d.set_physics_process(true)
	if _cam != null:
		_cam.current = false
	if d is Player:
		d.vehicle = null
		d.camera_rig.camera.current = true
		if not d.is_dead:
			d.take_damage(45.0)
	if was != DriveState.ENTERING:
		driver_exited.emit(d)
	_show_ui(false)

# деталь отрывается и летит как отдельное физическое тело
func _detach(part: Node3D, is_wheel: bool) -> void:
	var box := _node_box(part)
	var center: Vector3 = global_transform * box.get_center()
	var body := RigidBody3D.new()
	body.mass = 25.0 if is_wheel else 18.0
	body.collision_layer = 0
	body.collision_mask = 1
	var shape := CollisionShape3D.new()
	if is_wheel:
		var cyl := CylinderShape3D.new()
		cyl.radius = _ref_r
		cyl.height = 0.35
		shape.shape = cyl
		shape.rotation.z = PI * 0.5
	else:
		var b := BoxShape3D.new()
		b.size = box.size.max(Vector3.ONE * 0.1)
		shape.shape = b
	body.add_child(shape)
	get_parent().add_child(body)
	body.global_transform = Transform3D(global_basis.orthonormalized(), center)
	part.reparent(body, true)
	body.add_collision_exception_with(self)
	var out: Vector3 = center - global_position
	out.y = 0.0
	out = out.normalized()
	body.linear_velocity = linear_velocity + out * randf_range(5.0, 10.0) + Vector3.UP * randf_range(4.0, 9.0)
	body.angular_velocity = Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))
	get_tree().create_timer(25.0).timeout.connect(body.queue_free)

func _break_apart() -> void:
	for w in _wheels:
		_detach(w["pivot"], true)
		w["phys"].queue_free()
	_wheels.clear()
	for k in _doors:
		_detach(_doors[k]["pivot"], false)
	_doors.clear()
	for k in _lids:
		_detach(_lids[k]["pivot"], false)
	_lids.clear()

func _explode() -> void:
	_wrecked = true
	_audio.set_running(false)
	remove_from_group("enterable_vehicle")
	engine_force = 0.0
	brake = 10.0
	if has_method("set_siren"):
		call("set_siren", false)
	for key in panes.keys():
		break_pane(key)
	_eject_driver()
	var at: Vector3 = global_position + Vector3.UP
	apply_central_impulse(Vector3.UP * mass * 5.0)
	apply_torque_impulse(global_basis.z * mass * 1.5)
	for mi in find_children("*", "MeshInstance3D", true, false):
		mi.material_override = Prewarm.burnt_mat
	_break_apart()
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.5, 0.15)
	light.light_energy = 12.0
	light.omni_range = 16.0
	light.position = Vector3.UP * 1.5
	add_child(light)
	create_tween().tween_property(light, "light_energy", 1.5, 1.2)
	var fire := CPUParticles3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.25
	mesh.height = 0.5
	mesh.radial_segments = 6
	mesh.rings = 3
	mesh.material = Prewarm.fire_mat
	fire.mesh = mesh
	fire.amount = 24
	fire.lifetime = 0.8
	fire.local_coords = false
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = 1.2
	fire.gravity = Vector3(0, 4.0, 0)
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	fire.scale_amount_curve = curve
	fire.position = Vector3.UP
	add_child(fire)
	AudioManager.play_at("tyre_burst", at, 12.0, 0.35)
	for n in get_tree().get_nodes_in_group("police") + get_tree().root.find_children("*", "CharacterBody3D", true, false).filter(func(x): return x is Player):
		var d: float = (n as Node3D).global_position.distance_to(at)
		if d < 7.0 and n.has_method("take_damage"):
			if n is Player:
				n.take_damage(60.0 * (1.0 - d / 7.0))
			else:
				n.take_damage(160.0 * (1.0 - d / 7.0), false, at, (n.global_position - at).normalized())
