extends Control
class_name ParallaxBackgroundController

@export var background_texture: Texture2D
@export var max_shift_px: float = 26.0
@export var idle_drift_px: float = 8.0
@export var smoothing: float = 4.2
@export var overscan: float = 1.09
@export var is_settings_mode: bool = false

var _bg_rect: TextureRect
var _vignette: ColorRect
var _particles_layer: Control
var _time: float = 0.0
var _target_norm: Vector2 = Vector2.ZERO
var _current_norm: Vector2 = Vector2.ZERO
var _touch_active: bool = false
var _particles: Array[Dictionary] = []

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true

	_current_norm = SettingsManager.parallax_offset
	_target_norm = _current_norm

	# Layer 1: High-res parallax background artwork
	_bg_rect = TextureRect.new()
	_bg_rect.texture = background_texture
	_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg_rect)

	# Layer 2: Soft sunset bokeh/dust embers moving at a faster parallax depth
	_particles_layer = Control.new()
	_particles_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_particles_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_particles_layer.draw.connect(_draw_particles)
	add_child(_particles_layer)

	_init_particles()

	# Layer 3: Cinematic vignette + left readability scrim (or darker frost tint in Settings)
	_vignette = ColorRect.new()
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := load("res://shaders/sunset_vignette.gdshader") as Shader
	if shader:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		if is_settings_mode:
			mat.set_shader_parameter("vignette_strength", 0.45)
			mat.set_shader_parameter("left_scrim", 0.16)
			mat.set_shader_parameter("global_dim", 0.24)
			mat.set_shader_parameter("tint_color", Color(0.08, 0.06, 0.13, 1.0))
		else:
			mat.set_shader_parameter("vignette_strength", 0.42)
			mat.set_shader_parameter("left_scrim", 0.30)
			mat.set_shader_parameter("global_dim", 0.0)
			mat.set_shader_parameter("tint_color", Color(0.07, 0.05, 0.12, 1.0))
		_vignette.material = mat
	add_child(_vignette)

	_layout_bg()
	resized.connect(_layout_bg)

func _init_particles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42026
	_particles.clear()
	for i in 28:
		_particles.append({
			"x": rng.randf(),
			"y": rng.randf(),
			"r": rng.randf_range(1.6, 4.2),
			"speed_x": rng.randf_range(-0.008, 0.012),
			"speed_y": rng.randf_range(-0.018, -0.005),
			"phase": rng.randf_range(0.0, TAU),
			"depth": rng.randf_range(0.6, 1.8),
			"color": Color(1.0, rng.randf_range(0.45, 0.82), rng.randf_range(0.35, 0.72), rng.randf_range(0.08, 0.22))
		})

func _input(event: InputEvent) -> void:
	var vp_size := get_viewport_rect().size
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		return

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_target_norm = Vector2(
			clampf((mm.position.x / vp_size.x) * 2.0 - 1.0, -1.0, 1.0),
			clampf((mm.position.y / vp_size.y) * 2.0 - 1.0, -1.0, 1.0)
		)
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		_touch_active = st.pressed
		if st.pressed:
			_target_norm = Vector2(
				clampf((st.position.x / vp_size.x) * 2.0 - 1.0, -1.0, 1.0),
				clampf((st.position.y / vp_size.y) * 2.0 - 1.0, -1.0, 1.0)
			)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_touch_active = true
		_target_norm = Vector2(
			clampf((sd.position.x / vp_size.x) * 2.0 - 1.0, -1.0, 1.0),
			clampf((sd.position.y / vp_size.y) * 2.0 - 1.0, -1.0, 1.0)
		)

func _process(delta: float) -> void:
	_time += delta

	# Use iOS accelerometer tilt when available (landscape orientation)
	if OS.has_feature("ios") or OS.has_feature("mobile"):
		if not _touch_active:
			var accel := Input.get_accelerometer()
			if accel.length() > 0.2:
				var tilt_x := clampf(accel.y * 0.22, -1.0, 1.0)
				var tilt_y := clampf((accel.x + 0.3) * 0.20, -1.0, 1.0)
				_target_norm = _target_norm.lerp(Vector2(tilt_x, tilt_y), clampf(delta * 3.0, 0.0, 1.0))

	_current_norm = _current_norm.lerp(_target_norm, clampf(delta * smoothing, 0.0, 1.0))
	SettingsManager.parallax_offset = _current_norm

	_layout_bg()
	_update_particles(delta)

func _layout_bg() -> void:
	if _bg_rect == null or size.x <= 1.0 or size.y <= 1.0:
		return

	var drift := Vector2(
		sin(_time * 0.38) * idle_drift_px,
		cos(_time * 0.29) * (idle_drift_px * 0.55)
	)
	var shift := (-_current_norm * max_shift_px) + drift

	var pad_x := (size.x * (overscan - 1.0)) * 0.5 + max_shift_px + idle_drift_px
	var pad_y := (size.y * (overscan - 1.0)) * 0.5 + max_shift_px + idle_drift_px
	var target_size := size + Vector2(pad_x * 2.0, pad_y * 2.0)

	_bg_rect.size = target_size
	_bg_rect.position = -Vector2(pad_x, pad_y) + shift

func _update_particles(delta: float) -> void:
	for p in _particles:
		p["x"] = fposmod(float(p["x"]) + float(p["speed_x"]) * delta + 1.0, 1.0)
		p["y"] = fposmod(float(p["y"]) + float(p["speed_y"]) * delta + 1.0, 1.0)
	_particles_layer.queue_redraw()

func _draw_particles() -> void:
	var w := _particles_layer.size.x
	var h := _particles_layer.size.y
	if w <= 1.0 or h <= 1.0:
		return
	for p in _particles:
		var depth := float(p["depth"])
		var px := float(p["x"]) * w - _current_norm.x * max_shift_px * 1.45 * depth
		var py := float(p["y"]) * h - _current_norm.y * max_shift_px * 1.45 * depth
		var pulse := 0.72 + 0.28 * sin(_time * 1.8 + float(p["phase"]))
		var col: Color = p["color"]
		col.a *= pulse
		_particles_layer.draw_circle(Vector2(px, py), float(p["r"]), col)
