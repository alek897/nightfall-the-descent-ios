extends Node3D

## Мрачный постапокалиптический воксельный мир «Зона-01 (Пустошь)».
## Собран из реальных 1×1×1 кубов (MultiMeshInstance3D + пиксельные текстуры)
## для плавной работы на iPhone 11 и кинематографичной картинки на Forward+.
## Обычный мир (Main.tscn / World.gd) остаётся полностью без изменений.

const WASTELAND_ENV_PATH: String = "res://resources/wasteland_environment.tres"
const FLICKER_SCRIPT: Script = preload("res://scripts/FlickerLight.gd")
const TEX_DIR: String = "res://assets/textures/wasteland/"

const GRID_MIN_X: int = -30
const GRID_MAX_X: int = 30
const GRID_MIN_Z: int = -38
const GRID_MAX_Z: int = 20
const WATER_LEVEL: int = 0

@onready var _world_env: WorldEnvironment = $WorldEnvironment
@onready var _sun: DirectionalLight3D = $DirectionalLight3D
@onready var _props_root: Node3D = $WastelandProps
@onready var _fires_root: Node3D = $Fires
@onready var _player: CharacterBody3D = $MercenaryPlayer
@onready var _player_cam: Camera3D = $MercenaryPlayer/PlayerCamera
@onready var _player_mesh: Node3D = $MercenaryPlayer/MercenaryModel
@onready var _cutscene_cam: Camera3D = $CutsceneCamera
@onready var _anim_player: AnimationPlayer = $AnimationPlayer
@onready var _hud: CanvasLayer = $WastelandHUD
@onready var _skip_layer: CanvasLayer = $CutsceneSkipUI

# Состояние игры / выживания
var _in_cutscene: bool = false
var _yaw: float = 0.0
var _pitch: float = -0.05
var _stamina: float = 100.0
var _hunger: float = 92.0
var _health: float = 100.0
var _rad: float = 0.0
var _sprint_toggled: bool = false

# Сенсорное управление под iPhone (мультитач)
var _joy_base: Control
var _joy_knob: Control
var _joy_center: Vector2 = Vector2.ZERO
var _joy_radius: float = 52.0
var _joy_touch_id: int = -1
var _joy_vec: Vector2 = Vector2.ZERO
var _look_touch_id: int = -1
var _jump_queued: bool = false
var _sprint_btn: Button
var _mouse_looking: bool = false

# Элементы HUD
var _hp_bar: ProgressBar
var _sp_bar: ProgressBar
var _hunger_bar: ProgressBar
var _rad_bar: ProgressBar
var _rad_label: Label
var _compass_label: Label

# Материалы кубов
var _mats: Dictionary = {}
var _buckets: Dictionary = {} # key -> Array[Vector3]
var _grass_positions: Array[Vector3] = []
var _height_map: Dictionary = {} # Vector2i -> int
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	GameSettings.ensure_loaded()
	_rng.seed = 206701
	_configure_wasteland_environment()
	_configure_sun()
	_init_materials()
	_generate_voxel_wasteland()
	_flush_multimesh_buckets()
	_build_grass_tufts()
	_build_mercenary_silhouette()
	_build_ash_particles()
	_build_hud_and_touch_controls()
	_build_skip_ui()
	_build_intro_animation()

	if GameState.play_wasteland_intro:
		_start_intro_cutscene()
	else:
		_finish_cutscene_immediate()


func _configure_wasteland_environment() -> void:
	var env: Environment
	if ResourceLoader.exists(WASTELAND_ENV_PATH):
		env = (load(WASTELAND_ENV_PATH) as Environment).duplicate()
	else:
		env = Environment.new()
		env.background_mode = Environment.BG_SKY
		var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color("#3a3e38")
		sky_mat.sky_horizon_color = Color("#6e7366")
		sky_mat.ground_horizon_color = Color("#42453d")
		sky_mat.ground_bottom_color = Color("#2a2d28")
		var sky: Sky = Sky.new()
		sky.sky_material = sky_mat
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_color = Color("#474b42")
		env.ambient_light_energy = 0.45
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_exposure = 0.95
		env.tonemap_white = 1.15
		env.adjustment_enabled = true
		env.adjustment_brightness = 0.95
		env.adjustment_contrast = 1.15
		env.adjustment_saturation = 0.50

	# Forward+ эффекты безопасно отключаются на iPhone/Mobile (Godot 4.3 API)
	var renderer_name: String = str(ProjectSettings.get_setting_with_override("rendering/renderer/rendering_method"))
	var is_forward_plus: bool = (renderer_name == "forward_plus") and (not OS.has_feature("mobile"))
	env.sdfgi_enabled = is_forward_plus
	env.sdfgi_use_occlusion = is_forward_plus
	env.sdfgi_bounce_feedback = 0.45
	env.ssao_enabled = is_forward_plus
	env.ssao_radius = 1.5
	env.ssao_intensity = 3.2
	env.volumetric_fog_enabled = is_forward_plus
	env.volumetric_fog_density = 0.052
	env.volumetric_fog_albedo = Color("#5c6157")
	env.volumetric_fog_anisotropy = 0.4
	env.volumetric_fog_length = 85.0
	env.volumetric_fog_emission_energy = 0.0
	# На мобильном оставляем мягкий классический туман пустоши для атмосферы
	env.fog_enabled = true
	env.fog_light_color = Color("#5c6157")
	env.fog_density = 0.028 if not is_forward_plus else 0.014

	_world_env.environment = env


func _configure_sun() -> void:
	_sun.light_color = Color("#d1cfa8")
	_sun.light_energy = 0.76
	_sun.shadow_enabled = true
	_sun.shadow_blur = 2.5
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_sun.light_volumetric_fog_energy = 1.8
	_sun.rotation_degrees = Vector3(-32.0, -28.0, 0.0)


func _load_pixel_mat(tex_name: String, rough: float, metallic: float = 0.0, alpha: bool = false, emit_col: Color = Color.BLACK) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	var path: String = TEX_DIR + tex_name
	if ResourceLoader.exists(path):
		m.albedo_texture = load(path)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.roughness = rough
	m.metallic = metallic
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0.88, 0.90, 0.80, 0.84)
		m.roughness = 0.14
		m.metallic = 0.18
	if emit_col != Color.BLACK:
		m.emission_enabled = true
		m.emission = emit_col
		m.emission_energy_multiplier = 2.4
	return m


func _init_materials() -> void:
	_mats = {
		"dirt": _load_pixel_mat("ash_dirt.png", 0.96),
		"cobble": _load_pixel_mat("ash_cobble.png", 0.90),
		"concrete": _load_pixel_mat("concrete.png", 0.86),
		"brick": _load_pixel_mat("ruin_brick.png", 0.88),
		"wood": _load_pixel_mat("dead_wood.png", 0.95),
		"plank": _load_pixel_mat("old_plank.png", 0.90),
		"water": _load_pixel_mat("mud_water.png", 0.14, 0.18, true),
		"rust": _load_pixel_mat("rusted_metal.png", 0.52, 0.55),
		"ember": _load_pixel_mat("ember_fire.png", 0.80, 0.0, false, Color("#ff6e1f")),
	}
	for k in _mats.keys():
		_buckets[k] = []


func _put_cube(kind: String, pos: Vector3i) -> void:
	(_buckets[kind] as Array).append(Vector3(pos.x, pos.y, pos.z))


func _terrain_height(x: int, z: int) -> int:
	# Две характерные воронки/лужи впереди по центру (как на фото)
	var d_puddle1: float = Vector2(float(x + 4), float(z - 1)).length()
	var d_puddle2: float = Vector2(float(x - 6), float(z - 3)).length()
	if d_puddle1 < 4.6 or d_puddle2 < 3.6:
		return -1

	# Подъём к правому кирпичному зданию и левому мосту
	var h_float: float = sin(float(x) * 0.16) * cos(float(z) * 0.14) * 1.4
	h_float += sin(float(x + z) * 0.09) * 0.9
	if z < -14:
		h_float += minf(3.0, float(-14 - z) * 0.12)
	if x > 14 or x < -18:
		h_float += 1.0
	var h: int = int(round(h_float))
	return clampi(h, -1, 4)


func _generate_voxel_wasteland() -> void:
	# 1. Ступенчатый воксельный рельеф + грязные лужи + сухая трава
	var col_holder: StaticBody3D = StaticBody3D.new()
	col_holder.name = "TerrainCollisions"
	_props_root.add_child(col_holder)

	for x in range(GRID_MIN_X, GRID_MAX_X + 1):
		for z in range(GRID_MIN_Z, GRID_MAX_Z + 1):
			var h: int = _terrain_height(x, z)
			_height_map[Vector2i(x, z)] = h

			# Верхний блок
			var top_kind: String = "dirt"
			var n: float = sin(float(x) * 0.7) * cos(float(z) * 0.6)
			if n > 0.25 or (x < -8 and z > -10 and z < 0):
				top_kind = "cobble"
			elif h >= 2 and _rng.randf() < 0.28:
				top_kind = "concrete"
			_put_cube(top_kind, Vector3i(x, h, z))

			# Нижний заполняющий слой для закрытия ступенек
			if h > -1:
				for yy in range(maxi(-1, h - 2), h):
					_put_cube("dirt", Vector3i(x, yy, z))

			# Стоячая грязная вода в воронках
			if h < WATER_LEVEL:
				_put_cube("water", Vector3i(x, WATER_LEVEL, z))
			elif _rng.randf() < 0.085 and abs(x) < 22 and z > -24 and z < 14:
				_grass_positions.append(Vector3(float(x), float(h) + 0.98, float(z)))

			# Упрощённая коллизия под ногами (только в игровой зоне)
			if x >= -22 and x <= 22 and z >= -26 and z <= 14:
				var cs: CollisionShape3D = CollisionShape3D.new()
				var bs: BoxShape3D = BoxShape3D.new()
				bs.size = Vector3(1.0, 1.0, 1.0)
				cs.shape = bs
				cs.position = Vector3(float(x), float(h), float(z))
				col_holder.add_child(cs)

	# 2. Знаменитая кирпичная полуразрушенная башня справа (как на обоих фото)
	_build_voxel_tower(Vector3i(11, 1, -13), 7, 13, "brick", true)

	# 3. Дальний силуэт разрушенного города (уходит в объёмный туман)
	_build_voxel_tower(Vector3i(-21, 2, -23), 7, 12, "concrete", false)
	_build_voxel_tower(Vector3i(-8, 2, -31), 8, 10, "concrete", false)
	_build_voxel_tower(Vector3i(4, 2, -34), 6, 14, "concrete", false)
	_build_voxel_tower(Vector3i(23, 2, -27), 7, 11, "brick", false)
	_build_voxel_tower(Vector3i(-26, 2, -10), 6, 8, "brick", false)

	# 4. Разрушенный бетонный мост слева
	_build_voxel_bridge(Vector3i(-17, 0, -5))

	# 5. Низкая руина-укрытие в центре-слева (как на первом фото)
	_build_low_ruin(Vector3i(-6, 0, -6))

	# 6. Деревянные баррикады и заборчики на переднем плане
	_build_barricade(Vector3i(8, _h_at(8, 8) + 1, 8), 5)
	_build_barricade(Vector3i(-11, _h_at(-11, 8) + 1, 8), 5)

	# 7. Голые мёртвые воксельные деревья без листвы (силуэты из кубов)
	_build_voxel_dead_tree(Vector3i(17, _h_at(17, -2) + 1, -2), 9, 1)
	_build_voxel_dead_tree(Vector3i(-15, _h_at(-15, 3) + 1, 3), 8, -1)
	_build_voxel_dead_tree(Vector3i(-10, _h_at(-10, -17) + 1, -17), 7, 1)
	_build_voxel_dead_tree(Vector3i(5, _h_at(5, -22) + 1, -22), 8, -1)
	_build_voxel_dead_tree(Vector3i(22, _h_at(22, -13) + 1, -13), 7, 1)

	# 8. Ржавые фонарные столбы
	_build_streetlamp(Vector3i(4, _h_at(4, -3) + 1, -3))
	_build_streetlamp(Vector3i(-13, 6, -3))

	# 9. Горящие стальные бочки / костры (#ff7a29, Energy 1.5, Range 8.0)
	_build_burning_barrel(Vector3i(4, _h_at(4, -7) + 1, -7))
	_build_burning_barrel(Vector3i(-10, _h_at(-10, -10) + 1, -10))
	_build_burning_barrel(Vector3i(16, _h_at(16, -20) + 1, -20))

	# Позиционируем наёмника над землёй
	var spawn_h: int = _h_at(0, 8)
	_player.position = Vector3(0.0, float(spawn_h) + 0.65, 8.0)


func _h_at(x: int, z: int) -> int:
	return int(_height_map.get(Vector2i(x, z), 0))


func _build_voxel_tower(origin: Vector3i, size: int, height: int, wall_kind: String, detailed: bool) -> void:
	for y in range(height):
		for ix in range(size):
			for iz in range(size):
				var on_edge: bool = (ix == 0 or ix == size - 1 or iz == 0 or iz == size - 1)
				if not on_edge:
					# Межэтажные перекрытия с дырами
					if y > 0 and y % 4 == 0 and (ix + iz) % 3 != 0:
						_put_cube("concrete", origin + Vector3i(ix, y, iz))
					continue

				# Оконные проёмы (как в разрушенных домах на фото)
				var is_window: bool = (y % 4 == 2 or y % 4 == 3) and (ix == size / 2 or ix == 2 or iz == size / 2)
				if is_window and y < height - 1:
					continue

				# Рваный разрушенный верхний край
				if y >= height - 3:
					var skip_prob: float = 0.28 + float(y - (height - 3)) * 0.25
					if _rng.randf() < skip_prob:
						continue
				if iz == size - 1 and ix > size - 3 and y > height / 2:
					continue

				var k: String = wall_kind
				if detailed and (y == 0 or y % 4 == 0) and _rng.randf() < 0.35:
					k = "concrete"
				_put_cube(k, origin + Vector3i(ix, y, iz))

	# Осыпь кирпича / бетона у подножия
	if detailed:
		for _i in range(28):
			var rx: int = origin.x + _rng.randi_range(-2, size + 1)
			var rz: int = origin.z + _rng.randi_range(-2, size + 1)
			if rx >= origin.x and rx < origin.x + size and rz >= origin.z and rz < origin.z + size:
				continue
			var ry: int = _h_at(rx, rz) + 1
			_put_cube(wall_kind if _rng.randf() < 0.7 else "concrete", Vector3i(rx, ry, rz))


func _build_voxel_bridge(origin: Vector3i) -> void:
	# Две массивные бетонные опоры
	for px in [2, 10]:
		for y in range(0, 6):
			for z in range(0, 3):
				_put_cube("concrete", origin + Vector3i(px, y, z))
	# Полотно моста с обрушенным разрывом посередине
	for x in range(-4, 15):
		if x == 6 or x == 7:
			continue # Разлом в центре моста
		var dy: int = 0
		if x > 7:
			dy = -1 if x > 11 else 0
		for z in range(-1, 4):
			_put_cube("concrete" if z >= 0 and z <= 2 else "ash_cobble" if _mats.has("ash_cobble") else "cobble", origin + Vector3i(x, 5 + dy, z))
		# Перила по краям
		if x % 2 == 0:
			_put_cube("rust", origin + Vector3i(x, 6 + dy, -1))
			_put_cube("rust", origin + Vector3i(x, 6 + dy, 3))
	# Обрушенные куски в воде под разломом
	for i in range(6):
		_put_cube("concrete", origin + Vector3i(6 + (i % 2), 0 + (i / 3), i % 3))


func _build_low_ruin(origin: Vector3i) -> void:
	for x in range(6):
		for y in range(3):
			if y == 2 and (x == 2 or x == 3):
				continue
			_put_cube("concrete" if (x + y) % 2 == 0 else "cobble", origin + Vector3i(x, y, 0))
	for z in range(4):
		for y in range(2):
			_put_cube("cobble", origin + Vector3i(0, y, z))
	# Небольшие обломки вокруг
	_put_cube("brick", origin + Vector3i(2, 0, 2))
	_put_cube("concrete", origin + Vector3i(4, 0, 1))


func _build_barricade(origin: Vector3i, width: int) -> void:
	for x in range(width):
		_put_cube("plank", origin + Vector3i(x, 0, 0))
		if x == 0 or x == width - 1 or x == width / 2:
			_put_cube("wood", origin + Vector3i(x, 1, 0))
			if x == 0 or x == width - 1:
				_put_cube("wood", origin + Vector3i(x, 2, 0))
		else:
			_put_cube("plank", origin + Vector3i(x, 1, 0))


func _build_voxel_dead_tree(base: Vector3i, height: int, flip: int) -> void:
	# Корни
	_put_cube("wood", base + Vector3i(flip, 0, 0))
	_put_cube("wood", base + Vector3i(0, 0, 1))
	# Основной ствол из кубов с лёгким изгибом
	var cx: int = 0
	for y in range(height):
		if y == height / 2:
			cx += flip
		_put_cube("wood", base + Vector3i(cx, y, 0))
		# Сухие ветви
		if y == height - 4:
			for b in range(1, 4):
				_put_cube("wood", base + Vector3i(cx - flip * b, y + (b / 2), 0))
		if y == height - 2:
			for b in range(1, 4):
				_put_cube("wood", base + Vector3i(cx + flip * b, y + (b - 1), (b % 2)))
			_put_cube("wood", base + Vector3i(cx, y + 1, -1))
			_put_cube("wood", base + Vector3i(cx, y + 2, -2))
	_put_cube("wood", base + Vector3i(cx, height, 0))
	_put_cube("wood", base + Vector3i(cx + flip, height + 1, 0))


func _build_streetlamp(base: Vector3i) -> void:
	for y in range(5):
		_put_cube("rust", base + Vector3i(0, y, 0))
	_put_cube("rust", base + Vector3i(1, 4, 0))
	_put_cube("ember", base + Vector3i(1, 3, 0))


func _build_burning_barrel(base: Vector3i) -> void:
	_put_cube("rust", base)
	_put_cube("ember", base + Vector3i(0, 1, 0))
	var light: OmniLight3D = OmniLight3D.new()
	light.set_script(FLICKER_SCRIPT)
	light.position = Vector3(float(base.x), float(base.y) + 1.8, float(base.z))
	_fires_root.add_child(light)


func _flush_multimesh_buckets() -> void:
	var unit_box: BoxMesh = BoxMesh.new()
	unit_box.size = Vector3(1.0, 1.0, 1.0)

	for kind in _buckets.keys():
		var pts: Array = _buckets[kind]
		if pts.is_empty():
			continue
		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.instance_count = pts.size()
		mm.mesh = unit_box
		for i in range(pts.size()):
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pts[i]))

		var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mmi.name = "VoxelLayer_" + str(kind)
		mmi.multimesh = mm
		mmi.material_override = _mats[kind]
		_props_root.add_child(mmi)


func _build_grass_tufts() -> void:
	if _grass_positions.is_empty():
		return
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	var gpath: String = TEX_DIR + "dead_grass.png"
	if ResourceLoader.exists(gpath):
		mat.albedo_texture = load(gpath)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.5
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var qm: QuadMesh = QuadMesh.new()
	qm.size = Vector2(0.9, 0.9)

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = _grass_positions.size() * 2
	mm.mesh = qm
	var idx: int = 0
	for p in _grass_positions:
		mm.set_instance_transform(idx, Transform3D(Basis(Vector3.UP, 0.78), p))
		mm.set_instance_transform(idx + 1, Transform3D(Basis(Vector3.UP, -0.78), p))
		idx += 2

	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = "DeadGrassTufts"
	mmi.multimesh = mm
	mmi.material_override = mat
	_props_root.add_child(mmi)


func _build_mercenary_silhouette() -> void:
	var gear_mat: StandardMaterial3D = StandardMaterial3D.new()
	gear_mat.albedo_color = Color("#232624")
	gear_mat.roughness = 0.85
	var vest_mat: StandardMaterial3D = StandardMaterial3D.new()
	vest_mat.albedo_color = Color("#343b33")
	vest_mat.roughness = 0.80
	var visor_mat: StandardMaterial3D = StandardMaterial3D.new()
	visor_mat.albedo_color = Color("#181f22")
	visor_mat.roughness = 0.25

	var parts: Array[Array] = [
		[Vector3(-0.22, 0.45, 0), Vector3(0.32, 0.9, 0.34), gear_mat],
		[Vector3(0.22, 0.45, 0), Vector3(0.32, 0.9, 0.34), gear_mat],
		[Vector3(0, 1.25, 0), Vector3(0.76, 0.82, 0.44), vest_mat],
		[Vector3(-0.52, 1.22, 0), Vector3(0.26, 0.72, 0.28), gear_mat],
		[Vector3(0.52, 1.22, 0), Vector3(0.26, 0.72, 0.28), gear_mat],
		[Vector3(0, 1.92, 0), Vector3(0.46, 0.46, 0.46), visor_mat],
	]
	for p in parts:
		var mi: MeshInstance3D = MeshInstance3D.new()
		var bm: BoxMesh = BoxMesh.new()
		bm.size = p[1]
		bm.material = p[2]
		mi.mesh = bm
		mi.position = p[0]
		_player_mesh.add_child(mi)


func _build_ash_particles() -> void:
	var ash: CPUParticles3D = CPUParticles3D.new()
	ash.position = Vector3(0, 8, -6)
	ash.amount = 110
	ash.lifetime = 6.5
	ash.preprocess = 2.0
	ash.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	ash.emission_box_extents = Vector3(26, 9, 26)
	ash.direction = Vector3(0.45, -0.7, 0.15)
	ash.spread = 35.0
	ash.gravity = Vector3(0.18, -0.32, 0.0)
	ash.initial_velocity_min = 0.6
	ash.initial_velocity_max = 1.6
	var quad: BoxMesh = BoxMesh.new()
	quad.size = Vector3(0.08, 0.08, 0.08)
	var qm: StandardMaterial3D = StandardMaterial3D.new()
	qm.albedo_color = Color(0.72, 0.68, 0.56, 0.75)
	qm.emission_enabled = true
	qm.emission = Color(0.55, 0.42, 0.26)
	qm.emission_energy_multiplier = 0.4
	quad.material = qm
	ash.mesh = quad
	add_child(ash)


func _build_intro_animation() -> void:
	var anim: Animation = Animation.new()
	anim.length = 8.5

	var pos_track: int = anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(pos_track, NodePath("CutsceneCamera:position"))
	anim.track_set_interpolation_type(pos_track, Animation.INTERPOLATION_CUBIC)
	anim.track_insert_key(pos_track, 0.0, Vector3(-13.5, 9.2, 16.5))
	anim.track_insert_key(pos_track, 3.2, Vector3(-4.5, 5.2, 12.0))
	anim.track_insert_key(pos_track, 6.2, Vector3(2.2, 3.4, 10.6))
	anim.track_insert_key(pos_track, 8.5, _player.position + Vector3(0.0, 1.72, 0.0))

	var rot_track: int = anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(rot_track, NodePath("CutsceneCamera:rotation_degrees"))
	anim.track_set_interpolation_type(rot_track, Animation.INTERPOLATION_CUBIC)
	anim.track_insert_key(rot_track, 0.0, Vector3(-15.0, -28.0, 0.0))
	anim.track_insert_key(rot_track, 3.2, Vector3(-10.0, -14.0, 0.0))
	anim.track_insert_key(rot_track, 6.2, Vector3(-5.0, 6.0, 0.0))
	anim.track_insert_key(rot_track, 8.5, Vector3(-3.0, 0.0, 0.0))

	var lib: AnimationLibrary = AnimationLibrary.new()
	lib.add_animation("intro", anim)
	_anim_player.add_animation_library("", lib)
	_anim_player.animation_finished.connect(_on_intro_animation_finished)


func _build_hud_and_touch_controls() -> void:
	# ---- 1. Верхняя левая панель выживания ----
	var panel: PanelContainer = PanelContainer.new()
	panel.position = Vector2(24, 16) # Учитывает безопасный отступ iPhone
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = Color(0.08, 0.09, 0.08, 0.84)
	st.border_color = Color(0.62, 0.56, 0.42, 0.92)
	st.set_border_width_all(2)
	st.set_corner_radius_all(6)
	st.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", st)
	_hud.add_child(panel)

	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	panel.add_child(v)

	var title: Label = Label.new()
	title.text = "ЗОНА-01  •  " + GameState.get_mode_display_name().to_upper()
	title.add_theme_font_size_override("font_size", 11)
	title.add_theme_color_override("font_color", Color(0.94, 0.88, 0.70))
	v.add_child(title)

	_hp_bar = _make_hud_bar(v, "HP", Color(0.76, 0.22, 0.18))
	_sp_bar = _make_hud_bar(v, "SP", Color(0.84, 0.68, 0.22))
	_hunger_bar = _make_hud_bar(v, "ГОЛОД", Color(0.62, 0.48, 0.24))
	_rad_bar = _make_hud_bar(v, "РАД", Color(0.52, 0.78, 0.28))

	_rad_label = Label.new()
	_rad_label.text = "Радиация: 0.12 мЗв/ч"
	_rad_label.add_theme_font_size_override("font_size", 10)
	_rad_label.add_theme_color_override("font_color", Color(0.74, 0.84, 0.56))
	v.add_child(_rad_label)

	# ---- 2. Компас сверху по центру ----
	_compass_label = Label.new()
	_compass_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_compass_label.offset_left = -120
	_compass_label.offset_right = 120
	_compass_label.offset_top = 14
	_compass_label.offset_bottom = 36
	_compass_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compass_label.text = "КУРС 000°  •  ЗОНА-01"
	_compass_label.add_theme_font_size_override("font_size", 13)
	_compass_label.add_theme_color_override("font_color", Color(0.94, 0.90, 0.78))
	_hud.add_child(_compass_label)

	# ---- 3. Кнопка МЕНЮ сверху справа ----
	var menu_btn: Button = Button.new()
	menu_btn.text = "МЕНЮ"
	menu_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	menu_btn.offset_left = -108
	menu_btn.offset_right = -24
	menu_btn.offset_top = 16
	menu_btn.offset_bottom = 50
	menu_btn.focus_mode = Control.FOCUS_NONE
	menu_btn.add_theme_stylebox_override("normal", _make_touch_btn_style(false, 8))
	menu_btn.add_theme_stylebox_override("pressed", _make_touch_btn_style(true, 8))
	menu_btn.pressed.connect(func():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().change_scene_to_file(GameState.SCENE_WORLD_SELECT)
	)
	_hud.add_child(menu_btn)

	# ---- 4. Сенсорный джойстик слева внизу (под iPhone) ----
	_joy_base = Control.new()
	_joy_base.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_joy_base.offset_left = 34
	_joy_base.offset_right = 174
	_joy_base.offset_top = -170
	_joy_base.offset_bottom = -30
	_joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_joy_base)

	var ring: Panel = Panel.new()
	ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var r_st: StyleBoxFlat = StyleBoxFlat.new()
	r_st.bg_color = Color(0.08, 0.09, 0.08, 0.42)
	r_st.border_color = Color(0.84, 0.72, 0.44, 0.72)
	r_st.set_border_width_all(3)
	r_st.set_corner_radius_all(70)
	ring.add_theme_stylebox_override("panel", r_st)
	_joy_base.add_child(ring)

	_joy_knob = Panel.new()
	_joy_knob.size = Vector2(58, 58)
	_joy_knob.position = Vector2(41, 41)
	_joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var k_st: StyleBoxFlat = StyleBoxFlat.new()
	k_st.bg_color = Color(0.86, 0.72, 0.40, 0.68)
	k_st.border_color = Color(1.0, 0.94, 0.74, 0.95)
	k_st.set_border_width_all(2)
	k_st.set_corner_radius_all(29)
	_joy_knob.add_theme_stylebox_override("panel", k_st)
	_joy_base.add_child(_joy_knob)

	# ---- 5. Кнопки справа внизу: ПРЫЖОК и БЕГ (под большой палец iPhone) ----
	var jump_btn: Button = Button.new()
	jump_btn.text = "▲"
	jump_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	jump_btn.offset_left = -104
	jump_btn.offset_right = -26
	jump_btn.offset_top = -110
	jump_btn.offset_bottom = -32
	jump_btn.focus_mode = Control.FOCUS_NONE
	jump_btn.add_theme_font_size_override("font_size", 26)
	jump_btn.add_theme_color_override("font_color", Color(0.98, 0.92, 0.76))
	jump_btn.add_theme_stylebox_override("normal", _make_touch_btn_style(false, 39))
	jump_btn.add_theme_stylebox_override("pressed", _make_touch_btn_style(true, 39))
	jump_btn.button_down.connect(func(): _jump_queued = true)
	_hud.add_child(jump_btn)

	_sprint_btn = Button.new()
	_sprint_btn.text = "БЕГ"
	_sprint_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_sprint_btn.offset_left = -188
	_sprint_btn.offset_right = -118
	_sprint_btn.offset_top = -98
	_sprint_btn.offset_bottom = -34
	_sprint_btn.focus_mode = Control.FOCUS_NONE
	_sprint_btn.add_theme_font_size_override("font_size", 14)
	_sprint_btn.add_theme_color_override("font_color", Color(0.96, 0.92, 0.80))
	_sprint_btn.add_theme_stylebox_override("normal", _make_touch_btn_style(false, 32))
	_sprint_btn.pressed.connect(func():
		_sprint_toggled = not _sprint_toggled
		_sprint_btn.add_theme_stylebox_override("normal", _make_touch_btn_style(_sprint_toggled, 32))
	)
	_hud.add_child(_sprint_btn)

	# Маленький прицел по центру
	var cross: Label = Label.new()
	cross.text = "+"
	cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	cross.offset_left = -10
	cross.offset_right = 10
	cross.offset_top = -12
	cross.offset_bottom = 12
	cross.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cross.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cross.add_theme_font_size_override("font_size", 18)
	cross.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(cross)


func _make_touch_btn_style(active: bool, radius: int) -> StyleBoxFlat:
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = Color(0.68, 0.48, 0.16, 0.78) if active else Color(0.10, 0.11, 0.10, 0.62)
	st.border_color = Color(0.98, 0.84, 0.42, 0.95) if active else Color(0.76, 0.66, 0.42, 0.80)
	st.set_border_width_all(3)
	st.set_corner_radius_all(radius)
	return st


func _make_hud_bar(parent: VBoxContainer, caption: String, fill_col: Color) -> ProgressBar:
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	parent.add_child(h)

	var lbl: Label = Label.new()
	lbl.text = caption
	lbl.custom_minimum_size = Vector2(44, 0)
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", Color(0.90, 0.88, 0.80))
	h.add_child(lbl)

	var pb: ProgressBar = ProgressBar.new()
	pb.custom_minimum_size = Vector2(130, 10)
	pb.max_value = 100.0
	pb.value = 100.0
	pb.show_percentage = false
	var bg_st: StyleBoxFlat = StyleBoxFlat.new()
	bg_st.bg_color = Color(0.14, 0.14, 0.13, 0.95)
	pb.add_theme_stylebox_override("background", bg_st)
	var f_st: StyleBoxFlat = StyleBoxFlat.new()
	f_st.bg_color = fill_col
	pb.add_theme_stylebox_override("fill", f_st)
	h.add_child(pb)
	return pb


func _build_skip_ui() -> void:
	var btn: Button = Button.new()
	btn.text = "ПРОПУСТИТЬ ▸"
	btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	btn.offset_left = -176
	btn.offset_right = -24
	btn.offset_top = -60
	btn.offset_bottom = -20
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_stylebox_override("normal", _make_touch_btn_style(false, 8))
	btn.pressed.connect(func():
		if _in_cutscene:
			_anim_player.stop()
			_finish_cutscene_immediate()
	)
	_skip_layer.add_child(btn)


func _start_intro_cutscene() -> void:
	_in_cutscene = true
	GameState.is_cutscene_active = true
	_hud.visible = false
	_skip_layer.visible = true
	_player_mesh.visible = true
	_player_cam.current = false
	_cutscene_cam.current = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_anim_player.play("intro")


func _on_intro_animation_finished(anim_name: StringName) -> void:
	if anim_name == &"intro":
		_finish_cutscene_immediate()


func _finish_cutscene_immediate() -> void:
	_in_cutscene = false
	GameState.is_cutscene_active = false
	GameState.play_wasteland_intro = false
	_skip_layer.visible = false
	_player_mesh.visible = false
	_cutscene_cam.current = false
	_player_cam.current = true
	_hud.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	if _in_cutscene:
		if event.is_action_pressed("ui_cancel"):
			_anim_player.stop()
			_finish_cutscene_immediate()
		return

	var vp_w: float = maxf(1.0, get_viewport().get_visible_rect().size.x)

	# 1. Настоящий мультитач для iPhone
	if event is InputEventScreenTouch:
		var st_ev: InputEventScreenTouch = event as InputEventScreenTouch
		var joy_rect: Rect2 = _joy_base.get_global_rect().grow(24.0)
		if st_ev.pressed:
			if joy_rect.has_point(st_ev.position) and _joy_touch_id == -1:
				_joy_touch_id = st_ev.index
				_joy_center = _joy_base.get_global_rect().get_center()
				_update_joystick(st_ev.position)
			elif st_ev.position.x > vp_w * 0.42 and _look_touch_id == -1:
				_look_touch_id = st_ev.index
		else:
			if st_ev.index == _joy_touch_id:
				_joy_touch_id = -1
				_joy_vec = Vector2.ZERO
				_joy_knob.position = Vector2(41, 41)
			elif st_ev.index == _look_touch_id:
				_look_touch_id = -1

	elif event is InputEventScreenDrag:
		var dr_ev: InputEventScreenDrag = event as InputEventScreenDrag
		if dr_ev.index == _joy_touch_id:
			_update_joystick(dr_ev.position)
		elif dr_ev.index == _look_touch_id:
			_apply_look_delta(dr_ev.relative, 0.0055)

	# 2. Фолбэк для теста мышью на ПК (перетаскивание правой половины экрана)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and mb.position.x > vp_w * 0.42:
				_mouse_looking = true
			elif not mb.pressed:
				_mouse_looking = false
	elif event is InputEventMouseMotion and _mouse_looking and _look_touch_id == -1:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		_apply_look_delta(mm.relative, 0.0038)


func _update_joystick(touch_pos: Vector2) -> void:
	var delta_v: Vector2 = touch_pos - _joy_center
	if delta_v.length() > _joy_radius:
		delta_v = delta_v.normalized() * _joy_radius
	_joy_vec = delta_v / _joy_radius
	_joy_knob.position = Vector2(41, 41) + delta_v


func _apply_look_delta(rel: Vector2, scale_factor: float) -> void:
	_yaw -= rel.x * scale_factor * GameSettings.sensitivity
	_pitch = clampf(_pitch - rel.y * scale_factor * GameSettings.sensitivity, -1.15, 1.15)
	_player.rotation.y = _yaw
	_player_cam.rotation.x = _pitch


func _physics_process(delta: float) -> void:
	if _in_cutscene:
		return

	# Сбор движения: iPhone джойстик + клавиатура на ПК
	var input_dir: Vector2 = _joy_vec
	if Input.is_key_pressed(KEY_W) or Input.is_action_pressed("ui_up"):
		input_dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_action_pressed("ui_down"):
		input_dir.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_action_pressed("ui_left"):
		input_dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_action_pressed("ui_right"):
		input_dir.x += 1.0
	if input_dir.length() > 1.0:
		input_dir = input_dir.normalized()

	var dir: Vector3 = (_player.transform.basis * Vector3(input_dir.x, 0.0, input_dir.y))
	var sprinting: bool = (_sprint_toggled or Input.is_key_pressed(KEY_SHIFT)) and input_dir.length() > 0.15 and _stamina > 5.0
	var spd: float = 7.2 if sprinting else 4.5
	_player.velocity.x = dir.x * spd
	_player.velocity.z = dir.z * spd

	if not _player.is_on_floor():
		_player.velocity.y -= 18.0 * delta
	elif _jump_queued or Input.is_key_pressed(KEY_SPACE):
		_player.velocity.y = 6.8
		_jump_queued = false
	else:
		_jump_queued = false

	_player.move_and_slide()

	# Автоподъём на 1 куб — удобно для воксельных ступенек на iPhone
	if _player.is_on_wall() and _player.is_on_floor() and input_dir.length() > 0.25:
		_player.velocity.y = 5.4

	# Обновление выживания
	if sprinting:
		_stamina = maxf(0.0, _stamina - 20.0 * delta)
	else:
		_stamina = minf(100.0, _stamina + 12.0 * delta)
	_hunger = maxf(0.0, _hunger - 0.16 * delta)
	_rad = clampf(_rad + (0.35 if GameState.selected_mode == GameState.GameMode.APOCALYPSE else 0.08) * delta, 0.0, 100.0)
	GameState.radiation_level = _rad

	if _hp_bar:
		_hp_bar.value = _health
	if _sp_bar:
		_sp_bar.value = _stamina
	if _hunger_bar:
		_hunger_bar.value = _hunger
	if _rad_bar:
		_rad_bar.value = _rad
	if _rad_label:
		_rad_label.text = "Радиация: %.2f мЗв/ч" % (0.12 + _rad * 0.015)
	if _compass_label:
		var deg: int = posmod(int(round(rad_to_deg(_yaw))), 360)
		_compass_label.text = "КУРС %03d°  •  ЗОНА-01" % deg
