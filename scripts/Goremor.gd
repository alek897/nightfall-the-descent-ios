class_name Goremor
extends Mob

## Враждебный моб Goremor (логика как у зомби в Minecraft):
## - преследует игрока в радиусе 22 м, перепрыгивает препятствия в 1 блок
## - атакует в ближнем бою с отбрасыванием и перезарядкой
## - горит на ярком дневном солнце (если не в воде и не под блоками/листвой)
## - использует модель goremor.glb и встроенные анимации walk, run, fall, press-up

const MODEL_PATH: String = "res://assets/models/goremor.glb"
const MODEL_SCALE: float = 2.45
const CHASE_RANGE: float = 22.0
const ATTACK_RANGE: float = 2.15
const ATTACK_DAMAGE: float = 12.0
const ATTACK_COOLDOWN: float = 1.15
const RUN_SPEED: float = 3.8
const WALK_SPEED: float = 1.4
const JUMP_VELOCITY: float = 7.2

var world_ref: World
var player_ref: Player

var _anim_player: AnimationPlayer
var _visual_root: Node3D
var _meshes: Array[MeshInstance3D] = []
var _fire_particles: CPUParticles3D
var _attack_cd: float = 0.0
var _windup: float = 0.0
var _stun: float = 0.0
var _jump_cd: float = 0.0
var _burn_tick: float = 0.0
var _idle_sfx_timer: float = 4.5
var _hit_flash: float = 0.0
var _current_anim: String = ""
var _attack_anim_timer: float = 0.0
var _is_burning: bool = false


func on_spawn() -> void:
	display_name = "Goremor"
	max_health = 24.0
	health = max_health
	move_speed = RUN_SPEED

	# Коллизия (гуманоид ~1.95 м высотой)
	var col: CollisionShape3D = CollisionShape3D.new()
	var cap: CapsuleShape3D = CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.90
	col.shape = cap
	col.position = Vector3(0.0, 0.95, 0.0)
	add_child(col)

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_load_model()
	_build_fire_fx()


func _load_model() -> void:
	if ResourceLoader.exists(MODEL_PATH):
		var packed: PackedScene = load(MODEL_PATH)
		if packed:
			var inst: Node3D = packed.instantiate()
			inst.scale = Vector3.ONE * MODEL_SCALE
			# Модель в GLB смотрит в +Z, поворачиваем к направлению движения -Z
			inst.rotation.y = PI
			_visual_root.add_child(inst)
			_setup_skeleton_and_meshes(inst)
			_anim_player = _find_anim_player(inst)
			if _anim_player:
				for anim_key in ["walk", "run", "fall"]:
					if _anim_player.has_animation(anim_key):
						_anim_player.get_animation(anim_key).loop_mode = Animation.LOOP_LINEAR
				_play_anim("walk", 1.0)
			return

	# Резервная капсула, если GLB не загрузился
	var fallback: MeshInstance3D = MeshInstance3D.new()
	var cm: CapsuleMesh = CapsuleMesh.new()
	cm.radius = 0.38
	cm.height = 1.85
	fallback.mesh = cm
	fallback.position = Vector3(0.0, 0.92, 0.0)
	var fm: StandardMaterial3D = StandardMaterial3D.new()
	fm.albedo_color = Color(0.28, 0.56, 0.32)
	fallback.material_override = fm
	_visual_root.add_child(fallback)
	_meshes.append(fallback)


func _setup_skeleton_and_meshes(root: Node) -> void:
	var skel: Skeleton3D = _find_skeleton(root)
	_collect_meshes(root, skel)


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for ch in node.get_children():
		var found: Skeleton3D = _find_skeleton(ch)
		if found:
			return found
	return null


func _collect_meshes(node: Node, skel: Skeleton3D) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		mi.extra_cull_margin = 32.0
		if skel:
			mi.skeleton = mi.get_path_to(skel)
		# Уникальная копия материала, чтобы урон/горение не окрашивали всех Goremor сразу
		var base_mat: Material = mi.get_active_material(0)
		if base_mat is StandardMaterial3D:
			mi.material_override = base_mat.duplicate()
		_meshes.append(mi)
	for ch in node.get_children():
		_collect_meshes(ch, skel)


func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for ch in node.get_children():
		var found: AnimationPlayer = _find_anim_player(ch)
		if found:
			return found
	return null


func _build_fire_fx() -> void:
	_fire_particles = CPUParticles3D.new()
	_fire_particles.position = Vector3(0.0, 1.0, 0.0)
	_fire_particles.amount = 10
	_fire_particles.lifetime = 0.55
	_fire_particles.emitting = false
	_fire_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_fire_particles.emission_box_extents = Vector3(0.35, 0.65, 0.35)
	_fire_particles.direction = Vector3(0.0, 1.0, 0.0)
	_fire_particles.spread = 22.0
	_fire_particles.gravity = Vector3(0.0, 1.5, 0.0)
	_fire_particles.initial_velocity_min = 0.8
	_fire_particles.initial_velocity_max = 1.6
	var bm: BoxMesh = BoxMesh.new()
	bm.size = Vector3(0.14, 0.14, 0.14)
	_fire_particles.mesh = bm
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.46, 0.10, 0.9)
	_fire_particles.material_override = mat
	add_child(_fire_particles)


func _ai_tick(delta: float) -> void:
	if _attack_cd > 0.0:
		_attack_cd -= delta
	if _jump_cd > 0.0:
		_jump_cd -= delta
	if _attack_anim_timer > 0.0:
		_attack_anim_timer -= delta
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta * 4.0)

	# Проверка горения на солнце днём (логика зомби в Minecraft)
	_check_sun_burn(delta)

	var desired_dir: Vector3 = Vector3.ZERO
	var spd: float = WALK_SPEED

	if player_ref and is_instance_valid(player_ref):
		var to_player: Vector3 = player_ref.global_position - global_position
		var dist_3d: float = to_player.length()
		_idle_sfx_timer -= delta
		if _idle_sfx_timer <= 0.0:
			_idle_sfx_timer = randf_range(5.5, 11.0)
			if dist_3d <= 18.0 and world_ref and world_ref.sound_manager:
				world_ref.sound_manager.play_goremor_idle(dist_3d / 18.0)
		var flat_to: Vector3 = Vector3(to_player.x, 0.0, to_player.z)
		var dist_flat: float = flat_to.length()

		if dist_flat <= CHASE_RANGE and dist_flat > 0.05:
			desired_dir = flat_to / dist_flat
			spd = RUN_SPEED
			if dist_3d <= ATTACK_RANGE and _attack_cd <= 0.0:
				_attack_cd = ATTACK_COOLDOWN
				_attack_anim_timer = 0.45
				_windup = 0.35
		else:
			_wander_tick(delta)
			desired_dir = _target_dir
			spd = WALK_SPEED
	else:
		_wander_tick(delta)
		desired_dir = _target_dir
		spd = WALK_SPEED

	# Замах: от удара можно отскочить
	if _windup > 0.0:
		_windup -= delta
		if _windup <= 0.0 and player_ref and global_position.distance_to(player_ref.global_position) <= ATTACK_RANGE:
			player_ref.apply_damage(ATTACK_DAMAGE, desired_dir)
	if _stun > 0.0:
		_stun -= delta
	var desired_vel: Vector3 = desired_dir * spd
	if _stun > 0.0:
		desired_vel = Vector3(velocity.x, 0.0, velocity.z)
	velocity.x = move_toward(velocity.x, desired_vel.x, delta * 14.0)
	velocity.z = move_toward(velocity.z, desired_vel.z, delta * 14.0)

	if desired_dir.length_squared() > 0.02:
		var target_yaw: float = atan2(-desired_dir.x, -desired_dir.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * 8.0, 0.0, 1.0))

	# Прыжок через препятствие в 1 блок при преследовании
	if is_on_floor() and _jump_cd <= 0.0 and desired_dir.length_squared() > 0.1 and world_ref != null:
		var probe: Vector3 = global_position + desired_dir.normalized() * 0.72
		var bx: int = int(floor(probe.x))
		var by: int = int(floor(global_position.y + 0.25))
		var bz: int = int(floor(probe.z))
		var front_low: bool = BlockRegistry.is_solid(world_ref.get_block(bx, by, bz))
		var front_mid: bool = BlockRegistry.is_solid(world_ref.get_block(bx, by + 1, bz))
		if front_low and not front_mid:
			velocity.y = JUMP_VELOCITY
			_jump_cd = 0.55

	# Защита от падения под мир
	if global_position.y < -8.0:
		queue_free()


func _wander_tick(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		_state_timer = randf_range(2.0, 4.5)
		if randf() > 0.35:
			var ang: float = randf() * TAU
			_target_dir = Vector3(cos(ang), 0.0, sin(ang))
		else:
			_target_dir = Vector3.ZERO


func _check_sun_burn(delta: float) -> void:
	if world_ref == null:
		return
	var exposed: bool = (not world_ref.is_night) and _is_under_open_sky()
	if exposed:
		if not _is_burning:
			_is_burning = true
			_fire_particles.emitting = true
		_burn_tick += delta
		if _burn_tick >= 1.0:
			_burn_tick = 0.0
			if world_ref and world_ref.sound_manager:
				world_ref.sound_manager.play_goremor_burn()
			take_damage(2.5)
	else:
		if _is_burning:
			_is_burning = false
			_fire_particles.emitting = false


func _is_under_open_sky() -> bool:
	var bx: int = int(floor(global_position.x))
	var by: int = int(floor(global_position.y + 1.0))
	var bz: int = int(floor(global_position.z))
	# В воде не горит
	if world_ref.get_block(bx, by, bz) == BlockRegistry.WATER:
		return false
	for y in range(by + 1, Chunk.SIZE_Y):
		if BlockRegistry.is_solid(world_ref.get_block(bx, y, bz)):
			return false
	return true


func _update_visuals(_delta: float) -> void:
	var hspd: float = Vector2(velocity.x, velocity.z).length()
	if _attack_anim_timer > 0.0:
		_play_anim("press-up", 1.8)
	elif not is_on_floor():
		_play_anim("fall", 1.0)
	elif hspd > 2.2:
		_play_anim("run", clampf(hspd / 3.2, 0.8, 1.4))
	elif hspd > 0.25:
		_play_anim("walk", clampf(hspd / 1.4, 0.6, 1.5))
	else:
		_play_anim("walk", 0.15)

	# Красная вспышка при получении урона
	var tint: Color = Color(1.0, 1.0, 1.0)
	if _hit_flash > 0.01:
		tint = Color(1.0, 0.35, 0.35).lerp(Color(1.0, 1.0, 1.0), 1.0 - _hit_flash)
	elif _is_burning:
		tint = Color(1.0, 0.78, 0.55)
	for mi in _meshes:
		var mat: Material = mi.get_active_material(0)
		if mat is StandardMaterial3D:
			var sm: StandardMaterial3D = mat as StandardMaterial3D
			sm.albedo_color = tint


func _play_anim(anim_name: String, speed_scale: float) -> void:
	if _anim_player == null:
		return
	if not _anim_player.has_animation(anim_name):
		return
	if _current_anim != anim_name:
		_current_anim = anim_name
		_anim_player.play(anim_name, 0.16)
	_anim_player.speed_scale = speed_scale


func take_hit(amount: float, knock_dir: Vector3) -> void:
	_hit_flash = 1.0
	_stun = 0.25
	_windup = 0.0
	velocity.x = knock_dir.x * 5.2
	velocity.z = knock_dir.z * 5.2
	velocity.y = maxf(velocity.y, 3.2)
	take_damage(amount)


func on_death() -> void:
	if world_ref:
		if world_ref.sound_manager:
			world_ref.sound_manager.play_goremor_death()
		if world_ref.inventory:
			world_ref.inventory.mobs_killed += 1
			world_ref.inventory.add_xp(18)
			world_ref.inventory.add_item(Inventory.ITEM_CRYSTAL_GEM, 1)
		world_ref.spawn_mob_death_particles(global_position + Vector3(0.0, 1.0, 0.0))
	queue_free()
