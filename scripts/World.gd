class_name World
extends Node3D

## Главный контроллер мира Кристалии (оптимизирован под iPhone 11):
## - тёплая стилизованная Mobile-графика (солнце, градиентное небо, туман, glow, день/ночь)
## - асинхронная генерация и сборка ArrayMesh в WorkerThreadPool
## - SoundManager со звуками ElevenLabs
## - спавн враждебных мобов Goremor по логике зомби в Minecraft

const COLLISION_RADIUS: int = 1
const MAX_UPLOADS_PER_FRAME: int = 1
const MAX_GOREMORS: int = 5
const GOREMOR_MIN_SPAWN_DIST: float = 15.0
const GOREMOR_MAX_SPAWN_DIST: float = 28.0

var render_distance: int = 2
var world_seed: int = 2026
var is_night: bool = false

var registry: BlockRegistry
var sound_manager: SoundManager
var player: Player
var touch_controls: TouchControls
var hud: HUD

var _chunks: Dictionary = {}        # Vector2i -> Chunk
var _voxel_cache: Dictionary = {}   # Vector2i -> PackedByteArray
var _gen_in_flight: Dictionary = {} # Vector2i -> bool
var _mesh_in_flight: Dictionary = {}# Vector2i -> bool
var _dirty_mesh: Dictionary = {}    # Vector2i -> bool

var _mutex: Mutex = Mutex.new()
var _ready_gen_queue: Array = []
var _ready_mesh_queue: Array = []

var _last_player_chunk: Vector2i = Vector2i(99999, 99999)
var _sun: DirectionalLight3D
var _world_env: WorldEnvironment
var _sky_mat: ProceduralSkyMaterial
var _env: Environment

var _mob_spawn_timer: float = 5.0
var _mobs: Array[Goremor] = []


func _ready() -> void:
	registry = BlockRegistry.new()
	_setup_atmosphere()

	sound_manager = SoundManager.new()
	add_child(sound_manager)

	touch_controls = TouchControls.new()
	add_child(touch_controls)

	hud = HUD.new()
	add_child(hud)

	player = Player.new()
	player.world_ref = self
	player.touch_controls = touch_controls
	player.hud_ref = hud
	player.sound_ref = sound_manager
	add_child(player)

	# Связь сигналов
	touch_controls.place_requested.connect(player.on_place_requested)
	touch_controls.break_state_changed.connect(player.on_break_state_changed)
	touch_controls.register_excluded_rect_provider(hud.get_jump_button_rect)
	touch_controls.register_excluded_rect_provider(hud.get_hotbar_rect)
	touch_controls.register_excluded_rect_provider(hud.get_top_controls_rect)

	hud.block_selected.connect(func(bid: int): player.selected_block = bid)
	hud.jump_pressed.connect(player.queue_jump)
	hud.render_distance_changed.connect(_on_render_distance_changed)
	hud.sensitivity_changed.connect(func(s: float): touch_controls.look_sensitivity = s)
	hud.time_mode_toggled.connect(toggle_day_night)
	hud.ui_clicked.connect(sound_manager.play_ui_slot)

	# Синхронно создаём стартовый чанк (0, 0)
	var start_voxels: PackedByteArray = Chunk.generate_data_pure(Vector2i.ZERO, world_seed)
	_voxel_cache[Vector2i.ZERO] = start_voxels
	var start_chunk: Chunk = Chunk.new()
	add_child(start_chunk)
	start_chunk.setup(Vector2i.ZERO)
	start_chunk.voxels = start_voxels
	var empty: PackedByteArray = PackedByteArray()
	var start_mesh: Dictionary = Chunk.build_mesh_data_pure(Vector2i.ZERO, start_voxels, empty, empty, empty, empty)
	start_chunk.apply_mesh_data(start_mesh, registry, true)
	_chunks[Vector2i.ZERO] = start_chunk

	var spawn_y: float = _find_spawn_height(8, 8) + 2.2
	player.spawn_point = Vector3(8.5, spawn_y, 8.5)
	player.global_position = player.spawn_point

	_update_streaming(Vector2i.ZERO)


var _cloud_root: Node3D
var _cloud_mat: StandardMaterial3D

func _setup_atmosphere() -> void:
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-48.0, -36.0, 0.0)
	_sun.light_color = Color(1.0, 0.94, 0.80)
	_sun.light_energy = 1.65
	_sun.shadow_enabled = true
	_sun.shadow_blur = 1.5
	_sun.shadow_opacity = 0.78
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_blend_splits = false
	_sun.directional_shadow_max_distance = 44.0
	add_child(_sun)

	_env = Environment.new()
	_sky_mat = ProceduralSkyMaterial.new()
	_sky_mat.sun_angle_max = 16.0
	_sky_mat.sun_curve = 0.06
	_sky_mat.sky_curve = 0.12
	_sky_mat.ground_curve = 0.04

	var sky: Sky = Sky.new()
	sky.sky_material = _sky_mat
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 1.02

	_env.adjustment_enabled = true
	_env.adjustment_contrast = 1.08
	_env.adjustment_saturation = 1.16

	_env.glow_enabled = true
	_env.glow_intensity = 0.48
	_env.glow_strength = 0.55
	_env.glow_bloom = 0.03
	_env.glow_hdr_threshold = 1.12

	# Лёгкая атмосферная дымка НЕ закрашивает настоящее небо!
	_env.fog_enabled = true
	_env.fog_density = 0.0052
	_env.fog_sky_affect = 0.0

	_world_env = WorldEnvironment.new()
	_world_env.environment = _env
	add_child(_world_env)

	_build_clouds()
	_apply_time_of_day()


func _build_clouds() -> void:
	_cloud_root = Node3D.new()
	_cloud_root.name = "Clouds"
	add_child(_cloud_root)

	_cloud_mat = StandardMaterial3D.new()
	_cloud_mat.albedo_color = Color(1.0, 0.99, 0.97, 0.88)
	_cloud_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cloud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cloud_mat.fog_enabled = false

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = world_seed + 555
	for i in range(18):
		var cx: float = rng.randf_range(-95.0, 95.0)
		var cz: float = rng.randf_range(-95.0, 95.0)
		var cy: float = rng.randf_range(52.0, 62.0)
		var w: float = rng.randf_range(9.0, 19.0)
		var d: float = rng.randf_range(6.0, 13.0)
		var mi: MeshInstance3D = MeshInstance3D.new()
		var bm: BoxMesh = BoxMesh.new()
		bm.size = Vector3(w, rng.randf_range(1.6, 2.6), d)
		mi.mesh = bm
		mi.material_override = _cloud_mat
		mi.position = Vector3(cx, cy, cz)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_cloud_root.add_child(mi)


func toggle_day_night() -> void:
	is_night = not is_night
	_apply_time_of_day()
	if hud:
		hud.set_night_label(is_night)
	if is_night:
		_mob_spawn_timer = 1.2 # Ночью Goremor появляется быстрее


func _apply_time_of_day() -> void:
	if is_night:
		_sun.rotation_degrees = Vector3(-148.0, -36.0, 0.0)
		_sun.light_color = Color(0.54, 0.68, 0.98)
		_sun.light_energy = 0.46
		_sky_mat.sky_top_color = Color(0.03, 0.05, 0.14)
		_sky_mat.sky_horizon_color = Color(0.10, 0.16, 0.32)
		_sky_mat.ground_horizon_color = Color(0.06, 0.09, 0.18)
		_sky_mat.ground_bottom_color = Color(0.02, 0.03, 0.07)
		_env.ambient_light_energy = 0.36
		_env.fog_light_color = Color(0.09, 0.14, 0.26)
		if _cloud_mat:
			_cloud_mat.albedo_color = Color(0.32, 0.38, 0.56, 0.55)
	else:
		_sun.rotation_degrees = Vector3(-48.0, -36.0, 0.0)
		_sun.light_color = Color(1.0, 0.94, 0.80)
		_sun.light_energy = 1.65
		_sky_mat.sky_top_color = Color(0.14, 0.45, 0.90)
		_sky_mat.sky_horizon_color = Color(0.66, 0.85, 0.99)
		_sky_mat.ground_horizon_color = Color(0.62, 0.78, 0.86)
		_sky_mat.ground_bottom_color = Color(0.30, 0.42, 0.36)
		_env.ambient_light_energy = 0.50
		_env.fog_light_color = Color(0.68, 0.86, 0.98)
		if _cloud_mat:
			_cloud_mat.albedo_color = Color(1.0, 0.99, 0.97, 0.88)


func _find_spawn_height(wx: int, wz: int) -> float:
	for y in range(Chunk.SIZE_Y - 1, 1, -1):
		if BlockRegistry.is_solid(get_block(wx, y, wz)):
			return float(y + 1)
	return float(Chunk.WATER_LEVEL + 4)


func _process(delta: float) -> void:
	var pc: Vector2i = _world_to_chunk(player.global_position)
	if pc != _last_player_chunk:
		_last_player_chunk = pc
		_update_streaming(pc)

	_drain_worker_queues()
	_dispatch_dirty_meshes(pc)
	_tick_goremor_spawner(delta)
	if _cloud_root:
		_cloud_root.position.x = player.global_position.x
		_cloud_root.position.z = player.global_position.z
		for cl in _cloud_root.get_children():
			cl.position.x += delta * 1.15
			if cl.position.x > 105.0:
				cl.position.x = -105.0


func _tick_goremor_spawner(delta: float) -> void:
	# Чистим ссылки на погибших или удалённых мобов и слишком далёких
	var alive: Array[Goremor] = []
	for m in _mobs:
		if is_instance_valid(m):
			if m.global_position.distance_to(player.global_position) > 48.0:
				m.queue_free()
			else:
				alive.append(m)
	_mobs = alive

	if _mobs.size() >= MAX_GOREMORS:
		return

	_mob_spawn_timer -= delta
	if _mob_spawn_timer > 0.0:
		return

	# Ночью спавнятся быстро (как зомби), днём реже — чтобы можно было встретить сразу
	_mob_spawn_timer = randf_range(5.5, 9.0) if is_night else randf_range(13.0, 20.0)
	_try_spawn_goremor()


func _try_spawn_goremor() -> void:
	for _attempt in range(10):
		var ang: float = randf() * TAU
		var dist: float = randf_range(GOREMOR_MIN_SPAWN_DIST, GOREMOR_MAX_SPAWN_DIST)
		var wx: int = int(floor(player.global_position.x + cos(ang) * dist))
		var wz: int = int(floor(player.global_position.z + sin(ang) * dist))
		var c: Vector2i = Vector2i(int(floor(float(wx) / float(Chunk.SIZE_X))), int(floor(float(wz) / float(Chunk.SIZE_Z))))
		if not _chunks.has(c):
			continue

		for y in range(Chunk.SIZE_Y - 4, Chunk.WATER_LEVEL, -1):
			var ground: int = get_block(wx, y, wz)
			var head1: int = get_block(wx, y + 1, wz)
			var head2: int = get_block(wx, y + 2, wz)
			if BlockRegistry.is_solid(ground) and head1 == BlockRegistry.AIR and head2 == BlockRegistry.AIR:
				var mob: Goremor = Goremor.new()
				mob.world_ref = self
				mob.player_ref = player
				add_child(mob)
				mob.global_position = Vector3(float(wx) + 0.5, float(y + 1), float(wz) + 0.5)
				_mobs.append(mob)
				return


func _update_streaming(center: Vector2i) -> void:
	var to_remove: Array[Vector2i] = []
	for c in _chunks.keys():
		if maxi(abs(c.x - center.x), abs(c.y - center.y)) > render_distance + 1:
			to_remove.append(c)
	for c in to_remove:
		var ch: Chunk = _chunks[c]
		ch.queue_free()
		_chunks.erase(c)
		_dirty_mesh.erase(c)

	var cache_remove: Array[Vector2i] = []
	for vc in _voxel_cache.keys():
		if maxi(abs(vc.x - center.x), abs(vc.y - center.y)) > render_distance + 2:
			cache_remove.append(vc)
	for vc in cache_remove:
		_voxel_cache.erase(vc)

	for dz in range(-render_distance, render_distance + 1):
		for dx in range(-render_distance, render_distance + 1):
			var c: Vector2i = Vector2i(center.x + dx, center.y + dz)
			if not _chunks.has(c) and not _gen_in_flight.has(c):
				_gen_in_flight[c] = true
				var seed_copy: int = world_seed
				WorkerThreadPool.add_task(func():
					var vox: PackedByteArray = Chunk.generate_data_pure(c, seed_copy)
					_mutex.lock()
					_ready_gen_queue.append({"coord": c, "voxels": vox})
					_mutex.unlock()
				)
			elif _chunks.has(c):
				var ch: Chunk = _chunks[c]
				var need_col: bool = maxi(abs(dx), abs(dz)) <= COLLISION_RADIUS
				if need_col != ch.has_collision:
					_dirty_mesh[c] = true


func _drain_worker_queues() -> void:
	var gen_items: Array = []
	_mutex.lock()
	var count_g: int = mini(MAX_UPLOADS_PER_FRAME, _ready_gen_queue.size())
	for _i in range(count_g):
		gen_items.append(_ready_gen_queue.pop_front())
	_mutex.unlock()

	for item in gen_items:
		var c: Vector2i = item["coord"]
		var vox: PackedByteArray = item["voxels"]
		_gen_in_flight.erase(c)
		_voxel_cache[c] = vox
		var ch: Chunk = Chunk.new()
		add_child(ch)
		ch.setup(c)
		ch.voxels = vox
		_chunks[c] = ch
		_dirty_mesh[c] = true
		for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if _chunks.has(c + off):
				_dirty_mesh[c + off] = true

	var mesh_items: Array = []
	_mutex.lock()
	var count_m: int = mini(MAX_UPLOADS_PER_FRAME, _ready_mesh_queue.size())
	for _i in range(count_m):
		mesh_items.append(_ready_mesh_queue.pop_front())
	_mutex.unlock()

	var pc: Vector2i = _world_to_chunk(player.global_position)
	for mdata in mesh_items:
		var c: Vector2i = mdata["coord"]
		_mesh_in_flight.erase(c)
		if _chunks.has(c):
			var ch: Chunk = _chunks[c]
			var need_col: bool = maxi(abs(c.x - pc.x), abs(c.y - pc.y)) <= COLLISION_RADIUS
			ch.apply_mesh_data(mdata, registry, need_col)


func _dispatch_dirty_meshes(center: Vector2i) -> void:
	var dispatched: int = 0
	var empty: PackedByteArray = PackedByteArray()
	var candidates: Array[Vector2i] = []
	for c in _dirty_mesh.keys():
		if not _mesh_in_flight.has(c) and _chunks.has(c):
			candidates.append(c)

	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.distance_squared_to(center) < b.distance_squared_to(center)
	)

	for c in candidates:
		if dispatched >= 1:
			break
		_dirty_mesh.erase(c)
		_mesh_in_flight[c] = true
		var ch: Chunk = _chunks[c]
		var self_v: PackedByteArray = ch.voxels.duplicate()
		var nx_p: PackedByteArray = _voxel_cache[c + Vector2i(1, 0)].duplicate() if _voxel_cache.has(c + Vector2i(1, 0)) else empty
		var nx_n: PackedByteArray = _voxel_cache[c + Vector2i(-1, 0)].duplicate() if _voxel_cache.has(c + Vector2i(-1, 0)) else empty
		var nz_p: PackedByteArray = _voxel_cache[c + Vector2i(0, 1)].duplicate() if _voxel_cache.has(c + Vector2i(0, 1)) else empty
		var nz_n: PackedByteArray = _voxel_cache[c + Vector2i(0, -1)].duplicate() if _voxel_cache.has(c + Vector2i(0, -1)) else empty
		WorkerThreadPool.add_task(func():
			var md: Dictionary = Chunk.build_mesh_data_pure(c, self_v, nx_p, nx_n, nz_p, nz_n)
			_mutex.lock()
			_ready_mesh_queue.append(md)
			_mutex.unlock()
		)
		dispatched += 1


func _on_render_distance_changed(new_dist: int) -> void:
	render_distance = clampi(new_dist, 2, 4)
	_update_streaming(_world_to_chunk(player.global_position))


static func _world_to_chunk(pos: Vector3) -> Vector2i:
	return Vector2i(int(floor(pos.x / float(Chunk.SIZE_X))), int(floor(pos.z / float(Chunk.SIZE_Z))))


func get_block(wx: int, wy: int, wz: int) -> int:
	if wy < 0 or wy >= Chunk.SIZE_Y:
		return BlockRegistry.AIR
	var cx: int = int(floor(float(wx) / float(Chunk.SIZE_X)))
	var cz: int = int(floor(float(wz) / float(Chunk.SIZE_Z)))
	var c: Vector2i = Vector2i(cx, cz)
	if not _chunks.has(c):
		return BlockRegistry.AIR
	var lx: int = wx - cx * Chunk.SIZE_X
	var lz: int = wz - cz * Chunk.SIZE_Z
	return _chunks[c].get_voxel(lx, wy, lz)


func set_block(wx: int, wy: int, wz: int, block_id: int) -> void:
	if wy < 0 or wy >= Chunk.SIZE_Y:
		return
	var cx: int = int(floor(float(wx) / float(Chunk.SIZE_X)))
	var cz: int = int(floor(float(wz) / float(Chunk.SIZE_Z)))
	var c: Vector2i = Vector2i(cx, cz)
	if not _chunks.has(c):
		return
	var lx: int = wx - cx * Chunk.SIZE_X
	var lz: int = wz - cz * Chunk.SIZE_Z
	var ch: Chunk = _chunks[c]
	ch.set_voxel(lx, wy, lz, block_id)
	_voxel_cache[c] = ch.voxels
	_rebuild_chunk_immediate(c)
	if lx == 0 and _chunks.has(c + Vector2i(-1, 0)):
		_rebuild_chunk_immediate(c + Vector2i(-1, 0))
	elif lx == Chunk.SIZE_X - 1 and _chunks.has(c + Vector2i(1, 0)):
		_rebuild_chunk_immediate(c + Vector2i(1, 0))
	if lz == 0 and _chunks.has(c + Vector2i(0, -1)):
		_rebuild_chunk_immediate(c + Vector2i(0, -1))
	elif lz == Chunk.SIZE_Z - 1 and _chunks.has(c + Vector2i(0, 1)):
		_rebuild_chunk_immediate(c + Vector2i(0, 1))


func _rebuild_chunk_immediate(c: Vector2i) -> void:
	if not _chunks.has(c):
		return
	var empty: PackedByteArray = PackedByteArray()
	var ch: Chunk = _chunks[c]
	var nx_p: PackedByteArray = _voxel_cache[c + Vector2i(1, 0)] if _voxel_cache.has(c + Vector2i(1, 0)) else empty
	var nx_n: PackedByteArray = _voxel_cache[c + Vector2i(-1, 0)] if _voxel_cache.has(c + Vector2i(-1, 0)) else empty
	var nz_p: PackedByteArray = _voxel_cache[c + Vector2i(0, 1)] if _voxel_cache.has(c + Vector2i(0, 1)) else empty
	var nz_n: PackedByteArray = _voxel_cache[c + Vector2i(0, -1)] if _voxel_cache.has(c + Vector2i(0, -1)) else empty
	var md: Dictionary = Chunk.build_mesh_data_pure(c, ch.voxels, nx_p, nx_n, nz_p, nz_n)
	var pc: Vector2i = _world_to_chunk(player.global_position)
	var need_col: bool = maxi(abs(c.x - pc.x), abs(c.y - pc.y)) <= COLLISION_RADIUS
	ch.apply_mesh_data(md, registry, need_col)


func place_block_animated(pos: Vector3i, block_id: int) -> void:
	set_block(pos.x, pos.y, pos.z, block_id)
	var pop: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = Vector3(1.02, 1.02, 1.02)
	pop.mesh = bm
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = BlockRegistry.get_swatch_color(block_id)
	mat.roughness = 0.55
	if block_id == BlockRegistry.CRYSTAL:
		mat.emission_enabled = true
		mat.emission = Color(0.32, 0.88, 1.0)
		mat.emission_energy_multiplier = 2.0
	pop.material_override = mat
	pop.position = Vector3(pos) + Vector3(0.5, 0.5, 0.5)
	pop.scale = Vector3(0.25, 0.25, 0.25)
	add_child(pop)
	var tw: Tween = create_tween()
	tw.tween_property(pop, "scale", Vector3(1.08, 1.08, 1.08), 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(pop, "scale", Vector3(1.0, 1.0, 1.0), 0.07)
	tw.tween_callback(pop.queue_free)


func break_block_with_particles(pos: Vector3i, block_id: int) -> void:
	set_block(pos.x, pos.y, pos.z, BlockRegistry.AIR)
	var p: CPUParticles3D = CPUParticles3D.new()
	p.position = Vector3(pos) + Vector3(0.5, 0.5, 0.5)
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = 14
	p.lifetime = 0.55
	p.spread = 180.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 4.6
	p.gravity = Vector3(0.0, -14.0, 0.0)
	var cube: BoxMesh = BoxMesh.new()
	cube.size = Vector3(0.16, 0.16, 0.16)
	p.mesh = cube
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = BlockRegistry.get_swatch_color(block_id)
	if block_id == BlockRegistry.CRYSTAL:
		mat.emission_enabled = true
		mat.emission = Color(0.32, 0.90, 1.0)
		mat.emission_energy_multiplier = 1.8
	p.material_override = mat
	add_child(p)
	p.emitting = true
	var t: SceneTreeTimer = get_tree().create_timer(0.85)
	t.timeout.connect(p.queue_free)


func spawn_mob_death_particles(pos: Vector3) -> void:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.position = pos
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = 18
	p.lifetime = 0.65
	p.spread = 180.0
	p.initial_velocity_min = 2.2
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0.0, -9.0, 0.0)
	var cube: BoxMesh = BoxMesh.new()
	cube.size = Vector3(0.18, 0.18, 0.18)
	p.mesh = cube
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.75, 0.85, 0.72)
	p.material_override = mat
	add_child(p)
	p.emitting = true
	var t: SceneTreeTimer = get_tree().create_timer(0.95)
	t.timeout.connect(p.queue_free)
