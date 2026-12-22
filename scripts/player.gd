class_name PlayerController
extends CharacterBody3D

signal block_interacted(is_break: bool, block_id: int)
signal state_changed

const MOVE_SPEED := 5.6
const FLY_SPEED := 11.0
const JUMP_VEL := 8.8
const GRAVITY := 22.0
const REACH := 6.5

var world: VoxelWorld
var camera: Camera3D
var highlight_box: MeshInstance3D

var yaw := 0.0
var pitch := -0.1
var look_sensitivity := 0.0055
var is_flying := false

var move_input := Vector2.ZERO
var selected_block := Blocks.ID.GRASS
var sfx_break: AudioStreamPlayer
var sfx_place: AudioStreamPlayer
var sfx_jump: AudioStreamPlayer

var has_target := false
var target_block := Vector3i.ZERO
var target_place := Vector3i.ZERO

var desktop_mouse_captured := false

func _ready() -> void:
	# Capsule collider for smooth stepping & mobile reliability
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.72
	col.shape = cap
	col.position = Vector3(0, 0.86, 0)
	add_child(col)

	camera = Camera3D.new()
	camera.position = Vector3(0, 1.54, 0)
	camera.fov = 74.0
	camera.near = 0.08
	camera.far = 220.0
	add_child(camera)

	_build_highlight_box()

	sfx_break = _make_sfx("res://assets/sfx/break.wav")
	sfx_place = _make_sfx("res://assets/sfx/place.wav")
	sfx_jump = _make_sfx("res://assets/sfx/jump.wav")

func _make_sfx(path: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	p.volume_db = -6.0
	add_child(p)
	return p

func _build_highlight_box() -> void:
	highlight_box = MeshInstance3D.new()
	var im := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.05, 0.05, 0.05, 0.9)
	highlight_box.material_override = mat
	highlight_box.top_level = true

	var s := 1.006
	var o := -0.003
	var pts := [
		Vector3(o, o, o), Vector3(s, o, o),
		Vector3(s, o, o), Vector3(s, o, s),
		Vector3(s, o, s), Vector3(o, o, s),
		Vector3(o, o, s), Vector3(o, o, o),
		Vector3(o, s, o), Vector3(s, s, o),
		Vector3(s, s, o), Vector3(s, s, s),
		Vector3(s, s, s), Vector3(o, s, s),
		Vector3(o, s, s), Vector3(o, s, o),
		Vector3(o, o, o), Vector3(o, s, o),
		Vector3(s, o, o), Vector3(s, s, o),
		Vector3(s, o, s), Vector3(s, s, s),
		Vector3(o, o, s), Vector3(o, s, s),
	]
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for pt in pts:
		im.surface_add_vertex(pt)
	im.surface_end()
	highlight_box.mesh = im
	highlight_box.visible = false
	add_child(highlight_box)

func add_look_delta(delta: Vector2) -> void:
	yaw -= delta.x * look_sensitivity
	pitch = clampf(pitch - delta.y * look_sensitivity, -1.48, 1.48)
	rotation.y = yaw
	camera.rotation.x = pitch

func _unhandled_input(event: InputEvent) -> void:
	# Optional desktop testing support
	if OS.has_feature("pc") or OS.has_feature("macos"):
		if event is InputEventMouseMotion and desktop_mouse_captured:
			add_look_delta(event.relative)
		elif event is InputEventMouseButton and event.pressed:
			if not desktop_mouse_captured:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				desktop_mouse_captured = true
			elif event.button_index == MOUSE_BUTTON_LEFT:
				try_break_block()
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				try_place_block()
		elif event.is_action_pressed("ui_cancel") and desktop_mouse_captured:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			desktop_mouse_captured = false

func _physics_process(delta: float) -> void:
	# Combine mobile joystick + desktop keyboard fallback
	var inp := move_input
	if inp.length_squared() < 0.001:
		var kx := 0.0
		var ky := 0.0
		if Input.is_key_pressed(KEY_D): kx += 1.0
		if Input.is_key_pressed(KEY_A): kx -= 1.0
		if Input.is_key_pressed(KEY_S): ky += 1.0
		if Input.is_key_pressed(KEY_W): ky -= 1.0
		inp = Vector2(kx, ky)
		if inp.length() > 1.0:
			inp = inp.normalized()

	var fwd := -transform.basis.z
	var right := transform.basis.x
	var dir := (right * inp.x + fwd * (-inp.y))
	dir.y = 0.0
	if dir.length() > 1.0:
		dir = dir.normalized()

	var spd := FLY_SPEED if is_flying else MOVE_SPEED
	velocity.x = lerpf(velocity.x, dir.x * spd, minf(1.0, delta * 14.0))
	velocity.z = lerpf(velocity.z, dir.z * spd, minf(1.0, delta * 14.0))

	var head_in_water := _in_water(global_position + Vector3(0, 0.9, 0))

	if is_flying:
		var vy := 0.0
		if Input.is_key_pressed(KEY_SPACE): vy += 1.0
		if Input.is_key_pressed(KEY_SHIFT): vy -= 1.0
		velocity.y = lerpf(velocity.y, vy * 8.0, minf(1.0, delta * 10.0))
	elif head_in_water:
		velocity.y -= GRAVITY * 0.25 * delta
		velocity.y = clampf(velocity.y, -3.5, 4.5)
		if Input.is_key_pressed(KEY_SPACE):
			velocity.y = 4.2
	else:
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		elif Input.is_key_pressed(KEY_SPACE):
			do_jump()

	move_and_slide()
	_update_voxel_raycast()

func do_jump() -> void:
	if is_flying:
		velocity.y = 7.5
		return
	var in_w := _in_water(global_position + Vector3(0, 0.5, 0))
	if in_w:
		velocity.y = 4.8
	elif is_on_floor():
		velocity.y = JUMP_VEL
		sfx_jump.play()

func fly_descend() -> void:
	if is_flying:
		velocity.y = -7.5

func toggle_fly() -> void:
	is_flying = not is_flying
	velocity.y = 0.0
	state_changed.emit()

func _in_water(pos: Vector3) -> bool:
	if world == null:
		return false
	return world.get_block_world(floori(pos.x), floori(pos.y), floori(pos.z)) == Blocks.ID.WATER

func _update_voxel_raycast() -> void:
	has_target = false
	if world == null:
		highlight_box.visible = false
		return

	var origin := camera.global_position
	var step_dir := -camera.global_transform.basis.z.normalized()
	var step := 0.06
	var dist := 0.0
	var prev_cell := Vector3i(floori(origin.x), floori(origin.y), floori(origin.z))

	while dist < REACH:
		var p := origin + step_dir * dist
		var cell := Vector3i(floori(p.x), floori(p.y), floori(p.z))
		var bid := world.get_block_world(cell.x, cell.y, cell.z)
		if bid != Blocks.ID.AIR and bid != Blocks.ID.WATER:
			has_target = true
			target_block = cell
			target_place = prev_cell
			highlight_box.global_position = Vector3(cell.x, cell.y, cell.z)
			highlight_box.visible = true
			return
		prev_cell = cell
		dist += step

	highlight_box.visible = false

func try_break_block() -> void:
	if not has_target or world == null:
		return
	var bid := world.get_block_world(target_block.x, target_block.y, target_block.z)
	if bid == Blocks.ID.BEDROCK or bid == Blocks.ID.AIR:
		return
	world.set_block_world(target_block.x, target_block.y, target_block.z, Blocks.ID.AIR)
	sfx_break.play()
	block_interacted.emit(true, bid)

func try_place_block() -> void:
	if not has_target or world == null:
		return
	# Prevent placing inside player's body AABB
	var bmin := Vector3(target_place.x, target_place.y, target_place.z)
	var bmax := bmin + Vector3.ONE
	var pmin := global_position + Vector3(-0.32, 0.0, -0.32)
	var pmax := global_position + Vector3(0.32, 1.72, 0.32)
	if pmin.x < bmax.x and pmax.x > bmin.x and pmin.y < bmax.y and pmax.y > bmin.y and pmin.z < bmax.z and pmax.z > bmin.z:
		return
	var existing := world.get_block_world(target_place.x, target_place.y, target_place.z)
	if existing != Blocks.ID.AIR and existing != Blocks.ID.WATER:
		return
	world.set_block_world(target_place.x, target_place.y, target_place.z, selected_block)
	sfx_place.play()
	block_interacted.emit(false, selected_block)
