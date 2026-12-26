extends Control

@export var player_path: NodePath

@onready var compass: Control = $CompassBar
@onready var joy_zone: Control = $JoystickZone
@onready var joy_base: Control = $JoystickZone/JoyBase
@onready var joy_knob: Control = $JoystickZone/JoyBase/JoyKnob
@onready var sprint_badge: PanelContainer = $SprintLockBadge
@onready var jump_btn: Button = $ActionCluster/JumpBtn
@onready var crouch_btn: Button = $ActionCluster/CrouchBtn
@onready var prone_btn: Button = $ActionCluster/ProneBtn
@onready var exit_btn: Button = $TopRight/ExitBtn
@onready var fade_rect: ColorRect = $FadeOverlay

var _player: CharacterBody3D = null
var _joy_touch_id: int = -1
var _cam_touch_id: int = -1
var _joy_center: Vector2 = Vector2.ZERO
var _joy_radius: float = 108.0
var _joy_vec: Vector2 = Vector2.ZERO
var _yaw_deg: float = 0.0
var _leaving: bool = false
var _sfx_click: AudioStreamPlayer = null

func _ready() -> void:
	fade_rect.color = Color(0.0, 0.0, 0.0, 1.0)
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 0.0, 0.45).set_trans(Tween.TRANS_SINE)

	_sfx_click = AudioStreamPlayer.new()
	_sfx_click.volume_db = 2.0
	var s := load("res://assets/audio/btn_click.wav")
	if s != null:
		_sfx_click.stream = s
	add_child(_sfx_click)

	if not player_path.is_empty():
		_player = get_node_or_null(player_path) as CharacterBody3D
	if _player != null:
		_player.connect("yaw_changed", _on_yaw_changed)
		_player.connect("stance_changed", _on_stance_changed)

	joy_base.draw.connect(_draw_joy_base)
	compass.draw.connect(_draw_compass)

	jump_btn.pressed.connect(func():
		_play_click()
		if _player != null:
			_player.call("request_jump")
	)
	crouch_btn.pressed.connect(func():
		_play_click()
		if _player != null:
			_player.call("toggle_crouch")
	)
	prone_btn.pressed.connect(func():
		_play_click()
		if _player != null:
			_player.call("toggle_prone")
	)
	exit_btn.pressed.connect(_on_exit_pressed)

	_joy_center = joy_base.position + joy_base.size * 0.5
	sprint_badge.visible = false
	joy_base.queue_redraw()
	compass.queue_redraw()

func _play_click() -> void:
	if GameState.audio_enabled and _sfx_click != null and _sfx_click.stream != null:
		_sfx_click.stop()
		_sfx_click.play()

func _on_exit_pressed() -> void:
	if _leaving:
		return
	_leaving = true
	_play_click()
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 1.0, 0.35).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func(): get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))

func _on_yaw_changed(deg: float) -> void:
	_yaw_deg = deg
	compass.queue_redraw()

func _on_stance_changed(st: String) -> void:
	crouch_btn.modulate = Color(1.0, 0.85, 0.25, 1.0) if st == "crouch" else Color(1.0, 1.0, 1.0, 0.92)
	prone_btn.modulate = Color(1.0, 0.85, 0.25, 1.0) if st == "prone" else Color(1.0, 1.0, 1.0, 0.92)

func _input(event: InputEvent) -> void:
	if _leaving or _player == null:
		return

	if event is InputEventScreenTouch:
		var ev := event as InputEventScreenTouch
		if ev.pressed:
			# Ignore touches that hit action buttons (Jump / Crouch / Prone / Exit)
			var on_btn := (
				jump_btn.get_global_rect().has_point(ev.position)
				or crouch_btn.get_global_rect().has_point(ev.position)
				or prone_btn.get_global_rect().has_point(ev.position)
				or exit_btn.get_global_rect().has_point(ev.position)
			)
			# Left half -> Virtual Joystick
			if not on_btn and ev.position.x < size.x * 0.42 and ev.position.y > size.y * 0.28 and _joy_touch_id == -1:
				_joy_touch_id = ev.index
				_joy_center = joy_base.global_position + joy_base.size * 0.5
				_update_joystick(ev.position)
			# Right side (away from buttons) -> Camera drag look
			elif not on_btn and ev.position.x >= size.x * 0.42 and _cam_touch_id == -1:
				_cam_touch_id = ev.index
		else:
			if ev.index == _joy_touch_id:
				_joy_touch_id = -1
				_reset_joystick()
			elif ev.index == _cam_touch_id:
				_cam_touch_id = -1

	elif event is InputEventScreenDrag:
		var ev := event as InputEventScreenDrag
		if ev.index == _joy_touch_id:
			_update_joystick(ev.position)
		elif ev.index == _cam_touch_id:
			_player.call("add_camera_delta", ev.relative.x, ev.relative.y)

	# Desktop mouse fallback for testing camera look
	elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		var mv := event as InputEventMouseMotion
		_player.call("add_camera_delta", mv.relative.x, mv.relative.y)

func _update_joystick(screen_pos: Vector2) -> void:
	var delta := screen_pos - _joy_center
	var dist := delta.length()
	var locked := delta.y < -_joy_radius * 1.15 and absf(delta.x) < _joy_radius * 0.72
	sprint_badge.visible = locked

	if dist > _joy_radius:
		delta = delta.normalized() * _joy_radius
	_joy_vec = delta / _joy_radius

	joy_knob.position = (joy_base.size * 0.5) - (joy_knob.size * 0.5) + delta
	_player.set("move_input", _joy_vec)
	_player.set("sprint_locked", locked)
	joy_base.queue_redraw()

func _reset_joystick() -> void:
	_joy_vec = Vector2.ZERO
	sprint_badge.visible = false
	joy_knob.position = (joy_base.size * 0.5) - (joy_knob.size * 0.5)
	_player.set("move_input", Vector2.ZERO)
	_player.set("sprint_locked", false)
	joy_base.queue_redraw()

func _draw_joy_base() -> void:
	var c := joy_base.size * 0.5
	var r := joy_base.size.x * 0.46
	joy_base.draw_circle(c, r, Color(0.08, 0.10, 0.13, 0.28))
	joy_base.draw_arc(c, r, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.45), 2.5, true)
	joy_base.draw_arc(c, r * 0.52, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.18), 1.5, true)

func _draw_compass() -> void:
	var w := compass.size.x
	var h := compass.size.y
	if w < 20.0:
		return
	var cx := w * 0.5
	var px_per_deg := 4.0
	var heading := fposmod(-_yaw_deg, 360.0)

	# Subtle translucent top strip
	compass.draw_rect(Rect2(0.0, 0.0, w, h), Color(0.0, 0.0, 0.0, 0.18), true)

	# Center amber triangle marker
	var tri := PackedVector2Array([
		Vector2(cx, h - 10.0),
		Vector2(cx - 7.0, h - 2.0),
		Vector2(cx + 7.0, h - 2.0)
	])
	compass.draw_colored_polygon(tri, Color(1.0, 0.82, 0.22, 0.98))

	var font := ThemeDB.fallback_font
	var labels := {
		0: "С", 45: "СВ", 90: "В", 135: "ЮВ",
		180: "Ю", 225: "ЮЗ", 270: "З", 315: "СЗ"
	}
	for deg in range(0, 360, 15):
		var diff := fposmod(float(deg) - heading + 540.0, 360.0) - 180.0
		if absf(diff) > 85.0:
			continue
		var x := cx + diff * px_per_deg
		var alpha := clampf(1.0 - absf(diff) / 88.0, 0.0, 1.0)
		var is_major := labels.has(deg)
		var tick_h := 11.0 if is_major else 6.0
		compass.draw_line(Vector2(x, h - 18.0 - tick_h), Vector2(x, h - 18.0), Color(1.0, 1.0, 1.0, 0.78 * alpha), 2.0 if is_major else 1.2)
		var txt := str(labels[deg]) if is_major else str(deg)
		var fsz := 17 if is_major else 13
		var tcol := Color(1.0, 0.92, 0.65, alpha) if deg == 0 else Color(1.0, 1.0, 1.0, 0.90 * alpha)
		var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fsz).x
		compass.draw_string(font, Vector2(x - tw * 0.5, 22.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, tcol)
