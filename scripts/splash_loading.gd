extends Control

var _logo_lbl: Label
var _load_root: Control
var _status_lbl: Label
var _pct_lbl: Label
var _bar_fill: ColorRect
var _bar_bg: ColorRect
var _fade: ColorRect

var _progress: float = 0.0
var _loading_active: bool = false

func _ready() -> void:
	_build_ui()
	_run_sequence()

func _build_ui() -> void:
	# Pure black base
	var black := ColorRect.new()
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.color = Color(0.0, 0.0, 0.0, 1.0)
	add_child(black)

	# 1. KINGSTAR Studio Logo (centered, Axlebolt style)
	_logo_lbl = Label.new()
	_logo_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_logo_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_logo_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_logo_lbl.text = "K I N G S T A R"
	_logo_lbl.add_theme_font_size_override("font_size", 58)
	_logo_lbl.add_theme_color_override("font_color", Color(0.62, 0.63, 0.65, 1.0))
	_logo_lbl.modulate.a = 0.0
	add_child(_logo_lbl)

	# 2. Loading Screen Root
	_load_root = Control.new()
	_load_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_load_root.modulate.a = 0.0
	_load_root.visible = false
	add_child(_load_root)

	var bg_tex := TextureRect.new()
	bg_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists("res://assets/icons/loading_bg.jpg"):
		bg_tex.texture = load("res://assets/icons/loading_bg.jpg") as Texture2D
	_load_root.add_child(bg_tex)

	# Bottom dark gradient scrim for crisp text & progress bar
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.78)])
	grad.offsets = PackedFloat32Array([0.0, 1.0])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill_from = Vector2(0.5, 0.0)
	gtex.fill_to = Vector2(0.5, 1.0)
	var scrim := TextureRect.new()
	scrim.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	scrim.offset_top = -170
	scrim.offset_bottom = 0
	scrim.texture = gtex
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_load_root.add_child(scrim)

	# Bottom status row (left status, right percentage)
	_status_lbl = Label.new()
	_status_lbl.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_status_lbl.position = Vector2(36, -56)
	_status_lbl.text = "Проверка обновления данных"
	_status_lbl.add_theme_font_size_override("font_size", 18)
	_status_lbl.add_theme_color_override("font_color", Color(0.88, 0.90, 0.94, 0.95))
	_load_root.add_child(_status_lbl)

	_pct_lbl = Label.new()
	_pct_lbl.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_pct_lbl.position = Vector2(-260, -56)
	_pct_lbl.custom_minimum_size = Vector2(224, 24)
	_pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pct_lbl.text = "0.0 % (0.0mb / 0.0mb)"
	_pct_lbl.add_theme_font_size_override("font_size", 18)
	_pct_lbl.add_theme_color_override("font_color", Color(0.88, 0.90, 0.94, 0.95))
	_load_root.add_child(_pct_lbl)

	# Thin bottom progress bar
	_bar_bg = ColorRect.new()
	_bar_bg.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bar_bg.offset_left = 36
	_bar_bg.offset_right = -36
	_bar_bg.offset_top = -24
	_bar_bg.offset_bottom = -20
	_bar_bg.color = Color(1.0, 1.0, 1.0, 0.22)
	_load_root.add_child(_bar_bg)

	_bar_fill = ColorRect.new()
	_bar_fill.color = Color(0.92, 0.95, 1.0, 0.96)
	_bar_fill.position = Vector2.ZERO
	_bar_fill.size = Vector2(0.0, 4.0)
	_bar_bg.add_child(_bar_fill)

	# Fade overlay
	_fade = ColorRect.new()
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)

func _run_sequence() -> void:
	# Step 1: KINGSTAR logo fade in -> hold -> fade out
	var tw := create_tween()
	tw.tween_interval(0.35)
	tw.tween_property(_logo_lbl, "modulate:a", 1.0, 0.45)
	tw.tween_interval(1.35)
	tw.tween_property(_logo_lbl, "modulate:a", 0.0, 0.45)
	tw.tween_interval(0.25)
	tw.tween_callback(func():
		_load_root.visible = true
		_loading_active = true
	)
	tw.tween_property(_load_root, "modulate:a", 1.0, 0.40)

func _process(delta: float) -> void:
	if not _loading_active:
		return
	_progress = minf(_progress + delta * 0.24, 1.0)
	var pct: float = _progress * 100.0
	_bar_fill.size = Vector2(_bar_bg.size.x * _progress, _bar_bg.size.y)

	if pct < 11.5:
		_status_lbl.text = "Проверка обновления данных"
		_pct_lbl.text = "%.1f %% (0.0mb / 0.0mb)" % pct
	elif pct < 38.0:
		_status_lbl.text = "Подключение"
		_pct_lbl.text = "%.1f %%" % pct
	elif pct < 66.0:
		_status_lbl.text = "Проверка целостности приложения"
		_pct_lbl.text = "%.1f %%" % pct
	else:
		var step: int = clampi(int((pct - 66.0) / 34.0 * 8.0) + 1, 1, 8)
		_status_lbl.text = "Загрузка данных пользователя [%d/8]" % step
		_pct_lbl.text = "%.1f %%" % pct

	if _progress >= 1.0:
		_loading_active = false
		var tw := create_tween()
		tw.tween_interval(0.25)
		tw.tween_property(_fade, "color:a", 1.0, 0.35)
		tw.tween_callback(func():
			get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
		)
