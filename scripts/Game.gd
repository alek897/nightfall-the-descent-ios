extends Node3D

const ROOM_MODEL_PATH: String = "res://assets/models/living_room.glb"
const SPAWN_POS: Vector3 = Vector3(0.12, 0.02, 2.25)
const CITY_DOOR_POS: Vector3 = Vector3(2.05, 0.02, 2.75)

@onready var player: Player = $Player
@onready var touch_controls: TouchControls = $TouchControls

func _ready() -> void:
	_build_environment()
	_build_room_model()
	_build_room_colliders()
	_build_lighting()
	_build_audio()

	if player != null:
		player.spawn_position = SPAWN_POS
		player.global_position = SPAWN_POS
		if touch_controls != null:
			touch_controls.setup(player, player.camera_rig)
			touch_controls.set_door_zone(CITY_DOOR_POS, "ВЫЙТИ В ГОРОД", "res://scenes/City.tscn")
		_build_door_marker()
		var sign := Label3D.new()
		sign.text = "◎ ПОЛИГОН"
		sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sign.pixel_size = 0.003
		sign.font_size = 64
		sign.modulate = Color(0.3, 1.0, 0.8)
		sign.position = RANGE_DOOR_POS + Vector3.UP * 0.6
		add_child(sign)
		_spawn_police_officer()
		player.set_physics_process(false)
		await Prewarm.run(self, ["res://assets/models/police_officer.glb", "res://assets/models/ak74.glb"])
		player.set_physics_process(true)

const RANGE_DOOR_POS := Vector3(-1.5, 0.02, 2.4)
var _range_on := false

# вторая зона выхода: переключаем подпись на ближайшую дверь
func _process(_d: float) -> void:
	if player == null or touch_controls == null:
		return
	var near := player.global_position.distance_to(RANGE_DOOR_POS) < player.global_position.distance_to(CITY_DOOR_POS)
	if near != _range_on:
		_range_on = near
		if near:
			touch_controls.set_door_zone(RANGE_DOOR_POS, "НА ПОЛИГОН", "res://scenes/Polygon.tscn")
		else:
			touch_controls.set_door_zone(CITY_DOOR_POS, "ВЫЙТИ В ГОРОД", "res://scenes/City.tscn")

func _spawn_police_officer() -> void:
	var cop_script := load("res://scripts/police_officer.gd") as GDScript
	if cop_script == null:
		push_error("Не удалось загрузить res://scripts/police_officer.gd")
		return
	var cop: Node3D = cop_script.new() as Node3D
	cop.name = "PoliceOfficer"
	# Спавн в поле зрения справа от столика, чтобы копа было сразу видно при входе
	cop.position = Vector3(1.35, 0.02, -1.55)
	add_child(cop)
	if cop.has_method("setup"):
		cop.call("setup", player)

func _build_environment() -> void:
	var we: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.07, 0.11, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.50, 0.62, 1.0)
	env.ambient_light_energy = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = SettingsManager.video_quality >= 3
	env.glow_intensity = 0.35
	we.environment = env
	add_child(we)

func _build_room_model() -> void:
	var packed: PackedScene = load(ROOM_MODEL_PATH) as PackedScene
	if packed == null:
		push_error("Не удалось загрузить комнату: " + ROOM_MODEL_PATH)
		return
	var room: Node3D = packed.instantiate() as Node3D
	room.name = "LivingRoom"
	add_child(room)
func _build_room_colliders() -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "RoomCollisions"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)

	var min_x: float = -2.70
	var max_x: float = 2.93
	var min_z: float = -4.83
	var max_z: float = 4.39
	var floor_y: float = -0.11
	var ceil_y: float = 3.33
	var mid_x: float = (min_x + max_x) * 0.5
	var mid_z: float = (min_z + max_z) * 0.5
	var room_w: float = max_x - min_x
	var room_d: float = max_z - min_z
	var wall_t: float = 0.60
	var wall_h: float = 4.40

	_add_box_collider(body, "FloorSlab", Vector3(mid_x, floor_y - 0.60, mid_z), Vector3(room_w + 2.0, 1.20, room_d + 2.0))
	_add_box_collider(body, "CeilingSlab", Vector3(mid_x, ceil_y + 0.30, mid_z), Vector3(room_w + 2.0, 0.60, room_d + 2.0))

	_add_box_collider(body, "WallLeft",  Vector3(min_x - wall_t * 0.5, floor_y + wall_h * 0.5, mid_z), Vector3(wall_t, wall_h, room_d + wall_t * 2.0))
	_add_box_collider(body, "WallRight", Vector3(max_x + wall_t * 0.5, floor_y + wall_h * 0.5, mid_z), Vector3(wall_t, wall_h, room_d + wall_t * 2.0))
	_add_box_collider(body, "WallBack",  Vector3(mid_x, floor_y + wall_h * 0.5, min_z - wall_t * 0.5), Vector3(room_w + wall_t * 2.0, wall_h, wall_t))
	_add_box_collider(body, "WallFront", Vector3(mid_x, floor_y + wall_h * 0.5, max_z + wall_t * 0.5), Vector3(room_w + wall_t * 2.0, wall_h, wall_t))

	_add_sofa_colliders(body)
	_add_aabb_collider(body, "CoffeeTable", Vector3(-0.60, -0.11, -3.09), Vector3(0.49, 0.63, -1.01))
	_add_aabb_collider(body, "FrontDesk", Vector3(-1.60, -0.11, 3.58), Vector3(2.76, 0.82, 4.42))
	_add_aabb_collider(body, "FrontLeftCabinet", Vector3(-2.73, -0.11, 1.58), Vector3(-2.29, 2.10, 4.12))
	_add_aabb_collider(body, "LeftConsole", Vector3(-2.65, -0.11, -0.50), Vector3(-2.08, 1.04, 1.28))
	_add_aabb_collider(body, "RightCabinet", Vector3(2.01, -0.11, -2.34), Vector3(2.75, 0.95, -0.40))
	_add_aabb_collider(body, "RightShelf", Vector3(2.37, -0.11, 0.75), Vector3(2.90, 1.86, 2.47))
	_add_aabb_collider(body, "Fireplace", Vector3(-0.55, -0.11, -4.83), Vector3(0.82, 2.20, -4.45))

# диван: несколько простых коробок вместо сетки из 100 000 треугольников
func _add_sofa_colliders(body: StaticBody3D) -> void:
	# левая секция: сиденье, спинка, подлокотники
	_add_aabb_collider(body, "SofaLeftSeat", Vector3(-2.18, -0.11, -3.45), Vector3(-1.60, 0.33, -0.60))
	_add_aabb_collider(body, "SofaLeftBack", Vector3(-2.65, -0.11, -3.45), Vector3(-2.18, 0.78, -0.60))
	_add_aabb_collider(body, "SofaLeftArmA", Vector3(-2.18, -0.11, -3.45), Vector3(-1.60, 0.55, -3.15))
	_add_aabb_collider(body, "SofaLeftArmB", Vector3(-2.18, -0.11, -0.90), Vector3(-1.60, 0.55, -0.60))
	# передняя секция
	_add_aabb_collider(body, "SofaFrontSeat", Vector3(-1.00, -0.11, -0.48), Vector3(0.95, 0.33, 0.30))
	_add_aabb_collider(body, "SofaFrontBack", Vector3(-1.00, -0.11, 0.30), Vector3(0.95, 0.76, 0.66))
	# кресло у камина, стоит под углом
	_add_box_collider(body, "ChairSeat", Vector3(2.12, 0.11, -3.75), Vector3(0.80, 0.44, 1.10))
	_add_box_collider(body, "ChairBack", Vector3(2.58, 0.32, -3.95), Vector3(0.28, 0.86, 1.20))
	for n in ["ChairSeat", "ChairBack"]:
		(body.get_node(n) as Node3D).rotation.y = deg_to_rad(24.0)

func _add_aabb_collider(parent: StaticBody3D, col_name: String, mn: Vector3, mx: Vector3) -> void:
	_add_box_collider(parent, col_name, (mn + mx) * 0.5, mx - mn)

func _add_box_collider(parent: StaticBody3D, col_name: String, center: Vector3, box_size: Vector3) -> void:
	var cs: CollisionShape3D = CollisionShape3D.new()
	cs.name = col_name
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = box_size
	cs.shape = shape
	cs.position = center
	parent.add_child(cs)

func _build_lighting() -> void:
	var ceiling_light: OmniLight3D = OmniLight3D.new()
	ceiling_light.position = Vector3(0.15, 2.95, 0.0)
	ceiling_light.light_color = Color(1.0, 0.92, 0.84, 1.0)
	ceiling_light.light_energy = 1.6
	ceiling_light.omni_range = 10.5
	ceiling_light.shadow_enabled = SettingsManager.shadows_reflections
	ceiling_light.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
	add_child(ceiling_light)

	var fire_light: OmniLight3D = OmniLight3D.new()
	fire_light.position = Vector3(0.12, 0.55, -4.15)
	fire_light.light_color = Color(1.0, 0.54, 0.24, 1.0)
	fire_light.light_energy = 1.85
	fire_light.omni_range = 5.5
	add_child(fire_light)

	var neon_light: OmniLight3D = OmniLight3D.new()
	neon_light.position = Vector3(0.15, 1.65, 3.65)
	neon_light.light_color = Color(0.76, 0.36, 1.0, 1.0)
	neon_light.light_energy = 1.15
	neon_light.omni_range = 6.5
	add_child(neon_light)

func _build_audio() -> void:
	AudioManager.create_fireplace_3d(self, Vector3(0.12, 0.55, -4.15))

func _build_door_marker() -> void:
	var ring := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.65
	cyl.bottom_radius = 0.65
	cyl.height = 0.03
	ring.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.98, 0.48, 0.72, 0.42)
	ring.material_override = mat
	ring.position = CITY_DOOR_POS
	add_child(ring)
