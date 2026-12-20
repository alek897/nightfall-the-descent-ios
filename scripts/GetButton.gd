extends Control
class_name GetButton

signal open_requested(app_id: String)

var app_id: String = ""
var filled_primary: bool = false
var translucent_overlay: bool = false
var _pressed_inside: bool = false

func setup(id: String, use_filled: bool = false, on_hero: bool = false) -> void:
	app_id = id
	filled_primary = use_filled
	translucent_overlay = on_hero
	custom_minimum_size = Vector2(88, 30)
	mouse_filter = Control.MOUSE_FILTER_STOP
	queue_redraw()

func _ready() -> void:
	StoreState.app_state_changed.connect(_on_state_changed)
	StoreState.app_progress_changed.connect(_on_progress_changed)
	StoreState.theme_changed.connect(_on_theme_changed)

func _on_state_changed(changed_id: String) -> void:
	if changed_id == app_id:
		queue_redraw()

func _on_progress_changed(changed_id: String, _p: float) -> void:
	if changed_id == app_id:
		queue_redraw()

func _on_theme_changed(_dark: bool) -> void:
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_pressed_inside = true
				pivot_offset = size * 0.5
				var tw := create_tween()
				tw.tween_property(self, "scale", Vector2(0.92, 0.92), 0.08)
			else:
				var tw := create_tween()
				tw.set_trans(Tween.TRANS_SPRING).set_ease(Tween.EASE_OUT)
				tw.tween_property(self, "scale", Vector2.ONE, 0.24)
				if _pressed_inside:
					_pressed_inside = false
					accept_event()
					_handle_tap()

func _handle_tap() -> void:
	var st := StoreState.get_status(app_id)
	if st == StoreState.AppStatus.NOT_INSTALLED or st == StoreState.AppStatus.UPDATE_AVAILABLE or st == StoreState.AppStatus.CLOUD:
		StoreState.start_download(app_id)
	elif st == StoreState.AppStatus.DOWNLOADING:
		StoreState.cancel_download(app_id)
	elif st == StoreState.AppStatus.INSTALLED:
		emit_signal("open_requested", app_id)

func _draw() -> void:
	if app_id == "":
		return
	var pal := StoreState.palette()
	var accent: Color = pal["accent"]
	var st := StoreState.get_status(app_id)

	if st == StoreState.AppStatus.CLOUD:
		var col: Color = Color.WHITE if translucent_overlay else accent
		var c := size * 0.5
		# Draw crisp iOS cloud-download icon
		draw_circle(c + Vector2(-7, 1), 6.2, col)
		draw_circle(c + Vector2(0, -4), 7.8, col)
		draw_circle(c + Vector2(8, 2), 5.5, col)
		draw_rect(Rect2(c + Vector2(-7, 1), Vector2(15, 6.2)), col, true)
		var bg_cut: Color = Color(0.06, 0.22, 0.10, 1.0) if translucent_overlay else pal["bg"]
		draw_circle(c + Vector2(-7, 1), 4.2, bg_cut)
		draw_circle(c + Vector2(0, -4), 5.8, bg_cut)
		draw_circle(c + Vector2(8, 2), 3.6, bg_cut)
		draw_rect(Rect2(c + Vector2(-7, 1), Vector2(15, 4.5)), bg_cut, true)
		# Downward arrow
		draw_line(c + Vector2(0, -1), c + Vector2(0, 11), col, 2.2, true)
		draw_line(c + Vector2(-4, 7), c + Vector2(0, 11.2), col, 2.2, true)
		draw_line(c + Vector2(4, 7), c + Vector2(0, 11.2), col, 2.2, true)
		return

	if st == StoreState.AppStatus.DOWNLOADING:
		var p: float = clampf(StoreState.get_progress(app_id), 0.0, 1.0)
		var center := size * 0.5
		var rad := 13.0
		var track_col := Color(accent.r, accent.g, accent.b, 0.25)
		draw_arc(center, rad, 0.0, TAU, 48, track_col, 2.8, true)
		var start_a := -PI * 0.5
		var end_a := start_a + TAU * maxf(p, 0.04)
		draw_arc(center, rad, start_a, end_a, 48, Color.WHITE if translucent_overlay else accent, 2.8, true)
		var sq := 8.0
		draw_rect(Rect2(center - Vector2(sq * 0.5, sq * 0.5), Vector2(sq, sq)), Color.WHITE if translucent_overlay else accent, true)
		return

	var label_txt := "Загрузить"
	if st == StoreState.AppStatus.INSTALLED:
		label_txt = "Открыть"
	elif st == StoreState.AppStatus.UPDATE_AVAILABLE:
		label_txt = "Обновить"

	var pill_bg: Color
	var text_col: Color
	if filled_primary:
		pill_bg = accent
		text_col = Color.WHITE
	elif translucent_overlay:
		pill_bg = Color(1, 1, 1, 0.72)
		text_col = Color("#1C1C1E")
	else:
		pill_bg = pal["pill_bg_solid"]
		text_col = accent

	var sb := UIUtils.style_box(pill_bg, int(size.y * 0.5))
	draw_style_box(sb, Rect2(Vector2.ZERO, size))

	var font := ThemeDB.fallback_font
	var fsize := 13
	var tsize := font.get_string_size(label_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
	var baseline := Vector2((size.x - tsize.x) * 0.5, (size.y + fsize * 0.68) * 0.5)
	draw_string(font, baseline, label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, text_col)
