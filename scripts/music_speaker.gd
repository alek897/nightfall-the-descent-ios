class_name MusicSpeaker
extends Node3D

## High-end interactive Bluetooth / Studio Music Speaker
## Plays the user's 5 tracks through a dedicated DSP bus (deep bass EQ,
## punchy compressor, subtle room reverb, distance low-pass muffle,
## and live FFT spectrum analyzer driving real-time bass thump & LED glow).

const BUS_NAME := "MusicSpeaker"

const PLAYLIST := [
	{"path": "res://assets/audio/speaker/track_1.mp3", "title": "Hasman — Бывшая"},
	{"path": "res://assets/audio/speaker/track_2.mp3", "title": "badCurt, TIMPLUSH — Миллион Чувств"},
	{"path": "res://assets/audio/speaker/track_3.mp3", "title": "Lustova, Rostovskiy — По району"},
	{"path": "res://assets/audio/speaker/track_4.mp3", "title": "GAZIROVKA — Black"},
	{"path": "res://assets/audio/speaker/track_5.mp3", "title": "SKRIMER & NAIREX — Издеваешься"},
]

@export var speaker_scale := 0.42
@export var interact_distance := 3.2
@export var start_on := true
@export var base_volume_db := 5.0

var _is_on := false
var _track_idx := 0
var _player: AudioStreamPlayer3D = null
var _model_holder: Node3D = null
var _bass_light: OmniLight3D = null
var _led_ring: MeshInstance3D = null
var _led_mat: StandardMaterial3D = null

var _bus_idx := -1
var _spectrum: AudioEffectSpectrumAnalyzerInstance = null
var _lpf: AudioEffectLowPassFilter = null
var _bass_smooth := 0.0
var _mid_smooth := 0.0
var _target_player: Node3D = null

var _ui_layer: CanvasLayer = null
var _panel: PanelContainer = null
var _lbl_track: Label = null
var _btn_power: Button = null

func _ready() -> void:
	_ensure_audio_bus()
	_build_speaker_model()
	_build_collision()
	_build_audio_player()
	_build_controls_ui()
	if start_on:
		set_power(true)

func set_target_player(p: Node3D) -> void:
	_target_player = p

func _ensure_audio_bus() -> void:
	_bus_idx = AudioServer.get_bus_index(BUS_NAME)
	if _bus_idx == -1:
		_bus_idx = AudioServer.bus_count
		AudioServer.add_bus(_bus_idx)
		AudioServer.set_bus_name(_bus_idx, BUS_NAME)
		AudioServer.set_bus_send(_bus_idx, "Master")

		# 1. Punchy Hi-Fi Speaker EQ (deep sub-bass + crisp highs)
		var eq := AudioEffectEQ6.new()
		eq.set_band_gain_db(0, 6.5)   # 32 Hz sub-bass
		eq.set_band_gain_db(1, 5.2)   # 100 Hz mid-bass kick
		eq.set_band_gain_db(2, 0.8)   # 320 Hz warmth
		eq.set_band_gain_db(3, 0.0)   # 1000 Hz vocals
		eq.set_band_gain_db(4, 2.0)   # 3200 Hz presence
		eq.set_band_gain_db(5, 3.0)   # 10000 Hz air/clarity
		AudioServer.add_bus_effect(_bus_idx, eq)

		# 2. Distance-driven room/wall low-pass filter
		var lpf := AudioEffectLowPassFilter.new()
		lpf.cutoff_hz = 19500.0
		lpf.resonance = 0.65
		AudioServer.add_bus_effect(_bus_idx, lpf)

		# 3. Subtle living-room acoustic reverb
		var rev := AudioEffectReverb.new()
		rev.room_size = 0.34
		rev.damping = 0.55
		rev.spread = 0.85
		rev.wet = 0.14
		rev.dry = 0.92
		AudioServer.add_bus_effect(_bus_idx, rev)

		# 4. Tight compressor so bass hits hard without clipping
		var comp := AudioEffectCompressor.new()
		comp.threshold = -14.0
		comp.ratio = 3.2
		comp.attack_us = 18.0
		comp.release_ms = 140.0
		comp.gain = 2.5
		AudioServer.add_bus_effect(_bus_idx, comp)

		# 5. Real-time FFT spectrum analyzer for bass thump & LEDs
		var spec := AudioEffectSpectrumAnalyzer.new()
		spec.buffer_length = 0.12
		spec.fft_size = AudioEffectSpectrumAnalyzer.FFT_SIZE_1024
		AudioServer.add_bus_effect(_bus_idx, spec)

	# Grab effect references (works across scene reloads!)
	var fx_count: int = AudioServer.get_bus_effect_count(_bus_idx)
	for i in range(fx_count):
		var fx: AudioEffect = AudioServer.get_bus_effect(_bus_idx, i)
		if fx is AudioEffectLowPassFilter:
			_lpf = fx as AudioEffectLowPassFilter
		elif fx is AudioEffectSpectrumAnalyzer:
			_spectrum = AudioServer.get_bus_effect_instance(_bus_idx, i) as AudioEffectSpectrumAnalyzerInstance

func _build_speaker_model() -> void:
	_model_holder = Node3D.new()
	_model_holder.name = "SpeakerCabinet"
	add_child(_model_holder)

	var model_path := "res://assets/models/speaker.glb"
	if ResourceLoader.exists(model_path):
		var sc := load(model_path) as PackedScene
		if sc != null:
			var inst := sc.instantiate() as Node3D
			# speaker.glb has cones facing +Y and woofer at -X / tweeter at +X.
			# Right-handed basis maps: raw +X (tweeter) -> +Y (up), raw +Y (cones) -> +Z (forward), raw +Z (width) -> +X (right).
			var rot_basis := Basis(Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0))
			inst.transform = Transform3D(rot_basis * speaker_scale, Vector3(0.0, 1.0 * speaker_scale, 0.0))
			_model_holder.add_child(inst)

	# Sleek bass LED accent strip on the front bottom edge
	_led_ring = MeshInstance3D.new()
	var strip := BoxMesh.new()
	strip.size = Vector3(0.42 * (speaker_scale / 0.42), 0.018, 0.018)
	_led_mat = StandardMaterial3D.new()
	_led_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_led_mat.albedo_color = Color(0.12, 0.14, 0.20)
	_led_mat.emission_enabled = true
	_led_mat.emission = Color(0.25, 0.55, 1.0)
	_led_mat.emission_energy_multiplier = 0.0
	strip.material = _led_mat
	_led_ring.mesh = strip
	_led_ring.position = Vector3(0.0, 0.055, 0.355 * speaker_scale)
	_model_holder.add_child(_led_ring)

	# Subtle bass-reactive ambient light in front of the speaker
	_bass_light = OmniLight3D.new()
	_bass_light.position = Vector3(0.0, 0.38 * (speaker_scale / 0.42), 0.38)
	_bass_light.light_color = Color(0.32, 0.58, 1.0)
	_bass_light.light_energy = 0.0
	_bass_light.omni_range = 3.2
	_bass_light.shadow_enabled = false
	add_child(_bass_light)

func _build_collision() -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 1
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(1.22 * speaker_scale, 2.0 * speaker_scale, 0.70 * speaker_scale)
	cs.shape = bx
	cs.position = Vector3(0.0, 1.0 * speaker_scale, 0.0)
	sb.add_child(cs)
	add_child(sb)

func _build_audio_player() -> void:
	_player = AudioStreamPlayer3D.new()
	_player.bus = BUS_NAME if _bus_idx >= 0 else "Master"
	_player.position = Vector3(0.0, 0.45 * (speaker_scale / 0.42), 0.16)
	_player.volume_db = base_volume_db
	_player.unit_size = 5.5
	_player.max_distance = 18.0
	_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	_player.attenuation_filter_cutoff_hz = 4800.0
	_player.attenuation_filter_db = -14.0
	_player.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	_player.finished.connect(_on_track_finished)
	add_child(_player)

func _resolve_track_path(orig_path: String) -> String:
	if ResourceLoader.exists(orig_path):
		return orig_path
	# Fallback for GitHub folder typo 'speaks' instead of 'speaker'
	var alt := orig_path.replace("/speaker/", "/speaks/")
	if ResourceLoader.exists(alt):
		return alt
	return ""

func _load_track(idx: int) -> void:
	if PLAYLIST.is_empty():
		return
	# Try requested index first, then automatically skip missing tracks
	var found_path := ""
	var found_idx := posmod(idx, PLAYLIST.size())
	for step in range(PLAYLIST.size()):
		var test_idx := posmod(idx + step, PLAYLIST.size())
		var p := _resolve_track_path(PLAYLIST[test_idx]["path"])
		if p != "":
			found_path = p
			found_idx = test_idx
			break
	_track_idx = found_idx
	if found_path != "":
		var stream: AudioStream = load(found_path)
		if stream != null:
			_player.stream = stream
			if _is_on:
				_player.play()
	_refresh_ui_text()

func _on_track_finished() -> void:
	if _is_on:
		_load_track(_track_idx + 1)

func set_power(on: bool) -> void:
	_is_on = on
	if _player == null:
		return
	if _is_on:
		if _player.stream == null:
			_load_track(_track_idx)
		else:
			_player.play()
	else:
		_player.stop()
		_bass_smooth = 0.0
		_mid_smooth = 0.0
	_refresh_ui_text()

func toggle_power() -> void:
	set_power(not _is_on)

func next_track() -> void:
	_is_on = true
	_load_track(_track_idx + 1)

func prev_track() -> void:
	_is_on = true
	_load_track(_track_idx - 1)

func _make_pill(bg: Color, bd: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.border_color = bd
	sb.corner_radius_top_left = 12
	sb.corner_radius_top_right = 12
	sb.corner_radius_bottom_left = 12
	sb.corner_radius_bottom_right = 12
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	return sb

func _build_controls_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 13
	add_child(_ui_layer)

	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.offset_left = -165
	_panel.offset_right = 165
	_panel.offset_top = -222
	_panel.offset_bottom = -166
	_panel.add_theme_stylebox_override("panel", _make_pill(Color(0.06, 0.07, 0.12, 0.90), Color(0.38, 0.66, 1.0, 0.85)))
	_ui_layer.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)
	_panel.add_child(vbox)

	_lbl_track = Label.new()
	_lbl_track.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_track.add_theme_font_size_override("font_size", 10)
	_lbl_track.add_theme_color_override("font_color", Color(0.86, 0.92, 1.0))
	_lbl_track.clip_text = true
	vbox.add_child(_lbl_track)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 6)
	vbox.add_child(hbox)

	var mk_btn := func(txt: String, bg: Color, w: float) -> Button:
		var b := Button.new()
		b.text = txt
		b.custom_minimum_size = Vector2(w, 24)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 11)
		b.add_theme_stylebox_override("normal", _make_pill(bg, Color(1, 1, 1, 0.45)))
		b.add_theme_stylebox_override("pressed", _make_pill(Color(1, 1, 1, 0.35), Color.WHITE))
		b.add_theme_color_override("font_color", Color.WHITE)
		return b

	var btn_prev: Button = mk_btn.call("◀", Color(0.16, 0.20, 0.30, 0.95), 36.0)
	btn_prev.pressed.connect(prev_track)
	hbox.add_child(btn_prev)

	_btn_power = mk_btn.call("ВЫКЛ", Color(0.16, 0.52, 0.88, 0.95), 140.0)
	_btn_power.pressed.connect(toggle_power)
	hbox.add_child(_btn_power)

	var btn_next: Button = mk_btn.call("▶", Color(0.16, 0.20, 0.30, 0.95), 36.0)
	btn_next.pressed.connect(next_track)
	hbox.add_child(btn_next)

	_refresh_ui_text()

func _refresh_ui_text() -> void:
	if _lbl_track != null:
		var title: String = PLAYLIST[_track_idx]["title"]
		_lbl_track.text = ("♪ " + title) if _is_on else ("КОЛОНКА ВЫКЛ • " + title)
	if _btn_power != null:
		_btn_power.text = "КОЛОНКА: ВЫКЛ" if _is_on else "КОЛОНКА: ВКЛ"
		var col := Color(0.78, 0.22, 0.28, 0.95) if _is_on else Color(0.14, 0.56, 0.36, 0.95)
		_btn_power.add_theme_stylebox_override("normal", _make_pill(col, Color(1, 1, 1, 0.55)))

func _process(delta: float) -> void:
	var dist := 2.0
	if _target_player != null and is_instance_valid(_target_player):
		dist = _target_player.global_position.distance_to(global_position)
		if _panel != null:
			_panel.visible = dist < interact_distance

	# Dynamic low-pass filter so sound feels real across the room & muffled far away
	if _lpf != null and _is_on:
		var t_dist: float = clampf((dist - 1.6) / 10.5, 0.0, 1.0)
		var target_hz: float = lerpf(20000.0, 2400.0, t_dist * t_dist)
		_lpf.cutoff_hz = lerpf(_lpf.cutoff_hz, target_hz, minf(1.0, delta * 8.0))

	# Live FFT bass bounce + reactive LED glow
	var bass_raw := 0.0
	var mid_raw := 0.0
	if _is_on and _spectrum != null:
		var b_vec: Vector2 = _spectrum.get_magnitude_for_frequency_range(28.0, 130.0)
		var m_vec: Vector2 = _spectrum.get_magnitude_for_frequency_range(350.0, 1800.0)
		bass_raw = clampf(b_vec.length() * 6.5, 0.0, 1.0)
		mid_raw = clampf(m_vec.length() * 5.0, 0.0, 1.0)

	_bass_smooth = lerpf(_bass_smooth, bass_raw, minf(1.0, delta * 18.0))
	_mid_smooth = lerpf(_mid_smooth, mid_raw, minf(1.0, delta * 12.0))

	if _model_holder != null:
		var thump := _bass_smooth * 0.048
		_model_holder.scale = Vector3(1.0 + thump * 0.85, 1.0 - thump * 0.35, 1.0 + thump * 1.15)

	if _led_mat != null:
		if _is_on:
			var col_a := Color(0.18, 0.62, 1.0)
			var col_b := Color(0.82, 0.24, 1.0)
			var c := col_a.lerp(col_b, clampf(_bass_smooth * 1.15, 0.0, 1.0))
			_led_mat.albedo_color = c
			_led_mat.emission = c
			_led_mat.emission_energy_multiplier = 0.7 + _bass_smooth * 3.8 + _mid_smooth * 0.8
		else:
			_led_mat.albedo_color = Color(0.10, 0.12, 0.16)
			_led_mat.emission_energy_multiplier = 0.0

	if _bass_light != null:
		if _is_on:
			var col_l := Color(0.24, 0.58, 1.0).lerp(Color(0.85, 0.28, 1.0), _bass_smooth)
			_bass_light.light_color = col_l
			_bass_light.light_energy = 0.22 + _bass_smooth * 1.65
		else:
			_bass_light.light_energy = 0.0
