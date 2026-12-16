extends Control

const GTA_BLUE := Color(0.294, 0.639, 0.890, 1.0)
const SLIDE_DUR := 3.2
const TOTAL_DUR := 6.6

const TIPS := [
	"Нажмите ОРУЖИЕ, чтобы открыть колесо выбора с замедлением времени и достать винтовку SG 553.",
	"Подойдите к длинному дивану в гостиной, чтобы поспать (+8 часов) и сохранить деньги.",
	"Используйте ПРИСЕД для бесшумного стелс-режима — радар подсветит вашу скрытность синим."
]

@onready var bg_a: TextureRect = $BgRoot/SlideA
@onready var bg_b: TextureRect = $BgRoot/SlideB
@onready var fade_rect: ColorRect = $FadeOverlay
@onready var ambient: AudioStreamPlayer = $AmbientPlayer

var slides: Array[Texture2D] = []
var _cur_slide := 0
var _elapsed := 0.0
var _slide_timer := 0.0
var _spin_ang := 0.0
var _finishing := false

var spinner: Control = null
var pct_lbl: Label = null
var tip_lbl: Label = null
var skip_btn: Button = null

func _ready() -> void:
	Engine.max_fps = 60
	Engine.time_scale = 1.0
	for p in [
		"res://assets/textures/loading_bg_1.jpg",
		"res://assets/textures/loading_bg_2.jpg",
		"res://assets/textures/menu_bg.jpg"
	]:
		var tex: Texture2D = load(p)
		if tex:
			slides.append(tex)

	if slides.size() > 0:
		bg_a.texture = slides[0]
	if slides.size() > 1:
		bg_b.texture = slides[1]
	bg_b.modulate.a = 0.0

	if ambient:
		ambient.finished.connect(func():
			if not _finishing and is_inside_tree():
				ambient.play()
		)

	_build_gta_loading_ui()

	fade_rect.color = Color(0, 0, 0, 1)
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 0.0, 0.5)

func _build_gta_loading_ui() -> void:
	# Subtle bottom gradient scrim
	var scrim := ColorRect.new()
	scrim.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	scrim.offset_top = -170
	scrim.color = Color(0.02, 0.02, 0.04, 0.72)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scrim)

	# Top-Left Title Badge
	var top_vb := VBoxContainer.new()
	top_vb.set_anchors_preset(Control.PRESET_TOP_LEFT)
	top_vb.offset_left = 44
	top_vb.offset_top = 28
	top_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_vb)

	var l1 := Label.new()
	l1.text = "KINGSTAR GAMES  •  NYC EDITION"
	l1.add_theme_font_size_override("font_size", 12)
	l1.add_theme_color_override("font_color", GTA_BLUE)
	top_vb.add_child(l1)

	var l2 := Label.new()
	l2.text = "NEW YORK CRIMES"
	l2.add_theme_font_size_override("font_size", 24)
	l2.add_theme_color_override("font_color", Color.WHITE)
	top_vb.add_child(l2)

	# Bottom-Left GTA V Tip Box
	var tip_panel := PanelContainer.new()
	tip_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	tip_panel.offset_left = 44
	tip_panel.offset_top = -112
	tip_panel.offset_right = 620
	tip_panel.offset_bottom = -28
	tip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.04, 0.06, 0.85)
	sb.border_width_left = 4
	sb.border_color = GTA_BLUE
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	tip_panel.add_theme_stylebox_override("panel", sb)
	add_child(tip_panel)

	var tvb := VBoxContainer.new()
	tip_panel.add_child(tvb)
	var th := Label.new()
	th.text = "ПОДСКАЗКА"
	th.add_theme_font_size_override("font_size", 11)
	th.add_theme_color_override("font_color", GTA_BLUE)
	tvb.add_child(th)

	tip_lbl = Label.new()
	tip_lbl.text = TIPS[0]
	tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_lbl.add_theme_font_size_override("font_size", 14)
	tip_lbl.add_theme_color_override("font_color", Color(0.94, 0.95, 0.98))
	tvb.add_child(tip_lbl)

	# Bottom-Right GTA V Spinner + Story Mode Label
	var load_hb := HBoxContainer.new()
	load_hb.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	load_hb.offset_left = -360
	load_hb.offset_top = -78
	load_hb.offset_right = -44
	load_hb.offset_bottom = -34
	load_hb.alignment = BoxContainer.ALIGNMENT_END
	load_hb.add_theme_constant_override("separation", 12)
	load_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(load_hb)

	pct_lbl = Label.new()
	pct_lbl.text = "ЗАГРУЗКА СЮЖЕТНОГО РЕЖИМА  0%"
	pct_lbl.add_theme_font_size_override("font_size", 13)
	pct_lbl.add_theme_color_override("font_color", Color.WHITE)
	load_hb.add_child(pct_lbl)

	spinner = Control.new()
	spinner.custom_minimum_size = Vector2(28, 28)
	spinner.draw.connect(func():
		var c := Vector2(14, 14)
		spinner.draw_arc(c, 11, 0.0, TAU, 32, Color(1, 1, 1, 0.2), 3.0)
		spinner.draw_arc(c, 11, _spin_ang, _spin_ang + PI * 1.25, 24, GTA_BLUE, 3.2)
	)
	load_hb.add_child(spinner)

	# Subtle Skip button after 1.8s
	skip_btn = Button.new()
	skip_btn.text = "ПРОПУСТИТЬ →"
	skip_btn.visible = false
	skip_btn.focus_mode = Control.FOCUS_NONE
	skip_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	skip_btn.offset_left = -180
	skip_btn.offset_top = 28
	skip_btn.offset_right = -44
	skip_btn.offset_bottom = 66
	var s_sb := StyleBoxFlat.new()
	s_sb.bg_color = Color(0.05, 0.06, 0.09, 0.78)
	s_sb.border_width_top = 2
	s_sb.border_color = GTA_BLUE
	skip_btn.add_theme_stylebox_override("normal", s_sb)
	skip_btn.add_theme_color_override("font_color", Color.WHITE)
	skip_btn.pressed.connect(_finish_loading)
	add_child(skip_btn)

func _process(delta: float) -> void:
	_elapsed += delta
	_slide_timer += delta
	_spin_ang += delta * 5.8
	if spinner:
		spinner.queue_redraw()

	# Ken Burns pan & zoom on active slides
	for bg in [bg_a, bg_b]:
		if bg:
			bg.pivot_offset = bg.size * 0.5
			var s := 1.03 + 0.05 * sin(_elapsed * 0.35)
			bg.scale = Vector2(s, s)
			bg.position = Vector2(sin(_elapsed * 0.25) * 16.0, cos(_elapsed * 0.20) * 10.0)

	if skip_btn and _elapsed > 1.8 and not _finishing:
		skip_btn.visible = true

	var pct := mini(100, int((_elapsed / TOTAL_DUR) * 100.0))
	if pct_lbl:
		pct_lbl.text = "ЗАГРУЗКА СЮЖЕТНОГО РЕЖИМА  %d%%" % pct

	if _slide_timer >= SLIDE_DUR and slides.size() > 1 and not _finishing:
		_slide_timer = 0.0
		_next_slide()

	if _elapsed >= TOTAL_DUR and not _finishing:
		_finish_loading()

func _next_slide() -> void:
	_cur_slide = (_cur_slide + 1) % slides.size()
	bg_b.texture = slides[_cur_slide]
	bg_b.modulate.a = 0.0
	if tip_lbl:
		tip_lbl.text = TIPS[_cur_slide % TIPS.size()]
	var tw := create_tween()
	tw.tween_property(bg_b, "modulate:a", 1.0, 0.75)
	tw.tween_callback(func():
		bg_a.texture = slides[_cur_slide]
		bg_b.modulate.a = 0.0
	)

func _finish_loading() -> void:
	if _finishing:
		return
	_finishing = true
	if ambient:
		var tw_a := create_tween()
		tw_a.tween_property(ambient, "volume_db", -45.0, 0.55)
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 1.0, 0.55)
	tw.tween_callback(func():
		var target := GameSettings.next_scene_path
		GameSettings.set_stage("LoadingScreen -> " + target)
		get_tree().call_deferred("change_scene_to_file", target)
	)
