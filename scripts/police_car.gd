extends GTAVehicle
class_name PoliceCar

signal arrived_and_deployed(car: PoliceCar, cops: Array)

var target_pos := Vector3.ZERO
var target_player: JasonController = null
var _arrived := false
var _deployed := false
var _ai_speed := 12.5
var _siren_t := 0.0
var _drive_timer := 0.0

var red_light: OmniLight3D = null
var blue_light: OmniLight3D = null
var red_beacon: MeshInstance3D = null
var blue_beacon: MeshInstance3D = null
var siren_audio: AudioStreamPlayer3D = null
var _cabin_cops: Array = []
var _siren_active := true

func _ready() -> void:
	is_police = true
	max_speed = 24.0
	accel = 15.0
	super._ready()
	add_to_group("police_cars")
	var car_scene: PackedScene = load("res://assets/models/police_car.glb")
	if car_scene and body_pivot:
		var m := car_scene.instantiate()
		m.scale = Vector3.ONE * 1.62
		m.position.y = -0.261
		body_pivot.add_child(m)

	_setup_lightbar_and_siren()
	_spawn_cabin_cops()

func _setup_lightbar_and_siren() -> void:
	red_light = OmniLight3D.new()
	red_light.position = Vector3(-0.38, 1.72, 0.05)
	red_light.light_color = Color(1.0, 0.12, 0.12)
	red_light.light_energy = 3.5
	red_light.omni_range = 8.5
	red_light.shadow_enabled = false
	add_child(red_light)

	blue_light = OmniLight3D.new()
	blue_light.position = Vector3(0.38, 1.72, 0.05)
	blue_light.light_color = Color(0.15, 0.45, 1.0)
	blue_light.light_energy = 3.5
	blue_light.omni_range = 8.5
	blue_light.shadow_enabled = false
	add_child(blue_light)

	red_beacon = _make_beacon(Vector3(-0.32, 1.56, 0.05), Color(1.0, 0.15, 0.15))
	blue_beacon = _make_beacon(Vector3(0.32, 1.56, 0.05), Color(0.20, 0.50, 1.0))

	siren_audio = AudioStreamPlayer3D.new()
	siren_audio.stream = load("res://assets/audio/police_siren.wav")
	siren_audio.volume_db = -4.0
	siren_audio.max_distance = 45.0
	siren_audio.autoplay = true
	siren_audio.finished.connect(func():
		if is_inside_tree() and _siren_active: siren_audio.play()
	)
	add_child(siren_audio)

func _make_beacon(pos: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.45, 0.10, 0.22)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	add_child(mi)
	return mi

func _spawn_cabin_cops() -> void:
	var seat_offsets := [Vector3(-0.36, -0.44, 0.08), Vector3(0.36, -0.44, 0.08)]
	for i in range(2):
		var cop := PoliceOfficer.new()
		cop.is_female = (i == 1)
		cop.target_player = target_player
		add_child(cop)
		cop.position = seat_offsets[i]
		cop.rotation = Vector3.ZERO
		cop.set_seated_in_vehicle(true)
		_cabin_cops.append(cop)

func turn_off_siren() -> void:
	_siren_active = false
	if siren_audio and siren_audio.playing:
		siren_audio.stop()

func _process(delta: float) -> void:
	if _siren_active:
		_siren_t += delta * 9.0
		var red_on := sin(_siren_t) > 0.0
		if red_light: red_light.light_energy = 4.2 if red_on else 0.1
		if blue_light: blue_light.light_energy = 0.1 if red_on else 4.2
		if red_beacon: red_beacon.visible = red_on
		if blue_beacon: blue_beacon.visible = not red_on
	else:
		if red_light: red_light.light_energy = 0.0
		if blue_light: blue_light.light_energy = 0.0
		if red_beacon: red_beacon.visible = false
		if blue_beacon: blue_beacon.visible = false

func _physics_process(delta: float) -> void:
	if driver != null or _arrived:
		super._physics_process(delta)
		return

	_drive_timer += delta
	var to_t := target_pos - global_position
	to_t.y = 0.0
	var dist := to_t.length()
	if dist < 1.6 or _drive_timer > 4.2:
		_arrived = true
		velocity = Vector3.ZERO
		_deploy_cops()
		return

	var dir := to_t.normalized()
	var desired_ang := atan2(dir.x, dir.z)
	rotation.y = lerp_angle(rotation.y, desired_ang, delta * 5.0)
	var cur_spd := lerpf(3.0, _ai_speed, clampf(dist / 8.0, 0.0, 1.0))
	velocity.x = dir.x * cur_spd
	velocity.z = dir.z * cur_spd
	velocity.y = 0.0
	move_and_slide()

func damage_cabin_cop(world_pos: Vector3, dmg: float) -> bool:
	var best_cop: PoliceOfficer = null
	var best_d := 2.4
	for c in _cabin_cops:
		if is_instance_valid(c) and c.in_vehicle and not c.is_dead:
			var d := c.global_position.distance_to(world_pos)
			if d < best_d:
				best_d = d
				best_cop = c
	if best_cop:
		best_cop.take_damage(dmg, world_pos, true)
		return true
	return false

func _deploy_cops() -> void:
	if _deployed:
		return
	_deployed = true
	var right_vec := global_transform.basis.x.normalized()
	var offsets := [-right_vec * 1.60, right_vec * 1.60]
	for i in range(_cabin_cops.size()):
		var cop: PoliceOfficer = _cabin_cops[i]
		if is_instance_valid(cop) and not cop.is_dead:
			cop.target_player = target_player
			cop.start_vehicle_exit(global_position + offsets[i % 2], get_parent())
	emit_signal("arrived_and_deployed", self, _cabin_cops)
