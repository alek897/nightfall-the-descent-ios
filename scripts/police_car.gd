extends CharacterBody3D

@onready var engine_player: AudioStreamPlayer3D = $EngineAudio
@onready var siren_player: AudioStreamPlayer3D = $SirenAudio
@onready var head_l: SpotLight3D = $HeadLightL
@onready var head_r: SpotLight3D = $HeadLightR

var occupied := false
var speed := 0.0
var steer := 0.0
var siren_on := false
var siren_flash_timer := 0.0
var door_state := "closed" # closed, entering_open, entering_close, exiting_open, exiting_close
var door_angle := 0.0
var move_input := Vector2.ZERO
var player_ref: PlayerController = null

var car_model: Node3D = null
var door_lf: Node3D = null
var steer_wheel: Node3D = null
var fl_steer_pivot: Node3D = null
var fr_steer_pivot: Node3D = null
var spin_wheels: Array[Node3D] = []

var siren_red_light: OmniLight3D = null
var siren_blue_light: OmniLight3D = null

func _ready() -> void:
	collision_layer = 2
	var car_scene: PackedScene = load("res://assets/models/dodge_charger_srt_police.glb")
	if car_scene:
		car_model = car_scene.instantiate()
		car_model.scale = Vector3.ONE * 1.72
		car_model.position = Vector3(0, -0.28, 0)
		car_model.rotation_degrees = Vector3(0, 180, 0)
		add_child(car_model)
		_bind_car_parts()

	_setup_siren_lights()
	if engine_player:
		engine_player.finished.connect(func():
			if occupied: engine_player.play()
		)
	if siren_player:
		siren_player.finished.connect(func():
			if siren_on: siren_player.play()
		)

func _setup_siren_lights() -> void:
	siren_red_light = OmniLight3D.new()
	siren_red_light.light_color = Color(1.0, 0.12, 0.12)
	siren_red_light.light_energy = 0.0
	siren_red_light.omni_range = 14.0
	siren_red_light.position = Vector3(-0.38, 1.55, 0.05)
	add_child(siren_red_light)

	siren_blue_light = OmniLight3D.new()
	siren_blue_light.light_color = Color(0.15, 0.42, 1.0)
	siren_blue_light.light_energy = 0.0
	siren_blue_light.omni_range = 14.0
	siren_blue_light.position = Vector3(0.38, 1.55, 0.05)
	add_child(siren_blue_light)

func _wrap_front_wheel_group(names: Array) -> Node3D:
	var found: Array[Node3D] = []
	for nm in names:
		var n := car_model.find_child(nm, true, false)
		if n is Node3D:
			found.append(n)
	if found.is_empty():
		return null
	var parent_n := found[0].get_parent()
	var pivot := Node3D.new()
	pivot.position = found[0].position
	parent_n.add_child(pivot)
	for n in found:
		var old_pos := n.position
		n.reparent(pivot, false)
		n.position = old_pos - pivot.position
		spin_wheels.append(n)
	return pivot

func _bind_car_parts() -> void:
	door_lf = car_model.find_child("CAR_DOOR_LF", true, false)
	steer_wheel = car_model.find_child("STEER_HR", true, false)

	fl_steer_pivot = _wrap_front_wheel_group(["WHEEL_FL", "RIM_FL", "WHEEL_PART_FL", "DISK_FL"])
	fr_steer_pivot = _wrap_front_wheel_group(["wheel_lf_SUB3.003", "RIM_FR", "WHEEL_PART_FR", "wheel_lf_SUB0.003"])

	for nm in ["WHEEL_FR", "RIM_RL", "WHEEL_PART_RL", "DISK_RL", "wheel_lf_SUB3.004", "RIM_RR", "WHEEL_PART_RR", "wheel_lf_SUB0.004"]:
		var n := car_model.find_child(nm, true, false)
		if n is Node3D:
			spin_wheels.append(n)

func toggle_enter_exit(p: PlayerController) -> void:
	if door_state != "closed":
		return
	player_ref = p
	if not occupied:
		if global_position.distance_to(p.global_position) > 5.2:
			return
		door_state = "entering_open"
		GameManager.play_sfx("car_door.wav", -3.0)
	else:
		door_state = "exiting_open"
		GameManager.play_sfx("car_door.wav", -3.0)

func toggle_siren() -> void:
	siren_on = not siren_on
	if siren_on:
		if siren_player and not siren_player.playing:
			siren_player.play()
	else:
		if siren_player:
			siren_player.stop()
		if siren_red_light: siren_red_light.light_energy = 0.0
		if siren_blue_light: siren_blue_light.light_energy = 0.0

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= 18.0 * delta
	else:
		velocity.y = 0.0

	if door_state == "entering_open":
		door_angle = min(1.15, door_angle + delta * 2.5)
		if door_angle >= 1.15:
			occupied = true
			if player_ref:
				player_ref.in_car = true
				player_ref.car_ref = self
				player_ref.visible = true
			if engine_player:
				engine_player.play()
			if not siren_on:
				toggle_siren()
			door_state = "entering_close"
			GameManager.play_sfx("car_door.wav", -3.0)
	elif door_state == "entering_close":
		door_angle = max(0.0, door_angle - delta * 2.6)
		if door_angle <= 0.0:
			door_state = "closed"
	elif door_state == "exiting_open":
		speed *= max(0.0, 1.0 - delta * 5.0)
		door_angle = min(1.15, door_angle + delta * 2.5)
		if door_angle >= 1.15:
			occupied = false
			if engine_player:
				engine_player.stop()
			if player_ref:
				player_ref.in_car = false
				player_ref.car_ref = null
				player_ref.visible = true
				player_ref.global_position = global_position - global_transform.basis.x * 1.95 + Vector3(0, 0.15, 0)
			door_state = "exiting_close"
			GameManager.play_sfx("car_door.wav", -3.0)
	elif door_state == "exiting_close":
		door_angle = max(0.0, door_angle - delta * 2.6)
		if door_angle <= 0.0:
			door_state = "closed"

	if door_lf:
		door_lf.rotation.y = -door_angle

	if siren_on:
		siren_flash_timer += delta * 9.0
		var red_phase := fmod(siren_flash_timer, 2.0) < 1.0
		if siren_red_light:
			siren_red_light.light_energy = 7.5 if red_phase else 0.0
		if siren_blue_light:
			siren_blue_light.light_energy = 0.0 if red_phase else 7.5

	if occupied and door_state != "exiting_open":
		if player_ref:
			move_input = player_ref.move_input
		var throttle := -move_input.y
		var steer_in := -move_input.x
		if abs(throttle) < 0.08:
			throttle = Input.get_action_strength("ui_up") - Input.get_action_strength("ui_down")
		if abs(steer_in) < 0.08:
			steer_in = Input.get_action_strength("ui_left") - Input.get_action_strength("ui_right")

		if throttle > 0.08:
			speed = min(19.0, speed + throttle * 12.5 * delta)
		elif throttle < -0.08:
			speed = max(-8.0, speed + throttle * 12.0 * delta)
		else:
			speed *= max(0.0, 1.0 - delta * 2.2)

		steer = lerp(steer, steer_in * 0.52, delta * 8.5)
		rotate_y(steer * clamp(speed / 3.8, -1.0, 1.0) * 1.65 * delta)
		var horiz := -global_transform.basis.z * speed
		velocity.x = horiz.x
		velocity.z = horiz.z
		move_and_slide()
		if engine_player:
			engine_player.pitch_scale = 0.85 + (abs(speed) / 19.0) * 1.2
	else:
		speed *= max(0.0, 1.0 - delta * 4.0)
		velocity.x = 0.0
		velocity.z = 0.0
		steer = lerp(steer, 0.0, delta * 6.0)
		move_and_slide()

	# Animate front wheel steering, steering wheel, and all 4 wheel rotations
	if fl_steer_pivot:
		fl_steer_pivot.rotation.y = steer
	if fr_steer_pivot:
		fr_steer_pivot.rotation.y = steer
	if steer_wheel:
		steer_wheel.rotation.z = -steer * 2.4

	var wheel_rot := (speed * delta) / 0.36
	if abs(wheel_rot) > 0.0001:
		for w in spin_wheels:
			w.rotate_x(wheel_rot)
