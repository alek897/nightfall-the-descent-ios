class_name Player
extends CharacterBody3D

## Игрок от первого лица: плавное движение, автопрыжок на 1 блок,
## звуки шагов/приземления/ударов, здоровье, атака Goremor и DDA-рейкаст.

const MOVE_SPEED: float = 4.6

signal died
var speed_mult: float = 1.0
var survival
const ACCEL: float = 22.0
const JUMP_VELOCITY: float = 7.4
const MAX_REACH: float = 5.8
const ATTACK_REACH: float = 4.2
const ATTACK_DAMAGE: float = 8.0
const EYE_HEIGHT: float = 1.62
const MAX_HEALTH: float = 100.0

var world_ref: World
var touch_controls: TouchControls
var hud_ref: HUD
var sound_ref: SoundManager
var inventory_ref: Inventory

var selected_block: int = BlockRegistry.GRASS
var spawn_point: Vector3 = Vector3(8.5, 34.0, 8.5)
var health: float = MAX_HEALTH

var _camera: Camera3D
var _yaw: float = 0.0
var _pitch: float = -0.18
var _gravity: float = 19.0
var _bob_time: float = 0.0
var _step_accum: float = 0.0
var _was_on_floor: bool = true
var _was_in_water: bool = false
var _swim_accum: float = 0.0
var _head_in_water: bool = false
var _jump_queued: bool = false
var _jump_buffer_timer: float = 0.0
var _coyote_timer: float = 0.0
var _auto_jump_cd: float = 0.0
var _regen_delay: float = 0.0

var _has_target: bool = false
var _target_block: Vector3i = Vector3i.ZERO
var _place_block: Vector3i = Vector3i.ZERO

var _select_box: MeshInstance3D
var _crack_box: MeshInstance3D
var _crack_mat: StandardMaterial3D
var _break_completed_this_hold: bool = false


func _ready() -> void:
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity")) * 1.95

	var col: CollisionShape3D = CollisionShape3D.new()
	var cap: CapsuleShape3D = CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.72
	col.shape = cap
	col.position = Vector3(0.0, 0.86, 0.0)
	add_child(col)

	_camera = Camera3D.new()
	_camera.position = Vector3(0.0, EYE_HEIGHT, 0.0)
	_camera.fov = 72.0
	_camera.far = 128.0
	add_child(_camera)

	_build_target_visuals()


func _build_target_visuals() -> void:
	_select_box = MeshInstance3D.new()
	var sm: BoxMesh = BoxMesh.new()
	sm.size = Vector3(1.015, 1.015, 1.015)
	_select_box.mesh = sm
	var s_mat: StandardMaterial3D = StandardMaterial3D.new()
	s_mat.albedo_color = Color(1.0, 0.98, 0.88, 0.08)
	s_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	s_mat.cull_mode = BaseMaterial3D.CULL_BACK
	_select_box.material_override = s_mat
	_select_box.visible = false
	_select_box.top_level = true
	add_child(_select_box)

	_crack_box = MeshInstance3D.new()
	var cm: BoxMesh = BoxMesh.new()
	cm.size = Vector3(1.028, 1.028, 1.028)
	_crack_box.mesh = cm
	_crack_mat = StandardMaterial3D.new()
	_crack_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_crack_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_crack_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
	_crack_mat.albedo_texture = _make_crack_texture()
	_crack_box.material_override = _crack_mat
	_crack_box.visible = false
	_crack_box.top_level = true
	add_child(_crack_box)


func _make_crack_texture() -> ImageTexture:
	var s: int = 32
	var img: Image = Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var lines: Array = [
		[Vector2i(16, 16), Vector2i(6, 5)],
		[Vector2i(16, 16), Vector2i(26, 7)],
		[Vector2i(16, 16), Vector2i(27, 24)],
		[Vector2i(16, 16), Vector2i(8, 27)],
		[Vector2i(16, 16), Vector2i(3, 17)],
		[Vector2i(16, 16), Vector2i(29, 15)],
	]
	for seg in lines:
		var a: Vector2i = seg[0]
		var b: Vector2i = seg[1]
		for t_i in range(18):
			var t: float = float(t_i) / 17.0
			var px: int = clampi(int(round(lerpf(float(a.x), float(b.x), t))), 0, s - 1)
			var py: int = clampi(int(round(lerpf(float(a.y), float(b.y), t))), 0, s - 1)
			img.set_pixel(px, py, Color(0.08, 0.06, 0.06, 0.92))
			if px + 1 < s:
				img.set_pixel(px + 1, py, Color(0.95, 0.92, 0.86, 0.35))
	return ImageTexture.create_from_image(img)


func queue_jump() -> void:
	_jump_queued = true
	_jump_buffer_timer = 0.18


func get_look_angles() -> Vector2:
	return Vector2(_yaw, _pitch)


func set_look_angles(yaw: float, pitch: float) -> void:
	_yaw = yaw
	_pitch = clampf(pitch, -1.42, 1.42)
	rotation.y = _yaw
	if _camera:
		_camera.rotation.x = _pitch


func apply_damage(amount: float, knock_dir: Vector3) -> void:
	health = maxf(0.0, health - amount)
	_regen_delay = 5.0
	velocity.x += knock_dir.x * 5.0
	velocity.z += knock_dir.z * 5.0
	if knock_dir != Vector3.ZERO:
		velocity.y = maxf(velocity.y, 2.8)
	if hud_ref:
		hud_ref.set_health(health, MAX_HEALTH)
		hud_ref.flash_damage()
	if sound_ref:
		sound_ref.play_player_hurt()
	Input.vibrate_handheld(35)
	if health <= 0.0:
		health = MAX_HEALTH
		global_position = spawn_point
		velocity = Vector3.ZERO
		died.emit()
		if hud_ref:
			hud_ref.set_health(health, MAX_HEALTH)
			hud_ref.show_toast("Вы погибли")


func on_place_requested() -> void:
	# Сначала проверяем, не попадает ли тап по враждебному мобу Goremor
	if _try_hit_mob():
		return
	if not _has_target or world_ref == null:
		return
	var block_aabb: AABB = AABB(Vector3(_place_block), Vector3(1.0, 1.0, 1.0))
	var player_aabb: AABB = AABB(global_position + Vector3(-0.34, 0.05, -0.34), Vector3(0.68, 1.68, 0.68))
	if block_aabb.intersects(player_aabb):
		return
	var cur: int = world_ref.get_block(_place_block.x, _place_block.y, _place_block.z)
	if cur == BlockRegistry.AIR or cur == BlockRegistry.WATER:
		if inventory_ref and not inventory_ref.remove_item(selected_block, 1):
			if hud_ref:
				hud_ref.show_toast("Блоки закончились")
			return
		world_ref.place_block_animated(_place_block, selected_block)
		if inventory_ref:
			inventory_ref.blocks_placed += 1
		if sound_ref:
			sound_ref.play_place(selected_block)
		Input.vibrate_handheld(15)


func _try_hit_mob() -> bool:
	var origin: Vector3 = _camera.global_position
	var dir: Vector3 = -_camera.global_transform.basis.z.normalized()
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, origin + dir * ATTACK_REACH)
	query.exclude = [get_rid()]
	var res: Dictionary = space.intersect_ray(query)
	if not res.is_empty():
		var col: Object = res["collider"]
		if col is Goremor:
			var g: Goremor = col as Goremor
			var dmg: float = ATTACK_DAMAGE
			if inventory_ref != null and Inventory.get_item_kind(inventory_ref.equipped_item_id) == "weapon":
				dmg = Inventory.get_item_damage(inventory_ref.equipped_item_id)
			g.take_hit(dmg, Vector3(dir.x, 0.0, dir.z).normalized())
			if sound_ref:
				sound_ref.play_goremor_hurt()
			Input.vibrate_handheld(22)
			return true
	return false


func on_break_state_changed(is_breaking: bool, progress: float) -> void:
	if not is_breaking:
		_crack_box.visible = false
		_break_completed_this_hold = false
		if hud_ref:
			hud_ref.set_break_progress(false, 0.0)
		return

	if not _has_target or world_ref == null:
		_crack_box.visible = false
		if hud_ref:
			hud_ref.set_break_progress(false, 0.0)
		return

	_crack_box.global_position = Vector3(_target_block) + Vector3(0.5, 0.5, 0.5)
	_crack_box.visible = true
	_crack_mat.albedo_color = Color(1.0, 1.0, 1.0, clampf(progress * 0.95, 0.12, 0.95))
	if hud_ref:
		hud_ref.set_break_progress(true, progress)
	if sound_ref and progress < 0.98:
		sound_ref.play_dig_hit()

	if progress >= 0.99 and not _break_completed_this_hold:
		_break_completed_this_hold = true
		var broken_id: int = world_ref.get_block(_target_block.x, _target_block.y, _target_block.z)
		if BlockRegistry.is_solid(broken_id):
			world_ref.break_block_with_particles(_target_block, broken_id)
			if inventory_ref:
				if broken_id == BlockRegistry.BUSH:
					var sticks: int = 1 + (randi() % 2)
					inventory_ref.add_item(Inventory.ITEM_STICK, sticks)
					if hud_ref:
						hud_ref.show_toast("Собрано палок: %d" % sticks)
				else:
					inventory_ref.add_item(broken_id, 1)
				inventory_ref.blocks_broken += 1
				inventory_ref.add_xp(2)
				if broken_id == BlockRegistry.LEAVES and randf() < 0.18:
					inventory_ref.add_item(Inventory.ITEM_APPLE, 1)
					if hud_ref:
						hud_ref.show_toast("Найдено яблоко")
				if broken_id == BlockRegistry.CRYSTAL:
					inventory_ref.add_item(Inventory.ITEM_CRYSTAL_GEM, 1)
			if sound_ref:
				sound_ref.play_break(broken_id)
			Input.vibrate_handheld(26)
		_crack_box.visible = false
	elif progress < 0.2:
		_break_completed_this_hold = false


func _physics_process(delta: float) -> void:
	# Медленное восстановление здоровья в покое
	if _regen_delay > 0.0:
		_regen_delay -= delta
	elif health < MAX_HEALTH and survival != null and survival.hunger > 55.0:
		health = minf(MAX_HEALTH, health + delta * 3.5)
		if hud_ref:
			hud_ref.set_health(health, MAX_HEALTH)

	# Обзор свайпом
	if touch_controls:
		var look: Vector2 = touch_controls.consume_look_delta()
		_yaw -= look.x
		_pitch = clampf(_pitch - look.y, -1.42, 1.42)
	rotation.y = _yaw
	_camera.rotation.x = _pitch

	# Вектор движения (тач-джойстик + клавиатура для проверки в редакторе)
	var move_2d: Vector2 = Vector2.ZERO
	if touch_controls:
		move_2d = touch_controls.move_input
	if move_2d.length_squared() < 0.001:
		var kx: float = float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))
		var ky: float = float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W))
		move_2d = Vector2(kx, ky).limit_length(1.0)
	if Input.is_key_pressed(KEY_SPACE):
		_jump_buffer_timer = 0.14

	var forward: Vector3 = -transform.basis.z
	var right: Vector3 = transform.basis.x
	var move_dir: Vector3 = (right * move_2d.x + forward * (-move_2d.y))
	if move_dir.length_squared() > 1.0:
		move_dir = move_dir.normalized()

	var in_water: bool = false
	var head_in_water: bool = false
	if world_ref != null:
		var fx: int = int(floor(global_position.x))
		var fy: int = int(floor(global_position.y + 0.45))
		var fz: int = int(floor(global_position.z))
		in_water = (world_ref.get_block(fx, fy, fz) == BlockRegistry.WATER)
		var ey: int = int(floor(_camera.global_position.y))
		head_in_water = (world_ref.get_block(fx, ey, fz) == BlockRegistry.WATER)
	_head_in_water = head_in_water
	if in_water and not _was_in_water and sound_ref:
		sound_ref.play_water_splash()
	_was_in_water = in_water
	if hud_ref:
		hud_ref.set_underwater(head_in_water)

	var cur_speed: float = MOVE_SPEED * (0.62 if in_water else speed_mult)
	var target_vel: Vector3 = move_dir * cur_speed
	velocity.x = move_toward(velocity.x, target_vel.x, ACCEL * delta)
	velocity.z = move_toward(velocity.z, target_vel.z, ACCEL * delta)

	if in_water:
		velocity.y = move_toward(velocity.y, -1.35, 10.0 * delta)
		if _jump_queued or Input.is_key_pressed(KEY_SPACE):
			velocity.y = 3.8
	elif not is_on_floor():
		velocity.y -= _gravity * delta

	if _auto_jump_cd > 0.0:
		_auto_jump_cd -= delta

	# Автопрыжок на 1 блок при движении в низкое препятствие
	if is_on_floor() and not in_water and _auto_jump_cd <= 0.0 and move_dir.length() > 0.28 and world_ref != null:
		var check_pos: Vector3 = global_position + move_dir.normalized() * 0.62
		var bx: int = int(floor(check_pos.x))
		var by: int = int(floor(global_position.y + 0.2))
		var bz: int = int(floor(check_pos.z))
		var front_low: bool = BlockRegistry.is_solid(world_ref.get_block(bx, by, bz))
		var front_mid: bool = BlockRegistry.is_solid(world_ref.get_block(bx, by + 1, bz))
		var front_high: bool = BlockRegistry.is_solid(world_ref.get_block(bx, by + 2, bz))
		if front_low and not front_mid and not front_high:
			_jump_queued = true
			_auto_jump_cd = 0.28

	if is_on_floor():
		_coyote_timer = 0.14
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)

	if _jump_buffer_timer > 0.0:
		_jump_buffer_timer -= delta
		if _coyote_timer > 0.0 and not in_water:
			velocity.y = JUMP_VELOCITY
			_jump_buffer_timer = 0.0
			_coyote_timer = 0.0
	_jump_queued = false

	move_and_slide()

	# Звук приземления
	var on_floor_now: bool = is_on_floor()
	if on_floor_now and not _was_on_floor and sound_ref:
		sound_ref.play_land()
	_was_on_floor = on_floor_now

	# Мягкое покачивание камеры и звуки шагов
	var hspeed: float = Vector2(velocity.x, velocity.z).length()
	if _was_in_water and hspeed > 0.7:
		_swim_accum += delta * hspeed
		if _swim_accum >= 2.8:
			_swim_accum = 0.0
			if sound_ref:
				sound_ref.play_swim_stroke()
	else:
		_swim_accum = 0.0

	if on_floor_now and not _was_in_water and hspeed > 0.6:
		_bob_time += delta * hspeed * 1.9
		_camera.position.y = lerpf(_camera.position.y, EYE_HEIGHT + sin(_bob_time) * 0.045, delta * 12.0)
		_step_accum += delta * hspeed
		if _step_accum >= 2.2:
			_step_accum = 0.0
			if sound_ref and world_ref:
				var under_id: int = world_ref.get_block(int(floor(global_position.x)), int(floor(global_position.y - 0.2)), int(floor(global_position.z)))
				sound_ref.play_step(under_id)
	else:
		_camera.position.y = lerpf(_camera.position.y, EYE_HEIGHT, delta * 10.0)
		_step_accum = 0.0

	# Адаптивный фон воды/ветра
	if sound_ref:
		sound_ref.update_ambient(global_position.y, delta, _head_in_water)

	# Защита от падения под мир
	if global_position.y < -10.0:
		global_position = spawn_point
		velocity = Vector3.ZERO

	_update_voxel_target()


func _update_voxel_target() -> void:
	if world_ref == null:
		return
	var origin: Vector3 = _camera.global_position
	var dir: Vector3 = -_camera.global_transform.basis.z.normalized()

	var hit: Dictionary = _raycast_voxel(origin, dir, MAX_REACH)
	if hit["hit"]:
		_has_target = true
		_target_block = hit["block"]
		_place_block = hit["place"]
		_select_box.global_position = Vector3(_target_block) + Vector3(0.5, 0.5, 0.5)
		_select_box.visible = true
		if touch_controls:
			var bid: int = world_ref.get_block(_target_block.x, _target_block.y, _target_block.z)
			touch_controls.set_current_break_duration(BlockRegistry.get_break_time(bid) / Inventory.get_item_mine_mult(inventory_ref.equipped_item_id))
	else:
		_has_target = false
		_select_box.visible = false
		_crack_box.visible = false


func _raycast_voxel(origin: Vector3, dir: Vector3, max_dist: float) -> Dictionary:
	# Точный 3D DDA (Amanatides & Woo) — не пропускает рёбра и даёт точную грань установки
	var x: int = int(floor(origin.x))
	var y: int = int(floor(origin.y))
	var z: int = int(floor(origin.z))

	var step_x: int = 1 if dir.x > 0.0 else (-1 if dir.x < 0.0 else 0)
	var step_y: int = 1 if dir.y > 0.0 else (-1 if dir.y < 0.0 else 0)
	var step_z: int = 1 if dir.z > 0.0 else (-1 if dir.z < 0.0 else 0)

	var t_delta_x: float = absf(1.0 / dir.x) if absf(dir.x) > 1e-6 else 1e30
	var t_delta_y: float = absf(1.0 / dir.y) if absf(dir.y) > 1e-6 else 1e30
	var t_delta_z: float = absf(1.0 / dir.z) if absf(dir.z) > 1e-6 else 1e30

	var t_max_x: float = ((float(x + 1) - origin.x) if step_x > 0 else (origin.x - float(x))) * t_delta_x if step_x != 0 else 1e30
	var t_max_y: float = ((float(y + 1) - origin.y) if step_y > 0 else (origin.y - float(y))) * t_delta_y if step_y != 0 else 1e30
	var t_max_z: float = ((float(z + 1) - origin.z) if step_z > 0 else (origin.z - float(z))) * t_delta_z if step_z != 0 else 1e30

	var last_air: Vector3i = Vector3i(x, y, z)
	var dist: float = 0.0
	while dist <= max_dist:
		if t_max_x < t_max_y:
			if t_max_x < t_max_z:
				dist = t_max_x
				x += step_x
				t_max_x += t_delta_x
			else:
				dist = t_max_z
				z += step_z
				t_max_z += t_delta_z
		else:
			if t_max_y < t_max_z:
				dist = t_max_y
				y += step_y
				t_max_y += t_delta_y
			else:
				dist = t_max_z
				z += step_z
				t_max_z += t_delta_z
		if dist > max_dist:
			break
		var bp: Vector3i = Vector3i(x, y, z)
		var bid: int = world_ref.get_block(bp.x, bp.y, bp.z)
		if BlockRegistry.is_solid(bid):
			return {"hit": true, "block": bp, "place": last_air}
		last_air = bp
	return {"hit": false}
