extends RefCounted
class_name NYCMaterials

## Procedural PBR material factory optimized for Godot 4.3 Mobile renderer on iPhone.
## Uses compact 128x128 generated ImageTextures (near-zero disk & VRAM cost) for:
## - Asphalt (dry/wet), Brick, Concrete, Reflective Glass, Brushed Metal
## - Emissive Skyscraper Windows & Neon Signage
## - Wet Puddles & Road Decals (stripes, cracks, grime)

static func _make_noise_tex(sz: int, base_c: Color, variance: float, seed_val: int) -> ImageTexture:
	var img := Image.create(sz, sz, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	for y in range(sz):
		for x in range(sz):
			var n := rng.randf_range(-variance, variance)
			img.set_pixel(x, y, Color(
				clampf(base_c.r + n, 0.0, 1.0),
				clampf(base_c.g + n, 0.0, 1.0),
				clampf(base_c.b + n, 0.0, 1.0)
			))
	return ImageTexture.create_from_image(img)

static func make_asphalt() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _make_noise_tex(128, Color(0.15, 0.16, 0.19), 0.035, 101)
	m.roughness = 0.72
	m.metallic = 0.02
	m.uv1_scale = Vector3(6.0, 24.0, 1.0)
	return m

static func make_concrete() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _make_noise_tex(128, Color(0.46, 0.45, 0.44), 0.03, 202)
	m.roughness = 0.86
	m.uv1_scale = Vector3(2.0, 24.0, 1.0)
	return m

static func make_brick(tint: Color) -> StandardMaterial3D:
	var sz := 128
	var img := Image.create(sz, sz, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(tint.r * 999.0 + tint.g * 77.0)
	var mortar := Color(0.55, 0.53, 0.50)
	for y in range(sz):
		var row := int(y / 16)
		var is_h_mortar := (y % 16) < 2
		for x in range(sz):
			var off_x := (x + (row % 2) * 16) % 32
			var is_v_mortar := off_x < 2
			if is_h_mortar or is_v_mortar:
				img.set_pixel(x, y, mortar)
			else:
				var n := rng.randf_range(-0.045, 0.045)
				img.set_pixel(x, y, Color(
					clampf(tint.r + n, 0.0, 1.0),
					clampf(tint.g + n, 0.0, 1.0),
					clampf(tint.b + n, 0.0, 1.0)
				))
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.roughness = 0.82
	m.uv1_scale = Vector3(3.0, 4.0, 1.0)
	return m

static func make_glass(tint: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.metallic = 0.72
	m.roughness = 0.12
	return m

static func make_metal(tint: Color = Color(0.18, 0.20, 0.24)) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.metallic = 0.85
	m.roughness = 0.28
	return m

static func make_puddle() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.10, 0.13, 0.18, 0.22)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic = 0.55
	m.roughness = 0.12
	return m

static func make_window_grid(seed_val: int) -> StandardMaterial3D:
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	for by in range(8):
		for bx in range(8):
			var lit := rng.randf() < 0.42
			var c := Color(1.0, 0.86, 0.56) if lit else Color(0.05, 0.06, 0.10)
			if lit and rng.randf() < 0.25:
				c = Color(0.62, 0.84, 1.0)
			for py in range(8):
				for px in range(8):
					var border := (px == 0 or px == 7 or py == 0 or py == 7)
					img.set_pixel(bx * 8 + px, by * 8 + py, Color(0.06, 0.07, 0.10) if border else c)
	var tex := ImageTexture.create_from_image(img)
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.emission_enabled = true
	m.emission_texture = tex
	m.emission_energy_multiplier = 1.6
	m.roughness = 0.22
	m.metallic = 0.45
	return m

static func make_neon(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 2.4
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m
