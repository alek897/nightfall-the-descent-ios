extends Node
## Грузит модели и компилирует шейдеры за экраном загрузки,
## чтобы не было фризов при первом выстреле, спавне машины и убийстве.

const CombatVFX = preload("res://scripts/CombatVFX.gd")

var _held: Array = []          # ресурсы текущей сцены (прошлой — освобождаются)
var smoke_mat := StandardMaterial3D.new()
var fire_mat := StandardMaterial3D.new()
var burnt_mat := StandardMaterial3D.new()
var clear_mat := StandardMaterial3D.new()

func _ready() -> void:
	smoke_mat.albedo_texture = load("res://assets/textures/fx/smoke_1.png")
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smoke_mat.vertex_color_use_as_albedo = true
	fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire_mat.albedo_color = Color(1.0, 0.45, 0.05)
	burnt_mat.albedo_color = Color(0.05, 0.045, 0.04)
	burnt_mat.roughness = 1.0
	clear_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	clear_mat.albedo_color = Color(1, 1, 1, 0)

func run(scene: Node, paths: Array) -> void:
	var cover := CanvasLayer.new()
	cover.layer = 100
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.04, 0.07)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.add_child(bg)
	var label := Label.new()
	label.text = "ЗАГРУЗКА…"
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cover.add_child(label)
	scene.add_child(cover)

	var held: Array = []
	for p in paths:
		if ResourceLoader.exists(p):
			held.append(load(p))
	_held = held

	await get_tree().process_frame
	if not is_instance_valid(scene):
		return
	var cam: Camera3D = scene.get_viewport().get_camera_3d()
	if cam == null:
		cover.queue_free()
		return
	var at: Vector3 = cam.global_position - cam.global_basis.z * 4.0

	var holder := Node3D.new()
	scene.add_child(holder)
	holder.global_position = at
	for r in held:
		if r is PackedScene:
			var pivot := Node3D.new()
			pivot.scale = Vector3.ONE * 0.02
			pivot.add_child((r as PackedScene).instantiate())
			holder.add_child(pivot)
	for m in [burnt_mat, clear_mat]:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3.ONE * 0.05
		mi.mesh = box
		mi.material_override = m
		holder.add_child(mi)
	for m in [smoke_mat, fire_mat]:
		var parts := CPUParticles3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * 0.05
		quad.material = m
		parts.mesh = quad
		parts.amount = 2
		holder.add_child(parts)

	var fx = CombatVFX.host(scene)
	fx.warmup(at)
	for i in 4:
		await get_tree().process_frame
	if not is_instance_valid(scene):
		return
	fx.clear_all()
	holder.queue_free()
	cover.queue_free()
