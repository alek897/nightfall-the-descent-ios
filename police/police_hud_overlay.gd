extends CanvasLayer
class_name PoliceHUDOverlay

## Safe-Area-aware police HUD overlay:
## - Top-right 1..5 Wanted stars positioned cleanly below money/time HUD
## - Surrender button at 1-2 stars (does not overlap gameplay touch controls)
## - Busted ("АРЕСТОВАН") / Wasted ("ПОГИБ") banner card
## - Bottom subtitle bar wired to VoiceManager (Stage 7)

var _stars_lbl: Label = null
var _surrender_btn: Button = null
var _banner: PanelContainer = null
var _banner_title: Label = null
var _banner_sub: Label = null
var _subtitle_panel: PanelContainer = null
var _subtitle_lbl: Label = null
var _blink_t: float = 0.0
var _cur_stars: int = 0
var _cur_searching: bool = false
var _player_hooked: bool = false

func _ready() -> void:
	layer = 32
	var sx := _safe_x()
	var sb_bottom := _safe_bottom()

	_stars_lbl = Label.new()
	_stars_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_stars_lbl.offset_left = -(sx + 170)
	_stars_lbl.offset_right = -sx
	_stars_lbl.offset_top = 84
	_stars_lbl.offset_bottom = 112
	_stars_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_stars_lbl.add_theme_font_size_override("font_size", 20)
	_stars_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.22))
	_stars_lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_stars_lbl.add_theme_constant_override("outline_size", 4)
	_stars_lbl.visible = false
	add_child(_stars_lbl)

	_surrender_btn = Button.new()
	_surrender_btn.text = "СДАТЬСЯ"
	_surrender_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_surrender_btn.offset_left = -(sx + 120)
	_surrender_btn.offset_right = -sx
	_surrender_btn.offset_top = 116
	_surrender_btn.offset_bottom = 148
	_surrender_btn.focus_mode = Control.FOCUS_NONE
	_surrender_btn.add_theme_font_size_override("font_size", 11)
	_surrender_btn.visible = false
	_surrender_btn.pressed.connect(func() -> void:
		var ws := get_node_or_null("/root/WantedSystem")
		if ws != null:
			ws.surrender()
	)
	add_child(_surrender_btn)

	_banner = PanelContainer.new()
	_banner.set_anchors_preset(Control.PRESET_CENTER)
	_banner.custom_minimum_size = Vector2(300, 110)
	_banner.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.05, 0.09, 0.90)
	sb.corner_radius_top_left = 14
	sb.corner_radius_top_right = 14
	sb.corner_radius_bottom_left = 14
	sb.corner_radius_bottom_right = 14
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	_banner.add_theme_stylebox_override("panel", sb)
	add_child(_banner)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 6)
	_banner.add_child(vb)

	_banner_title = Label.new()
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_title.add_theme_font_size_override("font_size", 24)
	vb.add_child(_banner_title)

	_banner_sub = Label.new()
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.add_theme_font_size_override("font_size", 12)
	_banner_sub.add_theme_color_override("font_color", Color(0.88, 0.90, 0.95))
	vb.add_child(_banner_sub)

	# Bottom subtitle bar (Safe Area aware)
	_subtitle_panel = PanelContainer.new()
	_subtitle_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_subtitle_panel.offset_left = -280
	_subtitle_panel.offset_right = 280
	_subtitle_panel.offset_top = -(sb_bottom + 52)
	_subtitle_panel.offset_bottom = -sb_bottom
	_subtitle_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle_panel.visible = false
	var sub_sb := StyleBoxFlat.new()
	sub_sb.bg_color = Color(0.03, 0.04, 0.07, 0.78)
	sub_sb.corner_radius_top_left = 10
	sub_sb.corner_radius_top_right = 10
	sub_sb.corner_radius_bottom_left = 10
	sub_sb.corner_radius_bottom_right = 10
	sub_sb.content_margin_left = 14
	sub_sb.content_margin_right = 14
	sub_sb.content_margin_top = 6
	sub_sb.content_margin_bottom = 6
	_subtitle_panel.add_theme_stylebox_override("panel", sub_sb)
	add_child(_subtitle_panel)

	_subtitle_lbl = Label.new()
	_subtitle_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_subtitle_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_lbl.add_theme_font_size_override("font_size", 13)
	_subtitle_lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0))
	_subtitle_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle_panel.add_child(_subtitle_lbl)

	var ws := get_node_or_null("/root/WantedSystem")
	if ws != null:
		ws.stars_changed.connect(_on_stars_changed)
		ws.arrest_triggered.connect(_on_arrested)

	var vm := get_node_or_null("/root/VoiceManager")
	if vm != null:
		vm.subtitle_requested.connect(_on_subtitle_requested)
		vm.subtitle_cleared.connect(_on_subtitle_cleared)

func _on_stars_changed(s: int, searching: bool) -> void:
	_cur_stars = s
	_cur_searching = searching
	if _stars_lbl != null:
		_stars_lbl.visible = (s > 0)
		var filled := ""
		for i in range(5):
			filled += "★" if i < s else "☆"
		_stars_lbl.text = filled
	if _surrender_btn != null:
		_surrender_btn.visible = (s == 1 or s == 2)

func _on_arrested(fine: int) -> void:
	show_banner("АРЕСТОВАН", "Штраф: $%d • Оружие изъято" % fine, Color(0.32, 0.68, 1.0))

func show_wasted() -> void:
	show_banner("ПОГИБ", "Розыск сброшен • Вы у больницы", Color(0.96, 0.24, 0.24))
	var ws := get_node_or_null("/root/WantedSystem")
	if ws != null and ws.has_method("report_player_wasted"):
		ws.report_player_wasted()

func show_banner(title: String, sub: String, col: Color) -> void:
	if _banner == null:
		return
	_banner_title.text = title
	_banner_title.add_theme_color_override("font_color", col)
	_banner_sub.text = sub
	_banner.visible = true
	_banner.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_banner, "modulate:a", 1.0, 0.25)
	tw.tween_interval(2.6)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.45)
	tw.tween_callback(func() -> void: _banner.visible = false)

func _on_subtitle_requested(speaker: String, text: String, _duration_s: float) -> void:
	if _subtitle_panel == null or _subtitle_lbl == null:
		return
	_subtitle_lbl.text = "%s: %s" % [speaker, text]
	_subtitle_panel.visible = true

func _on_subtitle_cleared() -> void:
	if _subtitle_panel != null:
		_subtitle_panel.visible = false

func _process(delta: float) -> void:
	if not _player_hooked:
		var sc := get_tree().current_scene
		if sc != null:
			var j := sc.find_child("Jason", true, false)
			if j != null and j.has_signal("player_wasted"):
				j.connect("player_wasted", show_wasted)
				_player_hooked = true

	if _cur_stars > 0 and _cur_searching and _stars_lbl != null:
		_blink_t += delta * 5.0
		_stars_lbl.modulate.a = 0.35 + 0.65 * absf(sin(_blink_t))
	elif _stars_lbl != null:
		_stars_lbl.modulate.a = 1.0

func _safe_x() -> float:
	var s := DisplayServer.get_display_safe_area()
	if s.size.x > 0 and s.position.x > 0:
		return clampf(float(s.position.x) * 0.4 + 12.0, 20.0, 52.0)
	return 18.0

func _safe_bottom() -> float:
	var s := DisplayServer.get_display_safe_area()
	var win := DisplayServer.window_get_size()
	if s.size.y > 0 and win.y > 0:
		var inset := float(win.y - (s.position.y + s.size.y))
		if inset > 0.0:
			return clampf(inset * 0.4 + 14.0, 18.0, 44.0)
	return 18.0
