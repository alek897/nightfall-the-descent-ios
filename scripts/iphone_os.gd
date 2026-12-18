extends CanvasLayer
class_name IPhoneOS

signal phone_toggled(is_open: bool)
signal tv_toggle_requested()
signal sleep_requested()

const PHONE_W := 274.0
const PHONE_H := 566.0
const TV_VIDEO_PATH := "res://assets/video/tv_channel.ogv"

var is_open := false
var _cur_app: String = "home"
var _home_page: int = 0
var _control_open := false

# Swipe gesture state
var _drag_start := Vector2.ZERO
var _dragging := false
var _swipe_handled := false

# Root nodes
var _backdrop: ColorRect = null
var _phone_pivot: Control = null
var _phone_shell: PanelContainer = null
var _screen_clip: Control = null
var _status_time: Label = null
var _home_view: Control = null
var _app_container: Control = null
var _cc_panel: PanelContainer = null
var _home_dots: Label = null
var _btn_open_phone: Button = null
var _btn_exit_hint: Button = null

# Toast notification (GTA style bottom-right)
var _toast: PanelContainer = null
var _toast_title: Label = null
var _toast_body: Label = null
var _toast_chat_id: String = "shirley"
var _toast_timer: float = 0.0

# App state
var _chats: Dictionary = {
	"shirley": {
		"name": "Ширли",
		"color": Color(0.92, 0.36, 0.56),
		"msgs": [
			{"me": false, "text": "Привет! Как дела в квартире?"},
			{"me": false, "text": "Зацени телик над камином и напиши мне, когда освободишься 😉"},
		]
	},
	"brother": {
		"name": "Дэвид",
		"color": Color(0.24, 0.62, 0.94),
		"msgs": [
			{"me": false, "text": "Бро, холодильник ЗИЛ привезли?"},
			{"me": true, "text": "Да, стоит в углу, работает."},
		]
	},
	"nyc": {
		"name": "NYC News",
		"color": Color(0.95, 0.60, 0.16),
		"msgs": [
			{"me": false, "text": "Сегодня ночью в Нью-Йорке спокойно. Днём ожидается солнечная погода."},
		]
	},
	"saved": {
		"name": "Избранное",
		"color": Color(0.45, 0.42, 0.92),
		"msgs": [
			{"me": true, "text": "Код от сейфа: 4820"},
		]
	}
}
var _notes_text: String = "Идеи для квартиры:\n- Проверить телевизор над камином\n- Выспаться до утра (день/ночь)\n- Записать новый трек"
var _calc_display: String = "0"
var _calc_acc: float = 0.0
var _calc_op: String = ""
var _calc_new: bool = true
var _yt_video: VideoStreamPlayer = null
var _yt_likes: int = 8420
var _yt_liked: bool = false
var _yt_subbed: bool = false
var _dial_num: String = ""
var _open_chat_id: String = ""
var _tv_is_on_cb: Callable = Callable()

func _ready() -> void:
	layer = 20
	_build_toggle_button()
	_build_toast()
	_build_phone_overlay()

func _make_sb(col: Color, radius: int = 12, bcol: Color = Color(0, 0, 0, 0), bw: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	if bw > 0:
		sb.border_color = bcol
		sb.border_width_left = bw
		sb.border_width_right = bw
		sb.border_width_top = bw
		sb.border_width_bottom = bw
	return sb

func _build_toggle_button() -> void:
	_btn_open_phone = Button.new()
	_btn_open_phone.text = "📱"
	_btn_open_phone.focus_mode = Control.FOCUS_NONE
	_btn_open_phone.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_btn_open_phone.offset_left = -74.0
	_btn_open_phone.offset_top = 66.0
	_btn_open_phone.offset_right = -24.0
	_btn_open_phone.offset_bottom = 116.0
	_btn_open_phone.add_theme_font_size_override("font_size", 22)
	_btn_open_phone.add_theme_stylebox_override("normal", _make_sb(Color(0.05, 0.06, 0.10, 0.72), 25, Color(1, 1, 1, 0.75), 2))
	_btn_open_phone.add_theme_stylebox_override("hover", _make_sb(Color(0.15, 0.18, 0.28, 0.85), 25, Color.WHITE, 2))
	_btn_open_phone.add_theme_stylebox_override("pressed", _make_sb(Color(0.29, 0.64, 0.89, 0.65), 25, Color.WHITE, 2))
	_btn_open_phone.pressed.connect(toggle_phone)
	add_child(_btn_open_phone)

func _build_toast() -> void:
	_toast = PanelContainer.new()
	_toast.visible = false
	_toast.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_toast.offset_left = -310.0
	_toast.offset_top = -176.0
	_toast.offset_right = -22.0
	_toast.offset_bottom = -104.0
	var sb := _make_sb(Color(0.10, 0.11, 0.15, 0.92), 16, Color(1, 1, 1, 0.22), 1)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	_toast.add_theme_stylebox_override("panel", sb)
	add_child(_toast)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	_toast.add_child(vb)

	_toast_title = Label.new()
	_toast_title.add_theme_color_override("font_color", Color(0.98, 0.98, 1.0))
	_toast_title.add_theme_font_size_override("font_size", 13)
	vb.add_child(_toast_title)

	_toast_body = Label.new()
	_toast_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_body.add_theme_color_override("font_color", Color(0.80, 0.82, 0.88))
	_toast_body.add_theme_font_size_override("font_size", 11)
	vb.add_child(_toast_body)

	var tap := Button.new()
	tap.flat = true
	tap.focus_mode = Control.FOCUS_NONE
	tap.set_anchors_preset(Control.PRESET_FULL_RECT)
	tap.pressed.connect(func() -> void:
		_toast.visible = false
		open_phone_to_chat(_toast_chat_id)
	)
	_toast.add_child(tap)

func show_notification(sender: String, text: String, chat_id: String = "shirley") -> void:
	if _toast == null or is_open:
		return
	_toast_chat_id = chat_id
	_toast_title.text = "Telegram • " + sender
	_toast_body.text = text
	_toast.visible = true
	_toast_timer = 7.5

func _build_phone_overlay() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.0, 0.0, 0.0, 0.56)
	_backdrop.visible = false
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)

	# Close button on right side (like GTA V / VI video "ВЫХОД")
	_btn_exit_hint = Button.new()
	_btn_exit_hint.text = "✕  УБРАТЬ ТЕЛЕФОН"
	_btn_exit_hint.focus_mode = Control.FOCUS_NONE
	_btn_exit_hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_btn_exit_hint.offset_left = -210.0
	_btn_exit_hint.offset_top = -62.0
	_btn_exit_hint.offset_right = -24.0
	_btn_exit_hint.offset_bottom = -22.0
	_btn_exit_hint.add_theme_stylebox_override("normal", _make_sb(Color(0.08, 0.09, 0.13, 0.85), 14, Color(1, 1, 1, 0.35), 1))
	_btn_exit_hint.add_theme_color_override("font_color", Color.WHITE)
	_btn_exit_hint.add_theme_font_size_override("font_size", 12)
	_btn_exit_hint.pressed.connect(close_phone)
	_backdrop.add_child(_btn_exit_hint)

	# Centered iPhone 14 Pro body
	_phone_pivot = Control.new()
	_phone_pivot.set_anchors_preset(Control.PRESET_CENTER)
	_phone_pivot.offset_left = -PHONE_W * 0.5
	_phone_pivot.offset_right = PHONE_W * 0.5
	_phone_pivot.offset_top = -PHONE_H * 0.5
	_phone_pivot.offset_bottom = PHONE_H * 0.5
	_backdrop.add_child(_phone_pivot)

	# Titanium outer frame
	_phone_shell = PanelContainer.new()
	_phone_shell.set_anchors_preset(Control.PRESET_FULL_RECT)
	var shell_sb := _make_sb(Color(0.11, 0.11, 0.13, 1.0), 38, Color(0.50, 0.52, 0.58, 0.95), 4)
	shell_sb.content_margin_left = 8
	shell_sb.content_margin_right = 8
	shell_sb.content_margin_top = 8
	shell_sb.content_margin_bottom = 8
	_phone_shell.add_theme_stylebox_override("panel", shell_sb)
	_phone_pivot.add_child(_phone_shell)

	# Inner OLED Display with clipping
	_screen_clip = Control.new()
	_screen_clip.clip_contents = true
	_screen_clip.set_anchors_preset(Control.PRESET_FULL_RECT)
	_phone_shell.add_child(_screen_clip)

	# iOS Wallpaper gradient
	var wall_top := ColorRect.new()
	wall_top.set_anchors_preset(Control.PRESET_FULL_RECT)
	wall_top.color = Color(0.08, 0.12, 0.28, 1.0)
	_screen_clip.add_child(wall_top)

	var wall_glow1 := Panel.new()
	wall_glow1.position = Vector2(-40, 60)
	wall_glow1.size = Vector2(260, 260)
	wall_glow1.add_theme_stylebox_override("panel", _make_sb(Color(0.32, 0.22, 0.72, 0.65), 130))
	wall_glow1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen_clip.add_child(wall_glow1)

	var wall_glow2 := Panel.new()
	wall_glow2.position = Vector2(90, 260)
	wall_glow2.size = Vector2(240, 240)
	wall_glow2.add_theme_stylebox_override("panel", _make_sb(Color(0.12, 0.52, 0.85, 0.55), 120))
	wall_glow2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen_clip.add_child(wall_glow2)

	# Home screen container
	_home_view = Control.new()
	_home_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen_clip.add_child(_home_view)

	# Active app container
	_app_container = Control.new()
	_app_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_app_container.visible = false
	_screen_clip.add_child(_app_container)

	# Control center overlay (swipe down from top)
	_build_control_center()

	# iOS Status Bar + Dynamic Island (always on top inside screen)
	_build_status_bar()

	# Home Indicator bar (swipe up / tap = Home)
	var home_bar_btn := Button.new()
	home_bar_btn.flat = true
	home_bar_btn.focus_mode = Control.FOCUS_NONE
	home_bar_btn.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	home_bar_btn.offset_top = -22.0
	home_bar_btn.offset_bottom = 0.0
	home_bar_btn.pressed.connect(func() -> void:
		if _control_open:
			_control_open = false
			_cc_panel.visible = false
		elif _cur_app != "home":
			_go_home()
		else:
			close_phone()
	)
	_screen_clip.add_child(home_bar_btn)

	var hb_pill := Panel.new()
	hb_pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hb_pill.offset_left = -46.0
	hb_pill.offset_right = 46.0
	hb_pill.offset_top = -9.0
	hb_pill.offset_bottom = -5.0
	hb_pill.add_theme_stylebox_override("panel", _make_sb(Color(1, 1, 1, 0.88), 3))
	hb_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen_clip.add_child(hb_pill)

	# Listen for swipe gestures over the screen
	_screen_clip.gui_input.connect(_on_screen_input)

	_rebuild_home_screen()

func _build_status_bar() -> void:
	_status_time = Label.new()
	_status_time.text = "00:45"
	_status_time.position = Vector2(18, 9)
	_status_time.add_theme_font_size_override("font_size", 11)
	_status_time.add_theme_color_override("font_color", Color.WHITE)
	_status_time.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen_clip.add_child(_status_time)

	# Dynamic Island
	var island := Panel.new()
	island.set_anchors_preset(Control.PRESET_CENTER_TOP)
	island.offset_left = -36.0
	island.offset_right = 36.0
	island.offset_top = 8.0
	island.offset_bottom = 26.0
	island.add_theme_stylebox_override("panel", _make_sb(Color(0.01, 0.01, 0.01, 1.0), 10))
	island.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen_clip.add_child(island)

	var right_ind := Label.new()
	right_ind.text = "5G  88%"
	right_ind.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	right_ind.offset_left = -64.0
	right_ind.offset_right = -14.0
	right_ind.offset_top = 9.0
	right_ind.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right_ind.add_theme_font_size_override("font_size", 10)
	right_ind.add_theme_color_override("font_color", Color.WHITE)
	right_ind.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen_clip.add_child(right_ind)

func _build_control_center() -> void:
	_cc_panel = PanelContainer.new()
	_cc_panel.visible = false
	_cc_panel.position = Vector2(12, 34)
	_cc_panel.size = Vector2(PHONE_W - 40, 210)
	var sb := _make_sb(Color(0.09, 0.10, 0.14, 0.94), 22, Color(1, 1, 1, 0.2), 1)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	_cc_panel.add_theme_stylebox_override("panel", sb)
	_screen_clip.add_child(_cc_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_cc_panel.add_child(vb)

	var t := Label.new()
	t.text = "Пункт управления"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 12)
	t.add_theme_color_override("font_color", Color.WHITE)
	vb.add_child(t)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 8)
	vb.add_child(row1)

	var b_tv := Button.new()
	b_tv.text = "📺 ТВ"
	b_tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_tv.custom_minimum_size = Vector2(0, 42)
	b_tv.add_theme_stylebox_override("normal", _make_sb(Color(0.22, 0.45, 0.92, 0.85), 14))
	b_tv.pressed.connect(func() -> void: emit_signal("tv_toggle_requested"))
	row1.add_child(b_tv)

	var b_snd := Button.new()
	b_snd.text = "🔊 Звук"
	b_snd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_snd.custom_minimum_size = Vector2(0, 42)
	b_snd.add_theme_stylebox_override("normal", _make_sb(Color(0.28, 0.30, 0.36, 0.9), 14))
	b_snd.pressed.connect(func() -> void:
		GameSettings.apply_volume(0.0 if GameSettings.master_volume > 0.05 else 0.85)
		b_snd.text = "🔇 Выкл" if GameSettings.master_volume <= 0.05 else "🔊 Звук"
	)
	row1.add_child(b_snd)

	var b_sleep := Button.new()
	b_sleep.text = "🌙 Спать +8ч (День/Ночь)"
	b_sleep.custom_minimum_size = Vector2(0, 38)
	b_sleep.add_theme_stylebox_override("normal", _make_sb(Color(0.48, 0.32, 0.82, 0.88), 14))
	b_sleep.pressed.connect(func() -> void:
		close_phone()
		emit_signal("sleep_requested")
	)
	vb.add_child(b_sleep)

	var b_close := Button.new()
	b_close.text = "Закрыть"
	b_close.custom_minimum_size = Vector2(0, 30)
	b_close.add_theme_stylebox_override("normal", _make_sb(Color(0.18, 0.19, 0.24, 0.9), 10))
	b_close.pressed.connect(func() -> void:
		_control_open = false
		_cc_panel.visible = false
	)
	vb.add_child(b_close)

func _rebuild_home_screen() -> void:
	for c in _home_view.get_children():
		c.queue_free()

	# Date / Clock widget at top of Page 0
	var page0_apps: Array = [
		["telegram", "Telegram", "✈", Color(0.16, 0.62, 0.92)],
		["youtube", "YouTube", "▶", Color(0.96, 0.08, 0.08)],
		["sms", "Сообщения", "💬", Color(0.20, 0.78, 0.35)],
		["camera", "Камера", "📷", Color(0.22, 0.23, 0.26)],
		["notes", "Заметки", "📝", Color(0.95, 0.78, 0.18)],
		["calc", "Калькул.", "＋", Color(0.16, 0.16, 0.18)],
		["clock", "Часы", "🕒", Color(0.10, 0.10, 0.12)],
		["settings", "Настройки", "⚙", Color(0.42, 0.44, 0.48)],
	]
	var page1_apps: Array = [
		["phone", "Телефон", "📞", Color(0.20, 0.78, 0.35)],
		["tv", "Пульт ТВ", "📺", Color(0.28, 0.42, 0.88)],
	]

	if _home_page == 0:
		# Weather / Time widget
		var wid := PanelContainer.new()
		wid.position = Vector2(16, 46)
		wid.size = Vector2(PHONE_W - 56, 76)
		wid.add_theme_stylebox_override("panel", _make_sb(Color(0.10, 0.14, 0.26, 0.68), 18, Color(1, 1, 1, 0.18), 1))
		_home_view.add_child(wid)
		var wvb := VBoxContainer.new()
		wid.add_child(wvb)
		var wl1 := Label.new()
		wl1.text = "  Нью-Йорк  •  %s" % GameSettings.get_time_string()
		wl1.add_theme_font_size_override("font_size", 11)
		wl1.add_theme_color_override("font_color", Color(0.85, 0.90, 1.0))
		wvb.add_child(wl1)
		var wl2 := Label.new()
		wl2.text = "  $ %d" % GameSettings.money
		wl2.add_theme_font_size_override("font_size", 22)
		wl2.add_theme_color_override("font_color", Color(0.35, 0.95, 0.55))
		wvb.add_child(wl2)

	var apps: Array = page0_apps if _home_page == 0 else page1_apps
	var start_y: float = 142.0 if _home_page == 0 else 58.0
	for i in range(apps.size()):
		var a: Array = apps[i]
		var col_i: int = i % 4
		var row_i: int = int(i / 4)
		var px: float = 16.0 + float(col_i) * 58.0
		var py: float = start_y + float(row_i) * 76.0
		_add_app_icon(_home_view, String(a[0]), String(a[1]), String(a[2]), a[3] as Color, Vector2(px, py))

	# Page dots
	_home_dots = Label.new()
	_home_dots.text = "● ○" if _home_page == 0 else "○ ●"
	_home_dots.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_home_dots.offset_left = -24.0
	_home_dots.offset_right = 24.0
	_home_dots.offset_top = -102.0
	_home_dots.offset_bottom = -84.0
	_home_dots.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_home_dots.add_theme_font_size_override("font_size", 10)
	_home_dots.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	_home_view.add_child(_home_dots)

	# iOS Dock
	var dock := Panel.new()
	dock.position = Vector2(12, PHONE_H - 96.0)
	dock.size = Vector2(PHONE_W - 48.0, 66.0)
	dock.add_theme_stylebox_override("panel", _make_sb(Color(1, 1, 1, 0.16), 22))
	_home_view.add_child(dock)

	var dock_apps: Array = [
		["phone", "📞", Color(0.20, 0.78, 0.35)],
		["telegram", "✈", Color(0.16, 0.62, 0.92)],
		["youtube", "▶", Color(0.96, 0.08, 0.08)],
		["settings", "⚙", Color(0.42, 0.44, 0.48)],
	]
	for i in range(dock_apps.size()):
		var da: Array = dock_apps[i]
		_add_app_icon(_home_view, String(da[0]), "", String(da[1]), da[2] as Color, Vector2(20.0 + float(i) * 56.0, PHONE_H - 87.0))

func _add_app_icon(parent: Control, app_id: String, label_txt: String, glyph: String, col: Color, pos: Vector2) -> void:
	var btn := Button.new()
	btn.position = pos
	btn.size = Vector2(46, 46)
	btn.text = glyph
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 20)
	btn.add_theme_stylebox_override("normal", _make_sb(col, 12))
	btn.add_theme_stylebox_override("hover", _make_sb(col.lightened(0.12), 12))
	btn.add_theme_stylebox_override("pressed", _make_sb(col.darkened(0.18), 12))
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.pressed.connect(func() -> void: _open_app(app_id))
	parent.add_child(btn)

	if label_txt != "":
		var l := Label.new()
		l.text = label_txt
		l.position = Vector2(pos.x - 6, pos.y + 49)
		l.size = Vector2(58, 16)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 9)
		l.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0))
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(l)

func toggle_phone() -> void:
	if is_open:
		close_phone()
	else:
		open_phone()

func open_phone() -> void:
	if is_open:
		return
	is_open = true
	if _toast:
		_toast.visible = false
	_backdrop.visible = true
	_phone_pivot.position.y = get_viewport().get_visible_rect().size.y * 0.5 + 140.0
	var target_y: float = (get_viewport().get_visible_rect().size.y - PHONE_H) * 0.5
	var tw := create_tween()
	tw.tween_property(_phone_pivot, "position:y", target_y, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_btn_open_phone.visible = false
	_rebuild_home_screen()
	emit_signal("phone_toggled", true)

func open_phone_to_chat(chat_id: String) -> void:
	open_phone()
	_open_chat_id = chat_id
	_open_app("telegram")

func close_phone() -> void:
	if not is_open:
		return
	is_open = false
	if _yt_video:
		_yt_video.stop()
	var tw := create_tween()
	tw.tween_property(_phone_pivot, "position:y", get_viewport().get_visible_rect().size.y, 0.22)
	await tw.finished
	_backdrop.visible = false
	_btn_open_phone.visible = true
	_control_open = false
	_cc_panel.visible = false
	emit_signal("phone_toggled", false)

func _go_home() -> void:
	if _yt_video:
		_yt_video.stop()
		_yt_video = null
	_cur_app = "home"
	_open_chat_id = ""
	_app_container.visible = false
	_home_view.visible = true
	for c in _app_container.get_children():
		c.queue_free()
	_rebuild_home_screen()

func _open_app(app_id: String) -> void:
	if app_id == "tv":
		emit_signal("tv_toggle_requested")
		return
	_cur_app = app_id
	_home_view.visible = false
	_app_container.visible = true
	for c in _app_container.get_children():
		c.queue_free()

	var app_bg := ColorRect.new()
	app_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	app_bg.color = Color(0.06, 0.06, 0.08, 1.0)
	_app_container.add_child(app_bg)

	if app_id == "telegram" or app_id == "sms":
		_build_telegram_app(app_id == "sms")
	elif app_id == "youtube":
		_build_youtube_app()
	elif app_id == "settings":
		_build_settings_app()
	elif app_id == "notes":
		_build_notes_app()
	elif app_id == "calc":
		_build_calc_app()
	elif app_id == "clock":
		_build_clock_app()
	elif app_id == "phone":
		_build_dialer_app()
	elif app_id == "camera":
		_build_camera_app()

func _make_app_header(title_txt: String, on_back: Callable, bg_col: Color = Color(0.10, 0.11, 0.14, 1.0)) -> Control:
	var bar := PanelContainer.new()
	bar.position = Vector2(0, 30)
	bar.size = Vector2(PHONE_W - 24, 38)
	bar.add_theme_stylebox_override("panel", _make_sb(bg_col, 0))
	_app_container.add_child(bar)
	var hb := HBoxContainer.new()
	bar.add_child(hb)
	var back := Button.new()
	back.text = " ‹ "
	back.flat = true
	back.focus_mode = Control.FOCUS_NONE
	back.add_theme_font_size_override("font_size", 20)
	back.add_theme_color_override("font_color", Color(0.32, 0.68, 1.0))
	back.pressed.connect(on_back)
	hb.add_child(back)
	var lbl := Label.new()
	lbl.text = title_txt
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	hb.add_child(lbl)
	return bar

# ---------------- TELEGRAM & SMS ----------------
func _build_telegram_app(is_sms: bool) -> void:
	if _open_chat_id != "" and _chats.has(_open_chat_id):
		_build_chat_view(_open_chat_id, is_sms)
		return
	_make_app_header("Сообщения" if is_sms else "Telegram", _go_home, Color(0.10, 0.16, 0.24) if not is_sms else Color(0.10, 0.12, 0.14))
	var sc := ScrollContainer.new()
	sc.position = Vector2(8, 74)
	sc.size = Vector2(PHONE_W - 40, PHONE_H - 110)
	_app_container.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	sc.add_child(vb)

	for cid in _chats.keys():
		var ch: Dictionary = _chats[cid]
		var msgs: Array = ch["msgs"]
		var last_t: String = String(msgs[msgs.size() - 1]["text"]) if msgs.size() > 0 else ""
		var row := Button.new()
		row.custom_minimum_size = Vector2(0, 52)
		row.focus_mode = Control.FOCUS_NONE
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.text = "  %s\n  %s" % [String(ch["name"]), last_t.substr(0, 28)]
		row.add_theme_font_size_override("font_size", 11)
		row.add_theme_stylebox_override("normal", _make_sb(Color(0.13, 0.15, 0.20, 1.0), 10))
		row.add_theme_color_override("font_color", Color.WHITE)
		var captured_id: String = cid
		row.pressed.connect(func() -> void:
			_open_chat_id = captured_id
			_open_app("sms" if is_sms else "telegram")
		)
		vb.add_child(row)

func _build_chat_view(cid: String, is_sms: bool) -> void:
	var ch: Dictionary = _chats[cid]
	_make_app_header(String(ch["name"]), func() -> void:
		_open_chat_id = ""
		_open_app("sms" if is_sms else "telegram")
	, Color(0.10, 0.16, 0.24))

	var sc := ScrollContainer.new()
	sc.position = Vector2(8, 72)
	sc.size = Vector2(PHONE_W - 40, PHONE_H - 148)
	_app_container.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	sc.add_child(vb)

	for m in ch["msgs"]:
		var is_me: bool = bool(m["me"])
		var b := PanelContainer.new()
		var sb := _make_sb(Color(0.18, 0.50, 0.85) if is_me else Color(0.16, 0.18, 0.22), 10)
		sb.content_margin_left = 8; sb.content_margin_right = 8
		sb.content_margin_top = 6; sb.content_margin_bottom = 6
		b.add_theme_stylebox_override("panel", sb)
		var l := Label.new()
		l.text = String(m["text"])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_font_size_override("font_size", 11)
		l.add_theme_color_override("font_color", Color.WHITE)
		b.add_child(l)
		vb.add_child(b)

	var input_hb := HBoxContainer.new()
	input_hb.position = Vector2(8, PHONE_H - 70)
	input_hb.size = Vector2(PHONE_W - 40, 36)
	input_hb.add_theme_constant_override("separation", 6)
	_app_container.add_child(input_hb)

	var le := LineEdit.new()
	le.placeholder_text = "Сообщение..."
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.add_theme_stylebox_override("normal", _make_sb(Color(0.15, 0.16, 0.20), 14))
	le.add_theme_font_size_override("font_size", 11)
	input_hb.add_child(le)

	var send_b := Button.new()
	send_b.text = "➤"
	send_b.custom_minimum_size = Vector2(36, 36)
	send_b.add_theme_stylebox_override("normal", _make_sb(Color(0.16, 0.62, 0.92), 18))
	send_b.pressed.connect(func() -> void:
		var t: String = le.text.strip_edges()
		if t == "":
			return
		(ch["msgs"] as Array).append({"me": true, "text": t})
		le.text = ""
		if cid == "shirley":
			(ch["msgs"] as Array).append({"me": false, "text": "Поняла тебя! Скоро загляну 😊"})
		_open_app("sms" if is_sms else "telegram")
	)
	input_hb.add_child(send_b)

# ---------------- YOUTUBE CLONE ----------------
func _build_youtube_app() -> void:
	_make_app_header("YouTube", _go_home, Color(0.08, 0.08, 0.09))
	if ResourceLoader.exists(TV_VIDEO_PATH):
		var vs: VideoStream = load(TV_VIDEO_PATH)
		if vs:
			_yt_video = VideoStreamPlayer.new()
			_yt_video.stream = vs
			_yt_video.position = Vector2(8, 72)
			_yt_video.size = Vector2(PHONE_W - 40, 146)
			_yt_video.expand = true
			_yt_video.loop = true
			_yt_video.autoplay = true
			_yt_video.volume_db = -8.0
			_app_container.add_child(_yt_video)
			_yt_video.call_deferred("play")

	var title := Label.new()
	title.text = "New York Crimes — Прямой эфир из гостиной"
	title.position = Vector2(10, 224)
	title.size = Vector2(PHONE_W - 44, 38)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", Color.WHITE)
	_app_container.add_child(title)

	var hb := HBoxContainer.new()
	hb.position = Vector2(10, 266)
	hb.size = Vector2(PHONE_W - 44, 32)
	hb.add_theme_constant_override("separation", 6)
	_app_container.add_child(hb)

	var like_b := Button.new()
	like_b.text = "👍 %d" % (_yt_likes + (1 if _yt_liked else 0))
	like_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	like_b.add_theme_font_size_override("font_size", 11)
	like_b.add_theme_stylebox_override("normal", _make_sb(Color(0.24, 0.24, 0.28), 14))
	like_b.pressed.connect(func() -> void:
		_yt_liked = not _yt_liked
		like_b.text = "👍 %d" % (_yt_likes + (1 if _yt_liked else 0))
	)
	hb.add_child(like_b)

	var sub_b := Button.new()
	sub_b.text = "Подписаны" if _yt_subbed else "Подписаться"
	sub_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub_b.add_theme_font_size_override("font_size", 11)
	sub_b.add_theme_stylebox_override("normal", _make_sb(Color(0.24, 0.24, 0.28) if _yt_subbed else Color.WHITE, 14))
	sub_b.add_theme_color_override("font_color", Color.WHITE if _yt_subbed else Color.BLACK)
	sub_b.pressed.connect(func() -> void:
		_yt_subbed = not _yt_subbed
		_open_app("youtube")
	)
	hb.add_child(sub_b)

	var up_lbl := Label.new()
	up_lbl.text = "Рекомендации:"
	up_lbl.position = Vector2(10, 308)
	up_lbl.add_theme_font_size_override("font_size", 11)
	up_lbl.add_theme_color_override("font_color", Color(0.75, 0.75, 0.78))
	_app_container.add_child(up_lbl)

	var recs: Array[String] = ["Обзор квартиры в Нью-Йорке (60 FPS)", "Ночной Lo-Fi для отдыха", "Как устроить идеальный вечер у камина"]
	for i in range(recs.size()):
		var rb := Button.new()
		rb.position = Vector2(10, 330 + float(i) * 56)
		rb.size = Vector2(PHONE_W - 44, 48)
		rb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		rb.text = "  ▶  " + recs[i]
		rb.add_theme_font_size_override("font_size", 10)
		rb.add_theme_stylebox_override("normal", _make_sb(Color(0.14, 0.14, 0.17), 10))
		rb.pressed.connect(func() -> void:
			if _yt_video:
				_yt_video.play()
		)
		_app_container.add_child(rb)

# ---------------- SETTINGS ----------------
func _build_settings_app() -> void:
	_make_app_header("Настройки", _go_home)
	var vb := VBoxContainer.new()
	vb.position = Vector2(12, 80)
	vb.size = Vector2(PHONE_W - 48, 360)
	vb.add_theme_constant_override("separation", 10)
	_app_container.add_child(vb)

	var b_snd := Button.new()
	b_snd.text = "Звук: %s" % ("ВКЛ" if GameSettings.master_volume > 0.05 else "ВЫКЛ")
	b_snd.custom_minimum_size = Vector2(0, 42)
	b_snd.add_theme_stylebox_override("normal", _make_sb(Color(0.14, 0.15, 0.19), 12))
	b_snd.pressed.connect(func() -> void:
		GameSettings.apply_volume(0.0 if GameSettings.master_volume > 0.05 else 0.85)
		b_snd.text = "Звук: %s" % ("ВКЛ" if GameSettings.master_volume > 0.05 else "ВЫКЛ")
	)
	vb.add_child(b_snd)

	var b_tv := Button.new()
	b_tv.text = "Переключить ТВ в комнате"
	b_tv.custom_minimum_size = Vector2(0, 42)
	b_tv.add_theme_stylebox_override("normal", _make_sb(Color(0.16, 0.36, 0.72), 12))
	b_tv.pressed.connect(func() -> void: emit_signal("tv_toggle_requested"))
	vb.add_child(b_tv)

	var b_sl := Button.new()
	b_sl.text = "Сон +8 часов (День / Ночь)"
	b_sl.custom_minimum_size = Vector2(0, 42)
	b_sl.add_theme_stylebox_override("normal", _make_sb(Color(0.45, 0.28, 0.78), 12))
	b_sl.pressed.connect(func() -> void:
		close_phone()
		emit_signal("sleep_requested")
	)
	vb.add_child(b_sl)

	var info := Label.new()
	info.text = "Модель: iPhone 14 Pro\nОС: iOS 18 (NYC Edition)\nБаланс: $ %d" % GameSettings.money
	info.add_theme_font_size_override("font_size", 11)
	info.add_theme_color_override("font_color", Color(0.75, 0.78, 0.84))
	vb.add_child(info)

# ---------------- NOTES ----------------
func _build_notes_app() -> void:
	_make_app_header("Заметки", _go_home, Color(0.18, 0.16, 0.08))
	var te := TextEdit.new()
	te.text = _notes_text
	te.position = Vector2(10, 76)
	te.size = Vector2(PHONE_W - 44, PHONE_H - 120)
	te.add_theme_font_size_override("font_size", 12)
	te.text_changed.connect(func() -> void: _notes_text = te.text)
	_app_container.add_child(te)

# ---------------- CALCULATOR ----------------
func _build_calc_app() -> void:
	_make_app_header("Калькулятор", _go_home)
	var disp := Label.new()
	disp.text = _calc_display
	disp.position = Vector2(12, 86)
	disp.size = Vector2(PHONE_W - 48, 56)
	disp.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	disp.add_theme_font_size_override("font_size", 32)
	disp.add_theme_color_override("font_color", Color.WHITE)
	_app_container.add_child(disp)

	var keys: Array = ["7","8","9","/", "4","5","6","*", "1","2","3","-", "C","0","=","+"]
	for i in range(keys.size()):
		var k: String = String(keys[i])
		var ci: int = i % 4
		var ri: int = int(i / 4)
		var b := Button.new()
		b.text = k
		b.position = Vector2(16 + float(ci) * 56, 160 + float(ri) * 62)
		b.size = Vector2(50, 50)
		b.add_theme_font_size_override("font_size", 18)
		var col: Color = Color(0.95, 0.58, 0.12) if (k in ["/", "*", "-", "+", "="]) else (Color(0.6, 0.6, 0.64) if k == "C" else Color(0.2, 0.2, 0.22))
		b.add_theme_stylebox_override("normal", _make_sb(col, 25))
		b.pressed.connect(func() -> void:
			if k == "C":
				_calc_display = "0"; _calc_acc = 0.0; _calc_op = ""; _calc_new = true
			elif k in ["+", "-", "*", "/"]:
				_calc_acc = float(_calc_display); _calc_op = k; _calc_new = true
			elif k == "=":
				var cur: float = float(_calc_display)
				if _calc_op == "+": cur = _calc_acc + cur
				elif _calc_op == "-": cur = _calc_acc - cur
				elif _calc_op == "*": cur = _calc_acc * cur
				elif _calc_op == "/" and cur != 0.0: cur = _calc_acc / cur
				_calc_display = str(snappedf(cur, 0.001))
				_calc_op = ""; _calc_new = true
			else:
				_calc_display = k if (_calc_new or _calc_display == "0") else (_calc_display + k)
				_calc_new = false
			disp.text = _calc_display
		)
		_app_container.add_child(b)

# ---------------- CLOCK ----------------
func _build_clock_app() -> void:
	_make_app_header("Часы", _go_home)
	var big := Label.new()
	big.text = GameSettings.get_time_string()
	big.position = Vector2(12, 140)
	big.size = Vector2(PHONE_W - 48, 70)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big.add_theme_font_size_override("font_size", 46)
	big.add_theme_color_override("font_color", Color.WHITE)
	_app_container.add_child(big)

	var b_sleep := Button.new()
	b_sleep.text = "Поспать 8 часов"
	b_sleep.position = Vector2(28, 250)
	b_sleep.size = Vector2(PHONE_W - 80, 44)
	b_sleep.add_theme_stylebox_override("normal", _make_sb(Color(0.45, 0.28, 0.78), 16))
	b_sleep.pressed.connect(func() -> void:
		close_phone()
		emit_signal("sleep_requested")
	)
	_app_container.add_child(b_sleep)

# ---------------- DIALER ----------------
func _build_dialer_app() -> void:
	_make_app_header("Телефон", _go_home)
	var disp := Label.new()
	disp.text = _dial_num
	disp.position = Vector2(12, 86)
	disp.size = Vector2(PHONE_W - 48, 44)
	disp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	disp.add_theme_font_size_override("font_size", 24)
	disp.add_theme_color_override("font_color", Color.WHITE)
	_app_container.add_child(disp)
	var keys: Array[String] = ["1","2","3","4","5","6","7","8","9","*","0","#"]
	for i in range(keys.size()):
		var k: String = keys[i]
		var b := Button.new()
		b.text = k
		b.position = Vector2(36 + float(i % 3) * 64, 150 + float(int(i / 3)) * 58)
		b.size = Vector2(50, 50)
		b.add_theme_stylebox_override("normal", _make_sb(Color(0.20, 0.20, 0.23), 25))
		b.pressed.connect(func() -> void:
			_dial_num += k
			disp.text = _dial_num
		)
		_app_container.add_child(b)
	var call_b := Button.new()
	call_b.text = "📞"
	call_b.position = Vector2(100, 392)
	call_b.size = Vector2(50, 50)
	call_b.add_theme_stylebox_override("normal", _make_sb(Color(0.20, 0.78, 0.35), 25))
	call_b.pressed.connect(func() -> void: disp.text = "Вызов...")
	_app_container.add_child(call_b)

# ---------------- CAMERA ----------------
func _build_camera_app() -> void:
	_make_app_header("Камера", _go_home)
	var frame := Panel.new()
	frame.position = Vector2(16, 92)
	frame.size = Vector2(PHONE_W - 56, 260)
	frame.add_theme_stylebox_override("panel", _make_sb(Color(0.12, 0.14, 0.18, 0.35), 14, Color(1, 1, 1, 0.4), 1))
	_app_container.add_child(frame)
	var flbl := Label.new()
	flbl.text = "Видоискатель"
	flbl.position = Vector2(20, 200)
	flbl.size = Vector2(PHONE_W - 64, 30)
	flbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	flbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.94))
	_app_container.add_child(flbl)
	var shut := Button.new()
	shut.position = Vector2(100, 386)
	shut.size = Vector2(54, 54)
	shut.add_theme_stylebox_override("normal", _make_sb(Color.WHITE, 27, Color(0.75, 0.75, 0.78), 3))
	shut.pressed.connect(func() -> void:
		flbl.text = "Фото сохранено!"
	)
	_app_container.add_child(shut)

func _on_screen_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_drag_start = st.position
			_dragging = true
			_swipe_handled = false
		else:
			_dragging = false
	elif event is InputEventScreenDrag and _dragging and not _swipe_handled:
		var sd := event as InputEventScreenDrag
		var delta: Vector2 = sd.position - _drag_start
		if delta.length() > 55.0:
			_swipe_handled = true
			if absf(delta.y) > absf(delta.x):
				if delta.y < -55.0:
					# Swipe UP -> Home or close control center
					if _control_open:
						_control_open = false
						_cc_panel.visible = false
					elif _cur_app != "home":
						_go_home()
				elif delta.y > 55.0 and _drag_start.y < 85.0:
					# Swipe DOWN from top -> Control Center
					_control_open = true
					_cc_panel.visible = true
			elif _cur_app == "home":
				# Swipe LEFT / RIGHT -> switch Home Screen page
				_home_page = 1 if delta.x < 0.0 else 0
				_rebuild_home_screen()

func _process(delta: float) -> void:
	if _status_time:
		_status_time.text = GameSettings.get_time_string()
	if _toast and _toast.visible:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast.visible = false
