extends Node3D

@onready var room_holder: Node3D = $RoomMeshHolder
@onready var fireplace_light: OmniLight3D = $Lighting/FireplaceLight
@onready var tv_light: SpotLight3D = $Lighting/TVBounceLight
@onready var win_l: OmniLight3D = $Lighting/WindowMoonL
@onready var win_r: OmniLight3D = $Lighting/WindowMoonR
@onready var jason: JasonController = $Jason

var _t := 0.0
var _pickups: Array[Dictionary] = []
var _cash_audio: AudioStreamPlayer = null

const PICKUP_DEFS := [
	{"id": "cash_table", "pos": Vector3(-0.05, 0.65, -2.05), "amount": 500},
	{"id": "cash_dj", "pos": Vector3(2.10, 0.92, -1.45), "amount": 750},
	{"id": "cash_console", "pos": Vector3(-2.15, 0.78, 0.45), "amount": 350}
]

func _ready() -> void:
	GameSettings.set_stage("LivingRoom:_ready_start")
	var r_scene: PackedScene = load("res://assets/models/living_room.glb")
	if r_scene:
		var r := r_scene.instantiate()
		room_holder.add_child(r)
		_add_interior_collisions(r)
	_setup_fireplace_fx()
	_setup_room_audio()
	_spawn_cash_pickups()
	_setup_polygon_door()
	GameSettings.set_stage("LivingRoom:_ready_done")

func _add_interior_collisions(root: Node) -> void:
	for c in root.get_children():
		if c.name == "Object_0":
			continue
		if c is MeshInstance3D and c.mesh != null:
			if "Object_0" in c.mesh.resource_name:
				continue
			c.create_trimesh_collision()
		_add_interior_collisions(c)

func _make_glow_tex(col_inner: Color, col_outer: Color) -> GradientTexture2D:
	var grad := Gradient.new()
	grad.colors = PackedColorArray([col_inner, col_outer, Color(col_outer.r, col_outer.g, col_outer.b, 0.0)])
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	return tex

func _setup_fireplace_fx() -> void:
	var fx_root := Node3D.new()
	fx_root.name = "FireplaceFX"
	fx_root.position = Vector3(0.0, 0.24, -4.60)
	add_child(fx_root)

	var flames := CPUParticles3D.new()
	flames.amount = 34
	flames.lifetime = 0.72
	flames.preprocess = 1.0
	flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	flames.emission_box_extents = Vector3(0.42, 0.04, 0.08)
	flames.direction = Vector3(0.0, 1.0, 0.0)
	flames.spread = 16.0
	flames.gravity = Vector3(0.0, 1.35, 0.0)
	flames.initial_velocity_min = 0.28
	flames.initial_velocity_max = 0.72
	flames.scale_amount_min = 0.18
	flames.scale_amount_max = 0.36

	var f_grad := Gradient.new()
	f_grad.colors = PackedColorArray([
		Color(1.0, 0.92, 0.45, 0.85),
		Color(1.0, 0.45, 0.08, 0.75),
		Color(0.85, 0.12, 0.02, 0.0)
	])
	f_grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	flames.color_ramp = f_grad

	var f_mat := StandardMaterial3D.new()
	f_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	f_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	f_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	f_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	f_mat.vertex_color_use_as_albedo = true
	f_mat.albedo_texture = _make_glow_tex(Color(1.0, 0.85, 0.4, 1.0), Color(1.0, 0.35, 0.05, 0.6))
	f_mat.disable_receive_shadows = true
	flames.mesh = QuadMesh.new()
	flames.mesh.size = Vector2(0.45, 0.55)
	flames.mesh.material = f_mat
	fx_root.add_child(flames)

	var sparks := CPUParticles3D.new()
	sparks.amount = 18
	sparks.lifetime = 1.25
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	sparks.emission_box_extents = Vector3(0.40, 0.05, 0.06)
	sparks.direction = Vector3(0.0, 1.0, 0.0)
	sparks.spread = 28.0
	sparks.gravity = Vector3(0.0, 0.45, 0.0)
	sparks.initial_velocity_min = 0.35
	sparks.initial_velocity_max = 0.85
	sparks.scale_amount_min = 0.04
	sparks.scale_amount_max = 0.09

	var s_mat := StandardMaterial3D.new()
	s_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	s_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	s_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	s_mat.albedo_texture = _make_glow_tex(Color(1.0, 0.9, 0.5, 1.0), Color(1.0, 0.4, 0.05, 0.5))
	sparks.mesh = QuadMesh.new()
	sparks.mesh.size = Vector2(0.22, 0.22)
	sparks.mesh.material = s_mat
	fx_root.add_child(sparks)

func _setup_room_audio() -> void:
	var fp_stream: AudioStream = load("res://assets/audio/fireplace_crackling.wav")
	if fp_stream:
		var fp_audio := AudioStreamPlayer3D.new()
		fp_audio.stream = fp_stream
		fp_audio.position = Vector3(0.0, 0.42, -4.60)
		fp_audio.unit_size = 2.4
		fp_audio.max_distance = 9.0
		fp_audio.volume_db = -3.0
		fp_audio.autoplay = true
		fp_audio.finished.connect(func():
			if is_inside_tree(): fp_audio.play()
		)
		add_child(fp_audio)

	var city_stream: AudioStream = load("res://assets/audio/night_city_ambient.wav")
	if city_stream:
		var city_audio := AudioStreamPlayer.new()
		city_audio.stream = city_stream
		city_audio.volume_db = -13.5
		city_audio.autoplay = true
		city_audio.finished.connect(func():
			if is_inside_tree(): city_audio.play()
		)
		add_child(city_audio)

	_cash_audio = AudioStreamPlayer.new()
	_cash_audio.stream = load("res://assets/audio/cash_pickup.wav")
	_cash_audio.volume_db = -2.0
	add_child(_cash_audio)

func _spawn_cash_pickups() -> void:
	for pd in PICKUP_DEFS:
		var pid: String = pd["id"]
		if pid in GameSettings.collected_pickups:
			continue
		var holder := Node3D.new()
		holder.position = pd["pos"]
		add_child(holder)

		var mesh_inst := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.26, 0.08, 0.14)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.22, 0.78, 0.34, 1.0)
		mat.emission_enabled = true
		mat.emission = Color(0.25, 0.90, 0.38, 1.0)
		mat.emission_energy_multiplier = 1.4
		box.material = mat
		mesh_inst.mesh = box
		holder.add_child(mesh_inst)

		var glow := OmniLight3D.new()
		glow.light_color = Color(0.30, 0.95, 0.42, 1.0)
		glow.light_energy = 0.65
		glow.omni_range = 1.6
		holder.add_child(glow)

		_pickups.append({"id": pid, "node": holder, "base_y": pd["pos"].y, "amount": pd["amount"]})

func _process(delta: float) -> void:
	_t += delta
	if fireplace_light:
		fireplace_light.light_energy = 2.55 + sin(_t * 11.3) * 0.28 + sin(_t * 23.7) * 0.16
	if tv_light:
		tv_light.light_energy = 1.25 + sin(_t * 3.8) * 0.18

	# Dynamic day/night window light based on real GTA game time
	var hr := GameSettings.game_minutes / 60.0
	var is_day := hr >= 6.5 and hr < 19.5
	var win_col := Color(1.0, 0.90, 0.72) if is_day else Color(0.55, 0.72, 1.0)
	var win_e := 1.45 if is_day else 0.85
	if win_l:
		win_l.light_color = win_col
		win_l.light_energy = win_e
	if win_r:
		win_r.light_color = win_col
		win_r.light_energy = win_e

	# Rotate & check GTA cash pickups
	if jason:
		var j_xz := Vector2(jason.global_position.x, jason.global_position.z)
		for i in range(_pickups.size() - 1, -1, -1):
			var pk: Dictionary = _pickups[i]
			var n: Node3D = pk["node"]
			n.rotation.y += delta * 2.2
			n.position.y = pk["base_y"] + sin(_t * 3.0 + float(i)) * 0.05
			var p_xz := Vector2(n.position.x, n.position.z)
			if j_xz.distance_to(p_xz) < 1.15:
				GameSettings.collected_pickups.append(pk["id"])
				GameSettings.add_money(pk["amount"])
				if _cash_audio:
					_cash_audio.play()
				n.queue_free()
				_pickups.remove_at(i)

func _setup_polygon_door() -> void:
	var door_pos := Vector3(2.25, -0.12, 3.45)
	var ring := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.62
	cyl.bottom_radius = 0.62
	cyl.height = 0.04
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.294, 0.639, 0.890, 0.85)
	mat.emission_enabled = true
	mat.emission = Color(0.294, 0.639, 0.890, 1.0)
	mat.emission_energy_multiplier = 2.0
	cyl.material = mat
	ring.mesh = cyl
	ring.position = door_pos + Vector3(0, 0.03, 0)
	add_child(ring)
	if jason:
		jason.set_door_portal(door_pos, "НА ПОЛИГОН", "res://scenes/TestPolygon.tscn")
