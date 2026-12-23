extends Control

## Экран появления логотипа разработчика KINGSTAR STUDIOS.
## Плавная анимация созвездий, золотой звезды с короной, искр и перехода в главное меню.

const NEXT_SCENE: String = "res://scenes/MainMenu.tscn"

var _bg: TextureRect
var _bg_mat: ShaderMaterial
var _emblem: TextureRect
var _presents_en: Label
var _presents_ru: Label
var _title_lbl: Label
var _sub_lbl: Label
var _copy_lbl: Label
var _fade_rect: ColorRect
var _glow_circle: ColorRect
var _elapsed: float = 0.0
var _transitioning: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	_play_intro()


func _build_ui() -> void:
	_bg = TextureRect.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.texture = load("res://assets/textures/ui/splash_bg.jpg")
	_bg_mat = ShaderMaterial.new()
	_bg_mat.shader = preload("res://shaders/menu_parallax.gdshader")
	_bg_mat.set_shader_parameter("zoom_amount", 1.06)
	_bg_mat.set_shader_parameter("sun_pos", Vector2(0.5, 0.44))
	_bg_mat.set_shader_parameter("shimmer_strength", 0.14)
	_bg_mat.set_shader_parameter("vignette_strength", 0.35)
	_bg.material = _bg_mat
	add_child(_bg)

	# Золотые пылинки / искры на фоне
	var dust: CPUParticles2D = CPUParticles2D.new()
	dust.position = Vector2(480, 270)
	dust.amount = 36
	dust.lifetime = 4.2
	dust.preprocess = 2.0
	dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	dust.emission_rect_extents = Vector2(520, 300)
	dust.direction = Vector2(0.0, -1.0)
	dust.spread = 180.0
	dust.gravity = Vector2(0.0, -6.0)
	dust.initial_velocity_min = 6.0
	dust.initial_velocity_max = 22.0
	dust.scale_amount_min = 1.6
	dust.scale_amount_max = 4.2
	dust.color = Color(1.0, 0.86, 0.46, 0.72)
	add_child(dust)

	# Центральная колонка с логотипом
	var center_vbox: VBoxContainer = VBoxContainer.new()
	center_vbox.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	center_vbox.offset_left = -280
	center_vbox.offset_right = 280
	center_vbox.offset_top = -210
	center_vbox.offset_bottom = 210
	center_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	center_vbox.add_theme_constant_override("separation", 6)
	add_child(center_vbox)

	_presents_en = _make_label("PRESENTS", 17, Color(0.95, 0.88, 0.70, 0.92), 2)
	_presents_en.modulate.a = 0.0
	center_vbox.add_child(_presents_en)

	_presents_ru = _make_label("ПРЕДСТАВЛЯЕТ", 13, Color(0.84, 0.80, 0.72, 0.80), 1)
	_presents_ru.modulate.a = 0.0
	center_vbox.add_child(_presents_ru)

	var emblem_wrap: CenterContainer = CenterContainer.new()
	emblem_wrap.custom_minimum_size = Vector2(300, 210)
	center_vbox.add_child(emblem_wrap)

	_emblem = TextureRect.new()
	_emblem.texture = load("res://assets/textures/ui/kingstar_emblem.png")
	_emblem.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	_emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_emblem.custom_minimum_size = Vector2(248, 204)
	_emblem.pivot_offset = Vector2(124, 102)
	_emblem.scale = Vector2(0.55, 0.55)
	_emblem.modulate.a = 0.0
	emblem_wrap.add_child(_emblem)

	_title_lbl = _make_label("KINGSTAR", 46, Color(1.0, 0.86, 0.40, 1.0), 3)
	_title_lbl.add_theme_color_override("font_outline_color", Color(0.18, 0.11, 0.03, 0.95))
	_title_lbl.add_theme_constant_override("outline_size", 7)
	_title_lbl.modulate.a = 0.0
	_title_lbl.pivot_offset = Vector2(280, 28)
	center_vbox.add_child(_title_lbl)

	_sub_lbl = _make_label("S T U D I O S", 18, Color(0.95, 0.78, 0.36, 0.92), 1)
	_sub_lbl.modulate.a = 0.0
	center_vbox.add_child(_sub_lbl)

	_copy_lbl = _make_label("© 2026 KINGSTAR STUDIOS. ALL RIGHTS RESERVED.", 11, Color(0.76, 0.80, 0.88, 0.72), 1)
	_copy_lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_copy_lbl.offset_top = -34
	_copy_lbl.offset_bottom = -12
	_copy_lbl.modulate.a = 0.0
	add_child(_copy_lbl)

	_glow_circle = ColorRect.new()
	_glow_circle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_glow_circle.color = Color(1.0, 0.90, 0.55, 0.0)
	_glow_circle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_glow_circle)

	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_rect.color = Color(0.02, 0.03, 0.07, 1.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade_rect)


func _make_label(txt: String, size_px: int, col: Color, shadow_off: int) -> Label:
	var l: Label = Label.new()
	l.text = txt
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.78))
	l.add_theme_constant_override("shadow_offset_y", shadow_off)
	return l


func _play_intro() -> void:
	var tw: Tween = create_tween()
	tw.set_parallel(false)
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.75)

	var tw_logo: Tween = create_tween()
	tw_logo.set_parallel(true)
	tw_logo.tween_interval(0.35)
	tw_logo.tween_property(_emblem, "modulate:a", 1.0, 0.75).set_delay(0.35)
	tw_logo.tween_property(_emblem, "scale", Vector2(1.04, 1.04), 0.95).set_delay(0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw_logo.tween_property(_presents_en, "modulate:a", 1.0, 0.65).set_delay(0.85)
	tw_logo.tween_property(_presents_ru, "modulate:a", 1.0, 0.65).set_delay(1.05)
	tw_logo.tween_property(_title_lbl, "modulate:a", 1.0, 0.65).set_delay(1.0)
	tw_logo.tween_property(_sub_lbl, "modulate:a", 1.0, 0.65).set_delay(1.2)
	tw_logo.tween_property(_copy_lbl, "modulate:a", 1.0, 0.6).set_delay(1.35)
	# Мягкий золотой блик при раскрытии звезды
	tw_logo.tween_property(_glow_circle, "color:a", 0.16, 0.18).set_delay(1.05)
	tw_logo.tween_property(_glow_circle, "color:a", 0.0, 0.55).set_delay(1.23)

	var timer: SceneTreeTimer = get_tree().create_timer(4.2)
	timer.timeout.connect(_go_next)


func _process(delta: float) -> void:
	_elapsed += delta
	if _bg_mat:
		var ox: float = sin(_elapsed * 0.42) * 0.35
		var oy: float = cos(_elapsed * 0.33) * 0.25
		_bg_mat.set_shader_parameter("parallax_offset", Vector2(ox, oy))
		_bg_mat.set_shader_parameter("zoom_amount", 1.05 + sin(_elapsed * 0.35) * 0.025)
	if _emblem and _emblem.modulate.a > 0.9:
		var pulse: float = 1.02 + sin(_elapsed * 2.1) * 0.028
		_emblem.scale = Vector2(pulse, pulse)
		_emblem.position.y = sin(_elapsed * 1.6) * 3.5


func _input(event: InputEvent) -> void:
	if _elapsed < 0.7:
		return
	if (event is InputEventScreenTouch and event.pressed) or (event is InputEventMouseButton and event.pressed):
		_go_next()


func _go_next() -> void:
	if _transitioning:
		return
	_transitioning = true
	var tw: Tween = create_tween()
	tw.tween_property(_fade_rect, "color:a", 1.0, 0.55)
	tw.tween_callback(func(): call_deferred("_do_switch_scene"))


func _do_switch_scene() -> void:
	get_tree().change_scene_to_file(NEXT_SCENE)
