extends Node3D
## Все боевые эффекты сцены: осколки, искры, гильзы, дым, вспышки, трассеры, следы пуль, кровь.
## Всё в пулах — количество объектов ограничено (60 FPS на iPhone).

const TEX := "res://assets/textures/fx/"
const MAX_DECALS := 90
const MAX_SPRITES := 56

class Swarm:
	var mm := MultiMesh.new()
	var node := MultiMeshInstance3D.new()
	var count: int = 0
	var pos := PackedVector3Array()
	var vel := PackedVector3Array()
	var spin := PackedVector3Array()
	var ang := PackedVector3Array()
	var life := PackedFloat32Array()
	var size := PackedFloat32Array()
	var ground := PackedFloat32Array()
	var bounced := PackedByteArray()
	var head: int = 0
	var gravity: float = 14.0
	var bounce: float = 0.3
	var stretch: bool = false
	var kind: String = ""

	func setup(n: int, mesh: Mesh, mat: Material, g: float, b: float) -> void:
		count = n
		gravity = g
		bounce = b
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = n
		node.multimesh = mm
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = AABB(Vector3(-600, -60, -600), Vector3(1200, 240, 1200))
		pos.resize(n)
		vel.resize(n)
		spin.resize(n)
		ang.resize(n)
		life.resize(n)
		size.resize(n)
		ground.resize(n)
		bounced.resize(n)
		for i in n:
			life[i] = 0.0
			mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))

	func emit(at: Vector3, v: Vector3, s: float, t: float, floor_h: float, color: Color) -> void:
		var i: int = head
		head = (head + 1) % count
		pos[i] = at
		vel[i] = v
		size[i] = s
		life[i] = t
		ground[i] = floor_h
		bounced[i] = 0
		ang[i] = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		spin[i] = Vector3(randf_range(-14, 14), randf_range(-14, 14), randf_range(-14, 14))
		mm.set_instance_color(i, color)

	func update(delta: float, host: Node) -> void:
		for i in count:
			if life[i] <= 0.0:
				continue
			life[i] -= delta
			if life[i] <= 0.0:
				mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), pos[i]))
				continue
			var v: Vector3 = vel[i]
			if v != Vector3.ZERO:
				v.y -= gravity * delta
				var at: Vector3 = pos[i] + v * delta
				if at.y < ground[i] and v.y < 0.0:
					at.y = ground[i]
					if bounced[i] == 0:
						bounced[i] = 1
						host._on_first_bounce(kind, at)
					if absf(v.y) < 0.8:
						v = Vector3.ZERO
						ang[i] = Vector3(0.0, ang[i].y, 0.0)
					else:
						v = Vector3(v.x * 0.55, -v.y * bounce, v.z * 0.55)
						spin[i] = spin[i] * 0.6
				pos[i] = at
				vel[i] = v
				if v != Vector3.ZERO:
					ang[i] = ang[i] + spin[i] * delta
			var s: float = size[i] * minf(1.0, life[i] * 2.5)
			var basis: Basis
			if stretch and v.length_squared() > 0.25:
				var z: Vector3 = v.normalized()
				var x: Vector3 = z.cross(Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT).normalized()
				var y: Vector3 = z.cross(x)
				var long: float = clampf(v.length() * 0.22, 0.4, 2.2)
				basis = Basis(x * s, y * s, z * s * long)
			else:
				basis = Basis.from_euler(ang[i]) * Basis.from_scale(Vector3.ONE * s)
			mm.set_instance_transform(i, Transform3D(basis, pos[i]))

var _swarms: Dictionary = {}
var _tex: Dictionary = {}
var _sprites: Array[Dictionary] = []
var _sprite_head: int = 0
var _decals: Array = []
var _decal_mats: Dictionary = {}
var _quad := QuadMesh.new()
var _sh_mix: Shader = null
var _sh_add: Shader = null
var _tracers: Array[Dictionary] = []
var _tracer_head: int = 0
var _bounce_sfx_cd: float = 0.0

func _ready() -> void:
	_quad.size = Vector2.ONE
	for n in ["smoke_1", "smoke_2", "flash_1", "flash_2", "glow", "hole_concrete", "hole_metal", "crack_glass", "blood_1", "blood_2", "blood_3", "blood_pool"]:
		_tex[n] = load(TEX + n + ".png")
	_sh_mix = _make_shader("blend_mix")
	_sh_add = _make_shader("blend_add")
	_build_swarms()
	_build_sprites()
	_build_tracers()

func _make_shader(blend: String) -> Shader:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, """ + blend + """, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);
uniform float roll = 0.0;
void vertex() {
	float c = cos(roll);
	float s = sin(roll);
	vec2 v = vec2(VERTEX.x * c - VERTEX.y * s, VERTEX.x * s + VERTEX.y * c);
	float k = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	VERTEX = vec3(v * k, 0.0);
}
void fragment() {
	vec4 t = texture(tex, UV);
	ALBEDO = t.rgb * tint.rgb;
	ALPHA = t.a * tint.a;
}
"""
	return sh

func _mat(unshaded: bool, alpha: bool, additive: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m

# неровный "осколок": тетраэдр
func _shard_mesh(flat: float) -> ArrayMesh:
	var v: Array[Vector3] = [Vector3(1.0, 0.0, -0.2), Vector3(-0.7, 0.1, -0.8), Vector3(-0.3, -0.1, 0.9), Vector3(0.0, flat, 0.0)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in [[0, 2, 1], [0, 1, 3], [1, 2, 3], [2, 0, 3]]:
		for i in f:
			st.add_vertex(v[i])
	st.generate_normals()
	return st.commit()

func _add_swarm(name_: String, n: int, mesh: Mesh, mat: Material, g: float, b: float) -> Swarm:
	var s := Swarm.new()
	s.kind = name_
	s.setup(n, mesh, mat, g, b)
	add_child(s.node)
	_swarms[name_] = s
	return s

func _build_swarms() -> void:
	_add_swarm("chip", 170, _shard_mesh(0.8), _mat(false, false, false), 14.0, 0.32)
	_add_swarm("glass", 170, _shard_mesh(0.12), _mat(true, true, false), 14.0, 0.26)
	var spark := BoxMesh.new()
	spark.size = Vector3(1.0, 1.0, 9.0)
	var sp := _add_swarm("spark", 110, spark, _mat(true, true, true), 9.0, 0.4)
	sp.stretch = true
	_add_swarm("blood", 100, _shard_mesh(0.7), _mat(true, false, false), 13.0, 0.0)
	var shell := CylinderMesh.new()
	shell.top_radius = 0.2
	shell.bottom_radius = 0.2
	shell.height = 1.0
	shell.radial_segments = 6
	shell.rings = 0
	var brass := _mat(false, false, false)
	brass.metallic = 0.8
	brass.roughness = 0.35
	_add_swarm("shell", 48, shell, brass, 12.0, 0.45)

func _on_first_bounce(kind: String, at: Vector3) -> void:
	if kind == "blood":
		if randf() < 0.2:
			decal("blood_%d" % randi_range(1, 3), at, Vector3.UP, randf_range(0.08, 0.2))
		return
	if _bounce_sfx_cd > 0.0:
		return
	if kind == "shell":
		AudioManager.play_at("shell", at, -10.0)
		_bounce_sfx_cd = 0.07
	elif kind == "glass" and randf() < 0.5:
		AudioManager.play_at("impact_glass", at, -16.0, 1.5)
		_bounce_sfx_cd = 0.09

func _build_sprites() -> void:
	for i in MAX_SPRITES:
		var mi := MeshInstance3D.new()
		mi.mesh = _quad
		var mat := ShaderMaterial.new()
		mat.shader = _sh_mix
		var mat_add := ShaderMaterial.new()
		mat_add.shader = _sh_add
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_sprites.append({"mi": mi, "mat": mat, "mix": mat, "add": mat_add, "t": 0.0, "dur": 1.0, "s0": 1.0, "s1": 1.0, "col": Color.WHITE, "vel": Vector3.ZERO, "roll": 0.0, "rv": 0.0})

func sprite(tex: String, at: Vector3, s0: float, s1: float, dur: float, col: Color, vel: Vector3 = Vector3.ZERO, additive: bool = false) -> void:
	var d: Dictionary = _sprites[_sprite_head]
	_sprite_head = (_sprite_head + 1) % MAX_SPRITES
	# два готовых материала вместо смены шейдера на каждом выстреле
	var mat: ShaderMaterial = d["add"] if additive else d["mix"]
	d["mat"] = mat
	mat.set_shader_parameter("tex", _tex[tex])
	mat.set_shader_parameter("tint", col)
	var roll: float = randf() * TAU
	mat.set_shader_parameter("roll", roll)
	var mi: MeshInstance3D = d["mi"]
	mi.material_override = mat
	mi.global_position = at
	mi.scale = Vector3.ONE * s0
	mi.visible = true
	d["t"] = 0.0
	d["dur"] = dur
	d["s0"] = s0
	d["s1"] = s1
	d["col"] = col
	d["vel"] = vel
	d["roll"] = roll
	d["rv"] = randf_range(-1.2, 1.2)

func _build_tracers() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(0.012, 0.012, 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(1.0, 0.75, 0.35, 0.75)
	for i in 12:
		var mi := MeshInstance3D.new()
		mi.mesh = box
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_tracers.append({"mi": mi, "from": Vector3.ZERO, "dir": Vector3.FORWARD, "len": 0.0, "d": 0.0, "on": false})

func tracer(from: Vector3, to: Vector3) -> void:
	var diff: Vector3 = to - from
	var dist: float = diff.length()
	if dist < 2.0:
		return
	var t: Dictionary = _tracers[_tracer_head]
	_tracer_head = (_tracer_head + 1) % _tracers.size()
	t["from"] = from
	t["dir"] = diff / dist
	t["len"] = dist
	t["d"] = 0.6
	t["on"] = true

func _process(delta: float) -> void:
	_bounce_sfx_cd = maxf(0.0, _bounce_sfx_cd - delta)
	for k in _swarms:
		_swarms[k].update(delta, self)
	for d in _sprites:
		var mi: MeshInstance3D = d["mi"]
		if not mi.visible:
			continue
		d["t"] = float(d["t"]) + delta
		var u: float = float(d["t"]) / float(d["dur"])
		if u >= 1.0:
			mi.visible = false
			continue
		var grow: float = 1.0 - (1.0 - u) * (1.0 - u)
		mi.scale = Vector3.ONE * lerpf(d["s0"], d["s1"], grow)
		var v: Vector3 = d["vel"]
		mi.global_position += v * delta
		d["vel"] = v * exp(-3.0 * delta)
		var col: Color = d["col"]
		col.a *= (1.0 - u) * (1.0 - u * 0.5)
		var mat: ShaderMaterial = d["mat"]
		mat.set_shader_parameter("tint", col)
		d["roll"] = float(d["roll"]) + float(d["rv"]) * delta
		mat.set_shader_parameter("roll", d["roll"])
	for t in _tracers:
		var mi: MeshInstance3D = t["mi"]
		if not t["on"]:
			continue
		var head_d: float = float(t["d"]) + 190.0 * delta
		var tail: float = maxf(0.0, head_d - 3.2)
		var full: float = t["len"]
		t["d"] = head_d
		if tail >= full:
			t["on"] = false
			mi.visible = false
			continue
		var front: float = minf(head_d, full)
		var seg: float = maxf(front - tail, 0.05)
		var dir: Vector3 = t["dir"]
		var z: Vector3 = dir
		var x: Vector3 = z.cross(Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT).normalized()
		var y: Vector3 = z.cross(x)
		mi.global_transform = Transform3D(Basis(x, y, z * seg), (t["from"] as Vector3) + dir * (tail + seg * 0.5))
		mi.visible = true

# ---------- следы на поверхностях ----------
func decal(tex: String, at: Vector3, normal: Vector3, s: float, parent: Node3D = null) -> MeshInstance3D:
	if not _decal_mats.has(tex):
		var m := StandardMaterial3D.new()
		m.albedo_texture = _tex[tex]
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 0.35 if tex.begins_with("blood") else 0.9
		if tex == "crack_glass":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(1, 1, 1, 0.82)
		_decal_mats[tex] = m
	var mi: MeshInstance3D = null
	# следы на уничтоженных машинах удаляются вместе с ними
	_decals = _decals.filter(func(d): return is_instance_valid(d))
	if _decals.size() >= MAX_DECALS:
		mi = _decals.pop_front()
		mi.get_parent().remove_child(mi)
	else:
		mi = MeshInstance3D.new()
		mi.mesh = _quad
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var host_node: Node = parent if parent != null else self
	host_node.add_child(mi)
	_decals.append(mi)
	mi.material_override = _decal_mats[tex]
	var n: Vector3 = normal.normalized()
	if n.length_squared() < 0.5:
		n = Vector3.UP
	var x: Vector3 = n.cross(Vector3.UP if absf(n.y) < 0.95 else Vector3.RIGHT).normalized()
	x = x.rotated(n, randf() * TAU)
	var y: Vector3 = n.cross(x)
	mi.global_transform = Transform3D(Basis(x * s, y * s, n), at + n * randf_range(0.006, 0.014))
	mi.visible = true
	return mi

func clear_decals_in(box: AABB) -> void:
	for mi in _decals:
		if is_instance_valid(mi) and box.has_point(mi.global_position):
			mi.visible = false

func _floor_under(at: Vector3) -> float:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.05, at + Vector3.DOWN * 8.0, 1)
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return at.y - 1.3
	return (hit["position"] as Vector3).y + 0.012

func _rand_dir(n: Vector3, spread: float) -> Vector3:
	var r := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1))
	return (n + r * spread).normalized()

func _far(at: Vector3) -> bool:
	var cam: Camera3D = get_viewport().get_camera_3d()
	return cam != null and cam.global_position.distance_squared_to(at) > 3600.0

# ---------- дуло ----------
func muzzle(at: Vector3, dir: Vector3, k: float = 1.0) -> void:
	var tex: String = "flash_1" if randf() < 0.5 else "flash_2"
	sprite(tex, at + dir * 0.05, 0.30 * k, 0.40 * k, 0.055, Color(1, 1, 1, 1), Vector3.ZERO, true)
	sprite(tex, at + dir * 0.17, 0.17 * k, 0.22 * k, 0.045, Color(1, 0.9, 0.8, 1), Vector3.ZERO, true)
	sprite("glow", at, 0.8 * k, 0.9 * k, 0.07, Color(1, 0.8, 0.5, 0.45), Vector3.ZERO, true)
	for i in 2:
		var v: Vector3 = dir * randf_range(0.7, 2.2) + Vector3(randf_range(-0.2, 0.2), randf_range(0.1, 0.45), randf_range(-0.2, 0.2))
		sprite("smoke_%d" % (i + 1), at + dir * 0.08, 0.07 * k, randf_range(0.32, 0.55) * k, randf_range(0.55, 0.95), Color(0.75, 0.74, 0.72, 0.30), v)
	if randf() < 0.6:
		for i in 3:
			_swarms["spark"].emit(at, _rand_dir(dir, 0.35) * randf_range(3.0, 8.0), 0.004, randf_range(0.05, 0.12), at.y - 2.0, Color(1.0, 0.7, 0.3, 1.0))

## тонкий дымок из ствола после очереди
func barrel_smoke(at: Vector3) -> void:
	sprite("smoke_%d" % randi_range(1, 2), at, 0.035, randf_range(0.16, 0.26), randf_range(0.8, 1.3), Color(0.82, 0.82, 0.84, 0.22), Vector3(randf_range(-0.08, 0.08), randf_range(0.3, 0.55), randf_range(-0.08, 0.08)))

func shell(at: Vector3, right: Vector3) -> void:
	var v: Vector3 = right * randf_range(1.3, 2.2) + Vector3.UP * randf_range(1.2, 2.2) + Vector3(randf_range(-0.3, 0.3), 0.0, randf_range(-0.3, 0.3))
	_swarms["shell"].emit(at, v, 0.032, 5.0, _floor_under(at), Color(0.86, 0.66, 0.28))

# ---------- попадания ----------
func impact(at: Vector3, normal: Vector3, dir: Vector3, surf: String, stick: Node3D = null) -> void:
	if _far(at):
		return
	var n: Vector3 = normal.normalized()
	if n.dot(dir) > 0.0:
		n = -n
	var floor_h: float = _floor_under(at + n * 0.1)
	var refl: Vector3 = dir.bounce(n).normalized()
	match surf:
		"glass":
			decal("crack_glass", at, n, randf_range(0.2, 0.32) if stick != null else randf_range(0.34, 0.62), stick)
			for i in 18:
				var out: Vector3 = _rand_dir(n if i < 11 else dir, 0.7)
				var tint: float = randf_range(0.8, 1.0)
				_swarms["glass"].emit(at + out * 0.03, out * randf_range(1.0, 4.2), randf_range(0.012, 0.038), randf_range(3.0, 6.0), floor_h, Color(0.72 * tint, 0.9 * tint, 0.95, randf_range(0.4, 0.75)))
			_sparks(at, n, 4, Color(0.9, 0.95, 1.0), floor_h)
			sprite("smoke_1", at + n * 0.05, 0.08, 0.42, 0.45, Color(0.92, 0.96, 0.98, 0.4), n * 1.1)
			AudioManager.play_at("impact_glass", at, 1.0)
		"metal":
			decal("hole_metal", at, n, randf_range(0.05, 0.075), stick)
			_sparks(at, refl.lerp(n, 0.4), 14, Color(1.0, 0.72, 0.28), floor_h)
			sprite("glow", at + n * 0.03, 0.34, 0.18, 0.07, Color(1, 0.85, 0.5, 0.9), Vector3.ZERO, true)
			sprite("smoke_2", at + n * 0.04, 0.05, 0.28, 0.5, Color(0.55, 0.55, 0.57, 0.3), n * 0.6 + Vector3.UP * 0.2)
			AudioManager.play_at("impact_metal", at, -1.0)
			if randf() < 0.3:
				AudioManager.play_at("ricochet", at, -4.0)
		"wood":
			decal("hole_concrete", at, n, randf_range(0.08, 0.12))
			_chips(at, n, 11, Color(0.52, 0.34, 0.18), floor_h)
			sprite("smoke_1", at + n * 0.05, 0.07, 0.4, 0.55, Color(0.66, 0.52, 0.36, 0.45), n * 0.9)
			AudioManager.play_at("impact_wood", at, 0.0)
		"dirt":
			_chips(at, n, 9, Color(0.24, 0.20, 0.13), floor_h)
			sprite("smoke_2", at + n * 0.08, 0.12, 0.8, 0.9, Color(0.48, 0.40, 0.30, 0.55), n * 1.2)
			AudioManager.play_at("impact_flesh", at, -5.0, 0.8)
		_:
			decal("hole_concrete", at, n, randf_range(0.10, 0.17))
			_chips(at, n, 12, Color(0.60, 0.58, 0.54), floor_h)
			_sparks(at, refl.lerp(n, 0.5), 4, Color(1.0, 0.76, 0.35), floor_h)
			sprite("smoke_1", at + n * 0.06, 0.09, randf_range(0.5, 0.75), 0.75, Color(0.72, 0.70, 0.66, 0.55), n * 1.4)
			sprite("smoke_2", at + n * 0.03, 0.06, 0.34, 1.3, Color(0.62, 0.60, 0.57, 0.38), n * 0.3 + Vector3.DOWN * 0.1)
			AudioManager.play_at("impact_concrete", at, 0.0)
			if randf() < 0.18:
				AudioManager.play_at("ricochet", at, -6.0)

func _sparks(at: Vector3, n: Vector3, amount: int, col: Color, floor_h: float) -> void:
	for i in amount:
		_swarms["spark"].emit(at, _rand_dir(n, 0.8) * randf_range(2.5, 8.0), randf_range(0.004, 0.007), randf_range(0.14, 0.42), floor_h, col)

func _chips(at: Vector3, n: Vector3, amount: int, col: Color, floor_h: float) -> void:
	for i in amount:
		var shade: float = randf_range(0.65, 1.15)
		_swarms["chip"].emit(at + n * 0.03, _rand_dir(n, 0.85) * randf_range(1.0, 4.0), randf_range(0.008, 0.028), randf_range(2.5, 6.0), floor_h, Color(col.r * shade, col.g * shade, col.b * shade))

## пробитие тела: облачко крови, капли и брызги на стене позади
func blood(at: Vector3, normal: Vector3, dir: Vector3) -> void:
	var floor_h: float = _floor_under(at)
	sprite("smoke_1", at, 0.08, 0.46, 0.34, Color(0.42, 0.01, 0.02, 0.85), dir * 1.2)
	sprite("blood_%d" % randi_range(1, 3), at + normal * 0.06, 0.12, 0.34, 0.16, Color(1, 1, 1, 0.9), dir * 0.6)
	for i in 16:
		var out: Vector3 = _rand_dir(dir if i < 11 else normal, 0.6)
		_swarms["blood"].emit(at, out * randf_range(1.0, 4.5), randf_range(0.007, 0.018), randf_range(0.5, 1.1), floor_h, Color(randf_range(0.22, 0.42), 0.0, 0.01))
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(at, at + (dir + Vector3(randf_range(-0.15, 0.15), randf_range(-0.2, 0.05), randf_range(-0.15, 0.15))).normalized() * 2.6, 1)
	var hit: Dictionary = space.intersect_ray(q)
	if not hit.is_empty():
		decal("blood_%d" % randi_range(1, 3), hit["position"], hit["normal"], randf_range(0.4, 0.95))

## растекающаяся лужа под телом
func blood_pool(at: Vector3) -> void:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.DOWN * 2.0, 1)
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return
	var mi: MeshInstance3D = decal("blood_pool", hit["position"], hit["normal"], 1.0)
	var full: Vector3 = mi.scale
	mi.scale = full * 0.12
	var tw: Tween = create_tween()
	tw.tween_property(mi, "scale", full * randf_range(0.9, 1.25), 4.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func shatter(box: AABB, floor_h: float) -> void:
	var c: Vector3 = box.get_center()
	for i in 120:
		var at: Vector3 = box.position + Vector3(randf() * box.size.x, randf() * box.size.y, randf() * box.size.z)
		var v: Vector3 = (at - c) * randf_range(0.2, 1.2) + Vector3(randf_range(-1.2, 1.2), randf_range(-0.5, 1.5), randf_range(-1.2, 1.2))
		_swarms["glass"].emit(at, v, randf_range(0.025, 0.11), randf_range(5.0, 9.0), floor_h, Color(0.75, 0.92, 0.96, randf_range(0.35, 0.7)))
	clear_decals_in(box.grow(0.08))
	AudioManager.play_at("glass_shatter", c, 4.0)

# ---------- прогрев шейдеров ----------
func warmup(at: Vector3) -> void:
	for k in _swarms:
		_swarms[k].emit(at, Vector3.ZERO, 0.02, 0.5, at.y - 1.0, Color.WHITE)
	var i := 0
	for n in _tex:
		sprite(n, at, 0.05, 0.05, 0.5, Color.WHITE, Vector3.ZERO, false)
		sprite(n, at, 0.05, 0.05, 0.5, Color.WHITE, Vector3.ZERO, true)
		decal(n, at + Vector3.RIGHT * 0.02 * i, Vector3.UP, 0.05)
		i += 1
	tracer(at, at + Vector3.RIGHT * 3.0)

func clear_all() -> void:
	for k in _swarms:
		var s: Swarm = _swarms[k]
		for j in s.count:
			s.life[j] = 0.0
			s.mm.set_instance_transform(j, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
	for d in _sprites:
		(d["mi"] as MeshInstance3D).visible = false
	for t in _tracers:
		t["on"] = false
		(t["mi"] as MeshInstance3D).visible = false
	for mi in _decals:
		if is_instance_valid(mi):
			mi.queue_free()
	_decals.clear()
