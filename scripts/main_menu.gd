extends Control

## Classic New York Crimes Main Menu — fast, clean, touch-friendly for iPhone 11.
## Uses MainMenu.tscn's original menu_bg.jpg backdrop and audio nodes,
## and always launches scenes through LoadingScreen.tscn.

const GTA_BLUE := Color(0.294, 0.639, 0.890, 1.0)
const BTN_BG := Color(0.06, 0.08, 0.12, 0.84)
const BTN_HOVER := Color(0.14, 0.24, 0.36, 0.94)

const MODES := [
	{"label": "ИГРАТЬ  —  ДОМ #1", "scene": "res://scenes/LivingRoom.tscn", "accent": Color(0.294, 0.639, 0.890)},
	{"label": "ДОМ SWEET  (ИНТЕРЬЕР HD)", "scene": "res://scenes/SweetHouse.tscn", "accent": Color(0.95, 0.65, 0.18)},
	{"label": "МАГАЗИН 24/7  (GTA 5)", "scene": "res://scenes/GtaStore.tscn", "accent": Color(0.28, 0.78, 0.44)},
	{"label": "ХЭЛЛОУИН × RE4  (ХОРРОР)", "scene": "res://scenes/HorrorVillage.tscn", "accent": Color(0.92, 0.22, 0.22)},
	{"label": "АВТО ПОЛИГОН  (FORD RAPTOR)", "scene": "res://scenes/TestPolygon.tscn", "accent": Color(0.36, 0.56, 0.95)},
	{"label": "NPC ПОЛИГОН  (M4A4)", "scene": "res://scenes/NpcPolygon.tscn", "accent": Color(0.62, 0.44, 0.92)},
]

@onready var bg_art: TextureRect = $BgRoot/BgArt
@onready var fade_overlay: ColorRect = $FadeOverlay
@onready var ambient_player: AudioStreamPlayer = $AmbientPlayer
@onready var sfx_select: AudioStreamPlayer = $SfxSelect
@onready var sfx_back: AudioStreamPlayer = $SfxBack
@onready var sfx_play: AudioStreamPlayer = $SfxPlay

var _settings_panel: PanelContainer = null
var _launching := false
var _bg_time := 0.0

func _ready() -> void:
	Engine.max_fps = 60
	Engine.time_scale = 1.0
	GameSettings.apply_all()

	if bg_art != null:
		bg_art.pivot_offset = Vector2(480, 270)
		if bg_art.texture == null and ResourceLoader.exists("res://assets/textures/menu_bg.jpg"):
			bg_art.texture = load("res://assets/textures/menu_bg.jpg")

	if ambient_player != null:
		if ambient_player.stream is AudioStreamMP3:
			(ambient_player.stream as AudioStreamMP3).loop = true
		if not ambient_player.playing:
			ambient_player.play()

	_build_classic_ui()
	_build_settings_panel()

	if fade_overlay != null:
		fade_overlay.color = Color(0, 0, 0, 0)

func _make_sb(bg: Color, border_col: Color = Color(0, 0, 0, 0), left_w: int = 0, radius: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	if left_w > 0:
		sb.border_color = border_col
		sb.border_width_left = left_w
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb

func _build_classic_ui() -> void:
	# Subtle left dark gradient so title & buttons stay crisp on menu_bg.jpg
	var scrim := ColorRect.new()
	scrim.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	scrim.offset_right = 460
	scrim.color = Color(0.02, 0.03, 0.05, 0.62)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scrim)

	var left_vb := VBoxContainer.new()
	left_vb.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left_vb.offset_left = 42
	left_vb.offset_right = 382
	left_vb.offset_top = 28
	left_vb.offset_bottom = -24
	left_vb.add_theme_constant_override("separation", 9)
	add_child(left_vb)

	var studio := Label.new()
	studio.text = "KINGSTAR GAMES  •  NYC EDITION"
	studio.add_theme_font_size_override("font_size", 11)
	studio.add_theme_color_override("font_color", GTA_BLUE)
	left_vb.add_child(studio)

	var title := Label.new()
	title.text = "NEW YORK CRIMES"
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color.WHITE)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	title.add_theme_constant_override("shadow_offset_y", 2)
	left_vb.add_child(title)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 6)
	left_vb.add_child(spacer)

	for m in MODES:
		var btn := Button.new()
		btn.text = String(m["label"])
		btn.custom_minimum_size = Vector2(0, 42)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.focus_mode = Control.FOCUS_NONE
		var ac: Color = m["accent"]
		btn.add_theme_font_size_override("font_size", 13)
		btn.add_theme_color_override("font_color", Color.WHITE)
		btn.add_theme_stylebox_override("normal", _make_sb(BTN_BG, ac, 4, 8))
		btn.add_theme_stylebox_override("hover", _make_sb(BTN_HOVER, ac, 5, 8))
		btn.add_theme_stylebox_override("pressed", _make_sb(ac.darkened(0.25), Color.WHITE, 5, 8))
		var target_scene: String = String(m["scene"])
		btn.pressed.connect(func() -> void:
			_launch_scene(target_scene)
		)
		left_vb.add_child(btn)

	var btn_settings := Button.new()
	btn_settings.text = "⚙  НАСТРОЙКИ"
	btn_settings.custom_minimum_size = Vector2(0, 38)
	btn_settings.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn_settings.focus_mode = Control.FOCUS_NONE
	btn_settings.add_theme_font_size_override("font_size", 12)
	btn_settings.add_theme_color_override("font_color", Color(0.86, 0.90, 0.95))
	btn_settings.add_theme_stylebox_override("normal", _make_sb(Color(0.08, 0.09, 0.11, 0.78), Color(0.6, 0.65, 0.72), 3, 8))
	btn_settings.add_theme_stylebox_override("hover", _make_sb(Color(0.16, 0.18, 0.22, 0.92), Color.WHITE, 4, 8))
	btn_settings.pressed.connect(func() -> void:
		if sfx_select != null:
			sfx_select.play()
		if _settings_panel != null:
			_settings_panel.visible = not _settings_panel.visible
	)
	left_vb.add_child(btn_settings)

	# Bottom-right version & balance badge
	var info := Label.new()
	info.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	info.offset_left = -260
	info.offset_right = -24
	info.offset_top = -40
	info.offset_bottom = -16
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	info.text = "Баланс: $%d   •   iPhone 11  60 FPS" % GameSettings.money
	info.add_theme_font_size_override("font_size", 11)
	info.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98, 0.85))
	info.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	add_child(info)

func _build_settings_panel() -> void:
	_settings_panel = PanelContainer.new()
	_settings_panel.visible = false
	_settings_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_settings_panel.offset_left = -360
	_settings_panel.offset_right = -40
	_settings_panel.offset_top = -150
	_settings_panel.offset_bottom = 150
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.09, 0.94)
	sb.border_color = GTA_BLUE
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.corner_radius_top_left = 12
	sb.corner_radius_top_right = 12
	sb.corner_radius_bottom_left = 12
	sb.corner_radius_bottom_right = 12
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	_settings_panel.add_theme_stylebox_override("panel", sb)
	add_child(_settings_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	_settings_panel.add_child(vb)

	var hdr := Label.new()
	hdr.text = "НАСТРОЙКИ"
	hdr.add_theme_font_size_override("font_size", 16)
	hdr.add_theme_color_override("font_color", GTA_BLUE)
	vb.add_child(hdr)

	var vol_lbl := Label.new()
	vol_lbl.text = "Громкость: %d%%" % int(round(GameSettings.master_volume * 100.0))
	vol_lbl.add_theme_font_size_override("font_size", 12)
	vb.add_child(vol_lbl)

	var vol_sl := HSlider.new()
	vol_sl.min_value = 0.0
	vol_sl.max_value = 1.0
	vol_sl.step = 0.05
	vol_sl.value = GameSettings.master_volume
	vol_sl.value_changed.connect(func(v: float) -> void:
		GameSettings.master_volume = v
		GameSettings.apply_volume(v)
		GameSettings.save_settings()
		vol_lbl.text = "Громкость: %d%%" % int(round(v * 100.0))
	)
	vb.add_child(vol_sl)

	var fps_btn := Button.new()
	fps_btn.text = "Лимит FPS: %d" % GameSettings.target_fps
	fps_btn.focus_mode = Control.FOCUS_NONE
	fps_btn.pressed.connect(func() -> void:
		GameSettings.target_fps = 30 if GameSettings.target_fps == 60 else 60
		GameSettings.apply_graphics()
		GameSettings.save_settings()
		fps_btn.text = "Лимит FPS: %d" % GameSettings.target_fps
	)
	vb.add_child(fps_btn)

	var shd_btn := Button.new()
	shd_btn.text = "Тени: %s" % ("ВКЛ" if GameSettings.shadows_enabled else "ВЫКЛ")
	shd_btn.focus_mode = Control.FOCUS_NONE
	shd_btn.pressed.connect(func() -> void:
		GameSettings.shadows_enabled = not GameSettings.shadows_enabled
		GameSettings.apply_graphics()
		GameSettings.save_settings()
		shd_btn.text = "Тени: %s" % ("ВКЛ" if GameSettings.shadows_enabled else "ВЫКЛ")
	)
	vb.add_child(shd_btn)

	var close_b := Button.new()
	close_b.text = "ЗАКРЫТЬ"
	close_b.focus_mode = Control.FOCUS_NONE
	close_b.pressed.connect(func() -> void:
		if sfx_back != null:
			sfx_back.play()
		_settings_panel.visible = false
	)
	vb.add_child(close_b)

func _launch_scene(scene_path: String) -> void:
	if _launching:
		return
	_launching = true
	GameSettings.next_scene_path = scene_path
	if sfx_play != null:
		sfx_play.play()
	if ambient_player != null:
		var tw_a := create_tween()
		tw_a.tween_property(ambient_player, "volume_db", -45.0, 0.35)
	if fade_overlay != null:
		var tw := create_tween()
		tw.tween_property(fade_overlay, "color:a", 1.0, 0.32)
		await tw.finished
	get_tree().change_scene_to_file("res://scenes/LoadingScreen.tscn")

func _process(delta: float) -> void:
	_bg_time += delta
	if bg_art != null:
		var sc := 1.03 + sin(_bg_time * 0.25) * 0.02
		bg_art.scale = Vector2(sc, sc)
