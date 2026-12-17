extends Node3D
class_name CityWorld

signal wanted_changed(stars: int, evading: bool)

@onready var jason: JasonController = $Jason
@onready var hud: CanvasLayer = get_node_or_null("HUD")

var _wanted := 0
var _evade_timer := 0.0
var _evading := false
var _cop_spawn_timer := 8.0
var _amb_audio: AudioStreamPlayer = null

var _cops: Array[PoliceOfficer] = []
var _peds: Array[PedestrianNPC] = []
var _police_cars: Array[PoliceCar] = []
var _parked_car: GTAVehicle = null

# Cached shared materials for ultra-low draw calls on iPhone 11
var _mat_asphalt: StandardMaterial3D
var _mat_sidewalk: StandardMaterial3D
var _mat_curb: StandardMaterial3D
var _mat_line_yellow: StandardMaterial3D
var _mat_line_white: StandardMaterial3D
var _mat_grass: StandardMaterial3D
var _mat_plaza: StandardMaterial3D
var _mat_metal_dark: StandardMaterial3D
var _mat_bench_wood: StandardMaterial3D
var _mat_red_hydrant: StandardMaterial3D

# Extracted building prototypes from new_york_buildings.glb
var _bldg_protos: Dictionary = {}

# Exact world-space centers & Y-mins of nodes in new_york_buildings.glb
const BLDG_INFO := {
	"b1_0":                {"cx":  0.00, "cz": -4.71, "min_y":  0.01, "sx": 0.39, "sy": 1.33, "sz": 0.39},
	"b2_1":                {"cx":  0.00, "cz": -5.90, "min_y":  0.00, "sx": 0.58, "sy": 1.09, "sz": 1.00},
	"b3_2":                {"cx":  0.00, "cz": -7.19, "min_y": -0.01, "sx": 0.43, "sy": 1.23, "sz": 0.67},
	"b4_3":                {"cx":  0.00, "cz": -3.64, "min_y":  0.00, "sx": 0.49, "sy": 1.79, "sz": 0.99},
	"b5_4":                {"cx":  0.00, "cz": -8.54, "min_y":  0.00, "sx": 0.47, "sy": 1.11, "sz": 1.31},
	"b6_5":                {"cx":  0.00, "cz": -2.10, "min_y":  0.01, "sx": 0.78, "sy": 1.83, "sz": 1.11},
	"g1_8":                {"cx": -2.54, "cz": -0.03, "min_y":  0.01, "sx": 0.56, "sy": 3.20, "sz": 0.56},
	"g2_9":                {"cx": -3.89, "cz": -0.02, "min_y": -0.01, "sx": 0.57, "sy": 4.16, "sz": 0.58},
	"g3_10":               {"cx": -5.21, "cz": -0.03, "min_y":  0.02, "sx": 0.62, "sy": 3.66, "sz": 0.62},
	"g4_11":               {"cx": -6.58, "cz": -0.03, "min_y":  0.02, "sx": 0.78, "sy": 2.00, "sz": 0.78},
	"g5_12":               {"cx": -8.20, "cz": -0.03, "min_y":  0.01, "sx": 0.89, "sy": 2.81, "sz": 0.59},
	"g6_13":               {"cx": -9.66, "cz": -0.06, "min_y": -0.01, "sx": 0.57, "sy": 3.53, "sz": 0.62},
	"emp_state._final_14": {"cx": -0.14, "cz":  3.05, "min_y":  0.00, "sx": 0.73, "sy": 4.76, "sz": 0.73},
	"metlife_15":          {"cx": -0.05, "cz":  5.19, "min_y": -0.01, "sx": 0.83, "sy": 2.99, "sz": 2.00},
	"tower_one_16":        {"cx": -0.23, "cz":  0.76, "min_y":  0.01, "sx": 0.79, "sy": 5.27, "sz": 2.78},
	"christler_17":        {"cx":  0.00, "cz":  7.27, "min_y":  0.01, "sx": 0.59, "sy": 4.25, "sz": 0.61},
	"woolworth_18":        {"cx":  0.00, "cz":  8.59, "min_y":  0.03, "sx": 0.58, "sy": 3.58, "sz": 0.58},
	"new_york_times_19":   {"cx":  0.00, "cz": 10.18, "min_y":  0.00, "sx": 0.47, "sy": 4.32, "sz": 0.81},
	"flatiron_20":         {"cx": -0.45, "cz": 11.93, "min_y":  0.00, "sx": 0.90, "sy": 1.65, "sz": 1.87},
}

const HOME_DOOR_POS := Vector3(-12.2, 0.0, 14.5)

func _ready() -> void:
	GameSettings.set_stage("CityWorld:_ready_start")
	Engine.max_fps = 60
	_init_shared_materials()
	_setup_sunny_atmosphere()
	_build_streets_and_sidewalks()
	_build_central_park_plaza()
	_load_and_place_nyc_buildings()
	_place_animated_trees()
	_place_street_props()
	_build_world_boundaries()
	_setup_return_door()
	_spawn_drivable_car()
	_spawn_pedestrians()
	_spawn_police_patrols()
	_setup_ambient_audio()

	if jason:
		jason.equip_weapon(2) # Start with Pistol ready
		jason.ammo_mag = 15
		jason.ammo_reserve = 120
		jason.emit_signal("ammo_updated", jason.ammo_mag, jason.ammo_reserve, jason.weapon_id)
		if jason.has_signal("weapon_fired"):
			jason.weapon_fired.connect(_on_player_fired)
		jason.player_wasted.connect(_on_player_wasted)
		if jason.has_signal("door_requested"):
			jason.door_requested.connect(_on_return_door_used)

	if hud and hud.has_method("show_area_banner"):
		hud.show_area_banner("МАНХЭТТЕН • НЬЮ-ЙОРК", "ОТКРЫТЫЙ МИР • СОЛНЕЧНЫЙ ДЕНЬ")

	GameSettings.set_stage("CityWorld:_ready_done")

func _init_shared_materials() -> void:
	_mat_asphalt = StandardMaterial3D.new()
	_mat_asphalt.albedo_color = Color(0.19, 0.20, 0.22)
	_mat_asphalt.roughness = 0.90

	_mat_sidewalk = StandardMaterial3D.new()
	_mat_sidewalk.albedo_color = Color(0.68, 0.67, 0.64)
	_mat_sidewalk.roughness = 0.86

	_mat_curb = StandardMaterial3D.new()
	_mat_curb.albedo_color = Color(0.55, 0.54, 0.52)
	_mat_curb.roughness = 0.88

	_mat_line_yellow = StandardMaterial3D.new()
	_mat_line_yellow.albedo_color = Color(0.95, 0.78, 0.16)
	_mat_line_yellow.roughness = 0.65

	_mat_line_white = StandardMaterial3D.new()
	_mat_line_white.albedo_color = Color(0.93, 0.93, 0.92)
	_mat_line_white.roughness = 0.70

	_mat_grass = StandardMaterial3D.new()
	_mat_grass.albedo_color = Color(0.24, 0.48, 0.20)
	_mat_grass.roughness = 0.95

	_mat_plaza = StandardMaterial3D.new()
	_mat_plaza.albedo_color = Color(0.76, 0.73, 0.67)
	_mat_plaza.roughness = 0.82

	_mat_metal_dark = StandardMaterial3D.new()
	_mat_metal_dark.albedo_color = Color(0.18, 0.20, 0.23)
	_mat_metal_dark.metallic = 0.65
	_mat_metal_dark.roughness = 0.42

	_mat_bench_wood = StandardMaterial3D.new()
	_mat_bench_wood.albedo_color = Color(0.42, 0.26, 0.14)
	_mat_bench_wood.roughness = 0.80

	_mat_red_hydrant = StandardMaterial3D.new()
	_mat_red_hydrant.albedo_color = Color(0.78, 0.14, 0.12)
	_mat_red_hydrant.roughness = 0.45

func _setup_sunny_atmosphere() -> void:
	var we: WorldEnvironment = get_node_or_null("WorldEnvironment")
	if we and we.environment:
		var env: Environment = we.environment
		var sky_mat := ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color(0.18, 0.48, 0.90)
		sky_mat.sky_horizon_color = Color(0.75, 0.87, 0.98)
		sky_mat.ground_bottom_color = Color(0.42, 0.46, 0.50)
		sky_mat.ground_horizon_color = Color(0.72, 0.82, 0.92)
		sky_mat.sun_angle_max = 12.0
		sky_mat.sun_curve = 0.08
		var sky := Sky.new()
		sky.sky_material = sky_mat
		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_energy = 0.92
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_exposure = 1.04
		env.glow_enabled = false
		env.fog_enabled = true
		env.fog_light_color = Color(0.78, 0.88, 0.98)
		env.fog_density = 0.0028
		env.fog_sky_affect = 0.28

	var sun: DirectionalLight3D = get_node_or_null("SunLight")
	if sun:
		sun.light_color = Color(1.0, 0.95, 0.86)
		sun.light_energy = 1.48
		sun.shadow_enabled = true
		sun.directional_shadow_max_distance = 72.0
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_blend_splits = false

func _add_box_visual(pos: Vector3, sz: Vector3, mat: Material, with_col: bool = false, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	(parent if parent else self).add_child(mi)
	if with_col:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = sz
		cs.shape = sh
		sb.add_child(cs)
		mi.add_child(sb)
	return mi

func _build_streets_and_sidewalks() -> void:
	# Wide solid asphalt base covering entire Manhattan grid
	_add_box_visual(Vector3(0.0, -0.25, 0.0), Vector3(240.0, 0.5, 240.0), _mat_asphalt, true)

	# 4 quadrant sidewalk pads (slightly raised above asphalt, low curb feel)
	var block_coords := [
		Vector2(-32.0, -24.0), # NW (with park corner)
		Vector2( 32.0, -24.0), # NE
		Vector2(-32.0,  24.0), # SW
		Vector2( 32.0,  24.0), # SE
	]
	for bc in block_coords:
		_add_box_visual(Vector3(bc.x, 0.05, bc.y), Vector3(50.0, 0.10, 36.0), _mat_sidewalk, true)

	# Outer sidewalks framing the north/south/east/west perimeter
	_add_box_visual(Vector3(0.0, 0.05, -72.0), Vector3(130.0, 0.10, 32.0), _mat_sidewalk, false)
	_add_box_visual(Vector3(0.0, 0.05,  72.0), Vector3(130.0, 0.10, 32.0), _mat_sidewalk, false)
	_add_box_visual(Vector3(-84.0, 0.05, 0.0), Vector3(36.0, 0.10, 176.0), _mat_sidewalk, false)
	_add_box_visual(Vector3( 84.0, 0.05, 0.0), Vector3(36.0, 0.10, 176.0), _mat_sidewalk, false)

	# Yellow dashed centerlines along main North-South Avenue (X = 0)
	for z in range(-52, 54, 6):
		if abs(z) < 7 or abs(abs(z) - 48) < 6:
			continue
		_add_box_visual(Vector3(0.0, 0.015, float(z)), Vector3(0.24, 0.02, 3.0), _mat_line_yellow)

	# Yellow dashed centerlines along Cross Street (Z = 0)
	for x in range(-56, 58, 6):
		if abs(x) < 8:
			continue
		_add_box_visual(Vector3(float(x), 0.015, 0.0), Vector3(3.0, 0.02, 0.24), _mat_line_yellow)

	# Crisp white zebra crosswalks around main intersection (0, 0)
	for i in range(-5, 6):
		var off := float(i) * 1.15
		_add_box_visual(Vector3(off, 0.016, -7.8), Vector3(0.55, 0.02, 2.8), _mat_line_white)
		_add_box_visual(Vector3(off, 0.016,  7.8), Vector3(0.55, 0.02, 2.8), _mat_line_white)
		if abs(off) < 5.0:
			_add_box_visual(Vector3(-8.8, 0.016, off), Vector3(2.8, 0.02, 0.55), _mat_line_white)
			_add_box_visual(Vector3( 8.8, 0.016, off), Vector3(2.8, 0.02, 0.55), _mat_line_white)

func _build_central_park_plaza() -> void:
	# Sunny Midtown park lawn & stone promenade on the NW corner facing 5th Ave
	_add_box_visual(Vector3(-22.5, 0.11, -18.5), Vector3(24.0, 0.04, 19.0), _mat_plaza, false)
	_add_box_visual(Vector3(-22.5, 0.135, -18.5), Vector3(20.0, 0.04, 14.5), _mat_grass, false)
	# Cross walkway through grass
	_add_box_visual(Vector3(-22.5, 0.145, -18.5), Vector3(3.2, 0.04, 15.0), _mat_plaza, false)
	_add_box_visual(Vector3(-22.5, 0.145, -18.5), Vector3(20.5, 0.04, 3.0), _mat_plaza, false)

	# Park benches along the plaza
	var benches := [
		[Vector3(-14.5, 0.42, -13.0), 0.0],
		[Vector3(-14.5, 0.42, -24.0), 0.0],
		[Vector3(-29.5, 0.42, -13.0), 0.0],
		[Vector3(-19.5, 0.42, -10.8), 90.0],
	]
	for b in benches:
		var holder := Node3D.new()
		holder.position = b[0]
		holder.rotation_degrees.y = b[1]
		add_child(holder)
		_add_box_visual(Vector3.ZERO, Vector3(0.55, 0.10, 1.9), _mat_bench_wood, true, holder)
		_add_box_visual(Vector3(-0.22, 0.28, 0.0), Vector3(0.08, 0.46, 1.9), _mat_bench_wood, false, holder)
		_add_box_visual(Vector3(0.22, -0.18, 0.80), Vector3(0.45, 0.36, 0.08), _mat_metal_dark, false, holder)
		_add_box_visual(Vector3(0.22, -0.18, -0.80), Vector3(0.45, 0.36, 0.08), _mat_metal_dark, false, holder)

func _load_and_place_nyc_buildings() -> void:
	var scene: PackedScene = load("res://assets/models/new_york_buildings.glb")
	if scene == null:
		push_warning("new_york_buildings.glb not found")
		return
	var raw_root := scene.instantiate()
	# Extract each building subtree as a reusable prototype
	for bname in BLDG_INFO.keys():
		var nd := raw_root.find_child(bname, true, false)
		if nd:
			nd.get_parent().remove_child(nd)
			_bldg_protos[bname] = nd
	raw_root.queue_free()

	# Core playable city blocks: [name, pos_xz, scale, rot_y_deg, has_collider]
	var placements := [
		# NW Block (behind park plaza)
		["emp_state._final_14", Vector2(-39.0, -29.0), 22.0,   0.0, true],
		["b4_3",                Vector2(-24.0, -34.0), 17.5,  90.0, true],
		["g2_9",                Vector2(-44.0, -14.0), 18.0,   0.0, true],
		["b1_0",                Vector2(-15.5, -34.0), 18.0,   0.0, true],

		# NE Block (Chrysler & Midtown East glass towers)
		["christler_17",        Vector2( 22.0, -22.0), 21.0,   0.0, true],
		["g1_8",                Vector2( 16.0, -13.5), 16.5,   0.0, true],
		["b6_5",                Vector2( 36.0, -15.0), 16.5,  90.0, true],
		["g5_12",               Vector2( 36.0, -32.0), 18.0,   0.0, true],
		["b2_1",                Vector2( 17.0, -34.0), 15.0,  90.0, true],

		# SW Block (MetLife & Flatiron)
		["flatiron_20",         Vector2(-16.5,  15.5), 10.5,  18.0, true],
		["metlife_15",          Vector2(-38.0,  22.0), 15.5,  90.0, true],
		["g3_10",               Vector2(-24.0,  31.0), 17.0,   0.0, true],
		["b3_2",                Vector2(-42.0,  34.0), 16.5,   0.0, true],

		# SE Block (One WTC, NYT, Woolworth)
		["tower_one_16",        Vector2( 29.0,  24.0), 16.5,   0.0, true],
		["woolworth_18",        Vector2( 16.5,  14.5), 17.5,   0.0, true],
		["new_york_times_19",   Vector2( 16.5,  31.0), 16.0,  90.0, true],
		["g4_11",               Vector2( 42.0,  15.0), 17.0,   0.0, true],
		["g6_13",               Vector2( 42.0,  33.0), 16.5,   0.0, true],
		["b5_4",                Vector2( 29.0,  35.5), 13.5,  90.0, true],

		# Outer Skyline Backdrop (ultra low-poly 5k total tris — zero physics cost)
		["g2_9",                Vector2(-20.0, -68.0), 22.0,   0.0, false],
		["g3_10",               Vector2( 22.0, -68.0), 23.0,  90.0, false],
		["g1_8",                Vector2(  0.0, -76.0), 26.0,   0.0, false],
		["g5_12",               Vector2(-52.0, -68.0), 21.0,  90.0, false],
		["g6_13",               Vector2( 52.0, -68.0), 22.0,   0.0, false],
		["g4_11",               Vector2(-22.0,  68.0), 20.0,   0.0, false],
		["g2_9",                Vector2( 22.0,  68.0), 21.0,   0.0, false],
		["emp_state._final_14", Vector2(  0.0,  78.0), 24.0,  90.0, false],
		["g1_8",                Vector2(-76.0, -18.0), 22.0,   0.0, false],
		["christler_17",        Vector2(-76.0,  18.0), 22.0,  90.0, false],
		["g3_10",               Vector2( 76.0, -18.0), 23.0,  90.0, false],
		["g5_12",               Vector2( 76.0,  18.0), 21.0,   0.0, false],
	]

	for p in placements:
		_place_building(p[0], p[1], p[2], p[3], p[4])

func _place_building(bname: String, pos_xz: Vector2, sc: float, rot_y_deg: float, with_col: bool) -> void:
	if not _bldg_protos.has(bname):
		return
	var info: Dictionary = BLDG_INFO[bname]
	var holder := Node3D.new()
	holder.position = Vector3(pos_xz.x, 0.0, pos_xz.y)
	holder.rotation_degrees.y = rot_y_deg
	add_child(holder)

	var inst: Node3D = _bldg_protos[bname].duplicate()
	inst.scale = Vector3.ONE * sc
	inst.position = Vector3(
		-info["cx"] * sc,
		-info["min_y"] * sc,
		-info["cz"] * sc
	)
	holder.add_child(inst)

	if with_col:
		var bw: float = maxf(2.0, info["sx"] * sc * 0.92)
		var bh: float = maxf(6.0, info["sy"] * sc)
		var bd: float = maxf(2.0, info["sz"] * sc * 0.92)
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(bw, bh, bd)
		cs.shape = sh
		cs.position = Vector3(0.0, bh * 0.5, 0.0)
		sb.add_child(cs)
		holder.add_child(sb)

func _place_animated_trees() -> void:
	var tree_scene: PackedScene = load("res://assets/models/tree_animate.glb")
	if tree_scene == null:
		push_warning("tree_animate.glb not found")
		return

	# tree_animate.glb is a row of 3 trees spanning X ~ -187..+27 (height ~75).
	# Scale 0.125 -> ~9.4 m tall trees spaced ~9 m apart!
	var tree_rows := [
		[Vector3(-22.5, 0.14, -13.0),  0.0, 0.115, 0.92],
		[Vector3(-22.5, 0.14, -24.5), 180.0, 0.120, 1.05],
		[Vector3( 10.8, 0.08, -22.0),  90.0, 0.105, 0.88],
	]

	for tr in tree_rows:
		var holder := Node3D.new()
		holder.position = tr[0]
		holder.rotation_degrees.y = tr[1]
		add_child(holder)

		var inst := tree_scene.instantiate()
		var sc: float = tr[2]
		inst.scale = Vector3.ONE * sc
		# Center row horizontally around origin
		inst.position = Vector3(80.0 * sc, 0.0, 0.0)
		holder.add_child(inst)

		var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false)
		if ap:
			var list := ap.get_animation_list()
			if list.size() > 0:
				var anim_name := list[0]
				var anim := ap.get_animation(anim_name)
				if anim:
					anim.loop_mode = Animation.LOOP_LINEAR
				ap.speed_scale = tr[3]
				ap.play(anim_name)

func _place_street_props() -> void:
	# NYC streetlights along main avenue (no OmniLight per pole for crisp sunny 60 FPS!)
	var lamp_positions := [
		Vector3(-7.6, 0.08, -14.0), Vector3(7.6, 0.08, -14.0),
		Vector3(-7.6, 0.08, -32.0), Vector3(7.6, 0.08, -32.0),
		Vector3(-7.6, 0.08,  14.0), Vector3(7.6, 0.08,  14.0),
		Vector3(-7.6, 0.08,  32.0), Vector3(7.6, 0.08,  32.0),
	]
	for lp in lamp_positions:
		var pole := _add_box_visual(lp + Vector3(0.0, 2.75, 0.0), Vector3(0.14, 5.5, 0.14), _mat_metal_dark, true)
		pole.visibility_range_end = 85.0
		var arm_dir := 1.0 if lp.x < 0.0 else -1.0
		var arm := _add_box_visual(lp + Vector3(arm_dir * 0.75, 5.35, 0.0), Vector3(1.5, 0.10, 0.14), _mat_metal_dark)
		arm.visibility_range_end = 85.0

	# Classic red NYC fire hydrants near crosswalk corners
	var hydrants := [
		Vector3(-8.4, 0.42, -9.8),
		Vector3( 8.4, 0.42, -9.8),
		Vector3(-8.4, 0.42,  9.8),
		Vector3( 8.4, 0.42,  9.8),
	]
	for hp in hydrants:
		var hy := _add_box_visual(hp, Vector3(0.28, 0.68, 0.28), _mat_red_hydrant, true)
		hy.visibility_range_end = 60.0

func _build_world_boundaries() -> void:
	var walls := [
		[Vector3(  0.0, 3.0, -56.0), Vector3(120.0, 6.0, 1.0)],
		[Vector3(  0.0, 3.0,  56.0), Vector3(120.0, 6.0, 1.0)],
		[Vector3(-56.0, 3.0,   0.0), Vector3(1.0, 6.0, 120.0)],
		[Vector3( 56.0, 3.0,   0.0), Vector3(1.0, 6.0, 120.0)],
	]
	for w in walls:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = w[1]
		cs.shape = sh
		cs.position = w[0]
		sb.add_child(cs)
		add_child(sb)

func _setup_return_door() -> void:
	var ring := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.68
	cyl.bottom_radius = 0.68
	cyl.height = 0.05
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.294, 0.639, 0.890, 0.88)
	mat.emission_enabled = true
	mat.emission = Color(0.294, 0.639, 0.890, 1.0)
	mat.emission_energy_multiplier = 2.0
	cyl.material = mat
	ring.mesh = cyl
	ring.position = HOME_DOOR_POS + Vector3(0.0, 0.12, 0.0)
	add_child(ring)

	if jason:
		jason.set_door_portal(HOME_DOOR_POS, "В ДОМ", "res://scenes/LivingRoom.tscn")

func _on_return_door_used(target_scene: String) -> void:
	GameSettings.next_scene_path = target_scene
	get_tree().change_scene_to_file("res://scenes/LoadingScreen.tscn")

func _spawn_drivable_car() -> void:
	_parked_car = GTAVehicle.new()
	_parked_car.position = Vector3(-3.8, 0.06, 17.5)
	_parked_car.rotation_degrees.y = 0.0
	add_child(_parked_car)

func _spawn_pedestrians() -> void:
	var ped_spots := [
		Vector3(-9.5, 0.12,  -4.0),
		Vector3(-9.5, 0.12, -20.0),
		Vector3(-14.0, 0.12, -16.0),
		Vector3(-22.0, 0.12, -10.5),
		Vector3( 9.5, 0.12, -12.0),
		Vector3( 9.5, 0.12, -28.0),
		Vector3( 9.5, 0.12,  14.0),
		Vector3( 9.5, 0.12,  30.0),
		Vector3(-9.5, 0.12,  26.0),
		Vector3(-24.0, 0.12,  8.5),
		Vector3( 24.0, 0.12,  8.5),
		Vector3( 24.0, 0.12, -8.5),
		Vector3(-28.0, 0.12, -21.0),
		Vector3( 14.0, 0.12, -26.0),
	]
	for sp in ped_spots:
		var ped := PedestrianNPC.new()
		ped.position = sp
		ped.died.connect(_on_ped_died)
		add_child(ped)
		_peds.append(ped)

func _spawn_police_patrols() -> void:
	var cop_spots := [
		[Vector3( 9.6, 0.12, -16.0), false],
		[Vector3(-9.8, 0.12, -12.0), true],
		[Vector3( 9.6, 0.12,  22.0), true],
		[Vector3(-22.0, 0.12,  8.5), false],
	]
	for cs in cop_spots:
		var cop := PoliceOfficer.new()
		cop.is_female = cs[1]
		cop.position = cs[0]
		cop.target_player = jason
		cop.stand_down = true
		cop.died.connect(_on_cop_died)
		add_child(cop)
		_cops.append(cop)

	# One active patrol cruiser stationed up 5th Ave
	var pcar := PoliceCar.new()
	pcar.position = Vector3(3.6, 0.06, -24.0)
	pcar.target_pos = Vector3(3.6, 0.06, -12.0)
	pcar.target_player = jason
	pcar.turn_off_siren()
	add_child(pcar)
	_police_cars.append(pcar)

func _setup_ambient_audio() -> void:
	var stream := load("res://assets/audio/night_city_ambient.wav")
	if stream:
		_amb_audio = AudioStreamPlayer.new()
		_amb_audio.stream = stream
		_amb_audio.volume_db = -18.0
		_amb_audio.autoplay = true
		add_child(_amb_audio)

func _add_wanted(stars_delta: int) -> void:
	var old := _wanted
	_wanted = clampi(_wanted + stars_delta, 0, 5)
	_evade_timer = 18.0
	_evading = false
	for c in _cops:
		if is_instance_valid(c) and not c.is_dead:
			c.stand_down = false
	if _wanted != old:
		emit_signal("wanted_changed", _wanted, false)

func _on_player_fired() -> void:
	for p in _peds:
		if is_instance_valid(p) and not p.is_dead:
			if p.global_position.distance_to(jason.global_position) < 28.0:
				p.alert_panic(jason.global_position)
	if _wanted == 0:
		_add_wanted(1)

func _on_ped_died(_npc: PedestrianNPC, by_player: bool) -> void:
	if by_player:
		_add_wanted(1)

func _on_cop_died(_cop: PoliceOfficer, by_player: bool) -> void:
	if by_player:
		_add_wanted(1)

func _on_player_wasted() -> void:
	await get_tree().create_timer(3.2).timeout
	if not is_inside_tree():
		return
	_wanted = 0
	_evading = false
	emit_signal("wanted_changed", 0, false)
	for c in _cops:
		if is_instance_valid(c) and not c.is_dead:
			c.stand_down = true
	if jason:
		jason.respawn_player(Vector3(-9.2, 0.12, 12.0))

func _process(delta: float) -> void:
	if _wanted > 0 and jason != null:
		_evade_timer -= delta
		if _evade_timer <= 0.0:
			_wanted = 0
			_evading = false
			for c in _cops:
				if is_instance_valid(c) and not c.is_dead:
					c.stand_down = true
			emit_signal("wanted_changed", 0, false)
		elif _evade_timer < 6.0 and not _evading:
			_evading = true
			emit_signal("wanted_changed", _wanted, true)

		# Reinforce patrol cops when wanted (capped for iPhone 11 60 FPS)
		var alive_cops := 0
		for c in _cops:
			if is_instance_valid(c) and not c.is_dead:
				alive_cops += 1
		_cop_spawn_timer -= delta
		if _cop_spawn_timer <= 0.0 and alive_cops < mini(4, 1 + _wanted):
			_cop_spawn_timer = 12.0
			var spawn_p := Vector3(3.6, 0.12, -38.0 if jason.global_position.z > 0.0 else 38.0)
			var cop := PoliceOfficer.new()
			cop.is_female = (alive_cops % 2 == 1)
			cop.position = spawn_p
			cop.target_player = jason
			cop.stand_down = false
			cop.died.connect(_on_cop_died)
			add_child(cop)
			_cops.append(cop)
