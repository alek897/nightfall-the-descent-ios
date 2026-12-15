class_name PlayerFPS
extends CharacterBody3D

signal player_died(killer_name: String, killer_team: String, is_headshot: bool)
signal kill_scored(victim_name: String, victim_team: String, is_headshot: bool)

var team: String = "CT"
var player_name: String = "YOU"
var hp: int = 100
var armor: int = 100
var is_dead: bool = false

var mag_ammo: int = 30
var reserve_ammo: int = 90
var is_reloading: bool = false
var is_firing: bool = false
var is_scoped: bool = false
var is_crouching: bool = false

var _fire_cd: float = 0.0
var _recoil_pitch: float = 0.0
var _bob_t: float = 0.0
var _pitch: float = 0.0
var _yaw: float = 0.0

var cam: Camera3D
var vm_anchor: Node3D
var muzzle_light: OmniLight3D
var muzzle_flash: MeshInstance3D
var col_shape: CollisionShape3D
var hud: HudSO2

const WALK_SPEED: float = 5.4
const CROUCH_SPEED: float = 2.9
const JUMP_VEL: float = 5.2
const GRAVITY: float = 16.0
const VM_BASE_POS: Vector3 = Vector3(0.23, -0.21, -0.44)
const VM_SCOPE_POS: Vector3 = Vector3(0.08, -0.15, -0.34)

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4
	team = GameState.player_team

	col_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.76
	col_shape.shape = cap
	col_shape.position = Vector3(0, 0.88, 0)
	add_child(col_shape)

	cam = Camera3D.new()
	cam.position = Vector3(0, 1.60, 0)
	cam.fov = 70.0
	cam.near = 0.03
	add_child(cam)

	vm_anchor = Node3D.new()
	vm_anchor.position = VM_BASE_POS
	vm_anchor.rotation_degrees = Vector3(2.0, 5.0, -2.0)
	cam.add_child(vm_anchor)

	var m4_res: PackedScene = load("res://assets/models/weapons/m4_gucci.glb") as PackedScene
	if m4_res:
		var m4 := m4_res.instantiate()
		vm_anchor.add_child(m4)

	muzzle_light = OmniLight3D.new()
	muzzle_light.position = Vector3(0, 0.03, -0.58)
	muzzle_light.light_color = Color(1.0, 0.78, 0.35)
	muzzle_light.light_energy = 0.0
	muzzle_light.omni_range = 4.5
	vm_anchor.add_child(muzzle_light)

	muzzle_flash = MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.045
	sph.height = 0.09
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.85, 0.35)
	sph.material = mat
	muzzle_flash.mesh = sph
	muzzle_flash.position = Vector3(0, 0.03, -0.58)
	muzzle_flash.visible = false
	vm_anchor.add_child(muzzle_flash)

func bind_hud(h: HudSO2) -> void:
	hud = h
	hud.fire_pressed.connect(func(act: bool): is_firing = act)
	hud.scope_toggled.connect(func(sc: bool): is_scoped = sc)
	hud.jump_pressed.connect(_try_jump)
	hud.crouch_toggled.connect(func(cr: bool): is_crouching = cr)
	hud.reload_pressed.connect(_start_reload)
	hud.update_vitals(hp, armor)
	hud.update_ammo(mag_ammo, reserve_ammo, is_reloading)

func _try_jump() -> void:
	if not is_dead and is_on_floor():
		velocity.y = JUMP_VEL

func _start_reload() -> void:
	if is_dead or is_reloading or mag_ammo >= 30 or reserve_ammo <= 0:
		return
	is_reloading = true
	if hud:
		hud.update_ammo(mag_ammo, reserve_ammo, true)
	var tw := create_tween()
	tw.tween_property(vm_anchor, "rotation_degrees:x", -26.0, 0.25)
	tw.tween_interval(1.1)
	tw.tween_property(vm_anchor, "rotation_degrees:x", 2.0, 0.25)
	tw.tween_callback(func():
		var need: int = 30 - mag_ammo
		var take: int = mini(need, reserve_ammo)
		mag_ammo += take
		reserve_ammo -= take
		is_reloading = false
		if hud:
			hud.update_ammo(mag_ammo, reserve_ammo, false)
	)

func _physics_process(delta: float) -> void:
	if is_dead:
		return

	# Touch look
	if hud and hud.look_delta.length_squared() > 0.0:
		var sens: float = GameState.look_sensitivity
		_yaw -= hud.look_delta.x * sens * 0.012
		_pitch = clampf(_pitch - hud.look_delta.y * sens * 0.012, -1.35, 1.35)
		hud.look_delta = Vector2.ZERO
		rotation.y = _yaw
		cam.rotation.x = _pitch + _recoil_pitch

	# Smooth crouch & scope
	var target_cam_y: float = 1.05 if is_crouching else 1.60
	cam.position.y = lerpf(cam.position.y, target_cam_y, delta * 12.0)
	var cap: CapsuleShape3D = col_shape.shape as CapsuleShape3D
	cap.height = lerpf(cap.height, 1.18 if is_crouching else 1.76, delta * 12.0)
	col_shape.position.y = cap.height * 0.5

	var target_fov: float = 44.0 if is_scoped else 70.0
	cam.fov = lerpf(cam.fov, target_fov, delta * 14.0)

	# Movement
	var joy: Vector2 = hud.move_vec if hud else Vector2.ZERO
	var spd: float = CROUCH_SPEED if is_crouching else WALK_SPEED
	var wish: Vector3 = (transform.basis.x * joy.x + transform.basis.z * joy.y)
	if wish.length() > 1.0:
		wish = wish.normalized()
	velocity.x = lerpf(velocity.x, wish.x * spd, delta * 14.0)
	velocity.z = lerpf(velocity.z, wish.z * spd, delta * 14.0)

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	move_and_slide()

	# Viewmodel bob & recoil recovery
	_recoil_pitch = lerpf(_recoil_pitch, 0.0, delta * 10.0)
	cam.rotation.x = _pitch + _recoil_pitch
	var horiz_spd: float = Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and horiz_spd > 0.3:
		_bob_t += delta * (9.0 if not is_crouching else 6.0)
	var target_vm: Vector3 = VM_SCOPE_POS if is_scoped else VM_BASE_POS
	target_vm.x += sin(_bob_t) * 0.008 * minf(horiz_spd / WALK_SPEED, 1.0)
	target_vm.y += absf(cos(_bob_t)) * 0.009 * minf(horiz_spd / WALK_SPEED, 1.0)
	vm_anchor.position = vm_anchor.position.lerp(target_vm, delta * 14.0)

	# Firing
	if _fire_cd > 0.0:
		_fire_cd -= delta
	if is_firing and _fire_cd <= 0.0 and not is_reloading:
		_fire_shot()

func _fire_shot() -> void:
	if mag_ammo <= 0:
		_start_reload()
		return
	mag_ammo -= 1
	_fire_cd = 0.105
	if hud:
		hud.update_ammo(mag_ammo, reserve_ammo, false)

	# Recoil & flash
	_recoil_pitch = minf(_recoil_pitch + 0.022, 0.18)
	vm_anchor.position.z += 0.032
	muzzle_light.light_energy = 2.4
	muzzle_flash.visible = true
	get_tree().create_timer(0.045).timeout.connect(func():
		if is_instance_valid(muzzle_light): muzzle_light.light_energy = 0.0
		if is_instance_valid(muzzle_flash): muzzle_flash.visible = false
	)

	# Raycast shot
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var origin: Vector3 = cam.global_position
	var forward: Vector3 = -cam.global_transform.basis.z
	var spread: float = 0.004 if is_scoped else 0.014
	var dir: Vector3 = (forward + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), 0)).normalized()
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * 120.0, 1 | 4, [get_rid()])
	var hit: Dictionary = space.intersect_ray(query)
	var end_pos: Vector3 = origin + dir * 80.0
	if not hit.is_empty():
		end_pos = hit["position"]
		var collider: Object = hit["collider"]
		if collider is BotAI:
			var bot: BotAI = collider as BotAI
			if bot.team != team and not bot.is_dead:
				var is_hs: bool = end_pos.y >= bot.global_position.y + 1.38
				var dmg: int = 102 if is_hs else 34
				var killed: bool = bot.take_damage(dmg, player_name, team, is_hs)
				if killed:
					kill_scored.emit(bot.bot_name, bot.team, is_hs)
	_spawn_tracer(vm_anchor.global_position - cam.global_transform.basis.z * 0.4, end_pos)

func _spawn_tracer(a: Vector3, b: Vector3) -> void:
	var dist: float = a.distance_to(b)
	if dist < 0.3:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.014, 0.014, dist)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.90, 0.45, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.material = mat
	mi.mesh = bm
	get_tree().current_scene.add_child(mi)
	mi.global_position = (a + b) * 0.5
	mi.look_at(b, Vector3.UP)
	get_tree().create_timer(0.06).timeout.connect(func():
		if is_instance_valid(mi): mi.queue_free()
	)

func take_damage(amount: int, attacker_name: String, attacker_team: String, is_headshot: bool) -> void:
	if is_dead:
		return
	var absorbed: int = mini(armor, int(amount * 0.35))
	armor -= absorbed
	hp -= (amount - absorbed)
	if hud:
		hud.update_vitals(hp, armor)
		hud.flash_damage()
	if hp <= 0:
		is_dead = true
		is_firing = false
		if hud:
			hud.show_death(attacker_name)
		player_died.emit(attacker_name, attacker_team, is_headshot)

func respawn_at(pos: Vector3, yaw_rad: float) -> void:
	global_position = pos
	_yaw = yaw_rad
	_pitch = 0.0
	rotation.y = _yaw
	cam.rotation.x = 0.0
	hp = 100
	armor = 100
	mag_ammo = 30
	reserve_ammo = 90
	is_dead = false
	is_reloading = false
	if hud:
		hud.hide_death()
		hud.update_vitals(hp, armor)
		hud.update_ammo(mag_ammo, reserve_ammo, false)
