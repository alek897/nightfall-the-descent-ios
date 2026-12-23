extends Control
## Выживание: голод, бег, воздух, урон от падения, погода, смена суток, задания.

const DAY_LEN: float = 420.0
const NIGHT_LEN: float = 240.0
const GOALS: Array = [
	["Сломайте 10 блоков", "blocks_broken", 10, 30],
	["Поставьте 10 блоков", "blocks_placed", 10, 30],
	["Победите Goremor", "mobs_killed", 1, 50],
	["Сломайте 100 блоков", "blocks_broken", 100, 120],
	["Победите 10 Goremor", "mobs_killed", 10, 250],
]

var world: World
var hunger: float = 100.0
var air: float = 100.0
var goal: int = 0
var _peak_y: float = -1000.0
var _tick: float = 0.0
var _clock: float = 0.0
var _weather: float = 150.0
var _rain: CPUParticles3D
var _lamp: OmniLight3D
var _dark: float = 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rain = CPUParticles3D.new()
	_rain.amount = 220
	_rain.lifetime = 0.8
	_rain.emitting = false
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(12, 0.5, 12)
	_rain.direction = Vector3.DOWN
	_rain.spread = 2.0
	_rain.initial_velocity_min = 14.0
	_rain.initial_velocity_max = 18.0
	var drop: BoxMesh = BoxMesh.new()
	drop.size = Vector3(0.015, 0.45, 0.015)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.7, 0.8, 1.0, 0.45)
	drop.material = mat
	_rain.mesh = drop
	world.add_child(_rain)
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color(1.0, 0.82, 0.55)
	_lamp.omni_range = 9.0
	_lamp.light_energy = 0.0
	world.add_child(_lamp)
	# iPhone X / XR / XS: снижаем нагрузку
	var model: String = OS.get_model_name()
	if model.begins_with("iPhone10,") or model.begins_with("iPhone11,"):
		get_viewport().scaling_3d_scale = 0.75
		world._sun.directional_shadow_max_distance = 28.0

func reset() -> void:
	hunger = 100.0
	air = 100.0
	_peak_y = -1000.0

func eat(value: float) -> void:
	hunger = minf(100.0, hunger + value)

func _physics_process(delta: float) -> void:
	var p: Player = world.player
	if p == null:
		return
	var sprint: bool = hunger > 20.0 and p.touch_controls.move_input.length() > 0.96
	p.speed_mult = 1.35 if sprint else 1.0
	var moving: bool = Vector2(p.velocity.x, p.velocity.z).length() > 1.0
	hunger = maxf(0.0, hunger - delta * (0.4 if sprint and moving else 0.1))
	air = clampf(air + delta * (-7.0 if p._head_in_water else 35.0), 0.0, 100.0)

	if p._was_in_water:
		_peak_y = p.global_position.y
	elif p.is_on_floor():
		var fall: float = _peak_y - p.global_position.y
		_peak_y = p.global_position.y
		if fall > 3.5:
			p.apply_damage((fall - 3.0) * 7.0, Vector3.ZERO)
	else:
		_peak_y = maxf(_peak_y, p.global_position.y)

	_tick += delta
	if _tick >= 1.5:
		_tick = 0.0
		if air <= 0.0:
			p.apply_damage(9.0, Vector3.ZERO)
		elif hunger <= 0.0 and p.health > 10.0:
			p.apply_damage(3.0, Vector3.ZERO)

	_clock += delta
	if _clock >= (NIGHT_LEN if world.is_night else DAY_LEN):
		_clock = 0.0
		world.toggle_day_night()
		world.hud.show_toast("Наступает ночь" if world.is_night else "Рассвет")

	_weather -= delta
	if _weather <= 0.0:
		_rain.emitting = not _rain.emitting
		_weather = 50.0 if _rain.emitting else randf_range(150.0, 300.0)
		if _rain.emitting:
			world.hud.show_toast("Начинается дождь")
	_rain.global_position = p.global_position + Vector3(0, 10, 0)

	if goal < GOALS.size() and int(world.inventory.get(GOALS[goal][1])) >= int(GOALS[goal][2]):
		world.inventory.add_xp(int(GOALS[goal][3]))
		world.hud.show_toast("Задание выполнено! +%d XP" % GOALS[goal][3])
		goal += 1
	# Темнота в пещерах и мягкий налобный фонарь
	var above: int = 0
	var at: Vector3i = Vector3i(p.global_position.floor())
	for y in range(at.y + 2, Chunk.SIZE_Y):
		var id: int = world.get_block(at.x, y, at.z)
		if BlockRegistry.is_solid(id) and id != BlockRegistry.LEAVES:
			above += 1
	_dark = move_toward(_dark, 1.0 if above >= 3 else 0.0, delta * 1.5)
	world._env.ambient_light_energy = lerpf(0.36 if world.is_night else 0.42, 0.12, _dark)
	_lamp.light_energy = 1.4 * _dark
	_lamp.global_position = p.global_position + Vector3(0, 1.8, 0)
	_rain.visible = _dark < 0.5
	queue_redraw()

func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	var x: float = size.x - 190.0
	_bar(font, Vector2(x, 58), "Еда", hunger, Color(0.93, 0.62, 0.22))
	if air < 100.0:
		_bar(font, Vector2(x, 76), "Воздух", air, Color(0.35, 0.75, 1.0))
	if goal < GOALS.size():
		var have: int = mini(int(world.inventory.get(GOALS[goal][1])), int(GOALS[goal][2]))
		draw_string(font, Vector2(64, 72), "%s: %d/%d" % [GOALS[goal][0], have, GOALS[goal][2]], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 0.96, 0.85))

func _bar(font: Font, at: Vector2, title: String, value: float, color: Color) -> void:
	draw_string(font, at + Vector2(0, 10), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
	draw_rect(Rect2(at + Vector2(48, 1), Vector2(100, 10)), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(at + Vector2(48, 1), Vector2(value, 10)), color)
