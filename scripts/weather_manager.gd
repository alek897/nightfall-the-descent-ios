extends Node

## Dynamic Weather & 24-Hour Day-Night Cycle System (Mobile-Optimized for iPhone / Godot 4.3)
## Registered as autoload `WeatherManager` in project.godot.
## Drives smooth weather transitions, procedural rain/wind/thunder audio, camera rain particles,
## wet road roughness/albedo modulation, lightning flashes, and vehicle grip multipliers.

enum WeatherState {
	CLEAR,
	PARTLY_CLOUDY,
	OVERCAST,
	LIGHT_RAIN,
	HEAVY_RAIN,
	THUNDERSTORM,
	FOG,
	WINDY,
	HAZE,
}

signal weather_changed(state_id: int, wetness: float, wind: float, visibility: float)
signal lightning_flash(intensity: float)
signal lighting_updated(night_factor: float)

const WEATHER_NAMES_RU := {
	WeatherState.CLEAR: "Ясно",
	WeatherState.PARTLY_CLOUDY: "Переменная облачность",
	WeatherState.OVERCAST: "Пасмурно",
	WeatherState.LIGHT_RAIN: "Лёгкий дождь",
	WeatherState.HEAVY_RAIN: "Сильный ливень",
	WeatherState.THUNDERSTORM: "Гроза",
	WeatherState.FOG: "Туман",
	WeatherState.WINDY: "Сильный ветер",
	WeatherState.HAZE: "Дымка и влажность",
}

const WEATHER_ICONS := {
	WeatherState.CLEAR: "☀",
	WeatherState.PARTLY_CLOUDY: "⛅",
	WeatherState.OVERCAST: "☁",
	WeatherState.LIGHT_RAIN: "🌦",
	WeatherState.HEAVY_RAIN: "🌧",
	WeatherState.THUNDERSTORM: "⛈",
	WeatherState.FOG: "🌫",
	WeatherState.WINDY: "💨",
	WeatherState.HAZE: "🌤",
}

# Target parameters per weather state
const WEATHER_TARGETS := {
	WeatherState.CLEAR:         {"rain": 0.00, "cloud": 0.08, "fog": 0.0010, "wind": 0.14, "dim": 1.00, "storm": 0.0},
	WeatherState.PARTLY_CLOUDY: {"rain": 0.00, "cloud": 0.38, "fog": 0.0014, "wind": 0.24, "dim": 0.90, "storm": 0.0},
	WeatherState.OVERCAST:      {"rain": 0.00, "cloud": 0.85, "fog": 0.0028, "wind": 0.34, "dim": 0.62, "storm": 0.0},
	WeatherState.LIGHT_RAIN:    {"rain": 0.40, "cloud": 0.82, "fog": 0.0038, "wind": 0.42, "dim": 0.56, "storm": 0.0},
	WeatherState.HEAVY_RAIN:    {"rain": 0.92, "cloud": 0.95, "fog": 0.0068, "wind": 0.68, "dim": 0.44, "storm": 0.0},
	WeatherState.THUNDERSTORM:  {"rain": 1.00, "cloud": 1.00, "fog": 0.0085, "wind": 0.88, "dim": 0.36, "storm": 1.0},
	WeatherState.FOG:           {"rain": 0.00, "cloud": 0.62, "fog": 0.0150, "wind": 0.12, "dim": 0.64, "storm": 0.0},
	WeatherState.WINDY:         {"rain": 0.00, "cloud": 0.48, "fog": 0.0020, "wind": 0.92, "dim": 0.82, "storm": 0.0},
	WeatherState.HAZE:          {"rain": 0.00, "cloud": 0.30, "fog": 0.0056, "wind": 0.18, "dim": 0.78, "storm": 0.0},
}

var current_state: int = WeatherState.CLEAR
var target_state: int = WeatherState.CLEAR
var auto_weather: bool = true
var auto_time: bool = true
var time_speed: float = 0.35 # game minutes per real second (~1h game = ~3 min real)

# Smoothly interpolated live atmospheric values
var rain_intensity: float = 0.0
var cloud_cover: float = 0.08
var fog_target_density: float = 0.0010
var wind_strength: float = 0.14
var light_dim: float = 1.0
var storm_factor: float = 0.0
var wetness: float = 0.0      # builds up in rain, dries slowly after rain stops
var night_factor: float = 0.0 # 0 = full day, 1 = full night
var lightning_energy: float = 0.0
var wind_direction: Vector3 = Vector3(0.86, 0.0, 0.51).normalized()

var _weather_timer: float = 75.0
var _lightning_cd: float = 6.0
var _thunder_delay: float = -1.0
var _emit_timer: float = 0.0
var _rng := RandomNumberGenerator.new()

# Registered scene bindings (outdoor scenes only)
var _bound_env: Environment = null
var _bound_sky: ProceduralSkyMaterial = null
var _bound_sun: DirectionalLight3D = null
var _wet_materials: Array[Dictionary] = [] # [{mat, base_rough, base_albedo}]
var _street_lights: Array[Light3D] = []
var _outdoor_active: bool = false

# Mobile-friendly rain particles & procedural weather audio
var _rain_particles: CPUParticles3D = null
var _rain_player: AudioStreamPlayer = null
var _wind_player: AudioStreamPlayer = null
var _thunder_player: AudioStreamPlayer = null

func _ready() -> void:
	_rng.randomize()
	_setup_weather_audio()
	_setup_rain_particles()
	# Start at pleasant daytime on outdoor scenes
	_update_night_factor()

func _setup_weather_audio() -> void:
	_rain_player = AudioStreamPlayer.new()
	_rain_player.stream = _synth_noise_loop(1.6, 0.35, 0.72)
	_rain_player.volume_db = -60.0
	add_child(_rain_player)
	_rain_player.play()

	_wind_player = AudioStreamPlayer.new()
	_wind_player.stream = _synth_noise_loop(2.2, 0.08, 0.94)
	_wind_player.volume_db = -42.0
	add_child(_wind_player)
	_wind_player.play()

	_thunder_player = AudioStreamPlayer.new()
	_thunder_player.stream = _synth_thunder()
	_thunder_player.volume_db = -4.0
	add_child(_thunder_player)

func _synth_noise_loop(seconds: float, amp: float, lp_coef: float) -> AudioStreamWAV:
	var rate: int = 16000
	var count: int = int(seconds * rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	var last: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(seconds * 1000) + int(lp_coef * 100)
	for i in range(count):
		var w: float = rng.randf_range(-1.0, 1.0)
		last = last * lp_coef + w * (1.0 - lp_coef)
		var sample: int = clampi(int(last * amp * 32767.0), -32767, 32767)
		data.encode_s16(i * 2, sample)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = count
	wav.data = data
	return wav

func _synth_thunder() -> AudioStreamWAV:
	var rate: int = 16000
	var count: int = int(2.6 * rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	var last: float = 0.0
	var last2: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 9091
	for i in range(count):
		var t: float = float(i) / float(rate)
		var env: float = exp(-t * 1.45) * clampf(t / 0.08, 0.0, 1.0)
		var rumble: float = sin(t * 28.0 + sin(t * 5.0) * 1.5) * 0.28
		var w: float = rng.randf_range(-1.0, 1.0)
		last = last * 0.92 + w * 0.08
		last2 = last2 * 0.96 + last * 0.04
		var val: float = (last2 * 1.8 + rumble) * env
		var sample: int = clampi(int(val * 32767.0), -32767, 32767)
		data.encode_s16(i * 2, sample)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.data = data
	return wav

func _setup_rain_particles() -> void:
	_rain_particles = CPUParticles3D.new()
	_rain_particles.name = "GlobalRainParticles"
	_rain_particles.emitting = false
	_rain_particles.amount = 240 # mobile-safe cap for iPhone 11 60 FPS
	_rain_particles.lifetime = 0.65
	_rain_particles.preprocess = 0.2
	_rain_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain_particles.emission_box_extents = Vector3(16.0, 1.0, 16.0)
	_rain_particles.direction = Vector3(0.18, -1.0, 0.08)
	_rain_particles.spread = 4.0
	_rain_particles.initial_velocity_min = 18.0
	_rain_particles.initial_velocity_max = 24.0
	_rain_particles.gravity = Vector3(0.0, -14.0, 0.0)
	_rain_particles.local_coords = false

	var bm := BoxMesh.new()
	bm.size = Vector3(0.018, 0.58, 0.018)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.76, 0.86, 0.98, 0.34)
	bm.material = mat
	_rain_particles.mesh = bm
	_rain_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rain_particles)

func bind_outdoor_scene(env: Environment, sky_mat: ProceduralSkyMaterial, sun: DirectionalLight3D) -> void:
	_bound_env = env
	_bound_sky = sky_mat
	_bound_sun = sun
	_wet_materials.clear()
	_street_lights.clear()
	_outdoor_active = true
	_apply_environment(0.016)

func unbind_outdoor_scene() -> void:
	_outdoor_active = false
	_bound_env = null
	_bound_sky = null
	_bound_sun = null
	_wet_materials.clear()
	_street_lights.clear()
	if _rain_particles != null:
		_rain_particles.emitting = false

func register_wet_material(mat: StandardMaterial3D) -> void:
	if mat == null:
		return
	_wet_materials.append({
		"mat": mat,
		"base_rough": mat.roughness,
		"base_albedo": mat.albedo_color,
	})

func register_street_light(light: Light3D) -> void:
	if light != null:
		_street_lights.append(light)

func set_weather(state_id: int, instant: bool = false) -> void:
	target_state = clampi(state_id, 0, WeatherState.HAZE)
	current_state = target_state
	var tgt: Dictionary = WEATHER_TARGETS[target_state]
	if instant:
		rain_intensity = float(tgt["rain"])
		cloud_cover = float(tgt["cloud"])
		fog_target_density = float(tgt["fog"])
		wind_strength = float(tgt["wind"])
		light_dim = float(tgt["dim"])
		storm_factor = float(tgt["storm"])
		if rain_intensity > 0.25:
			wetness = clampf(rain_intensity * 0.85, 0.0, 1.0)
	_weather_timer = _rng.randf_range(55.0, 110.0)
	emit_signal("weather_changed", current_state, wetness, wind_strength, get_visibility_km())

func cycle_weather() -> void:
	set_weather((target_state + 1) % 9, false)

func set_time_hours(hour_float: float) -> void:
	GameSettings.game_minutes = fposmod(hour_float * 60.0, 1440.0)
	_update_night_factor()
	if _outdoor_active:
		_apply_environment(0.016)

func get_weather_name_ru() -> String:
	return String(WEATHER_NAMES_RU.get(current_state, "Ясно"))

func get_weather_icon() -> String:
	return String(WEATHER_ICONS.get(current_state, "☀"))

func get_wetness() -> float:
	return wetness

func get_rain_intensity() -> float:
	return rain_intensity

func get_wind_strength() -> float:
	return wind_strength

func get_wind_vector() -> Vector3:
	return wind_direction * wind_strength

func get_road_grip_multiplier() -> float:
	# Dry = 1.0, soaked road in heavy rain = 0.64 (realistic longer drifts & wheelspin)
	return lerpf(1.0, 0.64, wetness)

func get_braking_multiplier() -> float:
	return lerpf(1.0, 0.68, wetness)

func get_visibility_km() -> float:
	return lerpf(18.0, 1.6, clampf(fog_target_density / 0.015, 0.0, 1.0))

func get_temperature_c() -> int:
	var hr: float = fposmod(GameSettings.game_minutes / 60.0, 24.0)
	var day_curve: float = sin((hr - 9.0) / 24.0 * TAU) * 5.0
	var base: float = 21.0 + day_curve - rain_intensity * 4.0 - cloud_cover * 2.0
	return int(round(base))

func get_forecast_hours() -> Array:
	var out: Array = []
	var cur_hr: int = int(floor(fposmod(GameSettings.game_minutes / 60.0, 24.0)))
	for i in range(6):
		var st: int = target_state if i < 2 else ((target_state + i / 2) % 9)
		var h: int = (cur_hr + i) % 24
		out.append({
			"time": "Сейчас" if i == 0 else ("%02d:00" % h),
			"icon": String(WEATHER_ICONS.get(st, "☀")),
			"temp": get_temperature_c() - (1 if i >= 4 else 0),
			"name": String(WEATHER_NAMES_RU.get(st, "Ясно")),
		})
	return out

func _update_night_factor() -> void:
	var hr: float = fposmod(GameSettings.game_minutes / 60.0, 24.0)
	# Dawn 5..7, full day 7..17, sunset 17..20, night 20..5
	if hr >= 7.0 and hr <= 17.0:
		night_factor = 0.0
	elif hr > 17.0 and hr < 20.5:
		night_factor = smoothstep(17.0, 20.5, hr)
	elif hr > 4.5 and hr < 7.0:
		night_factor = 1.0 - smoothstep(4.5, 7.0, hr)
	else:
		night_factor = 1.0

func _process(delta: float) -> void:
	# 1. Advance time of day smoothly
	if auto_time and _outdoor_active:
		GameSettings.advance_time(delta * time_speed)
	_update_night_factor()

	# 2. Auto dynamic weather progression
	if auto_weather and _outdoor_active:
		_weather_timer -= delta
		if _weather_timer <= 0.0:
			var next_st: int = _rng.randi_range(0, 8)
			if next_st == target_state:
				next_st = (next_st + 1) % 9
			set_weather(next_st, false)

	# 3. Smooth parameter interpolation (zero sudden pops!)
	var tgt: Dictionary = WEATHER_TARGETS[target_state]
	var blend: float = clampf(delta * 0.42, 0.0, 1.0)
	rain_intensity = lerpf(rain_intensity, float(tgt["rain"]), blend)
	cloud_cover = lerpf(cloud_cover, float(tgt["cloud"]), blend)
	fog_target_density = lerpf(fog_target_density, float(tgt["fog"]), blend)
	wind_strength = lerpf(wind_strength, float(tgt["wind"]), blend)
	light_dim = lerpf(light_dim, float(tgt["dim"]), blend)
	storm_factor = lerpf(storm_factor, float(tgt["storm"]), blend)

	# Road wetness builds up during rain and dries slowly afterward
	if rain_intensity > 0.05:
		wetness = clampf(wetness + rain_intensity * delta * 0.055, 0.0, 1.0)
	else:
		var dry_rate: float = 0.016 + (1.0 - night_factor) * 0.018 + wind_strength * 0.012
		wetness = clampf(wetness - dry_rate * delta, 0.0, 1.0)

	# 4. Thunderstorm lightning flashes & delayed thunder
	if storm_factor > 0.25 and _outdoor_active:
		_lightning_cd -= delta
		if _lightning_cd <= 0.0:
			_lightning_cd = _rng.randf_range(5.5, 13.5)
			lightning_energy = _rng.randf_range(1.6, 2.8)
			_thunder_delay = _rng.randf_range(0.55, 2.2)
			emit_signal("lightning_flash", lightning_energy)
	if lightning_energy > 0.0:
		lightning_energy = maxf(0.0, lightning_energy - delta * 6.2)
	if _thunder_delay > 0.0:
		_thunder_delay -= delta
		if _thunder_delay <= 0.0:
			_thunder_delay = -1.0
			if _thunder_player != null and _outdoor_active:
				_thunder_player.pitch_scale = _rng.randf_range(0.84, 1.12)
				_thunder_player.volume_db = -5.0 + linear_to_db(maxf(0.05, GameSettings.sfx_volume))
				_thunder_player.play()

	# 5. Update weather audio smoothly
	var sfx_db: float = linear_to_db(maxf(0.05, GameSettings.sfx_volume))
	if _rain_player != null:
		var target_rain_db: float = lerpf(-58.0, -7.0, rain_intensity) + sfx_db if _outdoor_active else -60.0
		_rain_player.volume_db = lerpf(_rain_player.volume_db, target_rain_db, clampf(delta * 3.0, 0.0, 1.0))
	if _wind_player != null:
		var target_wind_db: float = lerpf(-44.0, -14.0, wind_strength) + sfx_db if _outdoor_active else -60.0
		_wind_player.volume_db = lerpf(_wind_player.volume_db, target_wind_db, clampf(delta * 2.5, 0.0, 1.0))

	# 6. Update rain particles following active camera
	if _rain_particles != null:
		var cam: Camera3D = get_viewport().get_camera_3d() if _outdoor_active else null
		if cam != null and rain_intensity > 0.06:
			_rain_particles.global_position = cam.global_position + Vector3(0.0, 11.5, 0.0)
			_rain_particles.direction = Vector3(wind_direction.x * wind_strength * 0.48, -1.0, wind_direction.z * wind_strength * 0.48).normalized()
			_rain_particles.emitting = true
		else:
			_rain_particles.emitting = false

	# 7. Apply environment, sky, sun/moon, wet road materials & streetlamps
	if _outdoor_active:
		_apply_environment(delta)

	_emit_timer += delta
	if _emit_timer >= 0.45:
		_emit_timer = 0.0
		emit_signal("weather_changed", current_state, wetness, wind_strength, get_visibility_km())
		emit_signal("lighting_updated", night_factor)

func _apply_environment(_delta: float) -> void:
	if _bound_env == null or _bound_sky == null or _bound_sun == null:
		return
	var hr: float = fposmod(GameSettings.game_minutes / 60.0, 24.0)
	# Golden hour detection (dawn 5..7.5, sunset 17..20)
	var golden: float = 0.0
	if hr > 5.0 and hr < 7.8:
		golden = sin(((hr - 5.0) / 2.8) * PI)
	elif hr > 16.8 and hr < 20.2:
		golden = sin(((hr - 16.8) / 3.4) * PI)

	# Clear sky palette across day / golden hour / night
	var day_top := Color(0.11, 0.36, 0.80)
	var day_hor := Color(0.56, 0.78, 0.98)
	var gold_top := Color(0.24, 0.28, 0.56)
	var gold_hor := Color(0.98, 0.56, 0.30)
	var night_top := Color(0.02, 0.04, 0.12)
	var night_hor := Color(0.07, 0.11, 0.22)

	var sky_top := day_top.lerp(gold_top, golden).lerp(night_top, night_factor)
	var sky_hor := day_hor.lerp(gold_hor, golden).lerp(night_hor, night_factor)

	# Blend overcast storm grey
	var grey_top := Color(0.20, 0.23, 0.28).lerp(Color(0.04, 0.05, 0.08), night_factor)
	var grey_hor := Color(0.38, 0.42, 0.48).lerp(Color(0.08, 0.09, 0.13), night_factor)
	sky_top = sky_top.lerp(grey_top, cloud_cover * 0.88)
	sky_hor = sky_hor.lerp(grey_hor, cloud_cover * 0.88)

	# Lightning flash illuminates entire sky momentarily
	if lightning_energy > 0.01:
		var fl: float = clampf(lightning_energy * 0.35, 0.0, 0.85)
		sky_top = sky_top.lerp(Color(0.84, 0.90, 1.0), fl)
		sky_hor = sky_hor.lerp(Color(0.90, 0.94, 1.0), fl)

	_bound_sky.sky_top_color = sky_top
	_bound_sky.sky_horizon_color = sky_hor
	_bound_sky.ground_horizon_color = sky_hor.darkened(0.22)
	_bound_sky.ground_bottom_color = sky_top.darkened(0.65)

	# Sun/moon elevation based on 24-hour clock
	var sun_elev: float = lerpf(-44.0, -14.0, golden) if night_factor < 0.75 else -58.0
	var sun_azim: float = fposmod((hr - 6.0) / 12.0, 2.0) * 180.0 - 90.0
	_bound_sun.rotation_degrees = Vector3(sun_elev, sun_azim, 0.0)

	var sun_col := Color(1.0, 0.94, 0.82).lerp(Color(1.0, 0.62, 0.36), golden).lerp(Color(0.56, 0.70, 1.0), night_factor)
	_bound_sun.light_color = sun_col.lerp(Color(0.85, 0.90, 1.0), clampf(lightning_energy * 0.4, 0.0, 1.0))
	var base_sun_e: float = lerpf(1.75, 0.45, night_factor) * light_dim
	_bound_sun.light_energy = base_sun_e + lightning_energy * 1.45
	_bound_sun.shadow_enabled = GameSettings.shadows_enabled and (cloud_cover < 0.85 or lightning_energy > 0.2)

	# Environment ambient, fog & exposure
	_bound_env.ambient_light_energy = lerpf(0.82, 0.34, night_factor) * lerpf(1.0, 0.72, cloud_cover) + lightning_energy * 0.45
	_bound_env.fog_light_color = sky_hor
	_bound_env.fog_density = fog_target_density * lerpf(1.0, 1.25, night_factor)
	_bound_env.tonemap_exposure = lerpf(1.06, 0.96, night_factor) + lightning_energy * 0.14
	_bound_env.adjustment_saturation = lerpf(1.12, 0.90, cloud_cover * 0.6 + night_factor * 0.3)

	# Dynamic wet asphalt / road reflections
	for entry in _wet_materials:
		var m: StandardMaterial3D = entry["mat"]
		if m != null:
			var base_r: float = float(entry["base_rough"])
			var base_c: Color = entry["base_albedo"]
			m.roughness = lerpf(base_r, 0.16, wetness)
			m.metallic = lerpf(0.04, 0.22, wetness)
			m.albedo_color = base_c.darkened(wetness * 0.28)

	# Streetlamps automatically fade on at dusk/night or heavy storm
	var lamp_on: float = clampf(maxf(night_factor, storm_factor * 0.65), 0.0, 1.0)
	for l in _street_lights:
		if is_instance_valid(l):
			l.visible = lamp_on > 0.12
			l.light_energy = lamp_on * 3.8
