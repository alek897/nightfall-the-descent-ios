extends CanvasLayer
class_name CutsceneDirector

signal cutscene_skipped()

var top_bar: ColorRect
var bot_bar: ColorRect
var fade_rect: ColorRect
var caption_lbl: Label
var skip_btn: Button
var cam: Camera3D

var is_playing := false
var _skip_requested := false

func _ready() -> void:
	layer = 38
	_build_cinema_ui()

func _build_cinema_ui() -> void:
	top_bar = ColorRect.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_top = -72.0
	top_bar.offset_bottom = 0.0
	top_bar.color = Color(0.0, 0.0, 0.0, 1.0)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_bar)

	bot_bar = ColorRect.new()
	bot_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bot_bar.offset_top = 0.0
	bot_bar.offset_bottom = 72.0
	bot_bar.color = Color(0.0, 0.0, 0.0, 1.0)
	bot_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bot_bar)

	fade_rect = ColorRect.new()
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade_rect)

	caption_lbl = Label.new()
	caption_lbl.set_anchors_preset(Control.PRESET_CENTER)
	caption_lbl.offset_left = -260
	caption_lbl.offset_right = 260
	caption_lbl.offset_top = -24
	caption_lbl.offset_bottom = 24
	caption_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption_lbl.add_theme_font_size_override("font_size", 22)
	caption_lbl.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0, 1.0))
	caption_lbl.modulate.a = 0.0
	caption_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(caption_lbl)

	skip_btn = Button.new()
	skip_btn.text = "ПРОПУСТИТЬ →"
	skip_btn.visible = false
	skip_btn.focus_mode = Control.FOCUS_NONE
	skip_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	skip_btn.offset_left = -170
	skip_btn.offset_top = 82
	skip_btn.offset_right = -24
	skip_btn.offset_bottom = 118
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.09, 0.78)
	sb.border_width_top = 2
	sb.border_color = Color(0.294, 0.639, 0.890, 1.0)
	skip_btn.add_theme_stylebox_override("normal", sb)
	skip_btn.add_theme_color_override("font_color", Color.WHITE)
	skip_btn.pressed.connect(func():
		_skip_requested = true
		emit_signal("cutscene_skipped")
	)
	add_child(skip_btn)

func ensure_camera(parent_3d: Node3D) -> Camera3D:
	if cam == null or not is_instance_valid(cam):
		cam = Camera3D.new()
		cam.fov = 40.0
		cam.near = 0.08
		cam.far = 160.0
		parent_3d.add_child(cam)
	return cam

func begin_cinema(hud: CanvasLayer, parent_3d: Node3D, allow_skip: bool = true) -> void:
	is_playing = true
	_skip_requested = false
	if hud:
		hud.visible = false
	ensure_camera(parent_3d)
	cam.current = true
	skip_btn.visible = allow_skip
	var tw := create_tween().set_parallel(true)
	tw.tween_property(top_bar, "offset_bottom", 64.0, 0.35)
	tw.tween_property(top_bar, "offset_top", 0.0, 0.35)
	tw.tween_property(bot_bar, "offset_top", -64.0, 0.35)
	tw.tween_property(bot_bar, "offset_bottom", 0.0, 0.35)

func end_cinema(hud: CanvasLayer, player_cam: Camera3D) -> void:
	skip_btn.visible = false
	caption_lbl.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(top_bar, "offset_top", -72.0, 0.32)
	tw.tween_property(top_bar, "offset_bottom", 0.0, 0.32)
	tw.tween_property(bot_bar, "offset_top", 0.0, 0.32)
	tw.tween_property(bot_bar, "offset_bottom", 72.0, 0.32)
	tw.tween_property(fade_rect, "color:a", 0.0, 0.30)
	if player_cam:
		player_cam.current = true
	if hud:
		hud.visible = true
	is_playing = false

func is_skipped() -> bool:
	return _skip_requested
