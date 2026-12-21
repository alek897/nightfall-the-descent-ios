extends CanvasLayer
class_name IPhoneOS

signal phone_toggled(is_open: bool)
signal tv_toggle_requested()
signal sleep_requested()
signal call_state_changed(is_calling: bool)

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

# Dynamic Island state
var _di_pill: Button = null
var _di_lbl: Label = null
var _di_timer: float = 0.0
var _di_expanded: bool = false

# Photos & Music real runtime state
var _captured_photos: Array[Dictionary] = [] # [{tex, time, scene}]
var _music_player: AudioStreamPlayer = null
var _music_idx: int = 0
var _music_playing: bool = false
const MUSIC_TRACKS: Array = [
	{"title": "NYC Night Drive", "artist": "KingStar FM", "path": "res://assets/audio/speaker/track_1.mp3"},
	{"title": "Brooklyn Bass", "artist": "DJ Jason", "path": "res://assets/audio/speaker/track_2.mp3"},
	{"title": "Midtown Rain", "artist": "Empire Wave", "path": "res://assets/audio/speaker/track_3.mp3"},
	{"title": "Harlem Drift", "artist": "Raptor Beats", "path": "res://assets/audio/speaker/track_4.mp3"},
	{"title": "Hudson Sunset", "artist": "Vice NYC", "path": "res://assets/audio/speaker/track_5.mp3"},
]
var _browser_page: int = 0

# App data (Telegram OLED dark + YouTube Premium dark)
var _tg_tab: String = "chats" # "contacts", "calls", "chats", "settings"
var _tg_search: String = ""
var _tg_calls_filter: String = "all" # "all", "missed"
var _tg_calls: Array = []
var _tg_contacts: Array = [
	{"id": "shirley", "name": "Ширли", "status": "в сети", "online": true, "col": Color(0.92, 0.34, 0.56), "glyph": "Ш"},
	{"id": "david", "name": "Дэвид", "status": "в сети", "online": true, "col": Color(0.24, 0.56, 0.94), "glyph": "Д"},
	{"id": "sarge", "name": "Сержант", "status": "в сети", "online": true, "col": Color(0.28, 0.68, 0.38), "glyph": "С"},
	{"id": "alex", "name": "Алексей", "status": "был(а) только что", "online": false, "col": Color(0.56, 0.38, 0.88), "glyph": "А"},
	{"id": "nika", "name": "Ника", "status": "был(а) 3 минуты назад", "online": false, "col": Color(0.95, 0.58, 0.22), "glyph": "Н"},
	{"id": "max", "name": "Макс", "status": "был(а) 18 минут назад", "online": false, "col": Color(0.18, 0.72, 0.78), "glyph": "М"},
	{"id": "store", "name": "Магазин 24/7", "status": "был(а) 40 минут назад", "online": false, "col": Color(0.32, 0.72, 0.44), "glyph": "🛒"},
]
var _chats: Dictionary = {
	"nyc": {
		"name": "Чат New York Crimes",
		"time": "00:36",
		"unread": 2740,
		"muted": true,
		"verified": false,
		"col": Color(0.22, 0.38, 0.68),
		"glyph": "💬",
		"msgs": [
			{"me": false, "text": "Я на районе, у магазина."},
			{"me": false, "text": "Новый патч уже в городе!"},
		]
	},
	"shirley": {
		"name": "Ширли",
		"time": "00:31",
		"unread": 2,
		"muted": false,
		"verified": false,
		"col": Color(0.92, 0.34, 0.56),
		"glyph": "Ш",
		"msgs": [
			{"me": false, "text": "Привет! Как дела в квартире?"},
			{"me": false, "text": "Зацени телик над камином и напиши мне 😉"},
		]
	},
	"nyc_news": {
		"name": "NYC News",
		"time": "сб",
		"unread": 104,
		"muted": false,
		"verified": true,
		"col": Color(0.16, 0.54, 0.90),
		"glyph": "★",
		"msgs": [
			{"me": false, "text": "Хэллоуин-ивент в деревне открыт! Осторожнее ночью."},
		]
	},
	"david": {
		"name": "Дэвид",
		"time": "сб",
		"unread": 0,
		"muted": false,
		"verified": false,
		"col": Color(0.24, 0.56, 0.94),
		"glyph": "Д",
		"msgs": [
			{"me": false, "text": "Бро, колонка качает бас нормально?"},
			{"me": true, "text": "Да, звук огонь, треки переключаются."},
		]
	},
	"sarge": {
		"name": "Сержант",
		"time": "сб",
		"unread": 23,
		"muted": true,
		"verified": false,
		"col": Color(0.26, 0.62, 0.36),
		"glyph": "С",
		"msgs": [
			{"me": false, "text": "Полигон готов к тренировке. Бери M4A4."},
		]
	},
	"store": {
		"name": "Магазин 24/7",
		"time": "сб",
		"unread": 4,
		"muted": false,
		"verified": true,
		"col": Color(0.85, 0.52, 0.16),
		"glyph": "24",
		"msgs": [
			{"me": false, "text": "Полки обновлены, заезжай из дома!"},
		]
	},
	"saved": {
		"name": "Избранное",
		"time": "вчера",
		"unread": 0,
		"muted": false,
		"verified": false,
		"col": Color(0.18, 0.62, 0.96),
		"glyph": "★",
		"msgs": [
			{"me": true, "text": "Код разблокировки: 1234"},
		]
	}
}

# YouTube Premium state
var _yt_mode: String = "home" # "home", "watch"
var _yt_nav: String = "home" # "home", "shorts", "subs", "profile", "downloads"
var _yt_cat: String = "Главная"
var _yt_video_idx: int = 0
var _yt_comments_open: bool = false
var _yt_comment_sort: String = "top" # "top", "new"
var _yt_videos: Array = [
	{
		"title": "New York Crimes — Обзор дома и улицы (60 FPS)",
		"channel": "@nyc_crimes",
		"views": "2 604 просмотра",
		"date": "6 дн. назад",
		"dur": "3:10",
		"likes": 48,
		"liked": false,
		"subbed": false,
		"thumb": "res://assets/textures/menu/card_house1.jpg",
		"av_col": Color(0.92, 0.68, 0.16),
		"av_txt": "NC",
		"comments": [
			{"user": "@pushnyasha", "time": "2 дн. назад", "text": "Очень плавно идёт на iPhone 11, тени и колонка топ!", "likes": 12},
			{"user": "@Classicboy091", "time": "1 дн. назад", "text": "От первого лица с автоматом вообще круто выглядит", "likes": 5},
		]
	},
	{
		"title": "Хэллоуин × RE4 Village — Ночная вылазка",
		"channel": "@horror_squad",
		"views": "46 тыс. просмотров",
		"date": "13 ч. назад",
		"dur": "8:01",
		"likes": 312,
		"liked": false,
		"subbed": false,
		"thumb": "res://assets/textures/menu/card_horror.jpg",
		"av_col": Color(0.86, 0.18, 0.22),
		"av_txt": "RE",
		"comments": [
			{"user": "@leon_s", "time": "5 ч. назад", "text": "Монстр 4 раза встаёт, крики реально жуткие!", "likes": 28},
			{"user": "@night_player", "time": "3 ч. назад", "text": "Фонарик и туман создают атмосферу на 10/10", "likes": 9},
		]
	},
	{
		"title": "Тюнинг Ford F-150 Raptor и тест скорости",
		"channel": "@auto_ny",
		"views": "18 тыс. просмотров",
		"date": "2 дн. назад",
		"dur": "5:42",
		"likes": 194,
		"liked": false,
		"subbed": false,
		"thumb": "res://assets/textures/menu/card_auto.jpg",
		"av_col": Color(0.24, 0.56, 0.94),
		"av_txt": "NY",
		"comments": [
			{"user": "@driver77", "time": "1 дн. назад", "text": "Звук мотора мощный, жду ночной заезд", "likes": 7},
		]
	},
	{
		"title": "NPC-Полигон — Тренировка стрельбы с сержантами",
		"channel": "@tactical_lab",
		"views": "9,4 тыс. просмотров",
		"date": "4 дн. назад",
		"dur": "6:15",
		"likes": 87,
		"liked": false,
		"subbed": false,
		"thumb": "res://assets/textures/menu/card_npc.jpg",
		"av_col": Color(0.26, 0.68, 0.36),
		"av_txt": "TL",
		"comments": [
			{"user": "@ghost_ops", "time": "2 дн. назад", "text": "После фикса анимаций сержанты двигаются отлично", "likes": 11},
		]
	},
]
var _yt_shorts: Array = [
	{"title": "Магазин 24/7 — новый интерьер", "thumb": "res://assets/textures/menu/card_store.jpg", "vid": 0},
	{"title": "Дом Sweet — спальня и колонка", "thumb": "res://assets/textures/menu/card_sweet.jpg", "vid": 1},
	{"title": "RE4 Деревня — скример!", "thumb": "res://assets/textures/menu/card_horror.jpg", "vid": 1},
	{"title": "Ford Raptor в деле", "thumb": "res://assets/textures/menu/card_auto.jpg", "vid": 2},
]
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
var _is_on_call: bool = false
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
	["weather", "Погода", "⛅", Color(0.20, 0.56, 0.94)],
	["photos", "Фото", "🖼", Color(0.95, 0.42, 0.38)],
	["maps", "Карты", "🗺", Color(0.22, 0.74, 0.46)],
	["music", "Музыка", "🎵", Color(0.96, 0.22, 0.36)],
	["browser", "Safari", "🧭", Color(0.18, 0.60, 0.96)],
	["tv", "Пульт ТВ", "📺", Color(0.28, 0.42, 0.88)],
	["calendar", "Календарь", "📅", Color(0.92, 0.24, 0.24)],
	["reminders", "Напомин.", "☑", Color(0.96, 0.56, 0.14)],
	["contacts", "Контакты", "👤", Color(0.46, 0.48, 0.54)],
	["appstore", "App Store", "🅰", Color(0.10, 0.50, 0.96)],
	["wallet", "Wallet", "💳", Color(0.14, 0.14, 0.16)],
	["health", "Здоровье", "❤", Color(0.94, 0.20, 0.36)],
	["compass", "Компас", "🧭", Color(0.18, 0.18, 0.20)],
	["voicememos", "Диктофон", "🎙", Color(0.88, 0.16, 0.24)],
	["files", "Файлы", "📁", Color(0.18, 0.56, 0.94)],
]

func _ready() -> void:
	layer = 20
	_build_toggle_button()
	_build_toast()
	_build_phone_overlay()
	_build_dynamic_island()
	_music_player = AudioStreamPlayer.new()
	add_child(_music_player)
	var pm := get_node_or_null("/root/PhoneManager")
	if pm != null:
		if pm.notif_mgr != null:
			pm.notif_mgr.notification_added.connect(_on_pm_notif_added)
			pm.notif_mgr.notifications_cleared.connect(_on_pm_notifs_cleared)
		pm.app_install_changed.connect(_on_pm_app_install_changed)
		pm.timer_finished.connect(_on_pm_timer_finished)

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
	_di_pulse("%s: %s" % [sender, text.left(20)], 3.4)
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

	# Bottom-right corner iPhone 14 Pro body (keeps Jason visible in center!)
	_phone_pivot = Control.new()
	_phone_pivot.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_phone_pivot.offset_right = -18.0
	_phone_pivot.offset_left = -18.0 - PHONE_W
	_phone_pivot.offset_bottom = -12.0
	_phone_pivot.offset_top = -12.0 - PHONE_H
	_phone_pivot.pivot_offset = Vector2(PHONE_W, PHONE_H)
	_phone_pivot.scale = Vector2(0.84, 0.84)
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

	var clear_b := Button.new()
	clear_b.text = "Очистить"
	clear_b.position = Vector2(PHONE_W - 128, 42)
	clear_b.size = Vector2(64, 26)
	clear_b.focus_mode = Control.FOCUS_NONE
	clear_b.add_theme_font_size_override("font_size", 10)
	clear_b.add_theme_stylebox_override("normal", _make_sb(Color(1, 1, 1, 0.14), 12))
	clear_b.pressed.connect(func() -> void:
		var pm := get_node_or_null("/root/PhoneManager")
		if pm != null and pm.notif_mgr != null:
			pm.notif_mgr.clear_all()
	)
	_notif_panel.add_child(clear_b)
	_rebuild_notification_cards()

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

	var pm_hs := get_node_or_null("/root/PhoneManager")
	var visible_apps: Array = []
	for app_entry in ALL_APPS:
		if pm_hs == null or pm_hs.is_app_installed(String(app_entry[0])):
			visible_apps.append(app_entry)
	var page0_cap: int = 8
	var page_cap: int = 12
	var total_pages: int = 1
	if visible_apps.size() > page0_cap:
		total_pages = 1 + int(ceil(float(visible_apps.size() - page0_cap) / float(page_cap)))
	_home_page = clampi(_home_page, 0, total_pages - 1)
	var start_idx: int = 0 if _home_page == 0 else (page0_cap + (_home_page - 1) * page_cap)
	var end_idx: int = mini(visible_apps.size(), page0_cap if _home_page == 0 else (start_idx + page_cap))
	var start_y: float = 138.0 if _home_page == 0 else 62.0
	for i in range(start_idx, end_idx):
		var local_i: int = i - start_idx
		var a: Array = visible_apps[i]
		var col_i: int = local_i % 4
		var row_i: int = int(local_i / 4)
		var px: float = 14.0 + float(col_i) * 59.0
		var py: float = start_y + float(row_i) * 80.0
		_add_app_icon(_home_view, String(a[0]), String(a[1]), String(a[2]), a[3] as Color, Vector2(px, py))
	# Page switcher dots + prev/next
	if total_pages > 1:
		var dots_lbl := Label.new()
		var dots_str: String = ""
		for pi in range(total_pages):
			dots_str += "● " if pi == _home_page else "○ "
		dots_lbl.text = dots_str.strip_edges()
		dots_lbl.position = Vector2(0, PHONE_H - 160)
		dots_lbl.size = Vector2(PHONE_W - 16, 18)
		dots_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dots_lbl.add_theme_font_size_override("font_size", 10)
		dots_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.78))
		_home_view.add_child(dots_lbl)
		if _home_page > 0:
			var prev_p := Button.new()
			prev_p.text = "‹"
			prev_p.position = Vector2(22, PHONE_H - 164)
			prev_p.size = Vector2(26, 22)
			prev_p.focus_mode = Control.FOCUS_NONE
			prev_p.add_theme_stylebox_override("normal", _make_sb(Color(1, 1, 1, 0.16), 11))
			prev_p.pressed.connect(func() -> void:
				_home_page = maxi(0, _home_page - 1)
				_rebuild_home_screen()
			)
			_home_view.add_child(prev_p)
		if _home_page < total_pages - 1:
			var next_p := Button.new()
			next_p.text = "›"
			next_p.position = Vector2(PHONE_W - 64, PHONE_H - 164)
			next_p.size = Vector2(26, 22)
			next_p.focus_mode = Control.FOCUS_NONE
			next_p.add_theme_stylebox_override("normal", _make_sb(Color(1, 1, 1, 0.16), 11))
			next_p.pressed.connect(func() -> void:
				_home_page = mini(total_pages - 1, _home_page + 1)
				_rebuild_home_screen()
			)
			_home_view.add_child(next_p)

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
	var vp_h: float = get_viewport().get_visible_rect().size.y
	var target_y: float = vp_h - PHONE_H - 12.0
	_phone_pivot.position.y = vp_h + 40.0
	create_tween().tween_property(_phone_pivot, "position:y", target_y, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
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
	if _is_on_call:
		_is_on_call = false
		emit_signal("call_state_changed", false)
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
	elif app_id == "weather": _build_weather_app()
	elif app_id == "photos": _build_photos_app()
	elif app_id == "maps": _build_maps_app()
	elif app_id == "music": _build_music_app()
	elif app_id == "browser": _build_browser_app()
	elif app_id == "calendar": _build_calendar_app()
	elif app_id == "reminders": _build_reminders_app()
	elif app_id == "contacts": _build_contacts_app()
	elif app_id == "appstore": _build_appstore_app()
	elif app_id == "wallet": _build_wallet_app()
	elif app_id == "health": _build_health_app()
	elif app_id == "compass": _build_compass_app()
	elif app_id == "voicememos": _build_voicememos_app()
	elif app_id == "files": _build_files_app()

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
func _tg_format_count(n: int) -> String:
	if n >= 1000:
		return ("%.1fK" % (float(n) / 1000.0)).replace(".", ",")
	return str(n)

func _tg_make_avatar(parent: Control, col: Color, glyph: String, sz: float, font_sz: int = 13) -> PanelContainer:
	var av := PanelContainer.new()
	av.custom_minimum_size = Vector2(sz, sz)
	av.add_theme_stylebox_override("panel", _make_sb(col, int(sz * 0.5)))
	var l := Label.new()
	l.text = glyph
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_sz)
	l.add_theme_color_override("font_color", Color.WHITE)
	av.add_child(l)
	parent.add_child(av)
	return av

func _tg_add_bottom_bar() -> void:
	var bar_w := PHONE_W - 28
	var bar := PanelContainer.new()
	bar.position = Vector2(6, PHONE_H - 64)
	bar.size = Vector2(bar_w, 46)
	var bsb := _make_sb(Color(0.11, 0.11, 0.13, 0.96), 23, Color(1, 1, 1, 0.08), 1)
	bsb.content_margin_left = 4; bsb.content_margin_right = 4
	bsb.content_margin_top = 3; bsb.content_margin_bottom = 3
	bar.add_theme_stylebox_override("panel", bsb)
	_app_container.add_child(bar)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 2)
	bar.add_child(hb)

	var total_unread := 0
	for cid in _chats.keys():
		total_unread += int(_chats[cid].get("unread", 0))

	var tabs := [
		["contacts", "Контакты", "👤", ""],
		["calls", "Звонки", "📞", ""],
		["chats", "Чаты", "💬", _tg_format_count(total_unread) if total_unread > 0 else ""],
		["settings", "Настройки", "⚙", "1"],
	]
	for t in tabs:
		var tid: String = t[0]
		var active: bool = (_tg_tab == tid)
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.focus_mode = Control.FOCUS_NONE
		btn.text = "%s
%s" % [t[2], t[1]]
		btn.add_theme_font_size_override("font_size", 8)
		btn.add_theme_stylebox_override("normal", _make_sb(Color(0.18, 0.19, 0.23, 0.95) if active else Color(0, 0, 0, 0), 19))
		btn.add_theme_stylebox_override("hover", _make_sb(Color(0.20, 0.21, 0.25, 0.95), 19))
		btn.add_theme_stylebox_override("pressed", _make_sb(Color(0.22, 0.24, 0.29, 0.95), 19))
		btn.add_theme_color_override("font_color", Color(0.20, 0.58, 1.0) if active else Color(0.82, 0.84, 0.88))
		var cap_id: String = tid
		btn.pressed.connect(func() -> void:
			_tg_tab = cap_id
			_open_chat_id = ""
			_open_app("telegram")
		)
		hb.add_child(btn)
		if t[3] != "":
			var badge := Label.new()
			badge.text = t[3]
			badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			badge.add_theme_font_size_override("font_size", 7)
			badge.add_theme_color_override("font_color", Color.WHITE)
			var bad_sb := _make_sb(Color(0.95, 0.24, 0.28), 7)
			bad_sb.content_margin_left = 4; bad_sb.content_margin_right = 4
			badge.add_theme_stylebox_override("normal", bad_sb)
			badge.position = Vector2(30 if tid == "chats" else 34, 1)
			btn.add_child(badge)

func _build_telegram_app(is_sms: bool) -> void:
	if _open_chat_id != "" and _chats.has(_open_chat_id):
		_build_chat_view(_open_chat_id, is_sms)
		return

	# Pure OLED black background
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.0, 0.0, 0.0, 1.0)
	_app_container.add_child(bg)

	# Small top blue pill (Telegram status hint)
	var pill := Button.new()
	pill.text = "✈ TELEGRAM" if not is_sms else "СООБЩЕНИЯ"
	pill.position = Vector2((PHONE_W - 16) * 0.5 - 42, 31)
	pill.size = Vector2(84, 16)
	pill.focus_mode = Control.FOCUS_NONE
	pill.add_theme_font_size_override("font_size", 7)
	pill.add_theme_color_override("font_color", Color.WHITE)
	pill.add_theme_stylebox_override("normal", _make_sb(Color(0.10, 0.45, 0.96), 8))
	pill.pressed.connect(_go_home)
	_app_container.add_child(pill)

	if _tg_tab == "contacts":
		_build_tg_contacts()
	elif _tg_tab == "calls":
		_build_tg_calls()
	elif _tg_tab == "settings":
		_build_tg_settings()
	else:
		_build_tg_chats(is_sms)

	_tg_add_bottom_bar()

func _tg_add_search_bar(y_pos: float, target_tab: String) -> void:
	var le := LineEdit.new()
	le.position = Vector2(10, y_pos)
	le.size = Vector2(PHONE_W - 36, 30)
	le.placeholder_text = "  🔍 Поиск"
	le.text = _tg_search
	le.add_theme_font_size_override("font_size", 11)
	le.add_theme_color_override("font_color", Color.WHITE)
	le.add_theme_color_override("font_placeholder_color", Color(0.54, 0.55, 0.58))
	var ssb := _make_sb(Color(0.11, 0.11, 0.12), 15)
	ssb.content_margin_left = 10; ssb.content_margin_right = 10
	le.add_theme_stylebox_override("normal", ssb)
	le.text_submitted.connect(func(txt: String) -> void:
		_tg_search = txt.strip_edges()
		_tg_tab = target_tab
		_open_app("telegram")
	)
	_app_container.add_child(le)

func _build_tg_chats(is_sms: bool) -> void:
	# Header: [Изм.]   Чаты   [+] [✎]
	var edit_b := Button.new()
	edit_b.text = "Изм."
	edit_b.position = Vector2(10, 52); edit_b.size = Vector2(46, 28)
	edit_b.focus_mode = Control.FOCUS_NONE
	edit_b.add_theme_font_size_override("font_size", 10)
	edit_b.add_theme_color_override("font_color", Color.WHITE)
	edit_b.add_theme_stylebox_override("normal", _make_sb(Color(0.12, 0.12, 0.14), 14))
	edit_b.pressed.connect(_go_home)
	_app_container.add_child(edit_b)

	var title := Label.new()
	title.text = "Сообщения" if is_sms else "Чаты"
	title.position = Vector2(60, 52); title.size = Vector2(PHONE_W - 144, 28)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", Color.WHITE)
	_app_container.add_child(title)

	var add_b := Button.new()
	add_b.text = "+"
	add_b.position = Vector2(PHONE_W - 84, 52); add_b.size = Vector2(28, 28)
	add_b.focus_mode = Control.FOCUS_NONE
	add_b.add_theme_font_size_override("font_size", 14)
	add_b.add_theme_stylebox_override("normal", _make_sb(Color(0.12, 0.12, 0.14), 14))
	add_b.pressed.connect(func() -> void:
		_tg_tab = "contacts"
		_open_app("telegram")
	)
	_app_container.add_child(add_b)

	var new_b := Button.new()
	new_b.text = "✎"
	new_b.position = Vector2(PHONE_W - 50, 52); new_b.size = Vector2(28, 28)
	new_b.focus_mode = Control.FOCUS_NONE
	new_b.add_theme_font_size_override("font_size", 12)
	new_b.add_theme_color_override("font_color", Color.WHITE)
	new_b.add_theme_stylebox_override("normal", _make_sb(Color(0.16, 0.54, 0.98), 14))
	new_b.pressed.connect(func() -> void:
		_open_chat_id = "shirley"
		_open_app("telegram")
	)
	_app_container.add_child(new_b)

	_tg_add_search_bar(86, "chats")

	var sc := ScrollContainer.new()
	sc.position = Vector2(6, 122); sc.size = Vector2(PHONE_W - 28, PHONE_H - 190)
	_app_container.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 2)
	sc.add_child(vb)

	var q := _tg_search.to_lower()
	for cid in _chats.keys():
		var ch: Dictionary = _chats[cid]
		var cname: String = String(ch["name"])
		if q != "" and not cname.to_lower().contains(q):
			continue
		var msgs: Array = ch["msgs"]
		var last_t: String = String(msgs[msgs.size() - 1]["text"]) if msgs.size() > 0 else ""

		var row_btn := Button.new()
		row_btn.custom_minimum_size = Vector2(0, 54)
		row_btn.focus_mode = Control.FOCUS_NONE
		row_btn.add_theme_stylebox_override("normal", _make_sb(Color(0.0, 0.0, 0.0, 0.0), 10))
		row_btn.add_theme_stylebox_override("hover", _make_sb(Color(0.09, 0.09, 0.11, 1.0), 10))
		row_btn.add_theme_stylebox_override("pressed", _make_sb(Color(0.13, 0.13, 0.16, 1.0), 10))

		var hb := HBoxContainer.new()
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.set_anchors_preset(Control.PRESET_FULL_RECT)
		hb.offset_left = 6; hb.offset_right = -6; hb.offset_top = 4; hb.offset_bottom = -4
		hb.add_theme_constant_override("separation", 9)
		row_btn.add_child(hb)

		_tg_make_avatar(hb, ch.get("col", Color(0.20, 0.56, 0.92)), String(ch.get("glyph", "?")), 40, 14)

		var mid := VBoxContainer.new()
		mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mid.add_theme_constant_override("separation", 1)
		hb.add_child(mid)

		var top_hb := HBoxContainer.new()
		top_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mid.add_child(top_hb)

		var nl := Label.new()
		var badge_sym := " ✓" if bool(ch.get("verified", false)) else (" 🔇" if bool(ch.get("muted", false)) else "")
		nl.text = cname + badge_sym
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nl.clip_text = true
		nl.add_theme_font_size_override("font_size", 11)
		nl.add_theme_color_override("font_color", Color.WHITE)
		top_hb.add_child(nl)

		var tl := Label.new()
		tl.text = String(ch.get("time", "00:36"))
		tl.add_theme_font_size_override("font_size", 9)
		tl.add_theme_color_override("font_color", Color(0.55, 0.56, 0.60))
		top_hb.add_child(tl)

		var bot_hb := HBoxContainer.new()
		bot_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mid.add_child(bot_hb)

		var pv := Label.new()
		pv.text = last_t
		pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pv.clip_text = true
		pv.add_theme_font_size_override("font_size", 9)
		pv.add_theme_color_override("font_color", Color(0.60, 0.61, 0.66))
		bot_hb.add_child(pv)

		var unr: int = int(ch.get("unread", 0))
		if unr > 0:
			var ub := Label.new()
			ub.text = _tg_format_count(unr)
			ub.add_theme_font_size_override("font_size", 8)
			ub.add_theme_color_override("font_color", Color.WHITE)
			var usb := _make_sb(Color(0.32, 0.33, 0.36) if bool(ch.get("muted", false)) else Color(0.16, 0.54, 0.98), 8)
			usb.content_margin_left = 5; usb.content_margin_right = 5
			usb.content_margin_top = 1; usb.content_margin_bottom = 1
			ub.add_theme_stylebox_override("normal", usb)
			bot_hb.add_child(ub)

		var sep := ColorRect.new()
		sep.custom_minimum_size = Vector2(0, 1)
		sep.color = Color(0.14, 0.14, 0.16)

		var captured_id: String = cid
		row_btn.pressed.connect(func() -> void:
			ch["unread"] = 0
			_open_chat_id = captured_id
			_open_app("sms" if is_sms else "telegram")
		)
		vb.add_child(row_btn)
		vb.add_child(sep)

func _build_tg_contacts() -> void:
	var sort_b := Button.new()
	sort_b.text = "Сорт."
	sort_b.position = Vector2(10, 52); sort_b.size = Vector2(54, 28)
	sort_b.focus_mode = Control.FOCUS_NONE
	sort_b.add_theme_font_size_override("font_size", 10)
	sort_b.add_theme_stylebox_override("normal", _make_sb(Color(0.12, 0.12, 0.14), 14))
	_app_container.add_child(sort_b)

	var title := Label.new()
	title.text = "Контакты"
	title.position = Vector2(64, 52); title.size = Vector2(PHONE_W - 134, 28)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", Color.WHITE)
	_app_container.add_child(title)

	var add_b := Button.new()
	add_b.text = "+"
	add_b.position = Vector2(PHONE_W - 50, 52); add_b.size = Vector2(28, 28)
	add_b.focus_mode = Control.FOCUS_NONE
	add_b.add_theme_font_size_override("font_size", 14)
	add_b.add_theme_stylebox_override("normal", _make_sb(Color(0.12, 0.12, 0.14), 14))
	_app_container.add_child(add_b)

	_tg_add_search_bar(86, "contacts")

	var inv := Button.new()
	inv.text = "  +👤   Пригласить"
	inv.position = Vector2(10, 122); inv.size = Vector2(PHONE_W - 36, 30)
	inv.alignment = HORIZONTAL_ALIGNMENT_LEFT
	inv.focus_mode = Control.FOCUS_NONE
	inv.add_theme_font_size_override("font_size", 11)
	inv.add_theme_color_override("font_color", Color(0.22, 0.58, 1.0))
	inv.add_theme_stylebox_override("normal", _make_sb(Color(0, 0, 0, 0), 0))
	_app_container.add_child(inv)

	var sc := ScrollContainer.new()
	sc.position = Vector2(6, 154); sc.size = Vector2(PHONE_W - 28, PHONE_H - 222)
	_app_container.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 2)
	sc.add_child(vb)

	var q := _tg_search.to_lower()
	for ct in _tg_contacts:
		var cname: String = String(ct["name"])
		if q != "" and not cname.to_lower().contains(q):
			continue
		var rb := Button.new()
		rb.custom_minimum_size = Vector2(0, 44)
		rb.focus_mode = Control.FOCUS_NONE
		rb.add_theme_stylebox_override("normal", _make_sb(Color(0, 0, 0, 0), 8))
		rb.add_theme_stylebox_override("hover", _make_sb(Color(0.09, 0.09, 0.11), 8))
		var hb := HBoxContainer.new()
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.set_anchors_preset(Control.PRESET_FULL_RECT)
		hb.offset_left = 6; hb.offset_right = -6; hb.offset_top = 4; hb.offset_bottom = -4
		hb.add_theme_constant_override("separation", 9)
		rb.add_child(hb)
		_tg_make_avatar(hb, ct["col"], String(ct["glyph"]), 32, 12)
		var tvb := VBoxContainer.new()
		tvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(tvb)
		var nl := Label.new()
		nl.text = cname
		nl.add_theme_font_size_override("font_size", 11)
		nl.add_theme_color_override("font_color", Color.WHITE)
		tvb.add_child(nl)
		var sl := Label.new()
		sl.text = String(ct["status"])
		sl.add_theme_font_size_override("font_size", 9)
		sl.add_theme_color_override("font_color", Color(0.22, 0.58, 1.0) if bool(ct["online"]) else Color(0.54, 0.55, 0.58))
		tvb.add_child(sl)
		var cap_id: String = String(ct["id"])
		rb.pressed.connect(func() -> void:
			if _chats.has(cap_id):
				_open_chat_id = cap_id
				_open_app("telegram")
		)
		vb.add_child(rb)

func _build_tg_calls() -> void:
	# Centered segmented control [Все | Пропущ.]
	var seg := PanelContainer.new()
	seg.position = Vector2((PHONE_W - 16) * 0.5 - 66, 54)
	seg.size = Vector2(132, 30)
	var ssb := _make_sb(Color(0.11, 0.11, 0.13), 15)
	ssb.content_margin_left = 3; ssb.content_margin_right = 3
	ssb.content_margin_top = 3; ssb.content_margin_bottom = 3
	seg.add_theme_stylebox_override("panel", ssb)
	_app_container.add_child(seg)

	var shb := HBoxContainer.new()
	shb.add_theme_constant_override("separation", 2)
	seg.add_child(shb)

	for pair in [["all", "Все"], ["missed", "Пропущ."]]:
		var active: bool = (_tg_calls_filter == pair[0])
		var b := Button.new()
		b.text = pair[1]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 10)
		b.add_theme_color_override("font_color", Color.WHITE)
		b.add_theme_stylebox_override("normal", _make_sb(Color(0.02, 0.02, 0.02) if active else Color(0, 0, 0, 0), 12))
		var cf: String = pair[0]
		b.pressed.connect(func() -> void:
			_tg_calls_filter = cf
			_open_app("telegram")
		)
		shb.add_child(b)

	var filtered: Array = []
	for c in _tg_calls:
		if _tg_calls_filter == "all" or bool(c.get("missed", false)):
			filtered.append(c)

	if filtered.is_empty():
		var ic := Label.new()
		ic.text = "📞"
		ic.position = Vector2(0, 192); ic.size = Vector2(PHONE_W - 16, 60)
		ic.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ic.add_theme_font_size_override("font_size", 46)
		_app_container.add_child(ic)

		var msg := Label.new()
		msg.text = "Здесь будут отображаться ваши
недавние голосовые и видеозвонки."
		msg.position = Vector2(18, 258); msg.size = Vector2(PHONE_W - 52, 42)
		msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		msg.add_theme_font_size_override("font_size", 10)
		msg.add_theme_color_override("font_color", Color(0.62, 0.63, 0.66))
		_app_container.add_child(msg)

		var start_b := Button.new()
		start_b.text = "📞  Начать новый звонок"
		start_b.position = Vector2(28, 308); start_b.size = Vector2(PHONE_W - 72, 34)
		start_b.focus_mode = Control.FOCUS_NONE
		start_b.add_theme_font_size_override("font_size", 11)
		start_b.add_theme_color_override("font_color", Color(0.22, 0.58, 1.0))
		start_b.add_theme_stylebox_override("normal", _make_sb(Color(0, 0, 0, 0), 8))
		start_b.pressed.connect(func() -> void:
			_tg_calls.insert(0, {"name": "Ширли", "time": "только что", "type": "Исходящий", "missed": false})
			_is_on_call = true
			emit_signal("call_state_changed", true)
			_open_app("telegram")
		)
		_app_container.add_child(start_b)
	else:
		var vb := VBoxContainer.new()
		vb.position = Vector2(12, 102); vb.size = Vector2(PHONE_W - 40, PHONE_H - 178)
		vb.add_theme_constant_override("separation", 6)
		_app_container.add_child(vb)
		for c in filtered:
			var row := PanelContainer.new()
			var rsb := _make_sb(Color(0.09, 0.09, 0.11), 12)
			rsb.content_margin_left = 10; rsb.content_margin_right = 10
			rsb.content_margin_top = 8; rsb.content_margin_bottom = 8
			row.add_theme_stylebox_override("panel", rsb)
			var l := Label.new()
			l.text = "📞  %s  •  %s (%s)" % [String(c["name"]), String(c["type"]), String(c["time"])]
			l.add_theme_font_size_override("font_size", 10)
			l.add_theme_color_override("font_color", Color.WHITE)
			row.add_child(l)
			vb.add_child(row)

func _build_tg_settings() -> void:
	# Top utility circles + [Изм.]
	var qr := Button.new()
	qr.text = "⊞"
	qr.position = Vector2(10, 52); qr.size = Vector2(28, 28)
	qr.focus_mode = Control.FOCUS_NONE
	qr.add_theme_stylebox_override("normal", _make_sb(Color(0.12, 0.12, 0.14), 14))
	_app_container.add_child(qr)

	var edit_b := Button.new()
	edit_b.text = "Изм."
	edit_b.position = Vector2(PHONE_W - 72, 52); edit_b.size = Vector2(46, 28)
	edit_b.focus_mode = Control.FOCUS_NONE
	edit_b.add_theme_font_size_override("font_size", 10)
	edit_b.add_theme_stylebox_override("normal", _make_sb(Color(0.12, 0.12, 0.14), 14))
	_app_container.add_child(edit_b)

	# Centered avatar + profile title
	var av_holder := CenterContainer.new()
	av_holder.position = Vector2(0, 82); av_holder.size = Vector2(PHONE_W - 16, 68)
	_app_container.add_child(av_holder)
	_tg_make_avatar(av_holder, Color(0.18, 0.42, 0.78), "J", 62, 26)

	var uname := Label.new()
	uname.text = "JASON"
	uname.position = Vector2(0, 152); uname.size = Vector2(PHONE_W - 16, 22)
	uname.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	uname.add_theme_font_size_override("font_size", 16)
	uname.add_theme_color_override("font_color", Color.WHITE)
	_app_container.add_child(uname)

	var phone_l := Label.new()
	phone_l.text = "+1 (212) 555-0194"
	phone_l.position = Vector2(0, 174); phone_l.size = Vector2(PHONE_W - 16, 16)
	phone_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	phone_l.add_theme_font_size_override("font_size", 10)
	phone_l.add_theme_color_override("font_color", Color(0.58, 0.59, 0.62))
	_app_container.add_child(phone_l)

	# Grouped dark rounded cards
	var vb := VBoxContainer.new()
	vb.position = Vector2(10, 198); vb.size = Vector2(PHONE_W - 36, 290)
	vb.add_theme_constant_override("separation", 8)
	_app_container.add_child(vb)

	var grp1 := PanelContainer.new()
	var gsb := _make_sb(Color(0.09, 0.09, 0.11), 14)
	gsb.content_margin_left = 10; gsb.content_margin_right = 10
	gsb.content_margin_top = 6; gsb.content_margin_bottom = 6
	grp1.add_theme_stylebox_override("panel", gsb)
	var g1v := VBoxContainer.new()
	g1v.add_theme_constant_override("separation", 8)
	grp1.add_child(g1v)
	for txt in ["📷  Изменить фотографию", "@  Выбрать имя пользователя"]:
		var lbl := Label.new()
		lbl.text = txt
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color(0.22, 0.58, 1.0))
		g1v.add_child(lbl)
	vb.add_child(grp1)

	var grp2 := PanelContainer.new()
	grp2.add_theme_stylebox_override("panel", gsb)
	var g2v := VBoxContainer.new()
	g2v.add_theme_constant_override("separation", 8)
	grp2.add_child(g2v)
	var items := [
		["👤", "Мой профиль", Color(0.95, 0.32, 0.32)],
		["🔖", "Избранное", Color(0.18, 0.58, 0.98)],
		["📞", "Недавние звонки", Color(0.24, 0.78, 0.38)],
		["📱", "Устройства", Color(0.96, 0.62, 0.16)],
		["📁", "Папки с чатами", Color(0.28, 0.72, 0.96)],
	]
	for it in items:
		var ih := HBoxContainer.new()
		ih.add_theme_constant_override("separation", 8)
		var ib := PanelContainer.new()
		ib.custom_minimum_size = Vector2(20, 20)
		ib.add_theme_stylebox_override("panel", _make_sb(it[2], 6))
		var ig := Label.new()
		ig.text = it[0]
		ig.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ig.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ig.add_theme_font_size_override("font_size", 10)
		ib.add_child(ig)
		ih.add_child(ib)
		var il := Label.new()
		il.text = it[1]
		il.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		il.add_theme_font_size_override("font_size", 11)
		il.add_theme_color_override("font_color", Color.WHITE)
		ih.add_child(il)
		var ar := Label.new()
		ar.text = "›"
		ar.add_theme_font_size_override("font_size", 13)
		ar.add_theme_color_override("font_color", Color(0.45, 0.46, 0.50))
		ih.add_child(ar)
		g2v.add_child(ih)
	vb.add_child(grp2)

func _build_chat_view(cid: String, is_sms: bool) -> void:
	var ch: Dictionary = _chats[cid]
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.0, 0.0, 0.0, 1.0)
	_app_container.add_child(bg)

	_make_app_header(String(ch["name"]), func() -> void:
		_open_chat_id = ""
		_open_app("sms" if is_sms else "telegram")
	, Color(0.06, 0.06, 0.08))

	var sc := ScrollContainer.new()
	sc.position = Vector2(8, 72); sc.size = Vector2(PHONE_W - 32, PHONE_H - 148)
	_app_container.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	sc.add_child(vb)

	for m in ch["msgs"]:
		var is_me: bool = bool(m["me"])
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if is_me:
			var sp := Control.new()
			sp.custom_minimum_size = Vector2(36, 0)
			sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(sp)
		var b := PanelContainer.new()
		var sb := _make_sb(Color(0.16, 0.52, 0.96) if is_me else Color(0.13, 0.13, 0.16), 14)
		sb.content_margin_left = 10; sb.content_margin_right = 10
		sb.content_margin_top = 6; sb.content_margin_bottom = 6
		b.add_theme_stylebox_override("panel", sb)
		var l := Label.new()
		l.text = String(m["text"])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(0, 0)
		l.add_theme_font_size_override("font_size", 11)
		l.add_theme_color_override("font_color", Color.WHITE)
		b.add_child(l)
		row.add_child(b)
		if not is_me:
			var sp2 := Control.new()
			sp2.custom_minimum_size = Vector2(36, 0)
			sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(sp2)
		vb.add_child(row)

	var input_hb := HBoxContainer.new()
	input_hb.position = Vector2(10, PHONE_H - 70); input_hb.size = Vector2(PHONE_W - 36, 36)
	input_hb.add_theme_constant_override("separation", 6)
	_app_container.add_child(input_hb)
	var le := LineEdit.new()
	le.placeholder_text = "Сообщение..."
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lsb := _make_sb(Color(0.11, 0.11, 0.13), 18)
	lsb.content_margin_left = 12; lsb.content_margin_right = 12
	le.add_theme_stylebox_override("normal", lsb)
	le.add_theme_font_size_override("font_size", 11)
	input_hb.add_child(le)
	var send_b := Button.new()
	send_b.text = "➤"
	send_b.custom_minimum_size = Vector2(36, 36)
	send_b.focus_mode = Control.FOCUS_NONE
	send_b.add_theme_stylebox_override("normal", _make_sb(Color(0.16, 0.54, 0.98), 18))
	send_b.pressed.connect(func() -> void:
		var t: String = le.text.strip_edges()
		if t == "": return
		(ch["msgs"] as Array).append({"me": true, "text": t})
		le.text = ""
		if cid == "shirley": (ch["msgs"] as Array).append({"me": false, "text": "Поняла тебя! Скоро загляну 😊"})
		elif cid == "david": (ch["msgs"] as Array).append({"me": false, "text": "Красава, бро! 🔥"})
		_open_app("sms" if is_sms else "telegram")
	)
	input_hb.add_child(send_b)

# ---------------- YOUTUBE PREMIUM ----------------
func _yt_load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null

func _yt_add_bottom_bar() -> void:
	var bar := PanelContainer.new()
	bar.position = Vector2(8, PHONE_H - 60)
	bar.size = Vector2(PHONE_W - 32, 42)
	var bsb := _make_sb(Color(0.14, 0.14, 0.16, 0.96), 21, Color(1, 1, 1, 0.10), 1)
	bsb.content_margin_left = 6; bsb.content_margin_right = 6
	bar.add_theme_stylebox_override("panel", bsb)
	_app_container.add_child(bar)
	var hb := HBoxContainer.new()
	bar.add_child(hb)
	var navs := [
		["home", "⌂"],
		["shorts", "⚡"],
		["subs", "▣"],
		["profile", "◉"],
		["downloads", "⬇"],
	]
	for n in navs:
		var active: bool = (_yt_nav == n[0])
		var b := Button.new()
		b.text = n[1]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 14)
		b.add_theme_color_override("font_color", Color.WHITE if active else Color(0.68, 0.68, 0.70))
		b.add_theme_stylebox_override("normal", _make_sb(Color(0.28, 0.28, 0.31) if active else Color(0, 0, 0, 0), 15))
		var nid: String = n[0]
		b.pressed.connect(func() -> void:
			_yt_nav = nid
			_yt_mode = "home"
			_yt_comments_open = false
			_open_app("youtube")
		)
		hb.add_child(b)

func _build_youtube_app() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.06, 0.06, 0.06, 1.0)
	_app_container.add_child(bg)

	if _yt_mode == "watch":
		_build_yt_watch()
		return

	# Top bar: [▶] Premium   [🔔 9+] [🔍]
	var logo_box := PanelContainer.new()
	logo_box.position = Vector2(10, 36); logo_box.size = Vector2(24, 17)
	logo_box.add_theme_stylebox_override("panel", _make_sb(Color(0.96, 0.08, 0.12), 5))
	var lp := Label.new()
	lp.text = "▶"
	lp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lp.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lp.add_theme_font_size_override("font_size", 9)
	lp.add_theme_color_override("font_color", Color.WHITE)
	logo_box.add_child(lp)
	_app_container.add_child(logo_box)

	var brand := Label.new()
	brand.text = "Premium"
	brand.position = Vector2(38, 34); brand.size = Vector2(88, 22)
	brand.add_theme_font_size_override("font_size", 14)
	brand.add_theme_color_override("font_color", Color.WHITE)
	_app_container.add_child(brand)

	var bell := Button.new()
	bell.text = "🔔"
	bell.position = Vector2(PHONE_W - 86, 31); bell.size = Vector2(28, 28)
	bell.focus_mode = Control.FOCUS_NONE
	bell.add_theme_stylebox_override("normal", _make_sb(Color(0.14, 0.14, 0.15), 14))
	_app_container.add_child(bell)
	var b_badge := Label.new()
	b_badge.text = "9+"
	b_badge.position = Vector2(14, -2)
	b_badge.add_theme_font_size_override("font_size", 7)
	b_badge.add_theme_color_override("font_color", Color.WHITE)
	var bsb := _make_sb(Color(0.94, 0.12, 0.16), 6)
	bsb.content_margin_left = 3; bsb.content_margin_right = 3
	b_badge.add_theme_stylebox_override("normal", bsb)
	bell.add_child(b_badge)

	var srch := Button.new()
	srch.text = "✕"
	srch.position = Vector2(PHONE_W - 50, 31); srch.size = Vector2(28, 28)
	srch.focus_mode = Control.FOCUS_NONE
	srch.add_theme_font_size_override("font_size", 11)
	srch.add_theme_stylebox_override("normal", _make_sb(Color(0.14, 0.14, 0.15), 14))
	srch.pressed.connect(_go_home)
	_app_container.add_child(srch)

	# Category tabs row with red underline
	var tabs_hb := HBoxContainer.new()
	tabs_hb.position = Vector2(10, 62); tabs_hb.size = Vector2(PHONE_W - 36, 26)
	tabs_hb.add_theme_constant_override("separation", 10)
	_app_container.add_child(tabs_hb)
	for cat in ["Главная", "Подписки", "Музыка", "Игры"]:
		var active: bool = (_yt_cat == cat)
		var cb := Button.new()
		cb.text = cat
		cb.flat = true
		cb.focus_mode = Control.FOCUS_NONE
		cb.add_theme_font_size_override("font_size", 10)
		cb.add_theme_color_override("font_color", Color.WHITE if active else Color(0.62, 0.62, 0.65))
		var ccap: String = cat
		cb.pressed.connect(func() -> void:
			_yt_cat = ccap
			_open_app("youtube")
		)
		tabs_hb.add_child(cb)
		if active:
			var ul := ColorRect.new()
			ul.color = Color(0.96, 0.10, 0.14)
			ul.position = Vector2(2, 22); ul.size = Vector2(44, 2)
			cb.add_child(ul)

	# Scrollable feed: featured 16:9 card + 2-column Shorts grid
	var sc := ScrollContainer.new()
	sc.position = Vector2(0, 90); sc.size = Vector2(PHONE_W - 16, PHONE_H - 154)
	_app_container.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 10)
	sc.add_child(vb)

	var feat_idx: int = 0 if _yt_cat != "Игры" else 1
	var fv: Dictionary = _yt_videos[feat_idx]
	var feat_btn := Button.new()
	feat_btn.custom_minimum_size = Vector2(PHONE_W - 16, 134)
	feat_btn.focus_mode = Control.FOCUS_NONE
	feat_btn.add_theme_stylebox_override("normal", _make_sb(Color(0.08, 0.08, 0.09), 0))
	var ftex := TextureRect.new()
	ftex.set_anchors_preset(Control.PRESET_FULL_RECT)
	ftex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ftex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	ftex.texture = _yt_load_tex(String(fv["thumb"]))
	ftex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	feat_btn.add_child(ftex)
	var dur_l := Label.new()
	dur_l.text = String(fv["dur"])
	dur_l.position = Vector2(PHONE_W - 58, 112)
	dur_l.add_theme_font_size_override("font_size", 8)
	dur_l.add_theme_color_override("font_color", Color.WHITE)
	var dsb := _make_sb(Color(0, 0, 0, 0.80), 4)
	dsb.content_margin_left = 4; dsb.content_margin_right = 4
	dur_l.add_theme_stylebox_override("normal", dsb)
	feat_btn.add_child(dur_l)
	feat_btn.pressed.connect(func() -> void:
		_yt_video_idx = feat_idx
		_yt_mode = "watch"
		_yt_comments_open = false
		_open_app("youtube")
	)
	vb.add_child(feat_btn)

	# Featured metadata row
	var meta_m := MarginContainer.new()
	meta_m.add_theme_constant_override("margin_left", 10)
	meta_m.add_theme_constant_override("margin_right", 10)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 4)
	meta_m.add_child(mv)
	var ft := Label.new()
	ft.text = String(fv["title"])
	ft.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ft.add_theme_font_size_override("font_size", 11)
	ft.add_theme_color_override("font_color", Color.WHITE)
	mv.add_child(ft)
	var fch := HBoxContainer.new()
	fch.add_theme_constant_override("separation", 6)
	_tg_make_avatar(fch, fv["av_col"], String(fv["av_txt"]), 22, 8)
	var fsub := Label.new()
	fsub.text = "%s
▷ %s  •  %s" % [String(fv["channel"]), String(fv["views"]), String(fv["date"])]
	fsub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fsub.add_theme_font_size_override("font_size", 8)
	fsub.add_theme_color_override("font_color", Color(0.66, 0.66, 0.70))
	fch.add_child(fsub)
	var fic := Label.new()
	fic.text = "👍  💬  🔖"
	fic.add_theme_font_size_override("font_size", 10)
	fch.add_child(fic)
	mv.add_child(fch)
	vb.add_child(meta_m)

	# 2-column Shorts grid with "Новое" white badges
	var grid_m := MarginContainer.new()
	grid_m.add_theme_constant_override("margin_left", 8)
	grid_m.add_theme_constant_override("margin_right", 8)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	grid_m.add_child(grid)
	for sh in _yt_shorts:
		var card := Button.new()
		card.custom_minimum_size = Vector2((PHONE_W - 38) * 0.5, 162)
		card.focus_mode = Control.FOCUS_NONE
		card.add_theme_stylebox_override("normal", _make_sb(Color(0.12, 0.12, 0.14), 10))
		card.clip_contents = true
		var stex := TextureRect.new()
		stex.set_anchors_preset(Control.PRESET_FULL_RECT)
		stex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		stex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		stex.texture = _yt_load_tex(String(sh["thumb"]))
		stex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(stex)
		var new_b := Label.new()
		new_b.text = "Новое"
		new_b.position = Vector2(6, 6)
		new_b.add_theme_font_size_override("font_size", 7)
		new_b.add_theme_color_override("font_color", Color.BLACK)
		var nsb := _make_sb(Color.WHITE, 6)
		nsb.content_margin_left = 5; nsb.content_margin_right = 5
		nsb.content_margin_top = 1; nsb.content_margin_bottom = 1
		new_b.add_theme_stylebox_override("normal", nsb)
		card.add_child(new_b)
		var stitle := Label.new()
		stitle.text = String(sh["title"])
		stitle.position = Vector2(6, 128); stitle.size = Vector2((PHONE_W - 50) * 0.5, 30)
		stitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		stitle.add_theme_font_size_override("font_size", 8)
		stitle.add_theme_color_override("font_color", Color.WHITE)
		stitle.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
		card.add_child(stitle)
		var target_v: int = int(sh["vid"])
		card.pressed.connect(func() -> void:
			_yt_video_idx = target_v
			_yt_mode = "watch"
			_yt_comments_open = false
			_open_app("youtube")
		)
		grid.add_child(card)
	vb.add_child(grid_m)

	_yt_add_bottom_bar()

func _build_yt_watch() -> void:
	var v: Dictionary = _yt_videos[_yt_video_idx]

	# Top video player (OGV stream or thumbnail)
	var player_box := Control.new()
	player_box.position = Vector2(0, 30); player_box.size = Vector2(PHONE_W - 16, 146)
	_app_container.add_child(player_box)

	var pthumb := TextureRect.new()
	pthumb.set_anchors_preset(Control.PRESET_FULL_RECT)
	pthumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pthumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pthumb.texture = _yt_load_tex(String(v["thumb"]))
	player_box.add_child(pthumb)

	if ResourceLoader.exists(TV_VIDEO_PATH) and _yt_video_idx == 0:
		var vs: VideoStream = load(TV_VIDEO_PATH)
		if vs:
			_yt_video = VideoStreamPlayer.new()
			_yt_video.stream = vs
			_yt_video.set_anchors_preset(Control.PRESET_FULL_RECT)
			_yt_video.expand = true; _yt_video.loop = true; _yt_video.autoplay = true; _yt_video.volume_db = -8.0
			player_box.add_child(_yt_video)
			_yt_video.call_deferred("play")

	var back_b := Button.new()
	back_b.text = "‹"
	back_b.position = Vector2(6, 6); back_b.size = Vector2(26, 26)
	back_b.focus_mode = Control.FOCUS_NONE
	back_b.add_theme_font_size_override("font_size", 16)
	back_b.add_theme_stylebox_override("normal", _make_sb(Color(0, 0, 0, 0.55), 13))
	back_b.pressed.connect(func() -> void:
		_yt_mode = "home"
		_yt_comments_open = false
		_open_app("youtube")
	)
	player_box.add_child(back_b)

	# Red progress bar line
	var ptrack := ColorRect.new()
	ptrack.color = Color(0.28, 0.28, 0.30)
	ptrack.position = Vector2(0, 144); ptrack.size = Vector2(PHONE_W - 16, 2)
	player_box.add_child(ptrack)
	var pfill := ColorRect.new()
	pfill.color = Color(0.96, 0.10, 0.14)
	pfill.position = Vector2(0, 144); pfill.size = Vector2((PHONE_W - 16) * 0.36, 2)
	player_box.add_child(pfill)

	if _yt_comments_open:
		_build_yt_comments_sheet(v)
		return

	var sc := ScrollContainer.new()
	sc.position = Vector2(0, 180); sc.size = Vector2(PHONE_W - 16, PHONE_H - 196)
	_app_container.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	sc.add_child(vb)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 10)
	m.add_theme_constant_override("margin_right", 10)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 8)
	m.add_child(mv)
	vb.add_child(m)

	var tl := Label.new()
	tl.text = String(v["title"])
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tl.add_theme_font_size_override("font_size", 12)
	tl.add_theme_color_override("font_color", Color.WHITE)
	mv.add_child(tl)

	var meta := Label.new()
	meta.text = "%s  •  %s  •  Ещё" % [String(v["views"]), String(v["date"])]
	meta.add_theme_font_size_override("font_size", 9)
	meta.add_theme_color_override("font_color", Color(0.62, 0.62, 0.66))
	mv.add_child(meta)

	# Channel row + Подписаться white pill
	var ch_hb := HBoxContainer.new()
	ch_hb.add_theme_constant_override("separation", 8)
	_tg_make_avatar(ch_hb, v["av_col"], String(v["av_txt"]), 26, 9)
	var cn := Label.new()
	cn.text = String(v["channel"])
	cn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cn.add_theme_font_size_override("font_size", 11)
	cn.add_theme_color_override("font_color", Color.WHITE)
	ch_hb.add_child(cn)
	var sub_b := Button.new()
	var is_sub: bool = bool(v["subbed"])
	sub_b.text = "Подписаны" if is_sub else "Подписаться"
	sub_b.focus_mode = Control.FOCUS_NONE
	sub_b.add_theme_font_size_override("font_size", 10)
	sub_b.add_theme_color_override("font_color", Color.WHITE if is_sub else Color.BLACK)
	var sub_sb := _make_sb(Color(0.20, 0.20, 0.22) if is_sub else Color.WHITE, 14)
	sub_sb.content_margin_left = 10; sub_sb.content_margin_right = 10
	sub_sb.content_margin_top = 4; sub_sb.content_margin_bottom = 4
	sub_b.add_theme_stylebox_override("normal", sub_sb)
	sub_b.pressed.connect(func() -> void:
		v["subbed"] = not bool(v["subbed"])
		_open_app("youtube")
	)
	ch_hb.add_child(sub_b)
	mv.add_child(ch_hb)

	# Action pills: 👍/👎 | Поделиться | Сохранить
	var act_hb := HBoxContainer.new()
	act_hb.add_theme_constant_override("separation", 6)
	var lk_b := Button.new()
	var lcnt: int = int(v["likes"]) + (1 if bool(v["liked"]) else 0)
	lk_b.text = "👍 %d  |  👎" % lcnt
	lk_b.focus_mode = Control.FOCUS_NONE
	lk_b.add_theme_font_size_override("font_size", 9)
	lk_b.add_theme_stylebox_override("normal", _make_sb(Color(0.16, 0.16, 0.18), 14))
	lk_b.pressed.connect(func() -> void:
		v["liked"] = not bool(v["liked"])
		_open_app("youtube")
	)
	act_hb.add_child(lk_b)
	for act_txt in ["↪ Поделиться", "🔖 Сохранить"]:
		var ab := Button.new()
		ab.text = act_txt
		ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ab.focus_mode = Control.FOCUS_NONE
		ab.add_theme_font_size_override("font_size", 9)
		ab.add_theme_stylebox_override("normal", _make_sb(Color(0.16, 0.16, 0.18), 14))
		act_hb.add_child(ab)
	mv.add_child(act_hb)

	# Comments preview card (opens bottom sheet)
	var cmts: Array = v["comments"]
	var top_txt: String = String(cmts[0]["text"]) if cmts.size() > 0 else "Оставьте первый комментарий!"
	var ccard := Button.new()
	ccard.custom_minimum_size = Vector2(0, 56)
	ccard.focus_mode = Control.FOCUS_NONE
	ccard.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var csb := _make_sb(Color(0.13, 0.13, 0.15), 12)
	csb.content_margin_left = 10; csb.content_margin_right = 10
	csb.content_margin_top = 6; csb.content_margin_bottom = 6
	ccard.add_theme_stylebox_override("normal", csb)
	ccard.text = "Комментарии  %d
%s" % [cmts.size(), top_txt.substr(0, 44)]
	ccard.add_theme_font_size_override("font_size", 9)
	ccard.add_theme_color_override("font_color", Color.WHITE)
	ccard.pressed.connect(func() -> void:
		_yt_comments_open = true
		_open_app("youtube")
	)
	mv.add_child(ccard)

	# Next recommended video card
	var next_idx: int = (_yt_video_idx + 1) % _yt_videos.size()
	var nv: Dictionary = _yt_videos[next_idx]
	var nbtn := Button.new()
	nbtn.custom_minimum_size = Vector2(0, 126)
	nbtn.focus_mode = Control.FOCUS_NONE
	nbtn.add_theme_stylebox_override("normal", _make_sb(Color(0.10, 0.10, 0.12), 10))
	nbtn.clip_contents = true
	var ntex := TextureRect.new()
	ntex.set_anchors_preset(Control.PRESET_FULL_RECT)
	ntex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ntex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	ntex.texture = _yt_load_tex(String(nv["thumb"]))
	ntex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nbtn.add_child(ntex)
	nbtn.pressed.connect(func() -> void:
		_yt_video_idx = next_idx
		_open_app("youtube")
	)
	mv.add_child(nbtn)

	var nt := Label.new()
	nt.text = String(nv["title"])
	nt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nt.add_theme_font_size_override("font_size", 10)
	nt.add_theme_color_override("font_color", Color.WHITE)
	mv.add_child(nt)

func _build_yt_comments_sheet(v: Dictionary) -> void:
	var sheet := PanelContainer.new()
	sheet.position = Vector2(0, 176)
	sheet.size = Vector2(PHONE_W - 16, PHONE_H - 190)
	var shsb := _make_sb(Color(0.08, 0.08, 0.09, 1.0), 14)
	sheet.add_theme_stylebox_override("panel", shsb)
	_app_container.add_child(sheet)

	var handle := ColorRect.new()
	handle.color = Color(0.42, 0.42, 0.45)
	handle.position = Vector2((PHONE_W - 16) * 0.5 - 16, 182); handle.size = Vector2(32, 3)
	_app_container.add_child(handle)

	var title := Label.new()
	title.text = "Комментарии"
	title.position = Vector2(12, 192); title.size = Vector2(160, 22)
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", Color.WHITE)
	_app_container.add_child(title)

	var close_b := Button.new()
	close_b.text = "✕"
	close_b.position = Vector2(PHONE_W - 48, 190); close_b.size = Vector2(26, 26)
	close_b.focus_mode = Control.FOCUS_NONE
	close_b.add_theme_stylebox_override("normal", _make_sb(Color(0.16, 0.16, 0.18), 13))
	close_b.pressed.connect(func() -> void:
		_yt_comments_open = false
		_open_app("youtube")
	)
	_app_container.add_child(close_b)

	# Filter chips: Сначала популярные / Сначала новые
	var chip_hb := HBoxContainer.new()
	chip_hb.position = Vector2(12, 220); chip_hb.size = Vector2(PHONE_W - 40, 26)
	chip_hb.add_theme_constant_override("separation", 6)
	_app_container.add_child(chip_hb)
	for cp in [["top", "Сначала популярные"], ["new", "Сначала новые"]]:
		var act: bool = (_yt_comment_sort == cp[0])
		var cb := Button.new()
		cb.text = cp[1]
		cb.focus_mode = Control.FOCUS_NONE
		cb.add_theme_font_size_override("font_size", 8)
		cb.add_theme_color_override("font_color", Color.BLACK if act else Color.WHITE)
		var csb := _make_sb(Color.WHITE if act else Color(0.18, 0.18, 0.20), 12)
		csb.content_margin_left = 8; csb.content_margin_right = 8
		cb.add_theme_stylebox_override("normal", csb)
		var cs: String = cp[0]
		cb.pressed.connect(func() -> void:
			_yt_comment_sort = cs
			_open_app("youtube")
		)
		chip_hb.add_child(cb)

	var sc := ScrollContainer.new()
	sc.position = Vector2(10, 252); sc.size = Vector2(PHONE_W - 36, PHONE_H - 318)
	_app_container.add_child(sc)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 10)
	sc.add_child(vb)

	var cmts: Array = (v["comments"] as Array).duplicate()
	if _yt_comment_sort == "new":
		cmts.reverse()
	for cm in cmts:
		var chb := HBoxContainer.new()
		chb.add_theme_constant_override("separation", 8)
		_tg_make_avatar(chb, Color(0.28, 0.30, 0.36), String(cm["user"]).substr(1, 1).to_upper(), 24, 9)
		var cvb := VBoxContainer.new()
		cvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var uh := Label.new()
		uh.text = "%s • %s" % [String(cm["user"]), String(cm["time"])]
		uh.add_theme_font_size_override("font_size", 8)
		uh.add_theme_color_override("font_color", Color(0.60, 0.60, 0.64))
		cvb.add_child(uh)
		var ct := Label.new()
		ct.text = String(cm["text"])
		ct.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ct.add_theme_font_size_override("font_size", 10)
		ct.add_theme_color_override("font_color", Color.WHITE)
		cvb.add_child(ct)
		var cl := Label.new()
		cl.text = "👍 %d   👎   💬" % int(cm.get("likes", 0))
		cl.add_theme_font_size_override("font_size", 8)
		cl.add_theme_color_override("font_color", Color(0.62, 0.62, 0.66))
		cvb.add_child(cl)
		chb.add_child(cvb)
		vb.add_child(chb)

	# Fixed bottom comment input
	var ihb := HBoxContainer.new()
	ihb.position = Vector2(10, PHONE_H - 60); ihb.size = Vector2(PHONE_W - 36, 32)
	ihb.add_theme_constant_override("separation", 6)
	_app_container.add_child(ihb)
	var le := LineEdit.new()
	le.placeholder_text = "Введите текст комментария"
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lsb := _make_sb(Color(0.15, 0.15, 0.17), 16)
	lsb.content_margin_left = 10; lsb.content_margin_right = 10
	le.add_theme_stylebox_override("normal", lsb)
	le.add_theme_font_size_override("font_size", 9)
	ihb.add_child(le)
	var post_b := Button.new()
	post_b.text = "➤"
	post_b.custom_minimum_size = Vector2(32, 32)
	post_b.focus_mode = Control.FOCUS_NONE
	post_b.add_theme_stylebox_override("normal", _make_sb(Color(0.96, 0.10, 0.14), 16))
	post_b.pressed.connect(func() -> void:
		var t: String = le.text.strip_edges()
		if t == "": return
		(v["comments"] as Array).append({"user": "@jason_nyc", "time": "только что", "text": t, "likes": 1})
		le.text = ""
		_open_app("youtube")
	)
	ihb.add_child(post_b)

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
	call_b.text = "✕" if _is_on_call else "📞"
	call_b.position = Vector2(100, 392); call_b.size = Vector2(50, 50)
	call_b.focus_mode = Control.FOCUS_NONE
	call_b.add_theme_stylebox_override("normal", _make_sb(Color(0.92, 0.22, 0.22) if _is_on_call else Color(0.20, 0.78, 0.35), 25))
	call_b.pressed.connect(func() -> void:
		_is_on_call = not _is_on_call
		if _is_on_call:
			disp.text = "Вызов: " + (_dial_num if _dial_num != "" else "Ширли")
			call_b.text = "✕"
			call_b.add_theme_stylebox_override("normal", _make_sb(Color(0.92, 0.22, 0.22), 25))
		else:
			disp.text = _dial_num
			call_b.text = "📞"
			call_b.add_theme_stylebox_override("normal", _make_sb(Color(0.20, 0.78, 0.35), 25))
		emit_signal("call_state_changed", _is_on_call)
	)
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
	shut.pressed.connect(func() -> void:
		_capture_photo_now()
		flbl.text = "Снимок в Фото (%d)!" % _captured_photos.size()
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
	if _memo_recording:
		_memo_timer += delta
		if _memo_lbl_timer != null and is_instance_valid(_memo_lbl_timer):
			_memo_lbl_timer.text = "● 00:%02d" % mini(59, int(_memo_timer))
	if _cur_app == "compass" and is_open:
		_refresh_compass_labels()
	var tstr: String = GameSettings.get_time_string()
	if _status_time:
		_status_time.text = tstr
	if _lock_clock:
		_lock_clock.text = tstr
	if _toast and _toast.visible:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast.visible = false
	if _di_expanded and _di_timer > 0.0:
		_di_timer -= delta
		if _di_timer <= 0.0:
			_di_collapse()

func _build_dynamic_island() -> void:
	if _screen_clip == null:
		return
	_di_pill = Button.new()
	_di_pill.position = Vector2((PHONE_W - 16.0 - 88.0) * 0.5, 8.0)
	_di_pill.size = Vector2(88.0, 22.0)
	_di_pill.focus_mode = Control.FOCUS_NONE
	_di_pill.add_theme_stylebox_override("normal", _make_sb(Color(0.02, 0.02, 0.03, 1.0), 11, Color(1, 1, 1, 0.14), 1))
	_di_pill.add_theme_stylebox_override("hover", _make_sb(Color(0.05, 0.05, 0.07, 1.0), 11, Color(1, 1, 1, 0.20), 1))
	_di_pill.pressed.connect(func() -> void:
		if _di_expanded:
			_di_collapse()
		elif _music_playing:
			_di_pulse("♪ " + String(MUSIC_TRACKS[_music_idx]["title"]), 3.5)
		elif _is_on_call:
			_di_pulse("📞 Вызов активен", 3.5)
		elif get_node_or_null("/root/WeatherManager") != null:
			_di_pulse("%s %d° %s" % [WeatherManager.get_weather_icon(), WeatherManager.get_temperature_c(), WeatherManager.get_weather_name_ru()], 3.5)
	)
	_screen_clip.add_child(_di_pill)

	_di_lbl = Label.new()
	_di_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_di_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_di_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_di_lbl.clip_text = true
	_di_lbl.add_theme_font_size_override("font_size", 9)
	_di_lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0))
	_di_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_di_pill.add_child(_di_lbl)

func _di_pulse(txt: String, duration: float = 3.0) -> void:
	if _di_pill == null or _di_lbl == null:
		return
	_di_expanded = true
	_di_timer = duration
	_di_lbl.text = txt
	var target_w: float = PHONE_W - 44.0
	var target_x: float = (PHONE_W - 16.0 - target_w) * 0.5
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_di_pill, "position:x", target_x, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_di_pill, "size:x", target_w, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_di_pill, "size:y", 28.0, 0.20)

func _di_collapse() -> void:
	if _di_pill == null or _di_lbl == null:
		return
	_di_expanded = false
	_di_timer = 0.0
	_di_lbl.text = ""
	var target_x: float = (PHONE_W - 16.0 - 88.0) * 0.5
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_di_pill, "position:x", target_x, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_di_pill, "size:x", 88.0, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_di_pill, "size:y", 22.0, 0.20)

func _capture_photo_now() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var tex := vp.get_texture()
	if tex == null:
		return
	var img: Image = tex.get_image()
	if img == null:
		return
	var img_tex := ImageTexture.create_from_image(img)
	var sc_name: String = get_tree().current_scene.name if get_tree().current_scene != null else "NYC"
	_captured_photos.push_front({"tex": img_tex, "time": GameSettings.get_time_string(), "scene": sc_name})
	if _captured_photos.size() > 12:
		_captured_photos.pop_back()
	DirAccess.make_dir_recursive_absolute("user://nyc_photos")
	img.save_png("user://nyc_photos/photo_%d.png" % Time.get_unix_time_from_system())
	_di_pulse("📸 Фото сохранено", 2.5)

func _build_weather_app() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.08, 0.16, 0.30, 1.0)
	_app_container.add_child(bg)
	_make_app_header("Погода NYC", _go_home, Color(0.08, 0.14, 0.26, 0.96))

	var wm := get_node_or_null("/root/WeatherManager")
	var icon: String = wm.get_weather_icon() if wm != null else "☀"
	var temp: int = wm.get_temperature_c() if wm != null else 22
	var wname: String = wm.get_weather_name_ru() if wm != null else "Ясно"
	var wet_pct: int = int(round((wm.get_wetness() if wm != null else 0.0) * 100.0))
	var wind_kmh: int = int(round((wm.get_wind_strength() if wm != null else 0.15) * 42.0))
	var vis_km: float = wm.get_visibility_km() if wm != null else 18.0

	var hero := Label.new()
	hero.text = "%s  %d°C" % [icon, temp]
	hero.position = Vector2(12, 84); hero.size = Vector2(PHONE_W - 40, 44)
	hero.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hero.add_theme_font_size_override("font_size", 32)
	hero.add_theme_color_override("font_color", Color.WHITE)
	_app_container.add_child(hero)

	var sub := Label.new()
	sub.text = "%s  •  Влажность дорог: %d%%" % [wname, wet_pct]
	sub.position = Vector2(12, 128); sub.size = Vector2(PHONE_W - 40, 22)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 11)
	sub.add_theme_color_override("font_color", Color(0.84, 0.91, 1.0))
	_app_container.add_child(sub)

	var info_card := PanelContainer.new()
	info_card.position = Vector2(14, 158); info_card.size = Vector2(PHONE_W - 44, 52)
	info_card.add_theme_stylebox_override("panel", _make_sb(Color(1, 1, 1, 0.12), 14))
	_app_container.add_child(info_card)
	var il := Label.new()
	il.text = "  Ветер: %d км/ч   •   Видимость: %.1f км
  Время мира: %s" % [wind_kmh, vis_km, GameSettings.get_time_string()]
	il.add_theme_font_size_override("font_size", 10)
	il.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0))
	info_card.add_child(il)

	if wm != null:
		var fc_card := PanelContainer.new()
		fc_card.position = Vector2(14, 218); fc_card.size = Vector2(PHONE_W - 44, 128)
		fc_card.add_theme_stylebox_override("panel", _make_sb(Color(1, 1, 1, 0.10), 14))
		_app_container.add_child(fc_card)
		var fvb := VBoxContainer.new()
		fvb.add_theme_constant_override("separation", 3)
		fc_card.add_child(fvb)
		for f in wm.get_forecast_hours():
			var fl := Label.new()
			fl.text = "  %s    %s   %d°   %s" % [f["time"], f["icon"], int(f["temp"]), f["name"]]
			fl.add_theme_font_size_override("font_size", 10)
			fl.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
			fvb.add_child(fl)

		var grid := GridContainer.new()
		grid.columns = 3
		grid.position = Vector2(14, 356); grid.size = Vector2(PHONE_W - 44, 130)
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 6)
		_app_container.add_child(grid)
		var presets: Array = [
			["☀ Ясно", 0], ["⛅ Обл.", 1], ["☁ Пас.", 2],
			["🌦 Дождь", 3], ["🌧 Ливень", 4], ["⛈ Гроза", 5],
			["🌫 Туман", 6], ["💨 Ветер", 7], ["🌤 Дымка", 8],
		]
		for pr in presets:
			var pb := Button.new()
			pb.text = String(pr[0])
			pb.focus_mode = Control.FOCUS_NONE
			pb.add_theme_font_size_override("font_size", 9)
			pb.add_theme_color_override("font_color", Color.WHITE)
			pb.add_theme_stylebox_override("normal", _make_sb(Color(0.20, 0.42, 0.72, 0.85), 10))
			var w_id: int = int(pr[1])
			pb.pressed.connect(func() -> void:
				wm.set_weather(w_id, false)
				_di_pulse("%s %s" % [wm.get_weather_icon(), wm.get_weather_name_ru()], 2.6)
				_open_app("weather")
			)
			grid.add_child(pb)

func _build_photos_app() -> void:
	_make_app_header("Фото (%d)" % _captured_photos.size(), _go_home)
	if _captured_photos.is_empty():
		var el := Label.new()
		el.text = "Снимков пока нет.
Откройте «Камера» и сделайте фото!"
		el.position = Vector2(16, 180); el.size = Vector2(PHONE_W - 48, 80)
		el.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		el.add_theme_color_override("font_color", Color(0.75, 0.78, 0.84))
		_app_container.add_child(el)
		return
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(10, 74); scroll.size = Vector2(PHONE_W - 36, PHONE_H - 120)
	_app_container.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(grid)
	for item in _captured_photos:
		var box := VBoxContainer.new()
		var tr := TextureRect.new()
		tr.texture = item["tex"]
		tr.custom_minimum_size = Vector2(108, 70)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		box.add_child(tr)
		var cl := Label.new()
		cl.text = "%s • %s" % [item["time"], item["scene"]]
		cl.add_theme_font_size_override("font_size", 8)
		cl.add_theme_color_override("font_color", Color(0.82, 0.84, 0.88))
		box.add_child(cl)
		grid.add_child(box)

func _build_maps_app() -> void:
	_make_app_header("Карты NYC", _go_home, Color(0.10, 0.24, 0.16, 1.0))
	var card := Panel.new()
	card.position = Vector2(14, 78); card.size = Vector2(PHONE_W - 44, 240)
	card.add_theme_stylebox_override("panel", _make_sb(Color(0.12, 0.22, 0.16, 1.0), 16, Color(0.32, 0.72, 0.45, 0.6), 1))
	_app_container.add_child(card)
	var sc_name: String = get_tree().current_scene.name if get_tree().current_scene != null else "NYC"
	var player_pos := Vector3.ZERO
	var j := get_tree().current_scene.find_child("Jason", true, false) if get_tree().current_scene != null else null
	if j is Node3D:
		player_pos = (j as Node3D).global_position
	var dot := Panel.new()
	var dx: float = clampf(106.0 + player_pos.x * 1.2, 16.0, 204.0)
	var dy: float = clampf(114.0 + player_pos.z * 1.2, 16.0, 214.0)
	dot.position = Vector2(dx, dy); dot.size = Vector2(12, 12)
	dot.add_theme_stylebox_override("panel", _make_sb(Color(0.20, 0.64, 1.0), 6, Color.WHITE, 2))
	card.add_child(dot)

	var loc_lbl := Label.new()
	loc_lbl.position = Vector2(16, 332); loc_lbl.size = Vector2(PHONE_W - 48, 86)
	loc_lbl.add_theme_font_size_override("font_size", 11)
	loc_lbl.add_theme_color_override("font_color", Color(0.92, 0.96, 0.94))
	var wm := get_node_or_null("/root/WeatherManager")
	var w_txt: String = ("%s %d°C" % [wm.get_weather_icon(), wm.get_temperature_c()]) if wm != null else "☀ 22°C"
	loc_lbl.text = "Локация: %s
Координаты: X %.1f / Z %.1f
Погода: %s
Время: %s" % [sc_name, player_pos.x, player_pos.z, w_txt, GameSettings.get_time_string()]
	_app_container.add_child(loc_lbl)

func _music_load_and_play(idx: int) -> void:
	_music_idx = posmod(idx, MUSIC_TRACKS.size())
	var tr: Dictionary = MUSIC_TRACKS[_music_idx]
	if _music_player != null and ResourceLoader.exists(String(tr["path"])):
		var st: AudioStream = load(String(tr["path"])) as AudioStream
		if st != null:
			_music_player.stream = st
			_music_player.volume_db = -6.0 + linear_to_db(maxf(0.05, GameSettings.master_volume))
			_music_player.play()
			_music_playing = true
			_di_pulse("♪ " + String(tr["title"]), 3.0)

func _build_music_app() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.16, 0.05, 0.09, 1.0)
	_app_container.add_child(bg)
	_make_app_header("Музыка", _go_home, Color(0.20, 0.06, 0.11, 0.96))
	var tr: Dictionary = MUSIC_TRACKS[_music_idx]
	var art := PanelContainer.new()
	art.position = Vector2(44, 86); art.size = Vector2(PHONE_W - 104, 150)
	art.add_theme_stylebox_override("panel", _make_sb(Color(0.88, 0.20, 0.34, 0.92), 20))
	_app_container.add_child(art)
	var al := Label.new()
	al.text = "🎵"
	al.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	al.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	al.add_theme_font_size_override("font_size", 52)
	art.add_child(al)
	var tl := Label.new()
	tl.text = String(tr["title"])
	tl.position = Vector2(14, 250); tl.size = Vector2(PHONE_W - 44, 28)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tl.add_theme_font_size_override("font_size", 15)
	tl.add_theme_color_override("font_color", Color.WHITE)
	_app_container.add_child(tl)
	var sl := Label.new()
	sl.text = String(tr["artist"])
	sl.position = Vector2(14, 276); sl.size = Vector2(PHONE_W - 44, 20)
	sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sl.add_theme_font_size_override("font_size", 11)
	sl.add_theme_color_override("font_color", Color(0.95, 0.72, 0.78))
	_app_container.add_child(sl)

	var row := HBoxContainer.new()
	row.position = Vector2(28, 326); row.size = Vector2(PHONE_W - 72, 52)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	_app_container.add_child(row)
	for btn_def in [["⏮", -1], ["⏸" if _music_playing else "▶", 0], ["⏭", 1]]:
		var b := Button.new()
		b.text = String(btn_def[0])
		b.custom_minimum_size = Vector2(48, 48)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 20)
		b.add_theme_stylebox_override("normal", _make_sb(Color(1, 1, 1, 0.16), 24))
		var act: int = int(btn_def[1])
		b.pressed.connect(func() -> void:
			if act == 0:
				if _music_playing and _music_player != null:
					_music_player.stop()
					_music_playing = false
				else:
					_music_load_and_play(_music_idx)
			else:
				_music_load_and_play(_music_idx + act)
			_open_app("music")
		)
		row.add_child(b)

func _build_browser_app() -> void:
	_make_app_header("Safari • NYC Web", _go_home, Color(0.10, 0.13, 0.18, 1.0))
	var tabs := HBoxContainer.new()
	tabs.position = Vector2(12, 74); tabs.size = Vector2(PHONE_W - 40, 28)
	tabs.add_theme_constant_override("separation", 4)
	_app_container.add_child(tabs)
	var titles := ["Новости", "Raptor", "Погода"]
	for i in range(3):
		var tb := Button.new()
		tb.text = titles[i]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.focus_mode = Control.FOCUS_NONE
		tb.add_theme_font_size_override("font_size", 9)
		tb.add_theme_stylebox_override("normal", _make_sb(Color(0.18, 0.48, 0.90) if _browser_page == i else Color(0.18, 0.20, 0.24), 8))
		var pi: int = i
		tb.pressed.connect(func() -> void:
			_browser_page = pi
			_open_app("browser")
		)
		tabs.add_child(tb)
	var body := Label.new()
	body.position = Vector2(16, 114); body.size = Vector2(PHONE_W - 48, 360)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 11)
	body.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98))
	if _browser_page == 0:
		body.text = "nyc-daily.local

Нью-Йорк: Новое обновление города

• Добавлена динамическая погода с дождём, туманом и грозой.
• Полигон полностью готов к испытаниям Ford F-150 Raptor (асфальт, песок, грязь).
• В Хэллоуин-деревне исправлен свет и анимации персонажа."
	elif _browser_page == 1:
		body.text = "ford-raptor.local

Ford F-150 Raptor

• Двигатель: EcoBoost V6 Twin-Turbo
• Коробка: 6-ступ. автомат с плавным переключением
• Подвеска: независимая длинноходная 4x4
• Масса: 2580 кг
• Режимы покрытия: асфальт / песок / грязь / трава / дождь."
	else:
		var wm := get_node_or_null("/root/WeatherManager")
		if wm != null:
			body.text = "weather.nyc

Сводка погоды

%s %s
Температура: %d°C
Влажность дороги: %d%%
Ветер: %d км/ч
Видимость: %.1f км" % [wm.get_weather_icon(), wm.get_weather_name_ru(), wm.get_temperature_c(), int(round(wm.get_wetness() * 100.0)), int(round(wm.get_wind_strength() * 42.0)), wm.get_visibility_km()]
		else:
			body.text = "weather.nyc

Ясно, 22°C."
	_app_container.add_child(body)

# ---------------- PHONEMANAGER CALLBACKS & LIVE NOTIFICATIONS ----------------
var _notif_cards_root: Control = null
var _memo_recording: bool = false
var _memo_timer: float = 0.0
var _memo_lbl_timer: Label = null
var _compass_lbl_deg: Label = null
var _compass_lbl_pos: Label = null
var _health_lbl_steps: Label = null

func _on_pm_notif_added(item: Dictionary) -> void:
	if _notif_panel != null:
		_rebuild_notification_cards()
	if not is_open:
		show_notification(String(item.get("sender", "iPhone")), String(item.get("body", "")), String(item.get("chat_id", "shirley")))

func _on_pm_notifs_cleared() -> void:
	if _notif_panel != null:
		_rebuild_notification_cards()

func _on_pm_app_install_changed(_app_id: String, _installed: bool) -> void:
	if _home_view != null and _cur_app == "home":
		_rebuild_home_screen()

func _on_pm_timer_finished() -> void:
	show_notification("Таймер", "Время вышло!", "")

func _rebuild_notification_cards() -> void:
	if _notif_panel == null:
		return
	if _notif_cards_root != null and is_instance_valid(_notif_cards_root):
		_notif_cards_root.queue_free()
	_notif_cards_root = Control.new()
	_notif_cards_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_notif_cards_root.mouse_filter = Control.MOUSE_FILTER_PASS
	_notif_panel.add_child(_notif_cards_root)

	var scroll := ScrollContainer.new()
	scroll.position = Vector2(12, 84)
	scroll.size = Vector2(PHONE_W - 40, PHONE_H - 120)
	_notif_cards_root.add_child(scroll)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	scroll.add_child(vb)

	var pm := get_node_or_null("/root/PhoneManager")
	var items: Array = []
	if pm != null and pm.notif_mgr != null:
		items = pm.notif_mgr.history
	if items.is_empty():
		var empty_l := Label.new()
		empty_l.text = "Нет новых уведомлений"
		empty_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_l.add_theme_font_size_override("font_size", 11)
		empty_l.add_theme_color_override("font_color", Color(0.65, 0.70, 0.80))
		vb.add_child(empty_l)
		return
	for i in range(mini(items.size(), 12)):
		var it: Dictionary = items[i]
		var card := Button.new()
		card.custom_minimum_size = Vector2(PHONE_W - 48, 60)
		card.focus_mode = Control.FOCUS_NONE
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.text = "  %s • %s\n  %s" % [String(it.get("sender", "")), String(it.get("time", "")), String(it.get("body", ""))]
		card.add_theme_font_size_override("font_size", 10)
		card.add_theme_color_override("font_color", Color.WHITE)
		card.add_theme_stylebox_override("normal", _make_sb(Color(0.14, 0.16, 0.22, 0.90), 14, Color(1, 1, 1, 0.14), 1))
		var target_app: String = String(it.get("app_id", "telegram"))
		var cid: String = String(it.get("chat_id", ""))
		card.pressed.connect(func() -> void:
			_toggle_shade("")
			if target_app == "telegram" and cid != "":
				_open_chat_id = cid
			_open_app(target_app)
		)
		vb.add_child(card)

# ---------------- NEW APPS (SUITE TO 24) ----------------
func _build_calendar_app() -> void:
	_make_app_header("Календарь", _go_home, Color(0.10, 0.10, 0.12))
	var pm := get_node_or_null("/root/PhoneManager")
	var hdr := Label.new()
	hdr.text = "Декабрь 2026"
	hdr.position = Vector2(16, 74)
	hdr.add_theme_font_size_override("font_size", 15)
	hdr.add_theme_color_override("font_color", Color(0.95, 0.30, 0.30))
	_app_container.add_child(hdr)

	var grid := GridContainer.new()
	grid.columns = 7
	grid.position = Vector2(12, 102)
	grid.size = Vector2(PHONE_W - 40, 150)
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	_app_container.add_child(grid)

	var days := ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]
	for dn in days:
		var dl := Label.new()
		dl.text = dn
		dl.custom_minimum_size = Vector2(28, 18)
		dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dl.add_theme_font_size_override("font_size", 9)
		dl.add_theme_color_override("font_color", Color(0.65, 0.68, 0.75))
		grid.add_child(dl)

	for d in range(1, 32):
		var db := Label.new()
		db.text = str(d)
		db.custom_minimum_size = Vector2(28, 20)
		db.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		db.add_theme_font_size_override("font_size", 10)
		if d == 21:
			db.add_theme_color_override("font_color", Color(1.0, 0.32, 0.32))
		else:
			db.add_theme_color_override("font_color", Color.WHITE)
		grid.add_child(db)

	var ev_hdr := Label.new()
	ev_hdr.text = "Ближайшие события"
	ev_hdr.position = Vector2(16, 260)
	ev_hdr.add_theme_font_size_override("font_size", 12)
	ev_hdr.add_theme_color_override("font_color", Color(0.85, 0.88, 0.94))
	_app_container.add_child(ev_hdr)

	var scroll := ScrollContainer.new()
	scroll.position = Vector2(12, 286)
	scroll.size = Vector2(PHONE_W - 40, 172)
	_app_container.add_child(scroll)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	scroll.add_child(vb)

	var events: Array = pm.save_sys.data.get("calendar_events", []) if pm != null else []
	for ev in events:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _make_sb(Color(0.14, 0.14, 0.18), 10))
		var lbl := Label.new()
		lbl.text = "  %d дек — %s" % [int(ev.get("day", 21)), String(ev.get("title", "Событие"))]
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color.WHITE)
		card.add_child(lbl)
		vb.add_child(card)

	var add_b := Button.new()
	add_b.text = "+ Добавить событие"
	add_b.position = Vector2(16, PHONE_H - 96)
	add_b.size = Vector2(PHONE_W - 48, 34)
	add_b.focus_mode = Control.FOCUS_NONE
	add_b.add_theme_font_size_override("font_size", 11)
	add_b.add_theme_stylebox_override("normal", _make_sb(Color(0.92, 0.24, 0.24), 12))
	add_b.pressed.connect(func() -> void:
		if pm != null:
			var arr: Array = pm.save_sys.data.get("calendar_events", [])
			arr.append({"day": 23 + (arr.size() % 7), "title": "Встреча в NYC #%d" % (arr.size() + 1)})
			pm.save_sys.data["calendar_events"] = arr
			pm.save_sys.save_state()
			_open_app("calendar")
	)
	_app_container.add_child(add_b)

func _build_reminders_app() -> void:
	_make_app_header("Напоминания", _go_home, Color(0.10, 0.10, 0.12))
	var pm := get_node_or_null("/root/PhoneManager")
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(12, 76)
	scroll.size = Vector2(PHONE_W - 40, PHONE_H - 220)
	_app_container.add_child(scroll)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	scroll.add_child(vb)

	var rems: Array = pm.save_sys.data.get("reminders", []) if pm != null else []
	for i in range(rems.size()):
		var rm: Dictionary = rems[i]
		var done: bool = bool(rm.get("done", false))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var cb := Button.new()
		cb.text = ("✓ " if done else "○ ") + String(rm.get("text", ""))
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		cb.focus_mode = Control.FOCUS_NONE
		cb.add_theme_font_size_override("font_size", 11)
		cb.add_theme_color_override("font_color", Color(0.55, 0.60, 0.65) if done else Color.WHITE)
		cb.add_theme_stylebox_override("normal", _make_sb(Color(0.14, 0.14, 0.18), 10))
		var idx: int = i
		cb.pressed.connect(func() -> void:
			if pm != null:
				var arr: Array = pm.save_sys.data.get("reminders", [])
				if idx < arr.size():
					arr[idx]["done"] = not bool(arr[idx].get("done", false))
					pm.save_sys.data["reminders"] = arr
					pm.save_sys.save_state()
					_open_app("reminders")
		)
		row.add_child(cb)

		var del_b := Button.new()
		del_b.text = "✕"
		del_b.custom_minimum_size = Vector2(28, 30)
		del_b.focus_mode = Control.FOCUS_NONE
		del_b.add_theme_stylebox_override("normal", _make_sb(Color(0.32, 0.12, 0.14), 8))
		del_b.pressed.connect(func() -> void:
			if pm != null:
				var arr: Array = pm.save_sys.data.get("reminders", [])
				if idx < arr.size():
					arr.remove_at(idx)
					pm.save_sys.data["reminders"] = arr
					pm.save_sys.save_state()
					_open_app("reminders")
		)
		row.add_child(del_b)
		vb.add_child(row)

	var input := LineEdit.new()
	input.placeholder_text = "Новое напоминание..."
	input.position = Vector2(12, PHONE_H - 134)
	input.size = Vector2(PHONE_W - 102, 34)
	input.add_theme_font_size_override("font_size", 11)
	_app_container.add_child(input)

	var add_b := Button.new()
	add_b.text = "+"
	add_b.position = Vector2(PHONE_W - 84, PHONE_H - 134)
	add_b.size = Vector2(56, 34)
	add_b.focus_mode = Control.FOCUS_NONE
	add_b.add_theme_stylebox_override("normal", _make_sb(Color(0.96, 0.56, 0.14), 10))
	add_b.pressed.connect(func() -> void:
		var t: String = input.text.strip_edges()
		if t != "" and pm != null:
			var arr: Array = pm.save_sys.data.get("reminders", [])
			arr.append({"text": t, "done": false})
			pm.save_sys.data["reminders"] = arr
			pm.save_sys.save_state()
			_open_app("reminders")
	)
	_app_container.add_child(add_b)

func _build_contacts_app() -> void:
	_make_app_header("Контакты", _go_home, Color(0.10, 0.10, 0.12))
	var list := [
		["Ширли", "+1 (212) 555-0142", "shirley"],
		["Дэвид", "+1 (212) 555-0198", "david"],
		["NYC News", "+1 (212) 555-0100", "nyc"],
		["Ford Service NYC", "+1 (212) 555-0177", ""],
		["Служба 911", "911", ""],
	]
	for i in range(list.size()):
		var c: Array = list[i]
		var card := PanelContainer.new()
		card.position = Vector2(12, 78 + float(i) * 72)
		card.size = Vector2(PHONE_W - 40, 62)
		card.add_theme_stylebox_override("panel", _make_sb(Color(0.13, 0.14, 0.18), 14))
		_app_container.add_child(card)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		card.add_child(hb)
		var info := Label.new()
		info.text = "  %s\n  %s" % [String(c[0]), String(c[1])]
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_font_size_override("font_size", 10)
		info.add_theme_color_override("font_color", Color.WHITE)
		hb.add_child(info)
		var call_b := Button.new()
		call_b.text = "📞"
		call_b.custom_minimum_size = Vector2(36, 36)
		call_b.focus_mode = Control.FOCUS_NONE
		call_b.add_theme_stylebox_override("normal", _make_sb(Color(0.20, 0.78, 0.35), 18))
		var num_s: String = String(c[1])
		call_b.pressed.connect(func() -> void:
			_dial_num = num_s
			_open_app("phone")
		)
		hb.add_child(call_b)
		if String(c[2]) != "":
			var tg_b := Button.new()
			tg_b.text = "✈"
			tg_b.custom_minimum_size = Vector2(36, 36)
			tg_b.focus_mode = Control.FOCUS_NONE
			tg_b.add_theme_stylebox_override("normal", _make_sb(Color(0.16, 0.62, 0.92), 18))
			var cid: String = String(c[2])
			tg_b.pressed.connect(func() -> void:
				_open_chat_id = cid
				_open_app("telegram")
			)
			hb.add_child(tg_b)

func _build_appstore_app() -> void:
	_make_app_header("App Store", _go_home, Color(0.08, 0.12, 0.20))
	var pm := get_node_or_null("/root/PhoneManager")
	var catalog := [
		["wallet", "Wallet", "Карты и баланс NYC", Color(0.18, 0.18, 0.22)],
		["health", "Здоровье", "Шагомер и дистанция", Color(0.94, 0.20, 0.36)],
		["compass", "Компас", "Азимут и координаты", Color(0.22, 0.22, 0.26)],
		["voicememos", "Диктофон", "Голосовые заметки", Color(0.88, 0.16, 0.24)],
		["files", "Файлы", "Фото и сохранения", Color(0.18, 0.56, 0.94)],
	]
	for i in range(catalog.size()):
		var it: Array = catalog[i]
		var aid: String = String(it[0])
		var inst: bool = true if pm == null else pm.is_app_installed(aid)
		var card := PanelContainer.new()
		card.position = Vector2(12, 78 + float(i) * 74)
		card.size = Vector2(PHONE_W - 40, 64)
		card.add_theme_stylebox_override("panel", _make_sb(Color(0.12, 0.14, 0.20), 14))
		_app_container.add_child(card)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		card.add_child(hb)
		var badge := Label.new()
		badge.text = "  %s\n  %s" % [String(it[1]), String(it[2])]
		badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		badge.add_theme_font_size_override("font_size", 10)
		badge.add_theme_color_override("font_color", Color.WHITE)
		hb.add_child(badge)
		var act := Button.new()
		act.text = "Удалить" if inst else "Скачать"
		act.custom_minimum_size = Vector2(68, 30)
		act.focus_mode = Control.FOCUS_NONE
		act.add_theme_font_size_override("font_size", 10)
		act.add_theme_stylebox_override("normal", _make_sb(Color(0.26, 0.28, 0.34) if inst else Color(0.10, 0.50, 0.96), 14))
		act.pressed.connect(func() -> void:
			if pm != null:
				pm.toggle_app_installed(aid)
				_open_app("appstore")
		)
		hb.add_child(act)

func _build_wallet_app() -> void:
	_make_app_header("Wallet", _go_home, Color(0.06, 0.06, 0.08))
	var pm := get_node_or_null("/root/PhoneManager")
	var card := PanelContainer.new()
	card.position = Vector2(14, 80)
	card.size = Vector2(PHONE_W - 44, 128)
	card.add_theme_stylebox_override("panel", _make_sb(Color(0.11, 0.14, 0.22), 18, Color(0.45, 0.72, 1.0, 0.35), 1))
	_app_container.add_child(card)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)
	var title := Label.new()
	title.text = "  NYC BLACK CARD"
	title.add_theme_font_size_override("font_size", 11)
	title.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0))
	vb.add_child(title)
	var bal := Label.new()
	bal.text = "  $ %d" % GameSettings.money
	bal.add_theme_font_size_override("font_size", 28)
	bal.add_theme_color_override("font_color", Color(0.35, 0.95, 0.55))
	vb.add_child(bal)
	var num := Label.new()
	num.text = "  ••••  ••••  ••••  4829"
	num.add_theme_font_size_override("font_size", 12)
	num.add_theme_color_override("font_color", Color(0.82, 0.86, 0.94))
	vb.add_child(num)

	var b_add := Button.new()
	b_add.text = "+ $250"
	b_add.position = Vector2(14, 222)
	b_add.size = Vector2((PHONE_W - 52) * 0.5, 34)
	b_add.focus_mode = Control.FOCUS_NONE
	b_add.add_theme_stylebox_override("normal", _make_sb(Color(0.18, 0.68, 0.36), 12))
	b_add.pressed.connect(func() -> void:
		GameSettings.money += 250
		if pm != null:
			pm.record_wallet_tx("Пополнение", 250)
		_open_app("wallet")
	)
	_app_container.add_child(b_add)

	var b_sub := Button.new()
	b_sub.text = "- $100"
	b_sub.position = Vector2(20 + (PHONE_W - 52) * 0.5, 222)
	b_sub.size = Vector2((PHONE_W - 52) * 0.5, 34)
	b_sub.focus_mode = Control.FOCUS_NONE
	b_sub.add_theme_stylebox_override("normal", _make_sb(Color(0.68, 0.22, 0.24), 12))
	b_sub.pressed.connect(func() -> void:
		if GameSettings.money >= 100:
			GameSettings.money -= 100
			if pm != null:
				pm.record_wallet_tx("Покупка", -100)
			_open_app("wallet")
	)
	_app_container.add_child(b_sub)

	var scroll := ScrollContainer.new()
	scroll.position = Vector2(14, 268)
	scroll.size = Vector2(PHONE_W - 44, PHONE_H - 310)
	_app_container.add_child(scroll)
	var hvb := VBoxContainer.new()
	hvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hvb.add_theme_constant_override("separation", 6)
	scroll.add_child(hvb)
	var hist: Array = pm.save_sys.data.get("wallet_history", []) if pm != null else []
	for tx in hist:
		var amt: int = int(tx.get("amount", 0))
		var tl := Label.new()
		tl.text = "%s • %s   %s$%d" % [String(tx.get("label", "")), String(tx.get("time", "")), "+" if amt >= 0 else "-", abs(amt)]
		tl.add_theme_font_size_override("font_size", 10)
		tl.add_theme_color_override("font_color", Color(0.42, 0.92, 0.56) if amt >= 0 else Color(0.95, 0.45, 0.45))
		hvb.add_child(tl)

func _build_health_app() -> void:
	_make_app_header("Здоровье", _go_home, Color(0.10, 0.06, 0.08))
	var pm := get_node_or_null("/root/PhoneManager")
	var steps: int = pm.get_steps() if pm != null else 0
	var dist_m: float = pm.get_distance_m() if pm != null else 0.0
	var kcal: int = int(round(float(steps) * 0.04))

	var card := PanelContainer.new()
	card.position = Vector2(14, 82)
	card.size = Vector2(PHONE_W - 44, 150)
	card.add_theme_stylebox_override("panel", _make_sb(Color(0.16, 0.10, 0.14), 18))
	_app_container.add_child(card)
	_health_lbl_steps = Label.new()
	_health_lbl_steps.text = "  ❤ Активность сегодня\n\n  Шаги: %d\n  Дистанция: %.1f м\n  Калории: ~%d ккал" % [steps, dist_m, kcal]
	_health_lbl_steps.add_theme_font_size_override("font_size", 13)
	_health_lbl_steps.add_theme_color_override("font_color", Color.WHITE)
	card.add_child(_health_lbl_steps)

	var note := Label.new()
	note.text = "Данные обновляются автоматически во время ходьбы и бега Джейсона по миру."
	note.position = Vector2(16, 250)
	note.size = Vector2(PHONE_W - 48, 60)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 11)
	note.add_theme_color_override("font_color", Color(0.75, 0.78, 0.85))
	_app_container.add_child(note)

func _build_compass_app() -> void:
	_make_app_header("Компас", _go_home, Color(0.06, 0.06, 0.08))
	_compass_lbl_deg = Label.new()
	_compass_lbl_deg.position = Vector2(16, 130)
	_compass_lbl_deg.size = Vector2(PHONE_W - 48, 120)
	_compass_lbl_deg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compass_lbl_deg.add_theme_font_size_override("font_size", 36)
	_compass_lbl_deg.add_theme_color_override("font_color", Color.WHITE)
	_app_container.add_child(_compass_lbl_deg)

	_compass_lbl_pos = Label.new()
	_compass_lbl_pos.position = Vector2(16, 270)
	_compass_lbl_pos.size = Vector2(PHONE_W - 48, 80)
	_compass_lbl_pos.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compass_lbl_pos.add_theme_font_size_override("font_size", 12)
	_compass_lbl_pos.add_theme_color_override("font_color", Color(0.75, 0.80, 0.90))
	_app_container.add_child(_compass_lbl_pos)
	_refresh_compass_labels()

func _refresh_compass_labels() -> void:
	if _compass_lbl_deg == null or not is_instance_valid(_compass_lbl_deg):
		return
	var sc := get_tree().current_scene
	if sc == null:
		return
	var j := sc.find_child("Jason", true, false)
	if j is Node3D:
		var yaw_deg: float = fposmod(-rad_to_deg((j as Node3D).rotation.y), 360.0)
		var dirs := ["С", "СВ", "В", "ЮВ", "Ю", "ЮЗ", "З", "СЗ"]
		var d_idx: int = int(round(yaw_deg / 45.0)) % 8
		_compass_lbl_deg.text = "%d° %s" % [int(round(yaw_deg)), dirs[d_idx]]
		var p: Vector3 = (j as Node3D).global_position
		if _compass_lbl_pos != null:
			_compass_lbl_pos.text = "X: %.1f м   Z: %.1f м\nВысота: %.1f м" % [p.x, p.z, p.y]
	else:
		_compass_lbl_deg.text = "0° С"
		if _compass_lbl_pos != null:
			_compass_lbl_pos.text = "Нью-Йорк"

func _build_voicememos_app() -> void:
	_make_app_header("Диктофон", _go_home, Color(0.08, 0.06, 0.07))
	var pm := get_node_or_null("/root/PhoneManager")
	_memo_lbl_timer = Label.new()
	_memo_lbl_timer.text = "00:00" if not _memo_recording else "● Запись..."
	_memo_lbl_timer.position = Vector2(16, 86)
	_memo_lbl_timer.size = Vector2(PHONE_W - 48, 40)
	_memo_lbl_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_memo_lbl_timer.add_theme_font_size_override("font_size", 24)
	_memo_lbl_timer.add_theme_color_override("font_color", Color(0.95, 0.25, 0.30) if _memo_recording else Color.WHITE)
	_app_container.add_child(_memo_lbl_timer)

	var rec_b := Button.new()
	rec_b.text = "■ Стоп" if _memo_recording else "● Запись"
	rec_b.position = Vector2((PHONE_W - 16) * 0.5 - 54, 134)
	rec_b.size = Vector2(108, 38)
	rec_b.focus_mode = Control.FOCUS_NONE
	rec_b.add_theme_stylebox_override("normal", _make_sb(Color(0.88, 0.16, 0.24), 19))
	rec_b.pressed.connect(func() -> void:
		if not _memo_recording:
			_memo_recording = true
			_memo_timer = 0.0
		else:
			_memo_recording = false
			if pm != null:
				var arr: Array = pm.save_sys.data.get("voice_memos", [])
				var secs: int = maxi(1, int(round(_memo_timer)))
				arr.push_front({"title": "Заметка #%d" % (arr.size() + 1), "dur": "00:%02d" % mini(59, secs), "time": GameSettings.get_time_string()})
				pm.save_sys.data["voice_memos"] = arr
				pm.save_sys.save_state()
		_open_app("voicememos")
	)
	_app_container.add_child(rec_b)

	var scroll := ScrollContainer.new()
	scroll.position = Vector2(12, 186)
	scroll.size = Vector2(PHONE_W - 40, PHONE_H - 230)
	_app_container.add_child(scroll)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	scroll.add_child(vb)

	var memos: Array = pm.save_sys.data.get("voice_memos", []) if pm != null else []
	for i in range(memos.size()):
		var m: Dictionary = memos[i]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _make_sb(Color(0.14, 0.14, 0.18), 10))
		var lbl := Label.new()
		lbl.text = "  🎙 %s  •  %s  (%s)" % [String(m.get("title", "Запись")), String(m.get("dur", "00:05")), String(m.get("time", ""))]
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color.WHITE)
		card.add_child(lbl)
		vb.add_child(card)

func _build_files_app() -> void:
	_make_app_header("Файлы", _go_home, Color(0.08, 0.10, 0.14))
	var photo_cnt: int = 0
	var dir := DirAccess.open("user://nyc_photos")
	if dir != null:
		dir.list_dir_begin()
		var fn := dir.get_next()
		while fn != "":
			if not dir.current_is_dir() and fn.ends_with(".png"):
				photo_cnt += 1
			fn = dir.get_next()
		dir.list_dir_end()
	var has_save: bool = FileAccess.file_exists("user://nyc_phone_state.json")
	var items := [
		["📁", "nyc_photos (%d фото)" % photo_cnt, "photos"],
		["📄", "nyc_phone_state.json (%s)" % ("OK" if has_save else "Новый"), ""],
		["🎵", "NYC Radio (5 треков)", "music"],
		["🗺", "Карта полигона NYC", "maps"],
	]
	for i in range(items.size()):
		var it: Array = items[i]
		var btn := Button.new()
		btn.position = Vector2(12, 80 + float(i) * 66)
		btn.size = Vector2(PHONE_W - 40, 56)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.focus_mode = Control.FOCUS_NONE
		btn.text = "  %s  %s" % [String(it[0]), String(it[1])]
		btn.add_theme_font_size_override("font_size", 11)
		btn.add_theme_color_override("font_color", Color.WHITE)
		btn.add_theme_stylebox_override("normal", _make_sb(Color(0.14, 0.16, 0.22), 14))
		var target_app: String = String(it[2])
		btn.pressed.connect(func() -> void:
			if target_app != "":
				_open_app(target_app)
		)
		_app_container.add_child(btn)
