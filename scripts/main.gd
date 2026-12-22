extends Node3D

var world: VoxelWorld
var player: PlayerController
var sun: DirectionalLight3D
var env: Environment
var hud: CanvasLayer

var time_of_day := 0.28 # 0..1 (0.25 morning, 0.5 noon, 0.75 dusk, 0.0 midnight)
var day_speed := 0.0022
var chunk_tick := 0.0

func _ready() -> void:
	_setup_sky_and_sun()

	world = VoxelWorld.new()
	add_child(world)

	player = PlayerController.new()
	player.world = world
	add_child(player)

	var saved := world.load_world()
	if saved.has("time"):
		time_of_day = float(saved["time"])

	var spawn := Vector3(8.5, 40.0, 8.5)
	if saved.has("player"):
		var pd: Dictionary = saved["player"]
		spawn = Vector3(float(pd.get("x", 8.5)), float(pd.get("y", 40.0)), float(pd.get("z", 8.5)))
		player.yaw = float(pd.get("yaw", 0.0))
		player.rotation.y = player.yaw
	else:
		var sy := world.get_surface_height(8, 8)
		spawn = Vector3(8.5, float(sy) + 3.0, 8.5)

	player.global_position = spawn
	world.build_initial_chunks(spawn)

	var hud_script = load("res://scripts/hud.gd")
	hud = hud_script.new()
	hud.setup(player, world, self)
	add_child(hud)

	_apply_time_of_day()

func _setup_sky_and_sun() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.24, 0.52, 0.88)
	sky_mat.sky_horizon_color = Color(0.68, 0.82, 0.96)
	sky_mat.ground_bottom_color = Color(0.22, 0.28, 0.36)
	sky_mat.ground_horizon_color = Color(0.62, 0.76, 0.90)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.fog_enabled = true
	env.fog_light_color = Color(0.66, 0.80, 0.94)
	env.fog_density = 0.0085
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.light_energy = 1.15
	sun.shadow_enabled = false # Disabled for locked 60 FPS on mobile
	add_child(sun)

func _process(delta: float) -> void:
	time_of_day = fposmod(time_of_day + day_speed * delta, 1.0)
	_apply_time_of_day()

	chunk_tick += delta
	if chunk_tick >= 0.15:
		chunk_tick = 0.0
		world.update_chunks_around(player.global_position)
	world.process_chunk_queue(1)

func _apply_time_of_day() -> void:
	var angle := (time_of_day - 0.25) * TAU
	sun.rotation = Vector3(-angle, -0.55, 0.0)
	var sun_h := sin(angle) # -1 midnight, +1 noon

	var day_f := clampf((sun_h + 0.20) / 0.55, 0.0, 1.0)
	var dusk_f := clampf(1.0 - abs(sun_h) * 3.5, 0.0, 1.0)

	var sky_mat := env.sky.sky_material as ProceduralSkyMaterial
	var day_top := Color(0.20, 0.50, 0.88)
	var night_top := Color(0.03, 0.05, 0.12)
	var day_hor := Color(0.68, 0.82, 0.96)
	var dusk_hor := Color(0.92, 0.54, 0.32)
	var night_hor := Color(0.07, 0.10, 0.20)

	sky_mat.sky_top_color = night_top.lerp(day_top, day_f)
	var hor := night_hor.lerp(day_hor, day_f).lerp(dusk_hor, dusk_f * 0.65)
	sky_mat.sky_horizon_color = hor
	sky_mat.ground_horizon_color = hor * 0.92
	env.fog_light_color = hor
	env.ambient_light_energy = lerpf(0.22, 0.82, day_f)
	sun.light_energy = lerpf(0.05, 1.25, clampf(sun_h + 0.1, 0.0, 1.0))

func toggle_day_night() -> void:
	if time_of_day > 0.2 and time_of_day < 0.7:
		time_of_day = 0.0 # Nightfall
	else:
		time_of_day = 0.35 # Morning
	_apply_time_of_day()

func save_now() -> void:
	world.save_world(player.global_position, player.yaw, time_of_day)

func reset_player_position() -> void:
	var sy := world.get_surface_height(floori(player.global_position.x), floori(player.global_position.z))
	player.global_position = Vector3(player.global_position.x, float(sy) + 3.0, player.global_position.z)
	player.velocity = Vector3.ZERO
