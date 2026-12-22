extends CharacterBody3D
class_name PoliceVehicle

## Police patrol/SWAT pursuit vehicle (Godot 4.3, fixed physics & anti-clipping).
## Reuses ford_f150_raptor.glb with flashing red/blue rooftop lightbar.
## - Smooth acceleration, braking, and speed-dependent steering
## - Separation steering so multiple patrol cars never stack together
## - Safe standoff distance (9.5m normal, 4.8m ram) + gentle knockback so player never clips inside the truck bed
## - Actually deploys 1-2 officers cleanly outside the doors

var config: PoliceConfig = null
var target_player: Node3D = null
var light_red: OmniLight3D = null
var light_blue: OmniLight3D = null
var siren_player: AudioStreamPlayer3D = null
var _flash_t: float = 0.0
var _deployed: bool = false
var _gravity: float = 18.0
var _cur_speed: float = 0.0
var _hit_cd: float = 0.0

func setup(p_config: PoliceConfig, p_target: Node3D) -> void:
	config = p_config
	target_player = p_target

func _ready() -> void:
	if config == null:
		config = PoliceConfig.new()
	add_to_group("police_vehicles")
	collision_layer = 1
	collision_mask = 1 | 2

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.25, 1.95, 5.2)
	col.shape = box
	col.position = Vector3(0.0, 0.98, 0.0)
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
	bar_mat.albedo_color = Color(0.10, 0.10, 0.14)
	bm.material = bar_mat
	bar.mesh = bm
	bar.position = Vector3(0.0, 2.08, 0.2)
	add_child(bar)

	light_red = OmniLight3D.new()
	light_red.light_color = Color(1.0, 0.10, 0.10)
	light_red.light_energy = 5.5
	light_red.omni_range = 11.0
	light_red.position = Vector3(-0.36, 2.22, 0.2)
	add_child(light_red)

	light_blue = OmniLight3D.new()
	light_blue.light_color = Color(0.12, 0.42, 1.0)
	light_blue.light_energy = 5.5
	light_blue.omni_range = 11.0
	light_blue.position = Vector3(0.36, 2.22, 0.2)
	add_child(light_blue)

	siren_player = AudioStreamPlayer3D.new()
	siren_player.max_distance = 55.0
	siren_player.volume_db = -6.0
	if ResourceLoader.exists("res://assets/audio/ford_engine.wav"):
		siren_player.stream = load("res://assets/audio/ford_engine.wav") as AudioStream
		siren_player.pitch_scale = 1.35
	add_child(siren_player)
	if siren_player.stream != null:
		siren_player.play()

func _physics_process(delta: float) -> void:
	_flash_t += delta * 11.0
	var red_on := sin(_flash_t) >= 0.0
	if light_red != null: light_red.visible = red_on
	if light_blue != null: light_blue.visible = not red_on

	if _hit_cd > 0.0:
		_hit_cd -= delta

	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = 0.0

	if target_player == null or not is_instance_valid(target_player):
		_cur_speed = move_toward(_cur_speed, 0.0, 8.0 * delta)
		_apply_drive_velocity()
		move_and_slide()
		return

	var to_p := target_player.global_position - global_position
	to_p.y = 0.0
	var dist := to_p.length()

	var ws := get_node_or_null("/root/WantedSystem")
	var stars: int = int(ws.stars) if ws != null else 0
	var stop_d := 5.2 if stars >= config.car_ram_min_stars else maxf(9.2, config.car_stop_dist_m)

	# Compute separation from other police cars so they don't clump
	var sep := Vector3.ZERO
	for other in get_tree().get_nodes_in_group("police_vehicles"):
		if other == self or not is_instance_valid(other) or not (other is Node3D):
			continue
		var diff := global_position - (other as Node3D).global_position
		diff.y = 0.0
		var od := diff.length()
		if od > 0.01 and od < 7.5:
			sep += diff.normalized() * ((7.5 - od) / 7.5) * 1.4

	# Desired direction & target speed
	var desired_dir := global_transform.basis.z
	desired_dir.y = 0.0
	if dist > 0.1:
		desired_dir = (to_p.normalized() + sep).normalized()

	var max_spd := 11.0 if stars >= 3 else 8.2
	var target_spd := 0.0
	if dist > stop_d + 1.5:
		# Slow slightly when turning sharply
		var fwd := global_transform.basis.z
		fwd.y = 0.0
		var align := fwd.normalized().dot(desired_dir) if fwd.length_squared() > 0.01 else 1.0
		target_spd = max_spd * clampf(0.45 + 0.55 * align, 0.35, 1.0)
	elif dist > stop_d:
		target_spd = max_spd * 0.35
	else:
		target_spd = 0.0
		if not _deployed:
			_deployed = true
			_deploy_officers()

	# Realistic acceleration / braking
	var accel := 5.8 if target_spd > _cur_speed else 9.5
	_cur_speed = move_toward(_cur_speed, target_spd, accel * delta)

	# Turn smoothly ONLY when rolling forward (no spinning in place)
	if absf(_cur_speed) > 0.45:
		var turn_rate := clampf(_cur_speed / 8.0, 0.35, 1.0) * 2.4
		var target_yaw := atan2(desired_dir.x, desired_dir.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, turn_rate * delta)

	_apply_drive_velocity()
	move_and_slide()

	# Keep player from ever clipping inside the truck bed; apply realistic bump damage at high speed
	if dist < 3.45 and _hit_cd <= 0.0:
		var push_dir := (target_player.global_position - global_position)
		push_dir.y = 0.0
		if push_dir.length_squared() < 0.01:
			push_dir = global_transform.basis.x
		push_dir = push_dir.normalized()
		# Gently push player outside bumper/side radius
		target_player.global_position.x = global_position.x + push_dir.x * 3.55
		target_player.global_position.z = global_position.z + push_dir.z * 3.55
		if _cur_speed > 3.5 and target_player.has_method("take_damage"):
			target_player.take_damage(10.0)
			Input.vibrate_handheld(75)
			_cur_speed *= 0.45
			_hit_cd = 1.1

func _apply_drive_velocity() -> void:
	var fwd := global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		fwd = Vector3(0.0, 0.0, 1.0)
	else:
		fwd = fwd.normalized()
	velocity.x = fwd.x * _cur_speed
	velocity.z = fwd.z * _cur_speed

func _deploy_officers() -> void:
	var sc := get_tree().current_scene
	if sc == null:
		return
	var sp := sc.find_child("PoliceSpawner", true, false)
	if sp == null or not sp.has_method("spawn_officer"):
		return
	var ws := get_node_or_null("/root/WantedSystem")
	var is_swat: bool = (ws != null and int(ws.stars) >= 4)
	var side := global_transform.basis.x.normalized()
	sp.spawn_officer(global_position + side * 3.1 + Vector3(0.0, 0.25, 0.0), is_swat)
	if is_swat:
		sp.spawn_officer(global_position - side * 3.1 + Vector3(0.0, 0.25, 0.0), is_swat)
