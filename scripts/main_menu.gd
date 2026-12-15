extends Control

var _team_ct_btn: Button
var _team_t_btn: Button
var _sens_lbl: Label

func _ready() -> void:
	_build_lobby()
	_refresh_team_buttons()

func _build_lobby() -> void:
	# Background artwork (CS2/SO2 avatar)
	var bg := TextureRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists("res://assets/icons/avatar_cs2.jpg"):
		bg.texture = load("res://assets/icons/avatar_cs2.jpg") as Texture2D
	add_child(bg)

	# Dark left gradient scrim
	var scrim := ColorRect.new()
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.06, 0.08, 0.12, 0.72)
	add_child(scrim)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 68)
	margin.add_theme_constant_override("margin_top", 44)
	margin.add_theme_constant_override("margin_right", 68)
	margin.add_theme_constant_override("margin_bottom", 44)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	margin.add_child(vbox)

	# Title
	var title := Label.new()
	title.text = "COUNTERSTAND 2"
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", Color(1.0, 0.82, 0.25))
	vbox.add_child(title)

	var sub := Label.new()
	sub.text = "CS2 × STANDOFF 2 • ОФФЛАЙН С БОТАМИ • SANDYARDS"
	sub.add_theme_font_size_override("font_size", 18)
	sub.add_theme_color_override("font_color", Color(0.78, 0.85, 0.95))
	vbox.add_child(sub)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 14)
	vbox.add_child(spacer)

	# Team Selection
	var team_lbl := Label.new()
	team_lbl.text = "ВЫБЕРИ КОМАНДУ:"
	team_lbl.add_theme_font_size_override("font_size", 18)
	team_lbl.add_theme_color_override("font_color", Color(0.88, 0.90, 0.94))
	vbox.add_child(team_lbl)

	var team_hb := HBoxContainer.new()
	team_hb.add_theme_constant_override("separation", 14)
	vbox.add_child(team_hb)

	_team_ct_btn = Button.new()
	_team_ct_btn.text = "СПЕЦНАЗ (CT)"
	_team_ct_btn.custom_minimum_size = Vector2(210, 52)
	_team_ct_btn.pressed.connect(func():
		GameState.player_team = "CT"
		_refresh_team_buttons()
	)
	team_hb.add_child(_team_ct_btn)

	_team_t_btn = Button.new()
	_team_t_btn.text = "ТЕРРОРИСТЫ (T)"
	_team_t_btn.custom_minimum_size = Vector2(210, 52)
	_team_t_btn.pressed.connect(func():
		GameState.player_team = "T"
		_refresh_team_buttons()
	)
	team_hb.add_child(_team_t_btn)

	# Sensitivity
	var sens_hb := HBoxContainer.new()
	sens_hb.add_theme_constant_override("separation", 14)
	vbox.add_child(sens_hb)

	_sens_lbl = Label.new()
	_sens_lbl.text = "ЧУВСТВИТЕЛЬНОСТЬ: %.2f" % GameState.look_sensitivity
	_sens_lbl.add_theme_font_size_override("font_size", 18)
	sens_hb.add_child(_sens_lbl)

	var slider := HSlider.new()
	slider.min_value = 0.08
	slider.max_value = 0.60
	slider.step = 0.02
	slider.value = GameState.look_sensitivity
	slider.custom_minimum_size = Vector2(220, 28)
	slider.value_changed.connect(func(v: float):
		GameState.look_sensitivity = v
		_sens_lbl.text = "ЧУВСТВИТЕЛЬНОСТЬ: %.2f" % v
	)
	sens_hb.add_child(slider)

	var spacer2 := Control.new()
	spacer2.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer2)

	# Play Button
	var play_btn := Button.new()
	play_btn.text = "ИГРАТЬ — SANDYARDS (БОЙ С БОТАМИ)"
	play_btn.custom_minimum_size = Vector2(434, 66)
	play_btn.add_theme_font_size_override("font_size", 22)
	var sb_play := StyleBoxFlat.new()
	sb_play.bg_color = Color(0.95, 0.56, 0.12, 0.96)
	sb_play.set_corner_radius_all(6)
	play_btn.add_theme_stylebox_override("normal", sb_play)
	play_btn.add_theme_color_override("font_color", Color(0.06, 0.07, 0.09))
	play_btn.pressed.connect(func():
		get_tree().change_scene_to_file("res://scenes/SandYards.tscn")
	)
	vbox.add_child(play_btn)

func _refresh_team_buttons() -> void:
	var is_ct: bool = GameState.player_team == "CT"
	_team_ct_btn.modulate = Color(0.45, 0.78, 1.0) if is_ct else Color(0.65, 0.65, 0.70)
	_team_t_btn.modulate = Color(1.0, 0.72, 0.30) if not is_ct else Color(0.65, 0.65, 0.70)
