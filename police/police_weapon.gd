extends Node3D
class_name PoliceWeapon

## Police handgun & shooting module (Godot 4.3, fixed for unrigged gta_cop.glb fallback).
## - Uses BoneAttachment3D (mixamorig_RightHand) when skeleton exists
## - Otherwise mounts pistol cleanly at chest/hand height (y = 1.38m) facing +Z
## - Raycast always originates at chest height (never clips into floor/curbs)
## - Muzzle flash (50ms), tracer (80ms), magazine (15), reload (1.8s), haptic feedback

signal shot_fired(hit_player: bool)
signal reload_started()
signal reload_finished()

var config: PoliceConfig = null
var owner_cop: PoliceAI = null
var pistol_node: Node3D = null
var muzzle_point: Node3D = null
var muzzle_flash: MeshInstance3D = null
var muzzle_light: OmniLight3D = null
var sfx_shot: AudioStreamPlayer3D = null
var sfx_reload: AudioStreamPlayer3D = null

var ammo: int = 15
var is_reloading: bool = false
var _reload_timer: float = 0.0
var _fire_cd: float = 0.0
var _flash_timer: float = 0.0
var _tracer_node: MeshInstance3D = null
var _tracer_timer: float = 0.0

func setup(p_cop: PoliceAI, p_config: PoliceConfig) -> void:
	owner_cop = p_cop
	config = p_config
	ammo = config.mag_size

	_build_pistol_visual()
	_build_audio()
	_build_tracer()

func _build_pistol_visual() -> void:
	var attach_parent: Node3D = self
	var has_bone := false
	var skel := _find_skeleton(owner_cop)
	if skel != null and skel.find_bone("mixamorig_RightHand") >= 0:
		var ba := BoneAttachment3D.new()
		ba.name = "RightHandPistolAttach"
		ba.bone_name = "mixamorig_RightHand"
		skel.add_child(ba)
		attach_parent = ba
		has_bone = true

	if ResourceLoader.exists("res://assets/police/handgun_low_poly.glb"):
		var sc := load("res://assets/police/handgun_low_poly.glb") as PackedScene
		if sc != null:
			pistol_node = sc.instantiate() as Node3D
	if pistol_node == null:
		pistol_node = Node3D.new()
		var bm := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.05, 0.11, 0.28)
		bm.mesh = box
		pistol_node.add_child(bm)

	pistol_node.name = "CopHandgun"
	attach_parent.add_child(pistol_node)
	if has_bone:
		pistol_node.position = Vector3(0.02, 0.05, 0.08)
	else:
		# Mount cleanly at shoulder/hand level facing +Z when using unrigged gta_cop.glb
		pistol_node.position = Vector3(-0.34, 1.38, 0.48)
		pistol_node.scale = Vector3.ONE * 0.22

	muzzle_point = Node3D.new()
	muzzle_point.position = Vector3(0.0, 0.04, 0.18)
	pistol_node.add_child(muzzle_point)

	muzzle_flash = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.09
	var mat := StandardMaterial3D.new()
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.78, 0.28)
	mat.emission_energy_multiplier = 5.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = mat
	muzzle_flash.mesh = sm
	muzzle_flash.visible = false
	muzzle_point.add_child(muzzle_flash)

	muzzle_light = OmniLight3D.new()
	muzzle_light.light_color = Color(1.0, 0.76, 0.36)
	muzzle_light.light_energy = 4.5
	muzzle_light.omni_range = 6.0
	muzzle_light.visible = false
	muzzle_point.add_child(muzzle_light)

func _build_audio() -> void:
	sfx_shot = AudioStreamPlayer3D.new()
	sfx_shot.max_distance = 55.0
	if ResourceLoader.exists("res://assets/audio/rifle_shot.wav"):
		sfx_shot.stream = load("res://assets/audio/rifle_shot.wav") as AudioStream
	sfx_shot.pitch_scale = 1.25
	add_child(sfx_shot)

	sfx_reload = AudioStreamPlayer3D.new()
	sfx_reload.max_distance = 22.0
	if ResourceLoader.exists("res://assets/audio/pistol_reload.wav"):
		sfx_reload.stream = load("res://assets/audio/pistol_reload.wav") as AudioStream
	add_child(sfx_reload)

func _build_tracer() -> void:
	_tracer_node = MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.88, 0.45)
	mat.emission_energy_multiplier = 3.5
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tracer_node.material_override = mat
	_tracer_node.visible = false
	var sc := get_tree().current_scene
	if sc != null:
		sc.add_child(_tracer_node)
	else:
		add_child(_tracer_node)

func _exit_tree() -> void:
	if _tracer_node != null and is_instance_valid(_tracer_node) and _tracer_node.get_parent() != self:
		_tracer_node.queue_free()

func _process(delta: float) -> void:
	if _fire_cd > 0.0:
		_fire_cd -= delta
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			if muzzle_flash != null: muzzle_flash.visible = false
			if muzzle_light != null: muzzle_light.visible = false
	if _tracer_timer > 0.0:
		_tracer_timer -= delta
		if _tracer_timer <= 0.0 and _tracer_node != null:
			_tracer_node.visible = false
	if is_reloading:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			is_reloading = false
			ammo = config.mag_size
			emit_signal("reload_finished")

func reset_engagement() -> void:
	_fire_cd = randf_range(config.first_shot_delay_min_s, config.first_shot_delay_max_s)

func try_fire(target: Node3D) -> bool:
	if owner_cop == null or owner_cop.is_dead or target == null or not is_instance_valid(target):
		return false
	if is_reloading or _fire_cd > 0.0:
		return false
	if ammo <= 0:
		start_reload()
		return false

	ammo -= 1
	_fire_cd = randf_range(config.fire_interval_min_s, config.fire_interval_max_s)

	# Always fire from chest/eye height so shots never clip into floor curbs
	var from_pt := owner_cop.global_position + Vector3(0.0, 1.42, 0.0)
	if muzzle_point != null and muzzle_point.global_position.y > owner_cop.global_position.y + 0.9:
		from_pt = muzzle_point.global_position
	var to_pt := target.global_position + Vector3(0.0, 1.15, 0.0)
	var dist := from_pt.distance_to(to_pt)

	# Distance-based hit probability + moving penalty
	var chance := config.hit_chance_far
	if dist <= 8.0:
		chance = config.hit_chance_close
	elif dist <= 20.0:
		chance = config.hit_chance_mid
	if target.get("is_sprinting") == true or target.get("driving_vehicle") != null:
		chance = maxf(0.10, chance - config.moving_target_penalty)

	var roll := randf()
	var end_pt := to_pt
	var did_hit_player := false

	# Check wall occlusion first
	var space := owner_cop.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from_pt, to_pt, 1 | 2)
	q.exclude = [owner_cop.get_rid()]
	var hit := space.intersect_ray(q)
	var blocked_by_wall := false
	if not hit.is_empty():
		var col = hit.get("collider")
		if col != target:
			end_pt = hit.get("position", end_pt)
			blocked_by_wall = true

	if not blocked_by_wall:
		if roll <= chance and target.has_method("take_damage"):
			target.take_damage(config.gun_damage)
			did_hit_player = true
			Input.vibrate_handheld(45)
		else:
			end_pt = to_pt + Vector3(randf_range(-0.85, 0.85), randf_range(-0.35, 0.55), randf_range(-0.85, 0.85))

	# Visuals & sound
	if muzzle_flash != null: muzzle_flash.visible = true
	if muzzle_light != null: muzzle_light.visible = true
	_flash_timer = config.muzzle_flash_s
	if sfx_shot != null:
		sfx_shot.play()
	_show_tracer(from_pt, end_pt)
	emit_signal("shot_fired", did_hit_player)
	return true

func start_reload() -> void:
	if is_reloading:
		return
	is_reloading = true
	_reload_timer = config.reload_time_s
	if sfx_reload != null:
		sfx_reload.play()
	emit_signal("reload_started")

func _show_tracer(a: Vector3, b: Vector3) -> void:
	if _tracer_node == null or not is_instance_valid(_tracer_node):
		return
	var len := a.distance_to(b)
	if len < 0.1:
		return
	var bm := BoxMesh.new()
	bm.size = Vector3(0.03, 0.03, len)
	_tracer_node.mesh = bm
	_tracer_node.global_position = (a + b) * 0.5
	_tracer_node.look_at(b, Vector3.UP)
	_tracer_node.visible = true
	_tracer_timer = config.tracer_duration_s

func _find_skeleton(n: Node) -> Skeleton3D:
	if n == null:
		return null
	if n is Skeleton3D:
		return n as Skeleton3D
	for c in n.get_children():
		var s := _find_skeleton(c)
		if s != null:
			return s
	return null
