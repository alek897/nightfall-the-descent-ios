extends Node
class_name GraphicsManager

## GTA 6-inspired Mobile-renderer graphics controller for New York Crimes (iPhone, 60 FPS target).
## Strictly avoids Forward+-only features (NO SDFGI, NO SSR, NO SSAO, NO Volumetric Fog).
## Manages:
## - Time of day (Dawn, Day, Sunset, Night) with smooth sky, sun, soft shadows, and night neon/window glow
## - Weather (Clear, Rain) with lightweight rain particles and wet asphalt puddle sheen
## - Cinematic ACES tonemapping, color grading, subtle glow, and distant haze fog
## - Quality presets: LOW (0), MEDIUM (1), HIGH (2)

enum TimePreset {
	DAY = 0,
	SUNSET = 1,
	NIGHT = 2,
}

enum QualityPreset {
	LOW = 0,
	MEDIUM = 1,
	HIGH = 2,
}

signal preset_changed(time_name: String, is_rain: bool, quality_name: String)

var world_env: WorldEnvironment = null
var env: Environment = null
var sky_mat: ProceduralSkyMaterial = null
var sun: DirectionalLight3D = null
var rain_particles: CPUParticles3D = null
var follow_target: Node3D = null

var time_preset: int = TimePreset.SUNSET
var is_rain: bool = false
var quality: int = QualityPreset.HIGH
var auto_cycle: bool = false
var _cycle_t: float = 0.0

var night_lights: Array[Light3D] = []
var emissive_mats: Array[StandardMaterial3D] = []
var asphalt_mat: StandardMaterial3D = null
var puddle_mat: StandardMaterial3D = null
var reflection_probe: ReflectionProbe = null

func _ready() -> void:
	_build_environment()
	_build_rain()
	apply_time_preset(TimePreset.SUNSET)
	apply_quality(QualityPreset.HIGH)

func _build_environment() -> void:
	world_env = WorldEnvironment.new()
	env = Environment.new()
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY

	# Cinematic ACES tonemapping & color grading (Mobile-safe)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.09
	env.adjustment_saturation = 1.15

	# Subtle bloom/glow for neon signs, streetlights, and wet specular highlights (Mobile-safe)
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_strength = 0.85
	env.glow_bloom = 0.14
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	# Lightweight distant atmospheric haze (NOT volumetric fog!)
	env.fog_enabled = true
	env.fog_density = 0.0042

	world_env.environment = env
	add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.68
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 52.0
	add_child(sun)

func _build_rain() -> void:
	rain_particles = CPUParticles3D.new()
	rain_particles.name = "RainParticles"
	rain_particles.amount = 260
	rain_particles.lifetime = 0.85
	rain_particles.preprocess = 0.5
	rain_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain_particles.emission_box_extents = Vector3(14.0, 2.0, 14.0)
	rain_particles.direction = Vector3(0.08, -1.0, 0.04)
	rain_particles.spread = 4.0
	rain_particles.initial_velocity_min = 16.0
	rain_particles.initial_velocity_max = 22.0
	rain_particles.emitting = false

	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.018, 0.68, 0.018)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.76, 0.86, 1.0, 0.36)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat
	rain_particles.mesh = mesh
	add_child(rain_particles)

func register_night_light(l: Light3D) -> void:
	if l != null:
		night_lights.append(l)

func register_emissive_material(m: StandardMaterial3D) -> void:
	if m != null:
		emissive_mats.append(m)

func apply_time_preset(preset: int) -> void:
	time_preset = clampi(preset, 0, 2)
	var night_factor := 0.0
	match time_preset:
		TimePreset.DAY:
			sky_mat.sky_top_color = Color(0.14, 0.42, 0.86)
			sky_mat.sky_horizon_color = Color(0.62, 0.82, 0.98)
			sky_mat.ground_horizon_color = Color(0.46, 0.54, 0.60)
			sky_mat.ground_bottom_color = Color(0.16, 0.18, 0.22)
			sun.rotation_degrees = Vector3(-48.0, 32.0, 0.0)
			sun.light_color = Color(1.0, 0.96, 0.88)
			sun.light_energy = 1.75
			env.ambient_light_energy = 0.82
			env.tonemap_exposure = 1.02
			env.fog_light_color = Color(0.66, 0.80, 0.96)
			env.fog_density = 0.0028 if not is_rain else 0.0065
			env.glow_intensity = 0.35
			night_factor = 0.0
		TimePreset.SUNSET:
			sky_mat.sky_top_color = Color(0.16, 0.24, 0.56)
			sky_mat.sky_horizon_color = Color(0.98, 0.50, 0.34)
			sky_mat.ground_horizon_color = Color(0.46, 0.26, 0.30)
			sky_mat.ground_bottom_color = Color(0.10, 0.09, 0.14)
			sun.rotation_degrees = Vector3(-16.0, 48.0, 0.0)
			sun.light_color = Color(1.0, 0.72, 0.48)
			sun.light_energy = 1.55
			env.ambient_light_energy = 0.72
			env.tonemap_exposure = 0.94
			env.fog_light_color = Color(0.88, 0.52, 0.42)
			env.fog_density = 0.0042 if not is_rain else 0.0075
			env.glow_intensity = 0.34
			night_factor = 0.55
		TimePreset.NIGHT:
			sky_mat.sky_top_color = Color(0.02, 0.03, 0.10)
			sky_mat.sky_horizon_color = Color(0.10, 0.09, 0.24)
			sky_mat.ground_horizon_color = Color(0.05, 0.05, 0.10)
			sky_mat.ground_bottom_color = Color(0.02, 0.02, 0.04)
			sun.rotation_degrees = Vector3(-54.0, -135.0, 0.0)
			sun.light_color = Color(0.48, 0.62, 1.0)
			sun.light_energy = 0.34
			env.ambient_light_energy = 0.34
			env.tonemap_exposure = 1.12
			env.fog_light_color = Color(0.08, 0.09, 0.20)
			env.fog_density = 0.0052 if not is_rain else 0.0085
			env.glow_intensity = 0.85
			night_factor = 1.0

	for l in night_lights:
		if l != null and is_instance_valid(l):
			l.visible = (night_factor >= 0.45 and quality >= QualityPreset.MEDIUM) or (night_factor >= 0.9 and quality == QualityPreset.LOW)
	for m in emissive_mats:
		if m != null:
			m.emission_energy_multiplier = lerpf(0.15, 2.8, night_factor)
	if reflection_probe != null and is_instance_valid(reflection_probe):
		reflection_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	_emit_state()

func cycle_time() -> String:
	apply_time_preset((time_preset + 1) % 3)
	return get_time_name()

func toggle_rain() -> bool:
	is_rain = not is_rain
	if rain_particles != null:
		rain_particles.emitting = is_rain
	if asphalt_mat != null:
		asphalt_mat.roughness = 0.18 if is_rain else 0.72
		asphalt_mat.metallic = 0.14 if is_rain else 0.02
	if puddle_mat != null:
		puddle_mat.albedo_color.a = 0.68 if is_rain else 0.22
		puddle_mat.roughness = 0.04 if is_rain else 0.14
	apply_time_preset(time_preset) # Refresh fog density
	return is_rain

func apply_quality(q: int) -> void:
	quality = clampi(q, 0, 2)
	var vp := get_viewport()
	match quality:
		QualityPreset.LOW:
			if vp != null: vp.scaling_3d_scale = 0.75
			sun.shadow_enabled = false
			env.glow_enabled = false
			if rain_particles != null: rain_particles.amount = 100
		QualityPreset.MEDIUM:
			if vp != null: vp.scaling_3d_scale = 0.88
			sun.shadow_enabled = true
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			sun.directional_shadow_max_distance = 36.0
			env.glow_enabled = true
			if rain_particles != null: rain_particles.amount = 180
		QualityPreset.HIGH:
			if vp != null: vp.scaling_3d_scale = 1.0
			sun.shadow_enabled = true
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun.directional_shadow_max_distance = 52.0
			env.glow_enabled = true
			if rain_particles != null: rain_particles.amount = 280
	apply_time_preset(time_preset)

func cycle_quality() -> String:
	apply_quality((quality + 1) % 3)
	return get_quality_name()

func get_time_name() -> String:
	return ["ДЕНЬ", "ЗАКАТ", "НОЧЬ"][time_preset]

func get_quality_name() -> String:
	return ["НИЗКОЕ", "СРЕДНЕЕ", "ВЫСОКОЕ"][quality]

func _emit_state() -> void:
	preset_changed.emit(get_time_name(), is_rain, get_quality_name())

func _process(delta: float) -> void:
	if rain_particles != null and follow_target != null and is_instance_valid(follow_target) and is_rain:
		rain_particles.global_position = follow_target.global_position + Vector3(0.0, 10.5, 0.0)
	if auto_cycle:
		_cycle_t += delta
		if _cycle_t >= 28.0:
			_cycle_t = 0.0
			cycle_time()
