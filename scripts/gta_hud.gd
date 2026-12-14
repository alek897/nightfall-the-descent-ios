extends CanvasLayer

@export var player_path: NodePath
@onready var player: JasonController = get_node_or_null(player_path)

@onready var joy_zone: Control = $JoyZone
@onready var joy_bg: Control = $JoyZone/JoyBG
@onready var joy_knob: Control = $JoyZone/JoyBG/JoyKnob
@onready var btn_sprint: Button = $BtnSprint

var btn_menu: Button = null
var minimap: GTAMinimap = null
var _joy_touch_idx := -1
var _look_touch_idx := -1
var _joy_center := Vector2.ZERO
var _mouse_mode := 0
var _saw_screen_touch := false
const JOY_RADIUS := 56.0

func _ready() -> void:
	if btn_sprint:
		btn_sprint.focus_mode = Control.FOCUS_NONE
	# Shift visible joystick to the right of the GTA V minimap so they never overlap
	if joy_zone:
		joy_zone.offset_left = 244.0
		joy_zone.offset_right = 410.0
	if joy_bg:
		_joy_center = joy_bg.global_position + joy_bg.size * 0.5
	_add_minimap()
	_add_menu_button()

func _add_minimap() -> void:
	minimap = GTAMinimap.new()
	minimap.player = player
	minimap.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	minimap.offset_left = 26.0
	minimap.offset_top = -148.0
	minimap.offset_right = 222.0
	minimap.offset_bottom = -22.0
	add_child(minimap)

func _add_menu_button() -> void:
	btn_menu = Button.new()
	btn_menu.text = "МЕНЮ"
	btn_menu.focus_mode = Control.FOCUS_NONE
	btn_menu.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	btn_menu.offset_left = -126
	btn_menu.offset_top = 24
	btn_menu.offset_right = -28
	btn_menu.offset_bottom = 64
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.09, 0.78)
	sb.border_width_top = 3
	sb.border_color = Color(0.294, 0.639, 0.890, 1.0)
	btn_menu.add_theme_stylebox_override("normal", sb)
	var sb_p := sb.duplicate()
	sb_p.bg_color = Color(0.96, 0.97, 1.0, 1.0)
	btn_menu.add_theme_stylebox_override("hover", sb_p)
	btn_menu.add_theme_stylebox_override("pressed", sb_p)
	btn_menu.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98, 1.0))
	btn_menu.add_theme_color_override("font_hover_color", Color(0.05, 0.06, 0.08, 1.0))
	btn_menu.add_theme_color_override("font_pressed_color", Color(0.05, 0.06, 0.08, 1.0))
	btn_menu.pressed.connect(func():
		get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
	)
	add_child(btn_menu)

func _is_over_button(pos: Vector2) -> bool:
	if btn_sprint and btn_sprint.visible and btn_sprint.get_global_rect().has_point(pos):
		return true
	if btn_menu and btn_menu.visible and btn_menu.get_global_rect().has_point(pos):
		return true
	return false

func _input(event: InputEvent) -> void:
	if player == null:
		return
	var vp_w := get_viewport().get_visible_rect().size.x
	var half_w := vp_w * 0.42

	if event is InputEventScreenTouch:
		_saw_screen_touch = true
		if event.pressed:
			if _is_over_button(event.position):
				return
			if event.position.x < half_w and _joy_touch_idx == -1:
				_joy_touch_idx = event.index
				_joy_center = event.position
				_update_joy(event.position)
			elif event.position.x >= half_w and _look_touch_idx == -1:
				_look_touch_idx = event.index
		else:
			if event.index == _joy_touch_idx:
				_joy_touch_idx = -1
				_reset_joy()
			elif event.index == _look_touch_idx:
				_look_touch_idx = -1
	elif event is InputEventScreenDrag:
		if event.index == _joy_touch_idx:
			_update_joy(event.position)
		elif event.index == _look_touch_idx:
			player.add_look_delta(event.relative.x, event.relative.y)
	elif not _saw_screen_touch:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				if _is_over_button(event.position):
					return
				if event.position.x < half_w:
					_mouse_mode = 1
					_joy_center = event.position
					_update_joy(event.position)
				else:
					_mouse_mode = 2
			else:
				if _mouse_mode == 1:
					_reset_joy()
				_mouse_mode = 0
		elif event is InputEventMouseMotion:
			if _mouse_mode == 1:
				_update_joy(event.position)
			elif _mouse_mode == 2:
				player.add_look_delta(event.relative.x, event.relative.y)

func _reset_joy() -> void:
	player.move_input = Vector2.ZERO
	if joy_knob and joy_bg:
		joy_knob.position = (joy_bg.size - joy_knob.size) * 0.5

func _update_joy(pos: Vector2) -> void:
	var delta := pos - _joy_center
	var dist := delta.length()
	if dist > JOY_RADIUS:
		delta = delta.normalized() * JOY_RADIUS
	if joy_knob and joy_bg:
		joy_knob.position = (joy_bg.size - joy_knob.size) * 0.5 + delta
	player.move_input = Vector2(delta.x / JOY_RADIUS, delta.y / JOY_RADIUS)

func _on_sprint_pressed() -> void:
	if player:
		player.is_sprinting = not player.is_sprinting
		btn_sprint.text = "SPRINT: ON" if player.is_sprinting else "SPRINT"
