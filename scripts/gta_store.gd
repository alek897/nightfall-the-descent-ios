extends Node3D

@onready var jason: CharacterBody3D = $Jason
@onready var hud: CanvasLayer = $HUD

var _half_x: float = 5.8
var _half_z: float = 5.8
var _ui_layer: CanvasLayer = null

func _ready() -> void:
	GameSettings.apply_all()
	_build_environment()
	_load_store_with_collisions()
	_setup_jason()
	_build_ui()

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.08, 0.10, 0.14)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.95, 0.96, 1.0)
	env.ambient_light_energy = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.10
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.10
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.09
	env.adjustment_saturation = 1.14
	we.environment = env
	add_child(we)

func _compute_aabb(node: Node, xform: Transform3D) -> AABB:
	var result := AABB()
	var has_any := false
	var cur := xform
	if node is Node3D:
		cur = xform * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var b := mi.mesh.get_aabb()
			for cx in [0.0, 1.0]:
				for cy in [0.0, 1.0]:
					for cz in [0.0, 1.0]:
						var pt := cur * (b.position + b.size * Vector3(cx, cy, cz))
						if not has_any:
							result = AABB(pt, Vector3.ZERO)
							has_any = true
						else:
							result = result.expand(pt)
	for ch in node.get_children():
		var cb := _compute_aabb(ch, cur)
		if cb.size != Vector3.ZERO:
			if not has_any:
				result = cb
				has_any = true
			else:
				result = result.merge(cb)
	return result

func _add_trimesh_and_enhance(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			# Crisp PBR sheen on store floor/shelves for rich GTA 5 look
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat is StandardMaterial3D:
					var m := mat.duplicate() as StandardMaterial3D
					m.roughness = 0.56
					m.metallic = 0.08
					m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
					mi.set_surface_override_material(s, m)
			mi.create_trimesh_collision()
			for ch in mi.get_children():
				if ch is StaticBody3D:
					var sb := ch as StaticBody3D
					sb.collision_layer = 1
					sb.collision_mask = 1
	for ch in node.get_children():
		_add_trimesh_and_enhance(ch)

func _add_wall(pos: Vector3, sz: Vector3) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 1
	sb.position = pos
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = sz
	cs.shape = bx
	sb.add_child(cs)
	add_child(sb)

func _load_store_with_collisions() -> void:
	var model_path := "res://assets/models/gta_store.glb"
	if ResourceLoader.exists(model_path):
		var sc := load(model_path) as PackedScene
		if sc != null:
			var inst := sc.instantiate()
			inst.name = "GtaStoreModel"
			add_child(inst)
			# Auto-scale raw microscopic 0.01m GLB up to real 3.45m ceiling height!
			var raw := _compute_aabb(inst, Transform3D.IDENTITY)
			if raw.size.y > 0.0001:
				var s_val: float = 3.45 / raw.size.y
				inst.scale = Vector3.ONE * s_val
				var cx: float = (raw.position.x + raw.size.x * 0.5) * s_val
				var cy: float = raw.position.y * s_val
				var cz: float = (raw.position.z + raw.size.z * 0.5) * s_val
				inst.position = Vector3(-cx, -cy, -cz)
				_half_x = maxf(3.2, raw.size.x * s_val * 0.5 - 0.35)
				_half_z = maxf(3.2, raw.size.z * s_val * 0.5 - 0.35)
			_add_trimesh_and_enhance(inst)

	# Safety floor right below Y = 0.0
	_add_wall(Vector3(0.0, -0.5, 0.0), Vector3(_half_x * 2.5 + 8.0, 1.0, _half_z * 2.5 + 8.0))
	# 4 solid perimeter containment walls matching store bounds
	_add_wall(Vector3(0.0, 2.0, -_half_z - 0.4), Vector3(_half_x * 2.4, 4.4, 0.8))
	_add_wall(Vector3(0.0, 2.0, _half_z + 0.4), Vector3(_half_x * 2.4, 4.4, 0.8))
	_add_wall(Vector3(-_half_x - 0.4, 2.0, 0.0), Vector3(0.8, 4.4, _half_z * 2.4))
	_add_wall(Vector3(_half_x + 0.4, 2.0, 0.0), Vector3(0.8, 4.4, _half_z * 2.4))

	# Rich GTA 5 store fluorescent overhead lighting
	var grid_x := [-_half_x * 0.45, 0.0, _half_x * 0.45]
	var grid_z := [-_half_z * 0.45, _half_z * 0.45]
	for lx in grid_x:
		for lz in grid_z:
			var ol := OmniLight3D.new()
			ol.position = Vector3(lx, 3.05, lz)
			ol.light_color = Color(0.98, 0.96, 0.90) if lz > 0 else Color(0.90, 0.95, 1.0)
			ol.light_energy = 1.65
			ol.omni_range = 10.5
			ol.shadow_enabled = false
			add_child(ol)

func _setup_jason() -> void:
	if jason == null:
		return
	jason.global_position = Vector3(0.0, 0.08, _half_z * 0.45)
	jason.rotation = Vector3(0.0, 0.0, 0.0)
	jason.floor_max_angle = deg_to_rad(50.0)
	jason.floor_snap_length = 0.30
	if hud != null and hud.has_method("set_active_player"):
		hud.set_active_player(jason)

func _make_pill(bg: Color, bd: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.border_color = bd
	sb.corner_radius_top_left = 14
	sb.corner_radius_top_right = 14
	sb.corner_radius_bottom_left = 14
	sb.corner_radius_bottom_right = 14
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	return sb

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 12
	add_child(_ui_layer)

	var lbl := Label.new()
	lbl.text = "МАГАЗИН 24/7 • GTA 5 HD"
	lbl.position = Vector2(16, 10)
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	_ui_layer.add_child(lbl)

	var bar := HBoxContainer.new()
	bar.position = Vector2(16, 32)
	bar.add_theme_constant_override("separation", 6)
	_ui_layer.add_child(bar)

	var make_nav := func(txt: String, col: Color, scene_path: String) -> void:
		var b := Button.new()
		b.text = txt
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 11)
		b.add_theme_stylebox_override("normal", _make_pill(col, Color(1, 1, 1, 0.42)))
		b.add_theme_stylebox_override("pressed", _make_pill(Color(1, 1, 1, 0.35), Color.WHITE))
		b.add_theme_color_override("font_color", Color.WHITE)
		b.pressed.connect(func():
			GameSettings.next_scene_path = scene_path
			get_tree().change_scene_to_file("res://scenes/LoadingScreen.tscn")
		)
		bar.add_child(b)

	make_nav.call("ДОМ SWEET", Color(0.28, 0.18, 0.42, 0.88), "res://scenes/SweetHouse.tscn")
	make_nav.call("ДОМ #1", Color(0.14, 0.16, 0.22, 0.88), "res://scenes/LivingRoom.tscn")
	make_nav.call("АВТО", Color(0.12, 0.24, 0.40, 0.88), "res://scenes/TestPolygon.tscn")
	make_nav.call("NPC", Color(0.18, 0.28, 0.22, 0.88), "res://scenes/NpcPolygon.tscn")

func _physics_process(_delta: float) -> void:
	if jason != null:
		if jason.global_position.y < -0.5:
			jason.global_position.y = 0.08
			jason.velocity.y = 0.0
		jason.global_position.x = clampf(jason.global_position.x, -_half_x + 0.1, _half_x - 0.1)
		jason.global_position.z = clampf(jason.global_position.z, -_half_z + 0.1, _half_z - 0.1)
