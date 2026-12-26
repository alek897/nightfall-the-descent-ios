class_name GazVehicle
extends CharacterBody3D

const MODEL_PATH: String = "res://assets/models/gaz_police.glb"
const TARGET_LENGTH: float = 5.65

enum Mode { PARKED, AI_ARRIVING, AI_DEPLOYING, PLAYER_DRIVING }

var mode: Mode = Mode.PARKED
var siren_on: bool = true

var _body_pivot: Node3D = null
var _model_root: Node3D = null
var _wheel_pivots: Array[Dictionary] = [] # { "steer": Node3D, "spin": Node3D, "front": bool }
var _door_hinges: Array[Dictionary] = []  # { "hinge": Node3D, "open_ang": float, "is_open": bool }

var _blue_light: OmniLight3D = null
var _red_light: OmniLight3D = null
var _blue_bulb_mat: StandardMaterial3D = null
var _red_bulb_mat: StandardMaterial3D = null
var _siren_phase: float = 0.0

var _speed: float = 0.0
var _steer_angle: float = 0.0
var _wheel_spin: float = 0.0
var _susp_pitch: float = 0.0
var _susp_roll: float = 0.0
var _door_close_timer: float = 0.0

var _ai_target: Vector3 = Vector3.ZERO
var _target_player: Player = null
var _pending_omon: Array[Node3D] = []
var _deploy_timer: float = 0.0
var _deploy_idx: int = 0
var _driver_player: Player = null

func _ready() -> void:
	add_to_group("vehicles")
	collision_layer = 1 | 4
	collision_mask = 1 | 2 | 4

	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.45, 2.25, 5.50)
	cs.shape = box
	cs.position = Vector3(0.0, 1.15, 0.0)
	add_child(cs)

	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	add_child(_body_pivot)

	_load_gaz_model()
	_setup_sirens_and_headlights()
	_setup_hinged_doors()

func _load_gaz_model() -> void:
	var packed: PackedScene = load(MODEL_PATH) as PackedScene
	if packed == null:
		push_error("Не удалось загрузить броневик: " + MODEL_PATH)
		return
	var inst: Node3D = packed.instantiate() as Node3D
	inst.name = "GazMesh"
	_body_pivot.add_child(inst)
	_model_root = inst

	var aabb: AABB = _compute_world_aabb(inst)
	var sc: float = TARGET_LENGTH / maxf(aabb.size.z, 0.1)
	inst.scale = Vector3.ONE * sc
	inst.position = Vector3(0.0, -aabb.position.y * sc, 0.0)

	# Переносим 4 реальных колеса (polySurface53701_Tire_lambert_0) на собственные шарниры вращения и поворота
	_attach_wheel_pivots(inst)

func _attach_wheel_pivots(root: Node) -> void:
	var wheel_meshes: Array[MeshInstance3D] = []
	_find_wheel_meshes(root, wheel_meshes)
	for wm in wheel_meshes:
		var local_c: Vector3 = wm.global_transform * wm.mesh.get_aabb().get_center()
		var local_in_car: Vector3 = to_local(local_c)
		var is_front: bool = local_in_car.z > 0.0

		var steer_pivot := Node3D.new()
		steer_pivot.name = "WheelSteer"
		steer_pivot.position = local_in_car
		add_child(steer_pivot)

		var spin_pivot := Node3D.new()
		spin_pivot.name = "WheelSpin"
		steer_pivot.add_child(spin_pivot)

		var saved_xform: Transform3D = wm.global_transform
		wm.get_parent().remove_child(wm)
		spin_pivot.add_child(wm)
		wm.global_transform = saved_xform

		_wheel_pivots.append({
			"steer": steer_pivot,
			"spin": spin_pivot,
			"front": is_front,
		})

func _find_wheel_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var nm: String = node.name.to_lower()
		# 53701 = 4 ходовых колеса; 53703 = запаска сзади (не крутим!)
		if "53701" in nm or ("tire" in nm and "53703" not in nm):
			out.append(node as MeshInstance3D)
	for ch in node.get_children():
		_find_wheel_meshes(ch, out)

func _setup_sirens_and_headlights() -> void:
	var bar_pos := Vector3(0.0, 2.38, 0.45)

	# Синий проблесковый маячок
	_blue_bulb_mat = StandardMaterial3D.new()
	_blue_bulb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_blue_bulb_mat.albedo_color = Color(0.15, 0.45, 1.0)
	_blue_bulb_mat.emission_enabled = true
	_blue_bulb_mat.emission = Color(0.15, 0.55, 1.0)
	_blue_bulb_mat.emission_energy_multiplier = 4.0

	var b_mesh := MeshInstance3D.new()
	var b_box := BoxMesh.new()
	b_box.size = Vector3(0.55, 0.14, 0.24)
	b_mesh.mesh = b_box
	b_mesh.material_override = _blue_bulb_mat
	b_mesh.position = bar_pos + Vector3(-0.36, 0.0, 0.0)
	_body_pivot.add_child(b_mesh)

	_blue_light = OmniLight3D.new()
	_blue_light.position = bar_pos + Vector3(-0.55, 0.35, 0.0)
	_blue_light.light_color = Color(0.18, 0.55, 1.0)
	_blue_light.light_energy = 5.0
	_blue_light.omni_range = 16.0
	_body_pivot.add_child(_blue_light)

	# Красный проблесковый маячок
	_red_bulb_mat = StandardMaterial3D.new()
	_red_bulb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_red_bulb_mat.albedo_color = Color(1.0, 0.14, 0.20)
	_red_bulb_mat.emission_enabled = true
	_red_bulb_mat.emission = Color(1.0, 0.14, 0.20)
	_red_bulb_mat.emission_energy_multiplier = 4.0

	var r_mesh := MeshInstance3D.new()
	var r_box := BoxMesh.new()
	r_box.size = Vector3(0.55, 0.14, 0.24)
	r_mesh.mesh = r_box
	r_mesh.material_override = _red_bulb_mat
	r_mesh.position = bar_pos + Vector3(0.36, 0.0, 0.0)
	_body_pivot.add_child(r_mesh)

	_red_light = OmniLight3D.new()
	_red_light.position = bar_pos + Vector3(0.55, 0.35, 0.0)
	_red_light.light_color = Color(1.0, 0.16, 0.22)
	_red_light.light_energy = 5.0
	_red_light.omni_range = 16.0
	_body_pivot.add_child(_red_light)

	# Фары спереди
	for sx in [-0.88, 0.88]:
		var hl := OmniLight3D.new()
		hl.position = Vector3(sx, 0.92, 3.05)
		hl.light_color = Color(1.0, 0.94, 0.82)
		hl.light_energy = 2.6
		hl.omni_range = 14.0
		_body_pivot.add_child(hl)

func _setup_hinged_doors() -> void:
	# Анимированные бронированные двери на петлях (открываются при высадке ОМОНа и посадке игрока)
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.88, 0.90, 0.95, 1.0)
	dmat.metallic = 0.22
	dmat.roughness = 0.42

	var configs: Array = [
		# Левая водительская
		{"pos": Vector3(-1.26, 1.15, 0.95), "size": Vector3(0.08, 1.05, 1.15), "offset": Vector3(0.0, 0.0, -0.58), "ang": deg_to_rad(-55.0)},
		# Правая пассажирская
		{"pos": Vector3(1.26, 1.15, 0.95), "size": Vector3(0.08, 1.05, 1.15), "offset": Vector3(0.0, 0.0, -0.58), "ang": deg_to_rad(55.0)},
		# Задняя левая распашная
		{"pos": Vector3(-0.78, 1.18, -2.72), "size": Vector3(0.72, 1.20, 0.08), "offset": Vector3(0.36, 0.0, 0.0), "ang": deg_to_rad(72.0)},
		# Задняя правая распашная
		{"pos": Vector3(0.78, 1.18, -2.72), "size": Vector3(0.72, 1.20, 0.08), "offset": Vector3(-0.36, 0.0, 0.0), "ang": deg_to_rad(-72.0)},
	]
	for cfg in configs:
		var hinge := Node3D.new()
		hinge.position = cfg["pos"]
		_body_pivot.add_child(hinge)

		var panel := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = cfg["size"]
		panel.mesh = bm
		panel.material_override = dmat
		panel.position = cfg["offset"]
		hinge.add_child(panel)

		_door_hinges.append({
			"hinge": hinge,
			"open_ang": float(cfg["ang"]),
			"is_open": false,
		})

func set_doors_open(open: bool) -> void:
	for d in _door_hinges:
		d["is_open"] = open

func start_omon_assault(stop_pos: Vector3, target_p: Player, squad: Array[Node3D]) -> void:
	_ai_target = stop_pos
	_target_player = target_p
	_pending_omon = squad
	_deploy_idx = 0
	_deploy_timer = 0.0
	mode = Mode.AI_ARRIVING
	siren_on = true
	var to_t: Vector3 = stop_pos - global_position
	to_t.y = 0.0
	if to_t.length_squared() > 0.1:
		rotation.y = atan2(to_t.x, to_t.z)

func enter_player_driver(p: Player) -> void:
	if p == null or _driver_player != null:
		return
	_driver_player = p
	mode = Mode.PLAYER_DRIVING
	set_doors_open(true)
	_door_close_timer = 0.75
	p.visible = false
	p.collision_layer = 0
	p.collision_mask = 0
	p.global_position = global_position + Vector3(0.0, 0.9, 0.0)
	AudioManager.play_car_door_start()

func exit_player_driver() -> void:
	if _driver_player == null:
		return
	var p: Player = _driver_player
	_driver_player = null
	mode = Mode.PARKED
	set_doors_open(true)
	_door_close_timer = 1.15
	var exit_pos: Vector3 = global_position - global_basis.x * 2.15
	exit_pos.y = 0.08
	p.global_position = exit_pos
	p.visible = true
	p.collision_layer = 2
	p.collision_mask = 1 | 4
	AudioManager.play_crouch()

func _physics_process(delta: float) -> void:
	_update_sirens(delta)
	_update_doors(delta)

	if _door_close_timer > 0.0:
		_door_close_timer -= delta
		if _door_close_timer <= 0.0:
			set_doors_open(false)

	var prev_speed: float = _speed
	var steer_input: float = 0.0

	match mode:
		Mode.AI_ARRIVING:
			var to_t: Vector3 = _ai_target - global_position
			to_t.y = 0.0
			var dist: float = to_t.length()
			if dist > 2.2:
				var desired_yaw: float = atan2(to_t.x, to_t.z)
				var ang_diff: float = wrapf(desired_yaw - rotation.y, -PI, PI)
				steer_input = clampf(ang_diff * 2.0, -1.0, 1.0)
				rotation.y = lerp_angle(rotation.y, desired_yaw, 1.0 - exp(-3.5 * delta))
				var target_spd: float = 11.5 if dist > 12.0 else clampf(dist * 0.85, 2.2, 8.5)
				_speed = lerpf(_speed, target_spd, 1.0 - exp(-3.0 * delta))
			else:
				_speed = lerpf(_speed, 0.0, 1.0 - exp(-8.0 * delta))
				if absf(_speed) < 0.45:
					_speed = 0.0
					mode = Mode.AI_DEPLOYING
					set_doors_open(true)
					_deploy_timer = 0.25
					AudioManager.play_car_door_start()

		Mode.AI_DEPLOYING:
			_speed = lerpf(_speed, 0.0, 1.0 - exp(-10.0 * delta))
			_deploy_timer -= delta
			if _deploy_timer <= 0.0:
				if _deploy_idx < _pending_omon.size():
					_deploy_single_omon(_deploy_idx)
					_deploy_idx += 1
					_deploy_timer = 0.38
				else:
					_pending_omon.clear()
					mode = Mode.PARKED
					_door_close_timer = 1.6

		Mode.PLAYER_DRIVING:
			if _driver_player != null:
				var throttle: float = Input.get_axis("move_back", "move_forward")
				var steer_k: float = Input.get_axis("move_right", "move_left")
				# Поддержка сенсорного джойстика через последние координаты / TouchControls
				var tc := get_tree().current_scene.find_child("TouchControls", true, false)
				if tc != null and tc.get("_joy_active") != null and bool(tc.get("_joy_active")):
					var jv: Vector2 = tc.get("_joy_vec")
					if absf(jv.y) > 0.05:
						throttle = -jv.y
					if absf(jv.x) > 0.05:
						steer_k = -jv.x
				steer_input = steer_k
				var target_spd: float = throttle * (14.5 if throttle >= 0.0 else 6.8)
				_speed = lerpf(_speed, target_spd, 1.0 - exp(-(3.2 if absf(throttle) > 0.05 else 2.2) * delta))
				if absf(_speed) > 0.35:
					var dir_sign: float = 1.0 if _speed >= 0.0 else -1.0
					rotation.y += steer_k * dir_sign * clampf(absf(_speed) / 6.0, 0.3, 1.0) * 1.95 * delta
				_driver_player.global_position = global_position + Vector3(0.0, 0.9, 0.0)
				_driver_player.rotation.y = rotation.y
				if _driver_player.camera_rig != null:
					_driver_player.camera_rig.step_camera(delta, Vector2.ZERO, 2, absf(_speed), global_basis.z)

		Mode.PARKED:
			_speed = lerpf(_speed, 0.0, 1.0 - exp(-5.0 * delta))

	# Движение вперёд по оси +Z броневика
	var fwd: Vector3 = global_basis.z.normalized()
	velocity.x = fwd.x * _speed
	velocity.z = fwd.z * _speed
	if not is_on_floor():
		velocity.y -= 18.0 * delta
	elif velocity.y < 0.0:
		velocity.y = -0.1
	move_and_slide()

	# Реалистичная подвеска (клевок при торможении, приседание при разгоне, крен в повороте)
	var accel: float = (_speed - prev_speed) / maxf(delta, 0.001)
	var target_pitch: float = clampf(-accel * 0.0085, deg_to_rad(-4.5), deg_to_rad(4.5))
	var target_roll: float = clampf(-steer_input * clampf(absf(_speed) / 10.0, 0.0, 1.0) * deg_to_rad(4.8), deg_to_rad(-5.5), deg_to_rad(5.5))
	_susp_pitch = lerpf(_susp_pitch, target_pitch, 1.0 - exp(-9.0 * delta))
	_susp_roll = lerpf(_susp_roll, target_roll, 1.0 - exp(-8.0 * delta))
	_body_pivot.rotation.x = _susp_pitch
	_body_pivot.rotation.z = _susp_roll

	# Вращение и поворот 4 реальных колёс
	_steer_angle = lerpf(_steer_angle, steer_input * deg_to_rad(26.0), 1.0 - exp(-10.0 * delta))
	_wheel_spin += (_speed / 0.55) * delta
	for w in _wheel_pivots:
		if w["front"]:
			(w["steer"] as Node3D).rotation.y = _steer_angle
		(w["spin"] as Node3D).rotation.x = _wheel_spin

func _deploy_single_omon(idx: int) -> void:
	var trooper: Node3D = _pending_omon[idx]
	if trooper == null or not is_instance_valid(trooper):
		return
	var right: Vector3 = global_basis.x.normalized()
	var fwd: Vector3 = global_basis.z.normalized()
	var exits: Array = [
		[global_position - right * 1.4 + fwd * 0.4, global_position - right * 3.1 + fwd * 0.6],
		[global_position + right * 1.4 + fwd * 0.4, global_position + right * 3.1 + fwd * 0.6],
		[global_position - fwd * 2.9 - right * 0.4, global_position - fwd * 4.6 - right * 1.5],
		[global_position - fwd * 2.9 + right * 0.4, global_position - fwd * 4.6 + right * 1.5],
		[global_position - fwd * 2.9, global_position - fwd * 5.0],
	]
	var ex: Array = exits[idx % exits.size()]
	var base_p: Vector3 = _target_player.global_position if _target_player != null else global_position
	var angle: float = (float(idx) - 2.0) * 0.42
	var to_truck: Vector3 = (global_position - base_p)
	to_truck.y = 0.0
	var base_dir: Vector3 = to_truck.normalized() if to_truck.length_squared() > 0.1 else Vector3.BACK
	var tac_dir: Vector3 = base_dir.rotated(Vector3.UP, angle)
	var tactical_spot: Vector3 = base_p + tac_dir * randf_range(9.5, 13.5)
	tactical_spot.y = 0.05

	if trooper.has_method("deploy_from_vehicle"):
		trooper.call("deploy_from_vehicle", ex[0], ex[1], tactical_spot)

func _update_sirens(delta: float) -> void:
	if _blue_light == null or _red_light == null:
		return
	if not siren_on:
		_blue_light.visible = false
		_red_light.visible = false
		return
	_siren_phase += delta * 7.5
	var blue_on: bool = sin(_siren_phase) > 0.0
	_blue_light.visible = blue_on
	_red_light.visible = not blue_on
	_blue_bulb_mat.emission_energy_multiplier = 5.5 if blue_on else 0.4
	_red_bulb_mat.emission_energy_multiplier = 5.5 if (not blue_on) else 0.4

func _update_doors(delta: float) -> void:
	for d in _door_hinges:
		var h: Node3D = d["hinge"]
		var tgt: float = float(d["open_ang"]) if bool(d["is_open"]) else 0.0
		h.rotation.y = lerp_angle(h.rotation.y, tgt, 1.0 - exp(-7.5 * delta))

func _compute_world_aabb(node: Node) -> AABB:
	var result := AABB()
	var has := false
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mi := node as MeshInstance3D
		var b: AABB = mi.global_transform * mi.mesh.get_aabb()
		result = result.merge(b) if has else b
		has = true
	for ch in node.get_children():
		var sub: AABB = _compute_world_aabb(ch)
		if sub.size.length_squared() > 0.0001:
			result = result.merge(sub) if has else sub
			has = true
	return result
