extends CanvasLayer
class_name IPhoneOS

signal phone_toggled(is_open: bool)
signal tv_toggle_requested()
signal sleep_requested()

const PHONE_W := 274.0
const PHONE_H := 566.0
const TV_VIDEO_PATH := "res://assets/video/tv_channel.ogv"
const PASSCODE := "1234"

var is_open := false
var _is_locked := true
var _entered_code: String = ""
var _cur_app: String = "home"
var _home_page: int = 0
var _shade_mode: String = "" # "", "notif", "cc", "search"
var _flashlight_on := false
var _brightness: float = 1.0
var _airplane_on := false
var _wifi_on := true
var _bt_on := true

# Swipe gesture state
var _drag_start := Vector2.ZERO
var _dragging := false
var _swipe_handled := false

# Root nodes
var _backdrop: ColorRect = null
var _phone_pivot: Control = null
var _screen_clip: Control = null
var _brightness_dim: ColorRect = null
var _status_time: Label = null
var _lock_view: Control = null
var _lock_clock: Label = null
var _passcode_view: Control = null
var _passcode_dots: Array[Panel] = []
var _passcode_dots_row: HBoxContainer = null
var _home_view: Control = null
var _app_container: Control = null
var _notif_panel: Control = null
var _cc_panel: Control = null
var _search_panel: Control = null
var _btn_open_phone: Button = null
var _btn_exit_hint: Button = null

# Toast notification
var _toast: PanelContainer = null
var _toast_title: Label = null
var _toast_body: Label = null
var _toast_chat_id: String = "shirley"
var _toast_timer: float = 0.0

# App data
var _chats: Dictionary = {
	"shirley": {
		"name": "Ширли",
		"msgs": [
			{"me": false, "text": "Привет! Как дела в квартире?"},
			{"me": false, "text": "Зацени телик над камином и напиши мне, когда освободишься 😉"},
		]
	},
	"david": {
		"name": "Дэвид",
		"msgs": [
			{"me": false, "text": "Бро, холодильник ЗИЛ привезли?"},
			{"me": true, "text": "Да, стоит в углу, работает."},
		]
	},
	"nyc": {
		"name": "NYC News",
		"msgs": [
			{"me": false, "text": "Сегодня ночью спокойно. Утром в городе солнечная погода."},
		]
	},
	"saved": {
		"name": "Избранное",
		"msgs": [
			{"me": true, "text": "Код разблокировки: 1234"},
		]
	}
}
var _notes_text: String = "Идеи для квартиры:\n- Проверить телевизор над камином\n- Выспаться (День / Ночь)\n- Код телефона: 1234"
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

const ALL_APPS: Array = [
	["telegram", "Telegram", "✈", Color(0.16, 0.62, 0.92)],
	["youtube", "YouTube", "▶", Color(0.96, 0.10, 0.12)],
	["sms", "Чаты", "💬", Color(0.20, 0.78, 0.35)],
	["camera", "Камера", "📷", Color(0.24, 0.25, 0.28)],
	["notes", "Заметки", "📝", Color(0.95, 0.78, 0.18)],
	["calc", "Калькул.", "＋", Color(0.18, 0.18, 0.20)],
	["clock", "Часы", "🕒", Color(0.12, 0.12, 0.14)],
	["settings", "Настройки", "⚙", Color(0.42, 0.44, 0.48)],
	["phone", "Телефон", "📞", Color(0.20, 0.78, 0.35)],
	["tv", "Пульт ТВ", "📺", Color(0.28, 0.42, 0.88)],
]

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
	_toast.offset_left = -316.0
	_toast.offset_top = -176.0
	_toast.offset_right = -22.0
	_toast.offset_bottom = -104.0
	var sb := _make_sb(Color(0.10, 0.11, 0.15, 0.92), 18, Color(1, 1, 1, 0.22), 1)
	sb.content_margin_left = 12; sb.content_margin_right = 12
	sb.content_margin_top = 8; sb.content_margin_bottom = 8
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
	_backdrop.color = Color(0.0, 0.0, 0.0, 0.58)
	_backdrop.visible = false
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)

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

	# Clipped OLED screen inside bezel (slightly inset so bezel mask frames corners cleanly)
	_screen_clip = Control.new()
	_screen_clip.clip_contents = true
	_screen_clip.position = Vector2(8, 8)
	_screen_clip.size = Vector2(PHONE_W - 16, PHONE_H - 16)
	_phone_pivot.add_child(_screen_clip)

	# Rich iOS wallpaper using the game's golden/night NYC art
	var wp_tex: Texture2D = load("res://assets/textures/loading_bg_1.jpg")
	if wp_tex:
		var wp := TextureRect.new()
		wp.texture = wp_tex
		wp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		wp.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		wp.set_anchors_preset(Control.PRESET_FULL_RECT)
		_screen_clip.add_child(wp)
	else:
		var wg := ColorRect.new()
		wg.color = Color(0.08, 0.12, 0.28)
		wg.set_anchors_preset(Control.PRESET_FULL_RECT)
		_screen_clip.add_child(wg)

	# Subtle dark glass tint over wallpaper for icon readability
	var wp_tint := ColorRect.new()
	wp_tint.color = Color(0.03, 0.04, 0.08, 0.26)
	wp_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	wp_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen_clip.add_child(wp_tint)

	# Home view
	_home_view = Control.new()
	_home_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen_clip.add_child(_home_view)

	# Active app view
	_app_container = Control.new()
	_app_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_app_container.visible = false
	_screen_clip.add_child(_app_container)

	# Lock Screen & Passcode view
	_build_lock_screen()
	_build_passcode_screen()

	# Notification Center, Control Center, Spotlight Search overlays
	_build_notification_center()
	_build_control_center()
	_build_search_overlay()

	# Brightness dim overlay
	_brightness_dim = ColorRect.new()
	_brightness_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_brightness_dim.color = Color(0, 0, 0, 0.0)
	_brightness_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen_clip.add_child(_brightness_dim)

	# Status Bar + Dynamic Island
	_build_status_bar()

	# Home Indicator (swipe up / tap)
	var home_bar_btn := Button.new()
	home_bar_btn.flat = true
	home_bar_btn.focus_mode = Control.FOCUS_NONE
	home_bar_btn.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	home_bar_btn.offset_top = -22.0
	home_bar_btn.offset_bottom = 0.0
	home_bar_btn.pressed.connect(_on_home_indicator_pressed)
	_screen_clip.add_child(home_bar_btn)

	var hb_pill := Panel.new()
	hb_pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hb_pill.offset_left = -46.0; hb_pill.offset_right = 46.0
	hb_pill.offset_top = -9.0; hb_pill.offset_bottom = -5.0
	hb_pill.add_theme_stylebox_override("panel", _make_sb(Color(1, 1, 1, 0.90), 3))
	hb_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen_clip.add_child(hb_pill)

	# Swipe input handler on screen
	_screen_clip.gui_input.connect(_on_screen_input)

	# PERFECT ROUNDED BEZEL MASK ON TOP (zero rectangular bleed at corners!)
	var bezel_tex: Texture2D = load("res://assets/textures/iphone_bezel_frame.png")
	if bezel_tex:
		var bezel := TextureRect.new()
		bezel.texture = bezel_tex
		bezel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bezel.stretch_mode = TextureRect.STRETCH_SCALE
		bezel.set_anchors_preset(Control.PRESET_FULL_RECT)
		bezel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_phone_pivot.add_child(bezel)

	_rebuild_home_screen()

func _build_status_bar() -> void:
	# Tap left status bar -> Notification Center
	var left_hit := Button.new()
	left_hit.flat = true
	left_hit.focus_mode = Control.FOCUS_NONE
	left_hit.position = Vector2(0, 0)
	left_hit.size = Vector2(96, 32)
	left_hit.pressed.connect(func() -> void:
		if not _is_locked:
			_toggle_shade("notif")
	)
	_screen_clip.add_child(left_hit)

	_status_time = Label.new()
	_status_time.text = "06:57"
	_status_time.position = Vector2(18, 8)
	_status_time.add_theme_font_size_override("font_size", 11)
	_status_time.add_theme_color_override("font_color", Color.WHITE)
	_status_time.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen_clip.add_child(_status_time)

	# Dynamic Island
	var island := Panel.new()
	island.set_anchors_preset(Control.PRESET_CENTER_TOP)
	island.offset_left = -36.0; island.offset_right = 36.0
	island.offset_top = 8.0; island.offset_bottom = 26.0
	island.add_theme_stylebox_override("panel", _make_sb(Color(0.01, 0.01, 0.01, 1.0), 10))
	island.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen_clip.add_child(island)

	# Tap right status bar -> Control Center
	var right_hit := Button.new()
	right_hit.flat = true
	right_hit.focus_mode = Control.FOCUS_NONE
	right_hit.position = Vector2(PHONE_W - 112, 0)
	right_hit.size = Vector2(96, 32)
	right_hit.pressed.connect(func() -> void:
		_toggle_shade("cc")
	)
	_screen_clip.add_child(right_hit)

	var right_ind := Label.new()
	right_ind.text = "LTE  88%"
	right_ind.position = Vector2(PHONE_W - 84, 8)
	right_ind.size = Vector2(64, 18)
	right_ind.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right_ind.add_theme_font_size_override("font_size", 10)
	right_ind.add_theme_color_override("font_color", Color.WHITE)
	right_ind.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen_clip.add_child(right_ind)

# ---------------- LOCK SCREEN ----------------
func _build_lock_screen() -> void:
	_lock_view = Control.new()
	_lock_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen_clip.add_child(_lock_view)

	var date_lbl := Label.new()
	date_lbl.text = "Пт 18 дек."
	date_lbl.position = Vector2(0, 62)
	date_lbl.size = Vector2(PHONE_W - 16, 22)
	date_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	date_lbl.add_theme_font_size_override("font_size", 14)
	date_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.92))
	_lock_view.add_child(date_lbl)

	_lock_clock = Label.new()
	_lock_clock.text = GameSettings.get_time_string()
	_lock_clock.position = Vector2(0, 82)
	_lock_clock.size = Vector2(PHONE_W - 16, 84)
	_lock_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lock_clock.add_theme_font_size_override("font_size", 64)
	_lock_clock.add_theme_color_override("font_color", Color(1, 1, 1, 0.88))
	_lock_view.add_child(_lock_clock)

	# Bottom quick buttons (Flashlight + Camera like video!)
	var fl_btn := Button.new()
	fl_btn.text = "🔦"
	fl_btn.position = Vector2(26, PHONE_H - 94)
	fl_btn.size = Vector2(44, 44)
	fl_btn.focus_mode = Control.FOCUS_NONE
	fl_btn.add_theme_font_size_override("font_size", 18)
	fl_btn.add_theme_stylebox_override("normal", _make_sb(Color(0.05, 0.06, 0.09, 0.58), 22, Color(1, 1, 1, 0.25), 1))
	fl_btn.pressed.connect(func() -> void:
		_flashlight_on = not _flashlight_on
		fl_btn.add_theme_stylebox_override("normal", _make_sb(Color(1, 1, 1, 0.88) if _flashlight_on else Color(0.05, 0.06, 0.09, 0.58), 22))
	)
	_lock_view.add_child(fl_btn)

	var cam_btn := Button.new()
	cam_btn.text = "📷"
	cam_btn.position = Vector2(PHONE_W - 86, PHONE_H - 94)
	cam_btn.size = Vector2(44, 44)
	cam_btn.focus_mode = Control.FOCUS_NONE
	cam_btn.add_theme_font_size_override("font_size", 18)
	cam_btn.add_theme_stylebox_override("normal", _make_sb(Color(0.05, 0.06, 0.09, 0.58), 22, Color(1, 1, 1, 0.25), 1))
	cam_btn.pressed.connect(func() -> void:
		_unlock_phone()
		_open_app("camera")
	)
	_lock_view.add_child(cam_btn)

	var hint := Button.new()
	hint.text = "Свайп вверх или нажмите"
	hint.position = Vector2(28, PHONE_H - 44)
	hint.size = Vector2(PHONE_W - 72, 24)
	hint.flat = true
	hint.focus_mode = Control.FOCUS_NONE
	hint.add_theme_font_size_override("font_size", 10)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.80))
	hint.pressed.connect(_show_passcode)
	_lock_view.add_child(hint)

func _build_passcode_screen() -> void:
	_passcode_view = Control.new()
	_passcode_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_passcode_view.visible = false
	_screen_clip.add_child(_passcode_view)

	var blur_bg := ColorRect.new()
	blur_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	blur_bg.color = Color(0.05, 0.06, 0.10, 0.82)
	_passcode_view.add_child(blur_bg)

	var lbl := Label.new()
	lbl.text = "Введите код-пароль"
	lbl.position = Vector2(0, 74)
	lbl.size = Vector2(PHONE_W - 16, 26)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	_passcode_view.add_child(lbl)

	var hint_code := Label.new()
	hint_code.text = "(код: 1234)"
	hint_code.position = Vector2(0, 98)
	hint_code.size = Vector2(PHONE_W - 16, 18)
	hint_code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_code.add_theme_font_size_override("font_size", 10)
	hint_code.add_theme_color_override("font_color", Color(0.72, 0.76, 0.84))
	_passcode_view.add_child(hint_code)

	_passcode_dots_row = HBoxContainer.new()
	_passcode_dots_row.position = Vector2((PHONE_W - 16) * 0.5 - 46, 128)
	_passcode_dots_row.add_theme_constant_override("separation", 14)
	_passcode_view.add_child(_passcode_dots_row)
	_passcode_dots.clear()
	for i in range(4):
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(12, 12)
		dot.add_theme_stylebox_override("panel", _make_sb(Color(1, 1, 1, 0.0), 6, Color.WHITE, 1))
		_passcode_dots_row.add_child(dot)
		_passcode_dots.append(dot)

	var keys: Array[String] = ["1","2","3","4","5","6","7","8","9","","0","⌫"]
	for i in range(keys.size()):
		var k: String = keys[i]
		if k == "":
			continue
		var ci: int = i % 3
		var ri: int = int(i / 3)
		var b := Button.new()
		b.text = k
		b.position = Vector2(36 + float(ci) * 66, 168 + float(ri) * 68)
		b.size = Vector2(56, 56)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 22 if k != "⌫" else 18)
		b.add_theme_stylebox_override("normal", _make_sb(Color(1, 1, 1, 0.16), 28))
		b.add_theme_stylebox_override("pressed", _make_sb(Color(1, 1, 1, 0.42), 28))
		b.add_theme_color_override("font_color", Color.WHITE)
		b.pressed.connect(func() -> void: _on_passcode_key(k))
		_passcode_view.add_child(b)

	# Quick Face ID button
	var fid := Button.new()
	fid.text = "Face ID"
	fid.position = Vector2(32, PHONE_H - 70)
	fid.size = Vector2(88, 30)
	fid.flat = true
	fid.focus_mode = Control.FOCUS_NONE
	fid.add_theme_font_size_override("font_size", 11)
	fid.add_theme_color_override("font_color", Color(0.55, 0.80, 1.0))
	fid.pressed.connect(_unlock_phone)
	_passcode_view.add_child(fid)

	var cancel := Button.new()
	cancel.text = "Отмена"
	cancel.position = Vector2(PHONE_W - 120, PHONE_H - 70)
	cancel.size = Vector2(78, 30)
	cancel.flat = true
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.add_theme_font_size_override("font_size", 11)
	cancel.add_theme_color_override("font_color", Color.WHITE)
	cancel.pressed.connect(func() -> void:
		_passcode_view.visible = false
		_lock_view.visible = true
		_entered_code = ""
		_update_passcode_dots()
	)
	_passcode_view.add_child(cancel)

func _show_passcode() -> void:
	_entered_code = ""
	_update_passcode_dots()
	_lock_view.visible = false
	_passcode_view.visible = true
	_passcode_view.modulate.a = 0.0
	create_tween().tween_property(_passcode_view, "modulate:a", 1.0, 0.18)

func _on_passcode_key(k: String) -> void:
	if k == "⌫":
		if _entered_code.length() > 0:
			_entered_code = _entered_code.substr(0, _entered_code.length() - 1)
		_update_passcode_dots()
		return
	if _entered_code.length() >= 4:
		return
	_entered_code += k
	_update_passcode_dots()
	if _entered_code.length() == 4:
		if _entered_code == PASSCODE:
			_unlock_phone()
		else:
			# Wrong code shake animation!
			var base_x: float = _passcode_dots_row.position.x
			var tw := create_tween()
			tw.tween_property(_passcode_dots_row, "position:x", base_x - 10, 0.05)
			tw.tween_property(_passcode_dots_row, "position:x", base_x + 10, 0.06)
			tw.tween_property(_passcode_dots_row, "position:x", base_x - 6, 0.05)
			tw.tween_property(_passcode_dots_row, "position:x", base_x, 0.05)
			tw.tween_callback(func() -> void:
				_entered_code = ""
				_update_passcode_dots()
			)

func _update_passcode_dots() -> void:
	for i in range(_passcode_dots.size()):
		var filled: bool = i < _entered_code.length()
		_passcode_dots[i].add_theme_stylebox_override("panel", _make_sb(Color.WHITE if filled else Color(1, 1, 1, 0.0), 6, Color.WHITE, 1))

func _unlock_phone() -> void:
	_is_locked = false
	_passcode_view.visible = false
	_lock_view.visible = false
	_home_view.visible = true
	_home_view.scale = Vector2(0.92, 0.92)
	_home_view.pivot_offset = _home_view.size * 0.5
	_home_view.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_home_view, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_home_view, "modulate:a", 1.0, 0.20)
	_rebuild_home_screen()

# ---------------- NOTIFICATION CENTER ----------------
func _build_notification_center() -> void:
	_notif_panel = Control.new()
	_notif_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_notif_panel.visible = false
	_screen_clip.add_child(_notif_panel)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.03, 0.04, 0.08, 0.88)
	_notif_panel.add_child(bg)

	var hdr := Label.new()
	hdr.text = "Центр уведомлений"
	hdr.position = Vector2(18, 44)
	hdr.add_theme_font_size_override("font_size", 16)
	hdr.add_theme_color_override("font_color", Color.WHITE)
	_notif_panel.add_child(hdr)

	var close_b := Button.new()
	close_b.text = "✕"
	close_b.position = Vector2(PHONE_W - 58, 40)
	close_b.size = Vector2(30, 30)
	close_b.add_theme_stylebox_override("normal", _make_sb(Color(1, 1, 1, 0.16), 15))
	close_b.pressed.connect(func() -> void: _toggle_shade(""))
	_notif_panel.add_child(close_b)

	var items: Array = [
		["Ширли • 20 мин назад", "Зацени телик над камином и напиши 😉", "shirley"],
		["Дэвид • 1 ч назад", "Холодильник ЗИЛ привезли?", "david"],
		["NYC News • Сегодня", "Утром ожидается солнечная погода.", "nyc"],
		["Экранное время", "Доступен отчёт за неделю: 3ч 20м в день.", ""],
	]
	for i in range(items.size()):
		var it: Array = items[i]
		var card := Button.new()
		card.position = Vector2(12, 86 + float(i) * 76)
		card.size = Vector2(PHONE_W - 40, 66)
		card.focus_mode = Control.FOCUS_NONE
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.text = "  %s\n  %s" % [String(it[0]), String(it[1])]
		card.add_theme_font_size_override("font_size", 11)
		card.add_theme_color_override("font_color", Color.WHITE)
		card.add_theme_stylebox_override("normal", _make_sb(Color(0.14, 0.16, 0.22, 0.88), 16, Color(1, 1, 1, 0.14), 1))
		var cid: String = String(it[2])
		card.pressed.connect(func() -> void:
			_toggle_shade("")
			if cid != "":
				_open_chat_id = cid
				_open_app("telegram")
		)
		_notif_panel.add_child(card)

# ---------------- CONTROL CENTER ----------------
func _build_control_center() -> void:
	_cc_panel = Control.new()
	_cc_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cc_panel.visible = false
	_screen_clip.add_child(_cc_panel)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.05, 0.06, 0.10, 0.88)
	_cc_panel.add_child(bg)

	# Connectivity Cluster (top-left glass card)
	var conn := Panel.new()
	conn.position = Vector2(14, 54)
	conn.size = Vector2(110, 110)
	conn.add_theme_stylebox_override("panel", _make_sb(Color(0.16, 0.17, 0.22, 0.82), 22))
	_cc_panel.add_child(conn)

	var b_air := _make_cc_circle("✈", Vector2(22, 62), Color(0.95, 0.60, 0.14) if _airplane_on else Color(0.28, 0.30, 0.36))
	b_air.pressed.connect(func() -> void:
		_airplane_on = not _airplane_on
		b_air.add_theme_stylebox_override("normal", _make_sb(Color(0.95, 0.60, 0.14) if _airplane_on else Color(0.28, 0.30, 0.36), 21))
	)
	_cc_panel.add_child(b_air)

	var b_wifi := _make_cc_circle("W", Vector2(72, 62), Color(0.18, 0.56, 0.96) if _wifi_on else Color(0.28, 0.30, 0.36))
	b_wifi.pressed.connect(func() -> void:
		_wifi_on = not _wifi_on
		b_wifi.add_theme_stylebox_override("normal", _make_sb(Color(0.18, 0.56, 0.96) if _wifi_on else Color(0.28, 0.30, 0.36), 21))
	)
	_cc_panel.add_child(b_wifi)

	var b_bt := _make_cc_circle("B", Vector2(22, 112), Color(0.18, 0.56, 0.96) if _bt_on else Color(0.28, 0.30, 0.36))
	b_bt.pressed.connect(func() -> void:
		_bt_on = not _bt_on
		b_bt.add_theme_stylebox_override("normal", _make_sb(Color(0.18, 0.56, 0.96) if _bt_on else Color(0.28, 0.30, 0.36), 21))
	)
	_cc_panel.add_child(b_bt)

	var b_5g := _make_cc_circle("5G", Vector2(72, 112), Color(0.20, 0.78, 0.35))
	_cc_panel.add_child(b_5g)

	# Now Playing Card (top-right)
	var np := Panel.new()
	np.position = Vector2(134, 54)
	np.size = Vector2(110, 110)
	np.add_theme_stylebox_override("panel", _make_sb(Color(0.16, 0.17, 0.22, 0.82), 22))
	_cc_panel.add_child(np)
	var np_l := Label.new()
	np_l.text = "ТВ • Эфир\n▶ ❚❚"
	np_l.position = Vector2(138, 86)
	np_l.size = Vector2(102, 54)
	np_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	np_l.add_theme_font_size_override("font_size", 12)
	np_l.add_theme_color_override("font_color", Color.WHITE)
	_cc_panel.add_child(np_l)
	var np_tap := Button.new()
	np_tap.flat = true
	np_tap.position = Vector2(134, 54)
	np_tap.size = Vector2(110, 110)
	np_tap.pressed.connect(func() -> void: emit_signal("tv_toggle_requested"))
	_cc_panel.add_child(np_tap)

	# Sliders: Brightness & Volume
	var br_lbl := Label.new()
	br_lbl.text = "☀ Яркость"
	br_lbl.position = Vector2(18, 184)
	br_lbl.add_theme_font_size_override("font_size", 11)
	br_lbl.add_theme_color_override("font_color", Color.WHITE)
	_cc_panel.add_child(br_lbl)

	var br_sl := HSlider.new()
	br_sl.min_value = 0.35; br_sl.max_value = 1.0; br_sl.step = 0.05; br_sl.value = _brightness
	br_sl.position = Vector2(18, 206); br_sl.size = Vector2(PHONE_W - 52, 24)
	br_sl.value_changed.connect(func(v: float) -> void:
		_brightness = v
		if _brightness_dim:
			_brightness_dim.color.a = clampf(1.0 - v, 0.0, 0.65)
	)
	_cc_panel.add_child(br_sl)

	var vol_lbl := Label.new()
	vol_lbl.text = "🔊 Громкость"
	vol_lbl.position = Vector2(18, 238)
	vol_lbl.add_theme_font_size_override("font_size", 11)
	vol_lbl.add_theme_color_override("font_color", Color.WHITE)
	_cc_panel.add_child(vol_lbl)

	var vol_sl := HSlider.new()
	vol_sl.min_value = 0.0; vol_sl.max_value = 1.0; vol_sl.step = 0.05; vol_sl.value = GameSettings.master_volume
	vol_sl.position = Vector2(18, 260); vol_sl.size = Vector2(PHONE_W - 52, 24)
	vol_sl.value_changed.connect(func(v: float) -> void: GameSettings.apply_volume(v))
	_cc_panel.add_child(vol_sl)

	# Bottom quick toggle row
	var toggles: Array = [
		["🔦", "flash"], ["🕒", "clock"], ["＋", "calc"], ["📷", "camera"],
	]
	for i in range(toggles.size()):
		var tg: Array = toggles[i]
		var tb := _make_cc_circle(String(tg[0]), Vector2(20 + float(i) * 58, 304), Color(0.22, 0.24, 0.30))
		var aid: String = String(tg[1])
		tb.pressed.connect(func() -> void:
			_toggle_shade("")
			if aid == "flash":
				_flashlight_on = not _flashlight_on
			else:
				_open_app(aid)
		)
		_cc_panel.add_child(tb)

	var b_sleep := Button.new()
	b_sleep.text = "🌙 Сон +8 ч (День / Ночь)"
	b_sleep.position = Vector2(18, 368)
	b_sleep.size = Vector2(PHONE_W - 52, 40)
	b_sleep.add_theme_stylebox_override("normal", _make_sb(Color(0.45, 0.28, 0.80, 0.90), 16))
	b_sleep.pressed.connect(func() -> void:
		_toggle_shade("")
		close_phone()
		emit_signal("sleep_requested")
	)
	_cc_panel.add_child(b_sleep)

	var b_done := Button.new()
	b_done.text = "Закрыть"
	b_done.position = Vector2(18, 424)
	b_done.size = Vector2(PHONE_W - 52, 34)
	b_done.add_theme_stylebox_override("normal", _make_sb(Color(0.18, 0.19, 0.24), 14))
	b_done.pressed.connect(func() -> void: _toggle_shade(""))
	_cc_panel.add_child(b_done)

func _make_cc_circle(txt: String, pos: Vector2, col: Color) -> Button:
	var b := Button.new()
	b.text = txt
	b.position = pos
	b.size = Vector2(42, 42)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", _make_sb(col, 21))
	return b

# ---------------- SPOTLIGHT SEARCH ----------------
func _build_search_overlay() -> void:
	_search_panel = Control.new()
	_search_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_search_panel.visible = false
	_screen_clip.add_child(_search_panel)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.05, 0.06, 0.10, 0.90)
	_search_panel.add_child(bg)

	var le := LineEdit.new()
	le.placeholder_text = "🔍 Поиск приложений..."
	le.position = Vector2(14, 48)
	le.size = Vector2(PHONE_W - 44, 38)
	le.add_theme_stylebox_override("normal", _make_sb(Color(0.18, 0.19, 0.25), 16))
	le.add_theme_font_size_override("font_size", 12)
	_search_panel.add_child(le)

	var res_vb := VBoxContainer.new()
	res_vb.position = Vector2(14, 98)
	res_vb.size = Vector2(PHONE_W - 44, 360)
	res_vb.add_theme_constant_override("separation", 6)
	_search_panel.add_child(res_vb)

	var populate: Callable = func(q: String) -> void:
		for c in res_vb.get_children():
			c.queue_free()
		var ql: String = q.strip_edges().to_lower()
		for a in ALL_APPS:
			var nm: String = String(a[1])
			if ql == "" or nm.to_lower().contains(ql):
				var rb := Button.new()
				rb.custom_minimum_size = Vector2(0, 42)
				rb.alignment = HORIZONTAL_ALIGNMENT_LEFT
				rb.text = "  %s   %s" % [String(a[2]), nm]
				rb.add_theme_stylebox_override("normal", _make_sb(Color(0.14, 0.16, 0.22), 12))
				var aid: String = String(a[0])
				rb.pressed.connect(func() -> void:
					_toggle_shade("")
					_open_app(aid)
				)
				res_vb.add_child(rb)
	populate.call("")
	le.text_changed.connect(populate)

	var close_b := Button.new()
	close_b.text = "Отмена"
	close_b.position = Vector2(14, PHONE_H - 70)
	close_b.size = Vector2(PHONE_W - 44, 34)
	close_b.add_theme_stylebox_override("normal", _make_sb(Color(0.18, 0.19, 0.24), 14))
	close_b.pressed.connect(func() -> void: _toggle_shade(""))
	_search_panel.add_child(close_b)

func _toggle_shade(mode: String) -> void:
	_shade_mode = "" if (_shade_mode == mode) else mode
	_notif_panel.visible = (_shade_mode == "notif")
	_cc_panel.visible = (_shade_mode == "cc")
	_search_panel.visible = (_shade_mode == "search")
	var target: Control = _notif_panel if _shade_mode == "notif" else (_cc_panel if _shade_mode == "cc" else (_search_panel if _shade_mode == "search" else null))
	if target:
		target.position.y = -40
		target.modulate.a = 0.0
		var tw := create_tween().set_parallel(true)
		tw.tween_property(target, "position:y", 0.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(target, "modulate:a", 1.0, 0.18)

# ---------------- HOME SCREEN ----------------
func _rebuild_home_screen() -> void:
	for c in _home_view.get_children():
		c.queue_free()

	if _home_page == 0:
		var wid := PanelContainer.new()
		wid.position = Vector2(16, 46)
		wid.size = Vector2(PHONE_W - 48, 72)
		wid.add_theme_stylebox_override("panel", _make_sb(Color(0.10, 0.14, 0.26, 0.65), 20, Color(1, 1, 1, 0.20), 1))
		_home_view.add_child(wid)
		var wvb := VBoxContainer.new()
		wid.add_child(wvb)
		var wl1 := Label.new()
		wl1.text = "  Нью-Йорк  •  %s" % GameSettings.get_time_string()
		wl1.add_theme_font_size_override("font_size", 11)
		wl1.add_theme_color_override("font_color", Color(0.88, 0.92, 1.0))
		wvb.add_child(wl1)
		var wl2 := Label.new()
		wl2.text = "  $ %d" % GameSettings.money
		wl2.add_theme_font_size_override("font_size", 22)
		wl2.add_theme_color_override("font_color", Color(0.35, 0.95, 0.55))
		wvb.add_child(wl2)

	var start_idx: int = 0 if _home_page == 0 else 8
	var end_idx: int = mini(ALL_APPS.size(), 8 if _home_page == 0 else ALL_APPS.size())
	var start_y: float = 138.0 if _home_page == 0 else 62.0
	for i in range(start_idx, end_idx):
		var local_i: int = i - start_idx
		var a: Array = ALL_APPS[i]
		var col_i: int = local_i % 4
		var row_i: int = int(local_i / 4)
		var px: float = 14.0 + float(col_i) * 59.0
		var py: float = start_y + float(row_i) * 80.0
		_add_app_icon(_home_view, String(a[0]), String(a[1]), String(a[2]), a[3] as Color, Vector2(px, py))

	# Spotlight Search pill (just like the video!)
	var sp := Button.new()
	sp.text = "🔍 Поиск"
	sp.position = Vector2((PHONE_W - 16) * 0.5 - 38, PHONE_H - 134)
	sp.size = Vector2(76, 24)
	sp.focus_mode = Control.FOCUS_NONE
	sp.add_theme_font_size_override("font_size", 10)
	sp.add_theme_color_override("font_color", Color.WHITE)
	sp.add_theme_stylebox_override("normal", _make_sb(Color(1, 1, 1, 0.22), 12))
	sp.pressed.connect(func() -> void: _toggle_shade("search"))
	_home_view.add_child(sp)

	# iOS Dock
	var dock := Panel.new()
	dock.position = Vector2(10, PHONE_H - 98.0)
	dock.size = Vector2(PHONE_W - 36.0, 68.0)
	dock.add_theme_stylebox_override("panel", _make_sb(Color(1, 1, 1, 0.18), 24, Color(1, 1, 1, 0.15), 1))
	_home_view.add_child(dock)

	var dock_apps: Array = [
		["phone", "📞", Color(0.20, 0.78, 0.35)],
		["telegram", "✈", Color(0.16, 0.62, 0.92)],
		["youtube", "▶", Color(0.96, 0.10, 0.12)],
		["settings", "⚙", Color(0.42, 0.44, 0.48)],
	]
	for i in range(dock_apps.size()):
		var da: Array = dock_apps[i]
		_add_app_icon(_home_view, String(da[0]), "", String(da[1]), da[2] as Color, Vector2(18.0 + float(i) * 57.0, PHONE_H - 87.0))

func _add_app_icon(parent: Control, app_id: String, label_txt: String, glyph: String, col: Color, pos: Vector2) -> void:
	var btn := Button.new()
	btn.position = pos
	btn.size = Vector2(46, 46)
	btn.text = glyph
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 20)
	btn.add_theme_stylebox_override("normal", _make_sb(col, 13))
	btn.add_theme_stylebox_override("hover", _make_sb(col.lightened(0.14), 13))
	btn.add_theme_stylebox_override("pressed", _make_sb(col.darkened(0.18), 13))
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.pressed.connect(func() -> void: _open_app(app_id))
	parent.add_child(btn)

	if label_txt != "":
		var l := Label.new()
		l.text = label_txt
		l.position = Vector2(pos.x - 6, pos.y + 49)
		l.size = Vector2(58, 15)
		l.clip_text = true
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 9)
		l.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0))
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(l)

func toggle_phone() -> void:
	if is_open: close_phone()
	else: open_phone()

func open_phone() -> void:
	if is_open:
		return
	is_open = true
	if _toast: _toast.visible = false
	_backdrop.visible = true
	_phone_pivot.position.y = get_viewport().get_visible_rect().size.y * 0.5 + 180.0
	var target_y: float = (get_viewport().get_visible_rect().size.y - PHONE_H) * 0.5
	create_tween().tween_property(_phone_pivot, "position:y", target_y, 0.30).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_btn_open_phone.visible = false
	_lock_view.visible = _is_locked
	_passcode_view.visible = false
	_home_view.visible = not _is_locked and _cur_app == "home"
	_app_container.visible = not _is_locked and _cur_app != "home"
	emit_signal("phone_toggled", true)

func open_phone_to_chat(chat_id: String) -> void:
	open_phone()
	_unlock_phone()
	_open_chat_id = chat_id
	_open_app("telegram")

func close_phone() -> void:
	if not is_open:
		return
	is_open = false
	if _yt_video: _yt_video.stop()
	var tw := create_tween()
	tw.tween_property(_phone_pivot, "position:y", get_viewport().get_visible_rect().size.y, 0.22)
	await tw.finished
	_backdrop.visible = false
	_btn_open_phone.visible = true
	_toggle_shade("")
	emit_signal("phone_toggled", false)

func _on_home_indicator_pressed() -> void:
	if _shade_mode != "":
		_toggle_shade("")
	elif _is_locked:
		if not _passcode_view.visible:
			_show_passcode()
	elif _cur_app != "home":
		_go_home()
	else:
		close_phone()

func _go_home() -> void:
	if _yt_video:
		_yt_video.stop()
		_yt_video = null
	_cur_app = "home"
	_open_chat_id = ""
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_app_container, "modulate:a", 0.0, 0.14)
	await tw.finished
	_app_container.visible = false
	_app_container.modulate.a = 1.0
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

	if app_id == "telegram" or app_id == "sms": _build_telegram_app(app_id == "sms")
	elif app_id == "youtube": _build_youtube_app()
	elif app_id == "settings": _build_settings_app()
	elif app_id == "notes": _build_notes_app()
	elif app_id == "calc": _build_calc_app()
	elif app_id == "clock": _build_clock_app()
	elif app_id == "phone": _build_dialer_app()
	elif app_id == "camera": _build_camera_app()

	# Smooth iOS zoom-in transition
	_app_container.pivot_offset = _app_container.size * 0.5
	_app_container.scale = Vector2(0.86, 0.86)
	_app_container.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_app_container, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_app_container, "modulate:a", 1.0, 0.16)

func _make_app_header(title_txt: String, on_back: Callable, bg_col: Color = Color(0.10, 0.11, 0.14, 1.0)) -> void:
	var bar := PanelContainer.new()
	bar.position = Vector2(0, 30)
	bar.size = Vector2(PHONE_W - 16, 38)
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

# ---------------- APPS ----------------
func _build_telegram_app(is_sms: bool) -> void:
	if _open_chat_id != "" and _chats.has(_open_chat_id):
		_build_chat_view(_open_chat_id, is_sms)
		return
	_make_app_header("Сообщения" if is_sms else "Telegram", _go_home, Color(0.10, 0.16, 0.24) if not is_sms else Color(0.10, 0.12, 0.14))
	var sc := ScrollContainer.new()
	sc.position = Vector2(10, 74); sc.size = Vector2(PHONE_W - 36, PHONE_H - 110)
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
		row.text = "  %s\n  %s" % [String(ch["name"]), last_t.substr(0, 26)]
		row.add_theme_font_size_override("font_size", 11)
		row.add_theme_stylebox_override("normal", _make_sb(Color(0.13, 0.15, 0.20, 1.0), 12))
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
	sc.position = Vector2(10, 74); sc.size = Vector2(PHONE_W - 36, PHONE_H - 150)
	_app_container.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	sc.add_child(vb)
	for m in ch["msgs"]:
		var is_me: bool = bool(m["me"])
		var b := PanelContainer.new()
		var sb := _make_sb(Color(0.18, 0.50, 0.85) if is_me else Color(0.16, 0.18, 0.22), 12)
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
	input_hb.position = Vector2(10, PHONE_H - 72); input_hb.size = Vector2(PHONE_W - 36, 36)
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
		if t == "": return
		(ch["msgs"] as Array).append({"me": true, "text": t})
		le.text = ""
		if cid == "shirley": (ch["msgs"] as Array).append({"me": false, "text": "Поняла тебя! Скоро загляну 😊"})
		_open_app("sms" if is_sms else "telegram")
	)
	input_hb.add_child(send_b)

func _build_youtube_app() -> void:
	_make_app_header("YouTube", _go_home, Color(0.08, 0.08, 0.09))
	if ResourceLoader.exists(TV_VIDEO_PATH):
		var vs: VideoStream = load(TV_VIDEO_PATH)
		if vs:
			_yt_video = VideoStreamPlayer.new()
			_yt_video.stream = vs
			_yt_video.position = Vector2(8, 72); _yt_video.size = Vector2(PHONE_W - 32, 144)
			_yt_video.expand = true; _yt_video.loop = true; _yt_video.autoplay = true; _yt_video.volume_db = -8.0
			_app_container.add_child(_yt_video)
			_yt_video.call_deferred("play")
	var title := Label.new()
	title.text = "New York Crimes — Прямой эфир из гостиной"
	title.position = Vector2(10, 222); title.size = Vector2(PHONE_W - 36, 38)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", Color.WHITE)
	_app_container.add_child(title)
	var hb := HBoxContainer.new()
	hb.position = Vector2(10, 264); hb.size = Vector2(PHONE_W - 36, 32)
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
	var recs: Array[String] = ["Обзор квартиры в Нью-Йорке (60 FPS)", "Ночной Lo-Fi для отдыха", "Уютный вечер у камина"]
	for i in range(recs.size()):
		var rb := Button.new()
		rb.position = Vector2(10, 314 + float(i) * 56); rb.size = Vector2(PHONE_W - 36, 48)
		rb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		rb.text = "  ▶  " + recs[i]
		rb.add_theme_font_size_override("font_size", 10)
		rb.add_theme_stylebox_override("normal", _make_sb(Color(0.14, 0.14, 0.17), 12))
		rb.pressed.connect(func() -> void:
			if _yt_video: _yt_video.play()
		)
		_app_container.add_child(rb)

func _build_settings_app() -> void:
	_make_app_header("Настройки", _go_home)
	var vb := VBoxContainer.new()
	vb.position = Vector2(12, 80); vb.size = Vector2(PHONE_W - 40, 360)
	vb.add_theme_constant_override("separation", 10)
	_app_container.add_child(vb)
	var profile := PanelContainer.new()
	profile.add_theme_stylebox_override("panel", _make_sb(Color(0.14, 0.15, 0.20), 14))
	var pl := Label.new()
	pl.text = "  Джейсон\n  Apple ID, iCloud и баланс $ %d" % GameSettings.money
	pl.add_theme_font_size_override("font_size", 11)
	pl.add_theme_color_override("font_color", Color.WHITE)
	profile.add_child(pl)
	vb.add_child(profile)
	var b_snd := Button.new()
	b_snd.text = "Звук: %s" % ("ВКЛ" if GameSettings.master_volume > 0.05 else "ВЫКЛ")
	b_snd.custom_minimum_size = Vector2(0, 40)
	b_snd.add_theme_stylebox_override("normal", _make_sb(Color(0.14, 0.15, 0.19), 12))
	b_snd.pressed.connect(func() -> void:
		GameSettings.apply_volume(0.0 if GameSettings.master_volume > 0.05 else 0.85)
		b_snd.text = "Звук: %s" % ("ВКЛ" if GameSettings.master_volume > 0.05 else "ВЫКЛ")
	)
	vb.add_child(b_snd)
	var b_tv := Button.new()
	b_tv.text = "Переключить ТВ в комнате"
	b_tv.custom_minimum_size = Vector2(0, 40)
	b_tv.add_theme_stylebox_override("normal", _make_sb(Color(0.16, 0.36, 0.72), 12))
	b_tv.pressed.connect(func() -> void: emit_signal("tv_toggle_requested"))
	vb.add_child(b_tv)
	var b_lock := Button.new()
	b_lock.text = "Заблокировать экран"
	b_lock.custom_minimum_size = Vector2(0, 40)
	b_lock.add_theme_stylebox_override("normal", _make_sb(Color(0.32, 0.24, 0.42), 12))
	b_lock.pressed.connect(func() -> void:
		_is_locked = true
		_cur_app = "home"
		_app_container.visible = false
		_home_view.visible = false
		_lock_view.visible = true
	)
	vb.add_child(b_lock)

func _build_notes_app() -> void:
	_make_app_header("Заметки", _go_home, Color(0.18, 0.16, 0.08))
	var te := TextEdit.new()
	te.text = _notes_text
	te.position = Vector2(10, 76); te.size = Vector2(PHONE_W - 36, PHONE_H - 120)
	te.add_theme_font_size_override("font_size", 12)
	te.text_changed.connect(func() -> void: _notes_text = te.text)
	_app_container.add_child(te)

func _build_calc_app() -> void:
	_make_app_header("Калькулятор", _go_home)
	var disp := Label.new()
	disp.text = _calc_display
	disp.position = Vector2(12, 86); disp.size = Vector2(PHONE_W - 40, 56)
	disp.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	disp.add_theme_font_size_override("font_size", 32)
	disp.add_theme_color_override("font_color", Color.WHITE)
	_app_container.add_child(disp)
	var keys: Array = ["7","8","9","/", "4","5","6","*", "1","2","3","-", "C","0","=","+"]
	for i in range(keys.size()):
		var k: String = String(keys[i])
		var b := Button.new()
		b.text = k
		b.position = Vector2(16 + float(i % 4) * 57, 160 + float(int(i / 4)) * 62)
		b.size = Vector2(50, 50)
		b.add_theme_font_size_override("font_size", 18)
		var col: Color = Color(0.95, 0.58, 0.12) if (k in ["/", "*", "-", "+", "="]) else (Color(0.6, 0.6, 0.64) if k == "C" else Color(0.2, 0.2, 0.22))
		b.add_theme_stylebox_override("normal", _make_sb(col, 25))
		b.pressed.connect(func() -> void:
			if k == "C": _calc_display = "0"; _calc_acc = 0.0; _calc_op = ""; _calc_new = true
			elif k in ["+", "-", "*", "/"]: _calc_acc = float(_calc_display); _calc_op = k; _calc_new = true
			elif k == "=":
				var cur: float = float(_calc_display)
				if _calc_op == "+": cur = _calc_acc + cur
				elif _calc_op == "-": cur = _calc_acc - cur
				elif _calc_op == "*": cur = _calc_acc * cur
				elif _calc_op == "/" and cur != 0.0: cur = _calc_acc / cur
				_calc_display = str(snappedf(cur, 0.001)); _calc_op = ""; _calc_new = true
			else:
				_calc_display = k if (_calc_new or _calc_display == "0") else (_calc_display + k)
				_calc_new = false
			disp.text = _calc_display
		)
		_app_container.add_child(b)

func _build_clock_app() -> void:
	_make_app_header("Часы", _go_home)
	var big := Label.new()
	big.text = GameSettings.get_time_string()
	big.position = Vector2(12, 140); big.size = Vector2(PHONE_W - 40, 70)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big.add_theme_font_size_override("font_size", 46)
	big.add_theme_color_override("font_color", Color.WHITE)
	_app_container.add_child(big)
	var b_sleep := Button.new()
	b_sleep.text = "Поспать 8 часов"
	b_sleep.position = Vector2(28, 250); b_sleep.size = Vector2(PHONE_W - 72, 44)
	b_sleep.add_theme_stylebox_override("normal", _make_sb(Color(0.45, 0.28, 0.78), 16))
	b_sleep.pressed.connect(func() -> void:
		close_phone()
		emit_signal("sleep_requested")
	)
	_app_container.add_child(b_sleep)

func _build_dialer_app() -> void:
	_make_app_header("Телефон", _go_home)
	var disp := Label.new()
	disp.text = _dial_num
	disp.position = Vector2(12, 86); disp.size = Vector2(PHONE_W - 40, 44)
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
	call_b.position = Vector2(100, 392); call_b.size = Vector2(50, 50)
	call_b.add_theme_stylebox_override("normal", _make_sb(Color(0.20, 0.78, 0.35), 25))
	call_b.pressed.connect(func() -> void: disp.text = "Вызов...")
	_app_container.add_child(call_b)

func _build_camera_app() -> void:
	_make_app_header("Камера", _go_home)
	var frame := Panel.new()
	frame.position = Vector2(16, 92); frame.size = Vector2(PHONE_W - 48, 260)
	frame.add_theme_stylebox_override("panel", _make_sb(Color(0.12, 0.14, 0.18, 0.35), 14, Color(1, 1, 1, 0.4), 1))
	_app_container.add_child(frame)
	var flbl := Label.new()
	flbl.text = "Видоискатель"
	flbl.position = Vector2(20, 200); flbl.size = Vector2(PHONE_W - 56, 30)
	flbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	flbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.94))
	_app_container.add_child(flbl)
	var shut := Button.new()
	shut.position = Vector2(100, 386); shut.size = Vector2(54, 54)
	shut.add_theme_stylebox_override("normal", _make_sb(Color.WHITE, 27, Color(0.75, 0.75, 0.78), 3))
	shut.pressed.connect(func() -> void: flbl.text = "Фото сохранено!")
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
		if delta.length() > 50.0:
			_swipe_handled = true
			if absf(delta.y) > absf(delta.x):
				if delta.y < -50.0:
					_on_home_indicator_pressed()
				elif delta.y > 50.0 and _drag_start.y < 90.0:
					_toggle_shade("cc" if _drag_start.x > PHONE_W * 0.5 else "notif")
			elif not _is_locked and _cur_app == "home" and _shade_mode == "":
				_home_page = 1 if delta.x < 0.0 else 0
				_rebuild_home_screen()

func _process(delta: float) -> void:
	var tstr: String = GameSettings.get_time_string()
	if _status_time:
		_status_time.text = tstr
	if _lock_clock:
		_lock_clock.text = tstr
	if _toast and _toast.visible:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast.visible = false
