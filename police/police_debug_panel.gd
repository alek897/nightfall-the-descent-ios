extends CanvasLayer
class_name PoliceDebugPanel

## Compact, Safe-Area-aware debug panel for testing the police system on iPhone:
## - Positioned cleanly so it never overlaps the minimap or top-left buttons
## - Give 0..5 Wanted stars
## - Spawn a cop in front of the player
## - Play any animation clip on the active cop
## - Toggle vision cone debug mesh & show live AI state.

signal stars_requested(level: int)
signal spawn_cop_requested()
signal play_anim_requested(clip_name: String)
signal toggle_vision_cone_requested(enabled: bool)

var _panel: PanelContainer = null
var _state_lbl: Label = null
var _toggle_btn: Button = null
var _cone_on: bool = false

func _ready() -> void:
	layer = 40
	var sx := _safe_x()

	_toggle_btn = Button.new()
	_toggle_btn.text = "🚔 DBG"
	_toggle_btn.position = Vector2(sx + 136, 46)
	_toggle_btn.size = Vector2(72, 28)
	_toggle_btn.focus_mode = Control.FOCUS_NONE
	_toggle_btn.add_theme_font_size_override("font_size", 10)
	_toggle_btn.pressed.connect(func() -> void:
		if _panel != null:
			_panel.visible = not _panel.visible
	)
	add_child(_toggle_btn)

	_panel = PanelContainer.new()
	_panel.position = Vector2(sx, 82)
	_panel.custom_minimum_size = Vector2(216, 185)
	_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.12, 0.88)
	sb.border_color = Color(0.32, 0.62, 1.0, 0.6)
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.corner_radius_top_left = 10
	sb.corner_radius_top_right = 10
	sb.corner_radius_bottom_left = 10
	sb.corner_radius_bottom_right = 10
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	_panel.add_child(vb)

	var hdr := Label.new()
	hdr.text = "POLICE DEBUG"
	hdr.add_theme_font_size_override("font_size", 10)
	hdr.add_theme_color_override("font_color", Color(0.55, 0.80, 1.0))
	vb.add_child(hdr)

	var s_row := HBoxContainer.new()
	s_row.add_theme_constant_override("separation", 2)
	for lvl in range(6):
		var b := Button.new()
		b.text = "★" + str(lvl)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 10)
		var l_val := lvl
		b.pressed.connect(func() -> void: emit_signal("stars_requested", l_val))
		s_row.add_child(b)
	vb.add_child(s_row)

	var sp_b := Button.new()
	sp_b.text = "+ Заспавнить копа"
	sp_b.focus_mode = Control.FOCUS_NONE
	sp_b.add_theme_font_size_override("font_size", 10)
	sp_b.pressed.connect(func() -> void: emit_signal("spawn_cop_requested"))
	vb.add_child(sp_b)

	var cone_b := Button.new()
	cone_b.text = "Конус зрения: ВЫКЛ"
	cone_b.focus_mode = Control.FOCUS_NONE
	cone_b.add_theme_font_size_override("font_size", 10)
	cone_b.pressed.connect(func() -> void:
		_cone_on = not _cone_on
		cone_b.text = "Конус зрения: " + ("ВКЛ" if _cone_on else "ВЫКЛ")
		emit_signal("toggle_vision_cone_requested", _cone_on)
	)
	vb.add_child(cone_b)

	var anim_opt := OptionButton.new()
	anim_opt.add_theme_font_size_override("font_size", 10)
	for cn in ["walk", "pistol_walk", "pistol_strafe", "pistol_idle", "aim", "holster", "run", "shooting", "boxing_1", "boxing_2", "boxing_4", "jump", "dying", "fallen_idle"]:
		anim_opt.add_item(cn)
	vb.add_child(anim_opt)

	var play_b := Button.new()
	play_b.text = "▶ Проиграть анимацию"
	play_b.focus_mode = Control.FOCUS_NONE
	play_b.add_theme_font_size_override("font_size", 10)
	play_b.pressed.connect(func() -> void:
		var nm := anim_opt.get_item_text(anim_opt.selected)
		emit_signal("play_anim_requested", nm)
	)
	vb.add_child(play_b)

	_state_lbl = Label.new()
	_state_lbl.text = "Живых: 0 | Машин: 0"
	_state_lbl.add_theme_font_size_override("font_size", 10)
	_state_lbl.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98))
	vb.add_child(_state_lbl)

func set_state_text(txt: String) -> void:
	if _state_lbl != null:
		_state_lbl.text = txt

func _safe_x() -> float:
	var s := DisplayServer.get_display_safe_area()
	if s.size.x > 0 and s.position.x > 0:
		return clampf(float(s.position.x) * 0.4 + 12.0, 20.0, 52.0)
	return 14.0
