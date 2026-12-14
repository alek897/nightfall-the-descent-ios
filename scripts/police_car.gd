extends CharacterBody3D

@onready var engine_player: AudioStreamPlayer3D = $EngineAudio
@onready var siren_player: AudioStreamPlayer3D = $SirenAudio
@onready var head_l: SpotLight3D = $HeadLightL
@onready var head_r: SpotLight3D = $HeadLightR

var occupied := false
var speed := 0.0
var steer := 0.0
var siren_on := false
var door_state := "closed" # closed, entering_open, entering_close, exiting_open, exiting_close
var door_angle := 0.0
var door_l_node: Node3D = null
var move_input := Vector2.ZERO
var player_ref: PlayerController = null

func _ready() -> void:
	var car_scene: PackedScene = load("res://assets/models/police_car.glb")
	if car_scene:
		var m := car_scene.instantiate()
		m.rotation_degrees = Vector3(0, 180, 0)
		add_child(m)
		door_l_node = m.find_child("CrownVic.Body", true, false)

func toggle_enter_exit(p: PlayerController) -> void:
	if door_state != "closed":
		return
	player_ref = p
	if not occupied:
		if global_position.distance_to(p.global_position) > 4.8:
			return
		door_state = "entering_open"
		GameManager.play_sfx("car_door.wav", -4.0)
	else:
		door_state = "exiting_open"
		GameManager.play_sfx("car_door.wav", -4.0)

func toggle_siren() -> void:
	siren_on = not siren_on
	if siren_on:
		siren_player.play()
	else:
		siren_player.stop()

func _physics_process(delta: float) -> void:
	if door_state == "entering_open":
		door_angle = min(1.15, door_angle + delta * 2.4)
		if door_angle >= 1.15:
			occupied = true
			if player_ref:
				player_ref.in_car = true
				player_ref.visible = false
			engine_player.play()
			door_state = "entering_close"
			GameManager.play_sfx("car_door.wav", -4.0)
	elif door_state == "entering_close":
		door_angle = max(0.0, door_angle - delta * 2.5)
		if door_angle <= 0.0:
			door_state = "closed"
	elif door_state == "exiting_open":
		speed *= max(0.0, 1.0 - delta * 5.0)
		door_angle = min(1.15, door_angle + delta * 2.4)
		if door_angle >= 1.15:
			occupied = false
			engine_player.stop()
			if player_ref:
				player_ref.in_car = false
				player_ref.visible = true
				player_ref.global_position = global_position + global_transform.basis.x * 1.75
			door_state = "exiting_close"
			GameManager.play_sfx("car_door.wav", -4.0)
	elif door_state == "exiting_close":
		door_angle = max(0.0, door_angle - delta * 2.5)
		if door_angle <= 0.0:
			door_state = "closed"

	if occupied and door_state != "exiting_open":
		var throttle := -move_input.y
		var steer_in := -move_input.x
		if throttle > 0.08:
			speed = min(17.5, speed + throttle * 11.5 * delta)
		elif throttle < -0.08:
			speed = max(-7.5, speed + throttle * 12.0 * delta)
		else:
			speed *= max(0.0, 1.0 - delta * 2.1)
		steer = lerp(steer, steer_in * 0.52, delta * 8.0)
		rotate_y(steer * clamp(speed / 3.8, -1.0, 1.0) * 1.6 * delta)
		velocity = -global_transform.basis.z * speed
		move_and_slide()
		if player_ref:
			player_ref.global_position = global_position
		engine_player.pitch_scale = 0.85 + (abs(speed) / 17.5) * 1.15
