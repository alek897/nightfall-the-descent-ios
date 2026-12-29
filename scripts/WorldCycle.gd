extends Node3D
# Смена суток и погода. 1 секунда = 1 игровая минута.
var sun: DirectionalLight3D
var env: Environment
var player: Node3D
var hour := 18.5
var _wet := 0.0
var _target := 0.0
var _weather_t := 90.0
var _tick := 0.0
var _flash := 0.0
var _rain: CPUParticles3D

func _ready() -> void:
	_rain = CPUParticles3D.new()
	var drop := QuadMesh.new()
	drop.size = Vector2(0.012, 0.45)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.7, 0.8, 1.0, 0.35)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	drop.material = m
	_rain.mesh = drop
	_rain.amount = 350
	_rain.lifetime = 0.6
	_rain.local_coords = false
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(12, 0.5, 12)
	_rain.direction = Vector3.DOWN
	_rain.spread = 3.0
	_rain.initial_velocity_min = 16.0
	_rain.initial_velocity_max = 19.0
	_rain.emitting = false
	add_child(_rain)

func _process(delta: float) -> void:
	hour = fmod(hour + delta / 60.0, 24.0)
	if is_instance_valid(player):
		_rain.global_position = player.global_position + Vector3(0, 9, 0)
	_weather_t -= delta
	if _weather_t <= 0.0:
		_weather_t = randf_range(90.0, 200.0)
		_target = [0.0, 0.0, 0.45, 1.0].pick_random()  # ясно, ясно, туман, гроза
	_wet = move_toward(_wet, _target, delta / 20.0)
	_rain.emitting = _wet > 0.7 and not player.get_meta("under_roof",false)
	if _wet > 0.9 and randf() < delta * 0.08:
		_flash = 1.0
	_flash = maxf(0.0, _flash - delta * 5.0)
	_tick -= delta
	if _tick > 0.0 and _flash <= 0.0:
		return
	_tick = 0.1
	var elev := sin((hour - 6.0) / 12.0 * PI)          # >0 днём
	var day := smoothstep(-0.15, 0.35, elev)
	var dusk := 1.0 - clampf(absf(elev) * 2.5, 0.0, 1.0)
	var col := Color(1.0, 0.95, 0.88).lerp(Color(1.0, 0.55, 0.36), dusk)
	if sun != null:
		sun.light_color = Color(0.45, 0.55, 0.9).lerp(col, day)
		sun.light_energy = lerpf(0.55, 1.6, day) * (1.0 - 0.6 * _wet) + _flash * 2.0
		sun.rotation_degrees = Vector3(-maxf(12.0, absf(elev) * 65.0), -58.0 + (hour - 12.0) * 6.0, 0.0)
	get_tree().call_group("night_windows", "set_visible", day < 0.45)
	if env != null:
		env.background_energy_multiplier = lerpf(0.35, 1.0, day) * (1.0 - 0.45 * _wet) + _flash
		env.ambient_light_energy = lerpf(0.85, 0.9, day) * (1.0 - 0.25 * _wet)
		env.fog_enabled = _wet > 0.05
		env.fog_density = 0.022 * _wet
		env.fog_light_color = Color(0.08, 0.1, 0.18).lerp(Color(0.55, 0.58, 0.66), day)
		env.fog_sky_affect = 0.5
