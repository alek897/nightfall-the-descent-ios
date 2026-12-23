class_name CutsceneStages
extends RefCounted

## Процедурные 3D воксельные локации и персонажи для вступительной катсцены KINGCRAFT.
## Все сцены строятся кодом в стиле игры и выгружаются при смене сцены.

const CHAR_LEVIN: String = "levin"
const CHAR_VOLSKAYA: String = "volskaya"
const CHAR_REIN: String = "rein"
const CHAR_SOLDIER: String = "soldier"
const CHAR_GENERAL: String = "general"
const CHAR_TECH: String = "tech"
const CHAR_SAIRES: String = "saires"


static func _mat(col: Color, rough: float = 0.82, metal: float = 0.05, emit_col: Color = Color.BLACK, emit_e: float = 0.0, alpha: float = 1.0) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	m.roughness = rough
	m.metallic = metal
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit_col
		m.emission_energy_multiplier = emit_e
	if alpha < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


static func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, cast_shadow: bool = true) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _make_env(top_col: Color, hor_col: Color, ground_col: Color, fog_col: Color, fog_dens: float, ambient_e: float = 0.55) -> WorldEnvironment:
	var env: Environment = Environment.new()
	var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = top_col
	sky_mat.sky_horizon_color = hor_col
	sky_mat.ground_horizon_color = hor_col.darkened(0.25)
	sky_mat.ground_bottom_color = ground_col
	var sky: Sky = Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = ambient_e
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.02
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.08
	env.fog_enabled = true
	env.fog_light_color = fog_col
	env.fog_density = fog_dens
	env.fog_sky_affect = 0.35
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	return we


static func _add_light(parent: Node3D, pos: Vector3, col: Color, energy: float, rng: float = 12.0) -> OmniLight3D:
	var l: OmniLight3D = OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	parent.add_child(l)
	return l


static func _make_voxel_human(kind: String, pos: Vector3, yaw_deg: float = 0.0, with_weapon: bool = false) -> Node3D:
	var root: Node3D = Node3D.new()
	root.position = pos
	root.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)

	var skin: Color = Color(0.84, 0.68, 0.56)
	var hair: Color = Color(0.18, 0.14, 0.12)
	var torso: Color = Color(0.85, 0.85, 0.84)
	var legs: Color = Color(0.22, 0.24, 0.28)
	var boots: Color = Color(0.12, 0.12, 0.13)
	var has_glasses: bool = false
	var has_cap: bool = false
	var has_backpack: bool = false
	var cap_col: Color = Color(0.22, 0.26, 0.18)

	match kind:
		CHAR_LEVIN:
			skin = Color(0.82, 0.70, 0.60)
			hair = Color(0.82, 0.82, 0.84)
			torso = Color(0.92, 0.92, 0.90) # Белый халат
			legs = Color(0.26, 0.26, 0.29)
			has_glasses = true
		CHAR_VOLSKAYA:
			skin = Color(0.88, 0.72, 0.62)
			hair = Color(0.14, 0.10, 0.09)
			torso = Color(0.20, 0.44, 0.64)
			legs = Color(0.16, 0.22, 0.30)
		CHAR_REIN:
			skin = Color(0.84, 0.68, 0.56)
			hair = Color(0.36, 0.24, 0.16)
			torso = Color(0.34, 0.40, 0.46)
			legs = Color(0.18, 0.20, 0.24)
		CHAR_SOLDIER:
			skin = Color(0.24, 0.28, 0.30) # Шлем/визор
			hair = Color(0.18, 0.20, 0.22)
			torso = Color(0.22, 0.25, 0.23)
			legs = Color(0.16, 0.18, 0.16)
			has_cap = true
			cap_col = Color(0.18, 0.20, 0.19)
			with_weapon = true
		CHAR_GENERAL:
			skin = Color(0.80, 0.64, 0.54)
			hair = Color(0.45, 0.44, 0.42)
			torso = Color(0.26, 0.32, 0.20)
			legs = Color(0.18, 0.22, 0.14)
			has_cap = true
			cap_col = Color(0.22, 0.28, 0.16)
		CHAR_TECH:
			skin = Color(0.82, 0.68, 0.58)
			hair = Color(0.26, 0.20, 0.16)
			torso = Color(0.32, 0.42, 0.52)
			legs = Color(0.18, 0.20, 0.24)
		CHAR_SAIRES:
			skin = Color(0.80, 0.64, 0.52)
			hair = Color(0.12, 0.11, 0.12)
			torso = Color(0.16, 0.18, 0.17) # Тёмная тактическая одежда
			legs = Color(0.13, 0.14, 0.15)
			has_backpack = true
			with_weapon = true

	var m_skin := _mat(skin, 0.72)
	var m_hair := _mat(hair, 0.85)
	var m_torso := _mat(torso, 0.78)
	var m_legs := _mat(legs, 0.85)
	var m_boots := _mat(boots, 0.75)

	# Ноги + ботинки
	_box(root, Vector3(-0.14, 0.40, 0.0), Vector3(0.22, 0.64, 0.24), m_legs)
	_box(root, Vector3(0.14, 0.40, 0.0), Vector3(0.22, 0.64, 0.24), m_legs)
	_box(root, Vector3(-0.14, 0.08, 0.03), Vector3(0.23, 0.16, 0.28), m_boots)
	_box(root, Vector3(0.14, 0.08, 0.03), Vector3(0.23, 0.16, 0.28), m_boots)

	# Торс
	_box(root, Vector3(0.0, 1.04, 0.0), Vector3(0.52, 0.68, 0.28), m_torso)

	# Руки
	_box(root, Vector3(-0.37, 1.04, 0.0), Vector3(0.20, 0.64, 0.22), m_torso)
	_box(root, Vector3(0.37, 1.04, 0.0), Vector3(0.20, 0.64, 0.22), m_torso)
	_box(root, Vector3(-0.37, 0.68, 0.0), Vector3(0.18, 0.12, 0.20), m_skin)
	_box(root, Vector3(0.37, 0.68, 0.0), Vector3(0.18, 0.12, 0.20), m_skin)

	# Голова + волосы
	_box(root, Vector3(0.0, 1.62, 0.0), Vector3(0.46, 0.46, 0.46), m_skin)
	_box(root, Vector3(0.0, 1.82, -0.02), Vector3(0.49, 0.14, 0.49), m_hair)
	_box(root, Vector3(0.0, 1.66, -0.22), Vector3(0.48, 0.34, 0.10), m_hair)

	# Глаза / визор
	if kind == CHAR_SOLDIER:
		_box(root, Vector3(0.0, 1.63, 0.24), Vector3(0.38, 0.12, 0.04), _mat(Color(0.20, 0.85, 0.96), 0.2, 0.5, Color(0.2, 0.85, 0.96), 1.6), false)
	else:
		var m_eye := _mat(Color(0.10, 0.10, 0.12), 0.3)
		_box(root, Vector3(-0.10, 1.62, 0.235), Vector3(0.07, 0.07, 0.02), m_eye, false)
		_box(root, Vector3(0.10, 1.62, 0.235), Vector3(0.07, 0.07, 0.02), m_eye, false)

	if has_glasses:
		var m_gl := _mat(Color(0.22, 0.24, 0.26), 0.25, 0.6)
		_box(root, Vector3(-0.10, 1.62, 0.245), Vector3(0.14, 0.02, 0.02), m_gl, false)
		_box(root, Vector3(0.10, 1.62, 0.245), Vector3(0.14, 0.02, 0.02), m_gl, false)
		_box(root, Vector3(0.0, 1.62, 0.245), Vector3(0.08, 0.02, 0.02), m_gl, false)

	if has_cap:
		var m_cap := _mat(cap_col, 0.75)
		_box(root, Vector3(0.0, 1.88, 0.02), Vector3(0.50, 0.14, 0.52), m_cap)
		_box(root, Vector3(0.0, 1.82, 0.28), Vector3(0.46, 0.05, 0.16), m_cap)

	if has_backpack:
		_box(root, Vector3(0.0, 1.08, -0.22), Vector3(0.38, 0.48, 0.18), _mat(Color(0.22, 0.24, 0.20), 0.85))
		_box(root, Vector3(0.14, 1.24, -0.32), Vector3(0.10, 0.24, 0.08), _mat(Color(0.55, 0.44, 0.24), 0.6))

	if with_weapon:
		var m_gun := _mat(Color(0.12, 0.12, 0.14), 0.42, 0.75)
		_box(root, Vector3(0.36, 0.92, 0.26), Vector3(0.08, 0.14, 0.56), m_gun)
		_box(root, Vector3(0.36, 0.80, 0.18), Vector3(0.06, 0.18, 0.08), m_gun)

	return root


static func _make_portal_ring(parent: Node3D, center: Vector3, radius: float = 3.2) -> Dictionary:
	var ring_root: Node3D = Node3D.new()
	ring_root.position = center
	parent.add_child(ring_root)

	var m_frame := _mat(Color(0.26, 0.28, 0.32), 0.48, 0.72)
	var m_glow := _mat(Color(0.24, 0.82, 1.0), 0.2, 0.2, Color(0.24, 0.82, 1.0), 0.4)
	var glow_nodes: Array[MeshInstance3D] = []

	var segs: int = 16
	for i in range(segs):
		var a: float = float(i) * TAU / float(segs)
		var p: Vector3 = Vector3(cos(a) * radius, sin(a) * radius, 0.0)
		var seg := _box(ring_root, p, Vector3(0.82, 0.82, 0.95), m_frame)
		seg.rotation = Vector3(0.0, 0.0, a)
		var gp: Vector3 = Vector3(cos(a) * (radius - 0.38), sin(a) * (radius - 0.38), 0.0)
		var gseg := _box(ring_root, gp, Vector3(0.32, 0.55, 0.40), m_glow, false)
		gseg.rotation = Vector3(0.0, 0.0, a)
		glow_nodes.append(gseg)

	# Светящийся диск портала (изначально выключен)
	var disk: MeshInstance3D = MeshInstance3D.new()
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = radius - 0.32
	cyl.bottom_radius = radius - 0.32
	cyl.height = 0.08
	disk.mesh = cyl
	disk.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	var m_disk := _mat(Color(0.22, 0.78, 1.0), 0.15, 0.0, Color(0.22, 0.84, 1.0), 2.8, 0.0)
	disk.material_override = m_disk
	disk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring_root.add_child(disk)

	var p_light: OmniLight3D = _add_light(ring_root, Vector3(0, 0, 1.2), Color(0.28, 0.84, 1.0), 0.4, 16.0)

	return {"root": ring_root, "glow_mat": m_glow, "disk_mat": m_disk, "light": p_light}


static func _make_particles(parent: Node3D, pos: Vector3, col: Color, amount: int = 36, extents: Vector3 = Vector3(1.5, 1.5, 1.5), vel_y: float = 1.6, size: float = 0.12) -> CPUParticles3D:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.position = pos
	p.amount = amount
	p.lifetime = 1.4
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = extents
	p.gravity = Vector3(0.0, vel_y, 0.0)
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 1.4
	p.spread = 180.0
	var bm: BoxMesh = BoxMesh.new()
	bm.size = Vector3(size, size, size)
	p.mesh = bm
	p.material_override = _mat(col, 0.2, 0.0, col, 2.2)
	parent.add_child(p)
	return p


static func build_stage(stage_id: String) -> Dictionary:
	var root: Node3D = Node3D.new()
	root.name = "Stage_" + stage_id
	var refs: Dictionary = {"root": root}

	match stage_id:
		"bg1": _build_bg1_city(root, refs)
		"bg2": _build_bg2_lab(root, refs)
		"bg3": _build_bg3_research(root, refs)
		"bg4": _build_bg4_hall(root, refs, true)
		"bg4b": _build_bg4_hall(root, refs, false)
		"bg5": _build_bg5_control(root, refs)
		"bg6": _build_bg6_meeting(root, refs)
		"bg7a": _build_bg7a_prep(root, refs)
		"bg7b": _build_bg7b_alien(root, refs)
		"bg7c": _build_bg7c_saires_ring(root, refs)
		_: _build_bg4_hall(root, refs, false)
	return refs


## BG1: Мегаполис 2067 года в сумерках, окна гаснут по одному, трубы, смог
static func _build_bg1_city(root: Node3D, refs: Dictionary) -> void:
	root.add_child(_make_env(Color(0.06, 0.08, 0.14), Color(0.20, 0.18, 0.22), Color(0.05, 0.06, 0.08), Color(0.16, 0.17, 0.22), 0.022, 0.45))
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-18.0, 32.0, 0.0)
	sun.light_color = Color(0.76, 0.62, 0.54)
	sun.light_energy = 0.85
	root.add_child(sun)

	# Улица/основание
	_box(root, Vector3(0, -0.5, -18), Vector3(110, 1, 90), _mat(Color(0.09, 0.10, 0.12), 0.92))

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2067
	var windows: Array[StandardMaterial3D] = []
	var b_mats: Array[StandardMaterial3D] = [
		_mat(Color(0.14, 0.16, 0.19), 0.85),
		_mat(Color(0.18, 0.19, 0.22), 0.82),
		_mat(Color(0.11, 0.12, 0.15), 0.88),
	]

	for gz in range(4):
		for gx in range(-4, 5):
			var bw: float = rng.randf_range(4.2, 6.4)
			var bd: float = rng.randf_range(4.2, 6.2)
			var bh: float = rng.randf_range(8.0, 26.0) + float(gz) * 3.0
			var bx: float = float(gx) * 8.2 + rng.randf_range(-1.2, 1.2)
			var bz: float = -6.0 - float(gz) * 11.0 + rng.randf_range(-1.5, 1.5)
			_box(root, Vector3(bx, bh * 0.5, bz), Vector3(bw, bh, bd), b_mats[rng.randi() % b_mats.size()])

			# Окна (отдельный материал на группу чтобы гасли по очереди)
			if gz <= 2:
				var col_w: Color = Color(1.0, 0.82, 0.48) if rng.randf() > 0.35 else Color(0.62, 0.86, 1.0)
				var wm: StandardMaterial3D = _mat(col_w, 0.3, 0.0, col_w, 1.9)
				windows.append(wm)
				var rows: int = int(bh / 2.6)
				for r in range(1, rows):
					for c in range(-1, 2):
						if rng.randf() > 0.32:
							_box(root, Vector3(bx + float(c) * 1.3, float(r) * 2.4, bz + bd * 0.5 + 0.06), Vector3(0.72, 1.05, 0.08), wm, false)

	# Заводские трубы и дым
	var m_pipe := _mat(Color(0.22, 0.20, 0.20), 0.78, 0.2)
	for px in [-14.0, -11.5, 12.5, 15.0]:
		var ph: float = 20.0 if px < 0 else 24.0
		_box(root, Vector3(px, ph * 0.5, -22.0), Vector3(1.6, ph, 1.6), m_pipe)
		_make_particles(root, Vector3(px, ph + 0.8, -22.0), Color(0.32, 0.34, 0.38), 18, Vector3(0.6, 0.6, 0.6), 2.2, 0.9)

	refs["windows"] = windows


## BG2: Большая лаборатория с кольцом-порталом, пьедесталом, кубом и льдом
static func _build_bg2_lab(root: Node3D, refs: Dictionary) -> void:
	root.add_child(_make_env(Color(0.05, 0.08, 0.12), Color(0.10, 0.14, 0.20), Color(0.05, 0.06, 0.08), Color(0.09, 0.13, 0.18), 0.018, 0.42))
	var m_floor := _mat(Color(0.18, 0.20, 0.24), 0.55, 0.25)
	var m_wall := _mat(Color(0.22, 0.24, 0.28), 0.72, 0.18)
	var m_plat := _mat(Color(0.28, 0.30, 0.34), 0.45, 0.55)
	var m_glass := _mat(Color(0.55, 0.82, 0.95), 0.12, 0.1, Color.BLACK, 0.0, 0.24)
	var m_cable := _mat(Color(0.92, 0.56, 0.14), 0.5, 0.1, Color(0.92, 0.56, 0.14), 0.5)

	_box(root, Vector3(4, -0.5, 0), Vector3(36, 1, 22), m_floor)
	_box(root, Vector3(4, 6, -9), Vector3(36, 13, 1), m_wall)
	_box(root, Vector3(-13, 6, 0), Vector3(1, 13, 22), m_wall)
	_box(root, Vector3(21, 6, 0), Vector3(1, 13, 22), m_wall)

	# Левая платформа + кольцо + пьедестал + железный куб
	_box(root, Vector3(-3.0, 0.35, -3.5), Vector3(8.5, 0.7, 6.5), m_plat)
	refs["portal"] = _make_portal_ring(root, Vector3(-3.0, 4.1, -5.2), 3.0)
	_box(root, Vector3(-3.0, 1.35, -1.5), Vector3(1.1, 1.3, 1.1), m_plat)
	var cube_a := _box(root, Vector3(-3.0, 2.35, -1.5), Vector3(0.75, 0.75, 0.75), _mat(Color(0.74, 0.78, 0.82), 0.28, 0.88))
	refs["cube_a"] = cube_a

	# Правая платформа (куда телепортируется куб)
	_box(root, Vector3(11.5, 0.35, -3.5), Vector3(7.5, 0.7, 6.5), m_plat)
	_box(root, Vector3(11.5, 1.35, -3.5), Vector3(1.1, 1.3, 1.1), m_plat)
	var cube_b := _box(root, Vector3(11.5, 2.35, -3.5), Vector3(0.75, 0.75, 0.75), _mat(Color(0.74, 0.78, 0.82), 0.28, 0.88))
	cube_b.visible = false
	refs["cube_b"] = cube_b

	# Растущие блоки льда вокруг куба B
	var m_ice := _mat(Color(0.58, 0.88, 1.0), 0.16, 0.05, Color(0.45, 0.80, 1.0), 0.65, 0.82)
	var ice_blocks: Array[MeshInstance3D] = []
	for off in [Vector3(-1.2, 0.7, 0.6), Vector3(1.2, 0.9, -0.4), Vector3(0.4, 0.8, 1.2), Vector3(-0.7, 1.1, -1.1), Vector3(1.4, 0.6, 0.9)]:
		var ic := _box(root, Vector3(11.5, 0.5, -3.5) + off, Vector3(0.95, 1.1, 0.95), m_ice)
		ic.scale = Vector3(0.01, 0.01, 0.01)
		ic.visible = false
		ice_blocks.append(ic)
	refs["ice"] = ice_blocks
	var steam := _make_particles(root, Vector3(11.5, 1.6, -3.5), Color(0.86, 0.94, 1.0), 34, Vector3(1.8, 0.8, 1.8), 1.4, 0.35)
	steam.emitting = false
	refs["steam"] = steam

	# Кабели по полу
	_box(root, Vector3(4.0, 0.06, -2.5), Vector3(11.0, 0.12, 0.25), m_cable, false)
	_box(root, Vector3(4.0, 0.06, -1.2), Vector3(11.0, 0.12, 0.25), _mat(Color(0.24, 0.78, 0.96), 0.4, 0.1, Color(0.24, 0.78, 0.96), 0.7), false)

	# Учёные за защитным стеклом
	_box(root, Vector3(-8.5, 2.2, 2.0), Vector3(0.2, 4.4, 7.0), m_glass, false)
	root.add_child(_make_voxel_human(CHAR_REIN, Vector3(-10.2, 0.0, 1.2), 90.0))
	root.add_child(_make_voxel_human(CHAR_TECH, Vector3(-10.4, 0.0, 3.0), 95.0))

	_add_light(root, Vector3(-3, 7.5, 1.0), Color(0.75, 0.88, 1.0), 2.4, 22.0)
	_add_light(root, Vector3(11.5, 7.5, 0.0), Color(0.70, 0.85, 1.0), 2.2, 20.0)


## BG3: Исследовательский отсек (сундуки с пробами, большой экран, профессор Левин)
static func _build_bg3_research(root: Node3D, refs: Dictionary) -> void:
	root.add_child(_make_env(Color(0.06, 0.09, 0.12), Color(0.11, 0.15, 0.20), Color(0.05, 0.06, 0.07), Color(0.10, 0.14, 0.18), 0.015, 0.48))
	_box(root, Vector3(0, -0.5, 0), Vector3(24, 1, 18), _mat(Color(0.20, 0.22, 0.25), 0.65, 0.2))
	_box(root, Vector3(0, 5.0, -6.0), Vector3(24, 11, 1), _mat(Color(0.24, 0.26, 0.29), 0.78))

	# Ряд сундуков с пробами
	var m_chest := _mat(Color(0.42, 0.28, 0.16), 0.78)
	var m_clasp := _mat(Color(0.76, 0.68, 0.42), 0.35, 0.7)
	for i in range(4):
		var cx: float = -6.0 + float(i) * 1.9
		_box(root, Vector3(cx, 0.45, -2.5), Vector3(1.1, 0.9, 0.85), m_chest)
		_box(root, Vector3(cx, 0.55, -2.05), Vector3(0.22, 0.24, 0.08), m_clasp)
		_box(root, Vector3(cx, 1.05, -2.5), Vector3(0.35, 0.35, 0.35), _mat(Color(0.26, 0.84, 0.78), 0.15, 0.1, Color(0.26, 0.84, 0.78), 1.4))

	# Большой экран со строками развёртки
	_box(root, Vector3(2.8, 3.0, -5.3), Vector3(6.8, 3.8, 0.35), _mat(Color(0.10, 0.12, 0.15), 0.4, 0.6))
	var screen_mat := _mat(Color(0.14, 0.62, 0.58), 0.2, 0.0, Color(0.20, 0.82, 0.74), 1.35)
	_box(root, Vector3(2.8, 3.0, -5.08), Vector3(6.2, 3.2, 0.05), screen_mat, false)
	var scan := _box(root, Vector3(2.8, 4.2, -5.02), Vector3(6.1, 0.14, 0.04), _mat(Color(0.78, 1.0, 0.96), 0.1, 0.0, Color(0.78, 1.0, 0.96), 2.4), false)
	refs["scan_line"] = scan

	# Профессор Левин
	root.add_child(_make_voxel_human(CHAR_LEVIN, Vector3(0.5, 0.0, -1.6), -22.0))
	_add_light(root, Vector3(2.8, 4.2, -2.2), Color(0.38, 0.95, 0.86), 2.6, 16.0)
	_add_light(root, Vector3(-3.0, 5.8, 1.5), Color(0.95, 0.88, 0.74), 1.8, 18.0)


## BG4 / BG4b: Зал с кольцом, с 5 людьми или без них
static func _build_bg4_hall(root: Node3D, refs: Dictionary, with_people: bool) -> void:
	root.add_child(_make_env(Color(0.05, 0.07, 0.10), Color(0.10, 0.13, 0.18), Color(0.04, 0.05, 0.06), Color(0.08, 0.11, 0.15), 0.02, 0.38))
	_box(root, Vector3(0, -0.5, 0), Vector3(28, 1, 24), _mat(Color(0.17, 0.19, 0.22), 0.58, 0.25))
	_box(root, Vector3(0, 6, -9), Vector3(28, 13, 1), _mat(Color(0.20, 0.22, 0.25), 0.76))
	_box(root, Vector3(0, 0.35, -4.5), Vector3(11, 0.7, 7), _mat(Color(0.26, 0.28, 0.32), 0.48, 0.55))

	# Опоры и лампы
	for px in [-7.0, 7.0]:
		_box(root, Vector3(px, 5.0, -4.0), Vector3(1.1, 10.0, 1.1), _mat(Color(0.18, 0.20, 0.23), 0.7))
		_box(root, Vector3(px, 8.2, -3.3), Vector3(0.8, 0.4, 0.2), _mat(Color(1.0, 0.9, 0.7), 0.2, 0.0, Color(1.0, 0.9, 0.7), 1.8), false)

	refs["portal"] = _make_portal_ring(root, Vector3(0.0, 4.1, -5.6), 3.1)
	var hall_light := _add_light(root, Vector3(0.0, 7.8, 1.5), Color(0.82, 0.90, 1.0), 2.4, 24.0)
	refs["hall_light"] = hall_light

	if with_people:
		var squad: Array[Node3D] = []
		squad.append(_make_voxel_human(CHAR_VOLSKAYA, Vector3(-1.1, 0.7, -2.5), 0.0))
		squad.append(_make_voxel_human(CHAR_REIN, Vector3(1.1, 0.7, -2.5), 0.0))
		squad.append(_make_voxel_human(CHAR_SOLDIER, Vector3(-2.8, 0.7, -2.8), 10.0, true))
		squad.append(_make_voxel_human(CHAR_SOLDIER, Vector3(2.8, 0.7, -2.8), -10.0, true))
		squad.append(_make_voxel_human(CHAR_SOLDIER, Vector3(0.0, 0.7, -3.4), 0.0, true))
		for p in squad:
			root.add_child(p)
		refs["squad"] = squad


## BG5: Пульт управления с видом на кольцо, красная аварийная лампа, дежурные
static func _build_bg5_control(root: Node3D, refs: Dictionary) -> void:
	root.add_child(_make_env(Color(0.04, 0.05, 0.07), Color(0.08, 0.08, 0.11), Color(0.03, 0.03, 0.04), Color(0.07, 0.06, 0.08), 0.022, 0.30))
	_box(root, Vector3(0, -0.5, 0), Vector3(22, 1, 18), _mat(Color(0.14, 0.15, 0.17), 0.75))
	# Пульт
	_box(root, Vector3(0, 0.95, 1.0), Vector3(8.5, 1.1, 1.8), _mat(Color(0.20, 0.22, 0.24), 0.55, 0.5))
	# Рация и кнопки на пульте
	_box(root, Vector3(-0.8, 1.65, 1.1), Vector3(0.42, 0.35, 0.28), _mat(Color(0.14, 0.16, 0.14), 0.6))
	_box(root, Vector3(0.5, 1.56, 1.1), Vector3(1.8, 0.10, 0.7), _mat(Color(0.22, 0.85, 0.62), 0.2, 0.0, Color(0.22, 0.85, 0.62), 1.4), false)

	# Окно в зал с кольцом
	refs["portal"] = _make_portal_ring(root, Vector3(0.0, 3.6, -6.8), 2.8)
	_box(root, Vector3(0, 2.5, -2.5), Vector3(12, 5.0, 0.15), _mat(Color(0.45, 0.65, 0.80), 0.15, 0.1, Color.BLACK, 0.0, 0.2), false)

	# Дежурные
	root.add_child(_make_voxel_human(CHAR_TECH, Vector3(-2.1, 0.0, 2.4), 180.0))
	root.add_child(_make_voxel_human(CHAR_TECH, Vector3(2.0, 0.0, 2.4), 170.0))

	# Обычный свет и красная аварийная лампа
	refs["normal_light"] = _add_light(root, Vector3(0, 5.2, 1.5), Color(0.86, 0.92, 1.0), 2.1, 18.0)
	refs["red_light"] = _add_light(root, Vector3(0, 4.4, 0.2), Color(1.0, 0.14, 0.12), 0.0, 18.0)
	refs["red_lamp"] = _box(root, Vector3(0, 4.6, 0.0), Vector3(0.45, 0.45, 0.45), _mat(Color(1.0, 0.15, 0.12), 0.2, 0.0, Color(1.0, 0.15, 0.12), 0.2), false)


## BG6: Комната совещаний (длинный стол, подвесные лампы, Левин, военный, учёные)
static func _build_bg6_meeting(root: Node3D, refs: Dictionary) -> void:
	root.add_child(_make_env(Color(0.04, 0.05, 0.06), Color(0.08, 0.08, 0.09), Color(0.03, 0.03, 0.04), Color(0.06, 0.06, 0.08), 0.018, 0.28))
	_box(root, Vector3(0, -0.5, 0), Vector3(22, 1, 18), _mat(Color(0.16, 0.15, 0.14), 0.8))
	_box(root, Vector3(0, 4.5, -5.5), Vector3(22, 10, 1), _mat(Color(0.20, 0.19, 0.18), 0.85))
	# Длинный стол
	_box(root, Vector3(0, 0.95, 0), Vector3(8.0, 0.22, 2.8), _mat(Color(0.32, 0.21, 0.13), 0.62))
	_box(root, Vector3(-3.2, 0.45, 0), Vector3(0.4, 0.9, 2.2), _mat(Color(0.20, 0.14, 0.10), 0.78))
	_box(root, Vector3(3.2, 0.45, 0), Vector3(0.4, 0.9, 2.2), _mat(Color(0.20, 0.14, 0.10), 0.78))

	# Подвесные лампы
	var lamps: Array[Node3D] = []
	for lx in [-2.0, 2.0]:
		var pivot: Node3D = Node3D.new()
		pivot.position = Vector3(lx, 4.8, 0.0)
		root.add_child(pivot)
		_box(pivot, Vector3(0, -1.0, 0), Vector3(0.08, 2.0, 0.08), _mat(Color(0.12, 0.12, 0.12), 0.5))
		_box(pivot, Vector3(0, -2.0, 0), Vector3(0.95, 0.25, 0.55), _mat(Color(1.0, 0.88, 0.64), 0.2, 0.0, Color(1.0, 0.86, 0.58), 2.2), false)
		_add_light(pivot, Vector3(0, -2.2, 0), Color(1.0, 0.86, 0.60), 2.4, 14.0)
		lamps.append(pivot)
	refs["lamps"] = lamps

	# Спорящие персонажи
	root.add_child(_make_voxel_human(CHAR_LEVIN, Vector3(-2.6, 0.0, -1.6), 25.0))
	root.add_child(_make_voxel_human(CHAR_GENERAL, Vector3(2.6, 0.0, -1.6), -25.0))
	root.add_child(_make_voxel_human(CHAR_TECH, Vector3(-0.6, 0.0, -1.9), 0.0))
	root.add_child(_make_voxel_human(CHAR_TECH, Vector3(0.9, 0.0, -1.9), -8.0))


## BG7a: Комната сборов (стол со снаряжением, стеллажи, Саирес)
static func _build_bg7a_prep(root: Node3D, refs: Dictionary) -> void:
	root.add_child(_make_env(Color(0.05, 0.06, 0.08), Color(0.10, 0.11, 0.14), Color(0.04, 0.04, 0.05), Color(0.08, 0.09, 0.11), 0.016, 0.38))
	_box(root, Vector3(0, -0.5, 0), Vector3(18, 1, 14), _mat(Color(0.18, 0.19, 0.20), 0.78))
	_box(root, Vector3(0, 4.0, -4.5), Vector3(18, 9, 1), _mat(Color(0.22, 0.22, 0.24), 0.82))
	# Стеллажи
	for sx in [-4.5, 4.5]:
		_box(root, Vector3(sx, 1.8, -3.5), Vector3(2.6, 3.6, 0.8), _mat(Color(0.24, 0.25, 0.27), 0.65, 0.45))
	# Стол со снаряжением
	_box(root, Vector3(0, 0.9, -1.0), Vector3(4.6, 0.18, 1.8), _mat(Color(0.30, 0.24, 0.18), 0.72))
	_box(root, Vector3(-1.4, 1.12, -1.0), Vector3(0.75, 0.22, 0.55), _mat(Color(0.22, 0.26, 0.20), 0.8)) # Броня
	_box(root, Vector3(-0.3, 1.10, -1.0), Vector3(0.85, 0.16, 0.22), _mat(Color(0.14, 0.14, 0.16), 0.4, 0.8)) # MP5
	_box(root, Vector3(0.8, 1.12, -1.0), Vector3(0.38, 0.26, 0.32), _mat(Color(0.82, 0.18, 0.18), 0.55)) # Аптечка
	_box(root, Vector3(1.6, 1.12, -1.0), Vector3(0.55, 0.22, 0.45), _mat(Color(0.42, 0.36, 0.22), 0.78)) # Сухпайки

	root.add_child(_make_voxel_human(CHAR_SAIRES, Vector3(0.0, 0.0, -2.6), 0.0))
	_add_light(root, Vector3(0, 4.6, 0.5), Color(0.95, 0.88, 0.74), 2.5, 16.0)


## BG7c: Саирес у кольца перед переходом
static func _build_bg7c_saires_ring(root: Node3D, refs: Dictionary) -> void:
	_build_bg4_hall(root, refs, false)
	var saires := _make_voxel_human(CHAR_SAIRES, Vector3(0.0, 0.7, -2.6), 180.0)
	root.add_child(saires)
	refs["saires"] = saires


## BG7b: Чужой мир (Саирес спиной, странные растения, парящие скалы, 2 луны)
static func _build_bg7b_alien(root: Node3D, refs: Dictionary) -> void:
	root.add_child(_make_env(Color(0.07, 0.11, 0.22), Color(0.26, 0.34, 0.42), Color(0.08, 0.12, 0.14), Color(0.20, 0.30, 0.38), 0.014, 0.58))
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-24.0, -35.0, 0.0)
	sun.light_color = Color(0.86, 0.94, 1.0)
	sun.light_energy = 1.65
	root.add_child(sun)

	# Холмистая чужая земля
	var m_ground := _mat(Color(0.18, 0.28, 0.26), 0.88)
	var m_rock := _mat(Color(0.26, 0.24, 0.30), 0.84)
	_box(root, Vector3(0, -1.0, -14), Vector3(90, 2, 70), m_ground)
	for gx in range(-6, 7):
		var h: float = 0.8 + absf(sin(float(gx) * 0.9)) * 3.2
		_box(root, Vector3(float(gx) * 4.5, h * 0.5, -18.0 - absf(float(gx)) * 1.4), Vector3(5.0, h, 5.0), m_rock)

	# Странные биолюминесцентные растения
	var m_stem := _mat(Color(0.16, 0.34, 0.36), 0.78)
	var m_glow := _mat(Color(0.32, 0.95, 0.82), 0.25, 0.0, Color(0.28, 0.95, 0.82), 1.9)
	for p in [Vector3(-3.8, 0, -5.5), Vector3(4.2, 0, -6.5), Vector3(-6.2, 0, -11.0), Vector3(6.8, 0, -12.0)]:
		_box(root, p + Vector3(0, 1.2, 0), Vector3(0.45, 2.4, 0.45), m_stem)
		_box(root, p + Vector3(0, 2.7, 0), Vector3(1.4, 0.75, 1.4), m_glow)

	# Парящие скалы
	var float_rocks: Array[Node3D] = []
	for fp in [Vector3(-9.5, 11.5, -24.0), Vector3(8.5, 13.5, -28.0), Vector3(0.5, 16.0, -34.0)]:
		var rn: Node3D = Node3D.new()
		rn.position = fp
		root.add_child(rn)
		_box(rn, Vector3.ZERO, Vector3(5.2, 2.6, 4.6), m_rock)
		_box(rn, Vector3(0, -1.8, 0), Vector3(3.0, 1.8, 2.6), m_rock)
		_box(rn, Vector3(0, 1.5, 0), Vector3(4.8, 0.6, 4.2), m_ground)
		float_rocks.append(rn)
	refs["float_rocks"] = float_rocks

	# Две луны в небе
	var moon1: MeshInstance3D = MeshInstance3D.new()
	var sp1: SphereMesh = SphereMesh.new()
	sp1.radius = 4.2
	sp1.height = 8.4
	moon1.mesh = sp1
	moon1.material_override = _mat(Color(0.92, 0.94, 0.98), 0.6, 0.0, Color(0.84, 0.90, 1.0), 1.4)
	moon1.position = Vector3(-11.0, 22.0, -48.0)
	root.add_child(moon1)

	var moon2: MeshInstance3D = MeshInstance3D.new()
	var sp2: SphereMesh = SphereMesh.new()
	sp2.radius = 2.3
	sp2.height = 4.6
	moon2.mesh = sp2
	moon2.material_override = _mat(Color(0.96, 0.78, 0.64), 0.6, 0.0, Color(0.96, 0.74, 0.56), 1.35)
	moon2.position = Vector3(12.5, 25.0, -52.0)
	root.add_child(moon2)

	# Саирес на переднем плане спиной к камере
	root.add_child(_make_voxel_human(CHAR_SAIRES, Vector3(0.0, 0.0, -2.0), 180.0))
