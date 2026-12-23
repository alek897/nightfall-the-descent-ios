extends Node3D

const ROOM_MODEL_PATH := "res://assets/models/living_room.glb"
const SPAWN_POS := Vector3(0.12, 0.05, 2.25)

var _player: PlayerController
var _hud: GameHUD

func _ready() -> void:
	_build_environment()
	_build_room_model()
	_build_room_colliders()
	_build_lighting()
	_spawn_player()
	_build_hud()

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.07, 0.11, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.50, 0.62, 1.0)
	env.ambient_light_energy = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.35
	we.environment = env
	add_child(we)

func _build_room_model() -> void:
	var packed := load(ROOM_MODEL_PATH) as PackedScene
	if packed == null:
		push_error("Не удалось загрузить комнату: " + ROOM_MODEL_PATH)
		return
	var room := packed.instantiate()
	room.name = "LivingRoom"
	add_child(room)

func _build_room_colliders() -> void:
	var body := StaticBody3D.new()
	body.name = "RoomCollisions"
	add_child(body)

	# Room outer bounds measured directly from living_room.glb world-space nodes:
	# X: -2.70 .. 2.93   |   Z: -4.83 .. 4.39   |   Floor Y: -0.12   |   Ceiling Y: 3.33
	var min_x := -2.70
	var max_x := 2.93
	var min_z := -4.83
	var max_z := 4.39
	var floor_y := -0.11
	var ceil_y := 3.33
	var mid_x := (min_x + max_x) * 0.5
	var mid_z := (min_z + max_z) * 0.5
	var room_w := max_x - min_x
	var room_d := max_z - min_z
	var wall_t := 0.60
	var wall_h := 4.40

	# Thick floor slab so player can NEVER fall through textures
	_add_box_collider(body, "FloorSlab", Vector3(mid_x, floor_y - 0.60, mid_z), Vector3(room_w + 2.0, 1.20, room_d + 2.0))

	# Ceiling slab
	_add_box_collider(body, "CeilingSlab", Vector3(mid_x, ceil_y + 0.30, mid_z), Vector3(room_w + 2.0, 0.60, room_d + 2.0))

	# 4 solid perimeter walls (inner faces flush with room walls)
	_add_box_collider(body, "WallLeft",  Vector3(min_x - wall_t * 0.5, floor_y + wall_h * 0.5, mid_z), Vector3(wall_t, wall_h, room_d + wall_t * 2.0))
	_add_box_collider(body, "WallRight", Vector3(max_x + wall_t * 0.5, floor_y + wall_h * 0.5, mid_z), Vector3(wall_t, wall_h, room_d + wall_t * 2.0))
	_add_box_collider(body, "WallBack",  Vector3(mid_x, floor_y + wall_h * 0.5, min_z - wall_t * 0.5), Vector3(room_w + wall_t * 2.0, wall_h, wall_t))
	_add_box_collider(body, "WallFront", Vector3(mid_x, floor_y + wall_h * 0.5, max_z + wall_t * 0.5), Vector3(room_w + wall_t * 2.0, wall_h, wall_t))

	# Furniture colliders matching the room plan and GLB node AABBs
	# Coffee table (Object_6)
	_add_aabb_collider(body, "CoffeeTable", Vector3(-0.60, -0.11, -3.09), Vector3(0.49, 0.63, -1.01))
	# Front neon desk/counter (Object_16)
	_add_aabb_collider(body, "FrontDesk", Vector3(-1.60, -0.11, 3.58), Vector3(2.76, 0.82, 4.42))
	# Front-left cabinet (Object_10)
	_add_aabb_collider(body, "FrontLeftCabinet", Vector3(-2.73, -0.11, 1.58), Vector3(-2.29, 2.10, 4.12))
	# Left wall console (Object_26)
	_add_aabb_collider(body, "LeftConsole", Vector3(-2.65, -0.11, -0.50), Vector3(-2.08, 1.04, 1.28))
	# Right side cabinet (Object_12)
	_add_aabb_collider(body, "RightCabinet", Vector3(2.01, -0.11, -2.34), Vector3(2.75, 0.95, -0.40))
	# Right tall shelf (Object_45)
	_add_aabb_collider(body, "RightShelf", Vector3(2.37, -0.11, 0.75), Vector3(2.90, 1.86, 2.47))
	# Back fireplace hearth (Object_50)
	_add_aabb_collider(body, "Fireplace", Vector3(-0.55, -0.11, -4.83), Vector3(0.82, 2.20, -4.45))

func _add_aabb_collider(parent: StaticBody3D, col_name: String, mn: Vector3, mx: Vector3) -> void:
	var center := (mn + mx) * 0.5
	var sz := mx - mn
	_add_box_collider(parent, col_name, center, sz)

func _add_box_collider(parent: StaticBody3D, col_name: String, center: Vector3, box_size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	cs.name = col_name
	var shape := BoxShape3D.new()
	shape.size = box_size
	cs.shape = shape
	cs.position = center
	parent.add_child(cs)

func _build_lighting() -> void:
	# Soft overhead warm room light
	var ceiling_light := OmniLight3D.new()
	ceiling_light.position = Vector3(0.15, 2.95, 0.0)
	ceiling_light.light_color = Color(1.0, 0.92, 0.84, 1.0)
	ceiling_light.light_energy = 1.6
	ceiling_light.omni_range = 10.5
	ceiling_light.shadow_enabled = SettingsManager.shadows_reflections
	add_child(ceiling_light)

	# Warm fireplace glow
	var fire_light := OmniLight3D.new()
	fire_light.position = Vector3(0.12, 0.55, -4.15)
	fire_light.light_color = Color(1.0, 0.54, 0.24, 1.0)
	fire_light.light_energy = 1.85
	fire_light.omni_range = 5.5
	add_child(fire_light)

	# Subtle purple/neon accent from front wall
	var neon_light := OmniLight3D.new()
	neon_light.position = Vector3(0.15, 1.65, 3.65)
	neon_light.light_color = Color(0.76, 0.36, 1.0, 1.0)
	neon_light.light_energy = 1.15
	neon_light.omni_range = 6.5
	add_child(neon_light)

func _spawn_player() -> void:
	_player = PlayerController.new()
	_player.name = "Player"
	_player.spawn_position = SPAWN_POS
	add_child(_player)

func _build_hud() -> void:
	_hud = GameHUD.new()
	_hud.name = "GameHUD"
	_hud.setup(_player)
	add_child(_hud)
