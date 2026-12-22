extends Control

## Экран загрузки мира KINGCRAFT:
## - анимированный замок с объёмным параллаксом и золотыми пылинками
## - асинхронная загрузка Main.tscn через ResourceLoader
## - каменная/золотая полоса прогресса с процентами, советы и вращающаяся кирка.

const TARGET_SCENE: String = "res://scenes/Main.tscn"

const TIPS: Array[String] = [
	"Фонари и кристаллы освещают путь и помогают ориентироваться ночью.",
	"Нажмите «СОХР» в любой момент — мир также сохраняется автоматически.",
	"Goremor горит на ярком дневном солнце, если не прячется в тени или воде.",
	"Используйте Кирпич и Доски из хотбара, чтобы возводить собственные замки.",
	"В воде можно плавать и всплывать на поверхность кнопкой прыжка.",
	"Подземные пещеры скрывают залежи камня и редкие выходы на поверхность.",
]

var _bg_mat: ShaderMaterial
var _title_lbl: Label
var _pct_lbl: Label
var _fill_bar: ColorRect
var _glow_edge: ColorRect
var _bar_inner: Control
var _tip_lbl: Label
var _pickaxe: TextureRect
var _fade_rect: ColorRect

var _elapsed: float = 0.0
var _display_progress: float = 0.0
var _tip_idx: int = 0
var _tip_timer: float = 0.0
var _loading_done: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tip_idx = randi() % TIPS.size()
	_build_ui()
	ResourceLoader.load_threaded_request(TARGET_SCENE)


func _build_ui() -> void:
	var bg: TextureRect = TextureRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.texture = load("res://assets/textures/ui/loading_bg.jpg")
	_bg_mat = ShaderMaterial.new()
	_bg_mat.shader = preload("res://shaders/menu_parallax.gdshader")
	_bg_mat.set_shader_parameter("zoom_amount", 1.09)
	_bg_mat.set_shader_parameter("sun_pos", Vector2(0.16, 0.25))
	_bg_mat.set_shader_parameter("shimmer_strength", 0.12)
	_bg_mat.set_shader_parameter("vignette_strength", 0.30)
	bg.material = _bg_mat
	add_child(bg)

	var dust: CPUParticles2D = CPUParticles2D.new()
	dust.position = Vector2(480, 270)
	dust.amount = 28
	dust.lifetime = 4.0
	dust.preprocess = 1.8
	dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	dust.emission_rect_extents = Vector2(520, 280)
	dust.direction = Vector2(0.2, -1.0)
	dust.spread = 120.0
	dust.gravity = Vector2(0.0, -4.0)
	dust.initial_velocity_min = 6.0
	dust.initial_velocity_max = 18.0
	dust.scale_amount_min = 1.8
	dust.scale_amount_max = 4.0
	dust.color = Color(1.0, 0.88, 0.54, 0.60)
	add_child(dust)

	# Маленький логотип KINGCRAFT сверху слева
	var logo_sm: TextureRect = TextureRect.new()
	logo_sm.texture = load("res://assets/textures/ui/kingcraft_logo.png")
	logo_sm.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	logo_sm.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo_sm.position = Vector2(22, 16)
	logo_sm.size = Vector2(182, 56)
	add_child(logo_sm)

	# Заголовок «ЗАГРУЗКА МИРА...»
	_title_lbl = Label.new()
	_title_lbl.text = "ЗАГРУЗКА МИРА..."
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_title_lbl.offset_left = -220
	_title_lbl.offset_right = 220
	_title_lbl.offset_top = -172
	_title_lbl.offset_bottom = -138
	_title_lbl.add_theme_font_size_override("font_size", 24)
	_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.84))
	_title_lbl.add_theme_color_override("font_outline_color", Color(0.10, 0.08, 0.06, 0.95))
	_title_lbl.add_theme_constant_override("outline_size", 5)
	add_child(_title_lbl)

	# Каменная/золотая рамка полосы прогресса
	var bar_frame: PanelContainer = PanelContainer.new()
	bar_frame.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bar_frame.offset_left = -270
	bar_frame.offset_right = 270
	bar_frame.offset_top = -132
	bar_frame.offset_bottom = -96
	var bf_st: StyleBoxFlat = StyleBoxFlat.new()
	bf_st.bg_color = Color(0.16, 0.17, 0.19, 0.92)
	bf_st.border_color = Color(0.66, 0.64, 0.62, 0.95)
	bf_st.set_border_width_all(3)
	bf_st.set_corner_radius_all(6)
	bf_st.set_content_margin_all(4)
	bf_st.shadow_color = Color(0, 0, 0, 0.6)
	bf_st.shadow_size = 8
	bar_frame.add_theme_stylebox_override("panel", bf_st)
	add_child(bar_frame)

	_bar_inner = Control.new()
	_bar_inner.custom_minimum_size = Vector2(520, 22)
	bar_frame.add_child(_bar_inner)

	_fill_bar = ColorRect.new()
	_fill_bar.color = Color(0.96, 0.72, 0.20, 1.0)
	_fill_bar.position = Vector2.ZERO
	_fill_bar.size = Vector2(0, 22)
	_bar_inner.add_child(_fill_bar)

	_glow_edge = ColorRect.new()
	_glow_edge.color = Color(0.36, 0.94, 1.0, 0.90)
	_glow_edge.position = Vector2(0, 0)
	_glow_edge.size = Vector2(12, 22)
	_bar_inner.add_child(_glow_edge)

	_pct_lbl = Label.new()
	_pct_lbl.text = "0%"
	_pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pct_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_pct_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pct_lbl.add_theme_font_size_override("font_size", 14)
	_pct_lbl.add_theme_color_override("font_color", Color(1.0, 0.99, 0.95))
	_pct_lbl.add_theme_color_override("font_outline_color", Color(0.12, 0.08, 0.04, 0.95))
	_pct_lbl.add_theme_constant_override("outline_size", 3)
	_bar_inner.add_child(_pct_lbl)

	# Деревянная плашка «СОВЕТ:»
	var tip_panel: PanelContainer = PanelContainer.new()
	tip_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	tip_panel.offset_left = -290
	tip_panel.offset_right = 290
	tip_panel.offset_top = -84
	tip_panel.offset_bottom = -22
	var tp_st: StyleBoxFlat = StyleBoxFlat.new()
	tp_st.bg_color = Color(0.18, 0.13, 0.10, 0.88)
	tp_st.border_color = Color(0.54, 0.42, 0.28, 0.92)
	tp_st.set_border_width_all(2)
	tp_st.set_corner_radius_all(6)
	tp_st.set_content_margin_all(10)
	tip_panel.add_theme_stylebox_override("panel", tp_st)
	add_child(tip_panel)

	_tip_lbl = Label.new()
	_tip_lbl.text = "СОВЕТ: " + TIPS[_tip_idx]
	_tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tip_lbl.add_theme_font_size_override("font_size", 14)
	_tip_lbl.add_theme_color_override("font_color", Color(0.98, 0.92, 0.78))
	tip_panel.add_child(_tip_lbl)

	# Золотая кирка справа внизу
	_pickaxe = TextureRect.new()
	_pickaxe.texture = load("res://assets/textures/ui/pickaxe_gold.png")
	_pickaxe.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_pickaxe.offset_left = -84
	_pickaxe.offset_right = -24
	_pickaxe.offset_top = -84
	_pickaxe.offset_bottom = -24
	_pickaxe.pivot_offset = Vector2(30, 30)
	_pickaxe.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pickaxe.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(_pickaxe)

	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_rect.color = Color(0.02, 0.03, 0.06, 1.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade_rect)

	var tw: Tween = create_tween()
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.45)


func _process(delta: float) -> void:
	_elapsed += delta
	_tip_timer += delta
	if _tip_timer >= 3.2:
		_tip_timer = 0.0
		_tip_idx = (_tip_idx + 1) % TIPS.size()
		_tip_lbl.text = "СОВЕТ: " + TIPS[_tip_idx]

	if _bg_mat:
		_bg_mat.set_shader_parameter("parallax_offset", Vector2(sin(_elapsed * 0.32) * 0.42, cos(_elapsed * 0.25) * 0.22))
		_bg_mat.set_shader_parameter("zoom_amount", 1.08 + sin(_elapsed * 0.28) * 0.02)

	# Анимация золотой кирки (ритмичный взмах)
	if _pickaxe:
		_pickaxe.rotation = sin(_elapsed * 6.5) * 0.48

	var dots: int = int(_elapsed * 2.5) % 4
	_title_lbl.text = "ЗАГРУЗКА МИРА" + ".".repeat(dots)

	if _loading_done:
		return

	var prog_arr: Array = []
	var status: int = ResourceLoader.load_threaded_get_status(TARGET_SCENE, prog_arr)
	var real_prog: float = float(prog_arr[0]) if not prog_arr.is_empty() else 0.0
	var target_p: float = real_prog
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		target_p = 1.0

	# Плавное визуальное заполнение полосы минимум ~1.2с, чтобы экран загрузки читался красиво
	var min_cap: float = clampf(_elapsed / 1.35, 0.0, 1.0)
	_display_progress = lerpf(_display_progress, minf(target_p, min_cap), clampf(delta * 5.0, 0.0, 1.0))

	var bw: float = maxf(10.0, _bar_inner.size.x)
	var fill_w: float = bw * _display_progress
	_fill_bar.size = Vector2(fill_w, 22.0)
	_glow_edge.position = Vector2(maxf(0.0, fill_w - 10.0), 0.0)
	_pct_lbl.text = "%d%%" % int(round(_display_progress * 100.0))

	if status == ResourceLoader.THREAD_LOAD_LOADED and _display_progress >= 0.985:
		_loading_done = true
		var packed: PackedScene = ResourceLoader.load_threaded_get(TARGET_SCENE)
		var tw: Tween = create_tween()
		tw.tween_property(_fade_rect, "color:a", 1.0, 0.35)
		tw.tween_callback(func():
			if packed:
				get_tree().change_scene_to_packed(packed)
			else:
				get_tree().change_scene_to_file(TARGET_SCENE)
		)
