extends CharacterBody3D
class_name PoliceVehicle

## Police patrol/SWAT pursuit vehicle (Godot 4.3, Stage 6).
## Reuses the existing Ford F-150 Raptor model with a flashing red/blue rooftop lightbar.
## Pursues player, stops at 8m to deploy officers, and rams at 3+ stars.

var config: PoliceConfig = null
var target_player: Node3D = null
var light_red: OmniLight3D = null
var light_blue: OmniLight3D = null
var siren_player: AudioStreamPlayer3D = null
var _flash_t: float = 0.0
var _deployed: bool = false
var _gravity: float = 9.8

func setup(p_config: PoliceConfig, p_target: Node3D) -> void:
	config = p_config
	target_player = p_target

func _ready() -> void:
	if config == null:
		config = PoliceConfig.new()
	collision_layer = 1
	collision_mask = 1 | 2

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.2, 1.9, 5.4)
	col.shape = box
	col.position = Vector3(0.0, 0.95, 0.0)
	add_child(col)

	if ResourceLoader.exists("res://assets/models/ford_f150_raptor.glb"):
		var sc := load("res://assets/models/ford_f150_raptor.glb") as PackedScene
		if sc != null:
			var m := sc.instantiate() as Node3D
			m.position = Vector3(0.0, 0.756, 0.0)
			add_child(m)

	# Rooftop red/blue flashing lightbar
	var bar := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.1, 0.14, 0.28)
	var bar_mat := StandardMaterial3D.new()
	bar_mat.albedo_color = Color(0.12, 0.12, 0.16)
	bm.material = bar_mat
	bar.mesh = bm
	bar.position = Vector3(0.0, 2.05, 0.2)
	add_child(bar)

	light_red = OmniLight3D.new()
	light_red.light_color = Color(1.0, 0.12, 0.12)
	light_red.light_energy = 5.0
	light_red.omni_range = 10.0
	light_red.position = Vector3(-0.36, 2.18, 0.2)
	add_child(light_red)

	light_blue = OmniLight3D.new()
	light_blue.light_color = Color(0.14, 0.42, 1.0)
	light_blue.light_energy = 5.0
	light_blue.omni_range = 10.0
	light_blue.position = Vector3(0.36, 2.18, 0.2)
	add_child(light_blue)

	siren_player = AudioStreamPlayer3D.new()
	siren_player.max_distance = 50.0
	if ResourceLoader.exists("res://assets/audio/ford_engine.wav"):
		siren_player.stream = load("res://assets/audio/ford_engine.wav") as AudioStream
		siren_player.pitch_scale = 1.4
	add_child(siren_player)

func _physics_process(delta: float) -> void:
	_flash_t += delta * 10.0
	var red_on := sin(_flash_t) >= 0.0
	if light_red != null: light_red.visible = red_on
	if light_blue != null: light_blue.visible = not red_on

	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = 0.0

	if target_player == null or not is_instance_valid(target_player):
		move_and_slide()
		return

	var to_p := target_player.global_position - global_position
	to_p.y = 0.0
	var dist := to_p.length()
	var ws := get_node_or_null("/root/WantedSystem")
	var stars: int = int(ws.stars) if ws != null else 0
	var stop_d := 2.2 if stars >= config.car_ram_min_stars else config.car_stop_dist_m

	if dist > stop_d:
		var dir := to_p.normalized()
		var spd := 9.5 if stars >= 3 else 7.2
		velocity.x = dir.x * spd
		velocity.z = dir.z * spd
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), delta * 4.5)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 12.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 12.0 * delta)
		if not _deployed:
			_deployed = true
			_deploy_officer()

	move_and_slide()

func _deploy_officer() -> void:
	var sc := get_tree().current_scene
	if sc == null:
		return
	var sp := sc.find_child("PoliceSpawner", true, false)
	if sp != null and sp.has_method("spawn_officer"):
		var ws := get_node_or_null("/root/WantedSystem")
		var is_swat: bool = (ws != null and int(ws.stars) >= 4)
		sp.spawn_officer(global_position + Vector3(-2.1, 0.2, 0.0), is_swat)
