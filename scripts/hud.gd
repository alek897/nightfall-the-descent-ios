extends CanvasLayer

@export var player_path: NodePath
@export var car_path: NodePath
@onready var player: PlayerController = get_node_or_null(player_path)
@onready var car: Node3D = get_node_or_null(car_path)

@onready var hp_bar: ProgressBar = $TopLeft/VBox/HPBar
@onready var ecg_lbl: Label = $TopLeft/VBox/ECGLabel
@onready var ammo_lbl: Label = $BottomRight/AmmoLabel
@onready var obj_lbl: Label = $TopLeft/VBox/ObjLabel
@onready var reticle: Control = $Reticle
@onready var joy_bg: Control = $JoyZone/JoyBG
@onready var joy_knob: Control = $JoyZone/JoyBG/JoyKnob
@onready var btn_car: Button = get_node_or_null("BottomRight/BtnCar")
@onready var btn_siren: Button = get_node_or_null("BottomRight/BtnSiren")

var _joy_touch_idx := -1
var _look_touch_idx := -1
var _joy_center := Vector2.ZERO
const JOY_RADIUS := 54.0

func _ready() -> void:
	_clear_button_focus(self)
	if joy_bg:
		_joy_center = joy_bg.global_position + joy_bg.size * 0.5
	if car == null:
		car = get_tree().current_scene.find_child("PoliceCar", true, false)

func _clear_button_focus(root: Node) -> void:
	for c in root.get_children():
		if c is Button:
			c.focus_mode = Control.FOCUS_NONE
		_clear_button_focus(c)

func _to_canvas(screen_pos: Vector2) -> Vector2:
	return get_viewport().get_screen_transform().affine_inverse() * screen_pos

func _is_over_button(canvas_pos: Vector2) -> bool:
	for c in find_children("", "Button", true, false):
		if c is Button and c.visible:
			if c.get_global_rect().has_point(canvas_pos):
				return true
	return false

func _input(event: InputEvent) -> void:
	if player == null or GameManager.is_paused:
		return
	var vp_w := get_viewport().get_visible_rect().size.x
	var half_w := vp_w * 0.42
	if event is InputEventScreenTouch:
		var pos := _to_canvas(event.position)
		if event.pressed:
			if _is_over_button(pos):
				return
			if pos.x < half_w and _joy_touch_idx == -1:
				_joy_touch_idx = event.index
				_joy_center = pos
				_update_joy(pos)
			elif pos.x >= half_w and _look_touch_idx == -1:
				_look_touch_idx = event.index
		else:
			if event.index == _joy_touch_idx:
				_joy_touch_idx = -1
				player.move_input = Vector2.ZERO
				if joy_knob and joy_bg:
					joy_knob.position = (joy_bg.size - joy_knob.size) * 0.5
			elif event.index == _look_touch_idx:
				_look_touch_idx = -1
	elif event is InputEventScreenDrag:
		var pos := _to_canvas(event.position)
		if event.index == _joy_touch_idx:
			_update_joy(pos)
		elif event.index == _look_touch_idx:
			var sc := get_viewport().get_screen_transform().affine_inverse().get_scale()
			player.add_look_delta(event.relative.x * sc.x, event.relative.y * sc.y)

func _update_joy(pos: Vector2) -> void:
	var delta := pos - _joy_center
	var dist := delta.length()
	if dist > JOY_RADIUS:
		delta = delta.normalized() * JOY_RADIUS
	if joy_knob and joy_bg:
		joy_knob.position = (joy_bg.size - joy_knob.size) * 0.5 + delta
	player.move_input = Vector2(delta.x / JOY_RADIUS, delta.y / JOY_RADIUS)

func _process(_delta: float) -> void:
	hp_bar.value = GameManager.hp
	if GameManager.hp > 65:
		ecg_lbl.text = "STATUS: FINE"
		ecg_lbl.modulate = Color(0.45, 0.95, 0.55)
	elif GameManager.hp > 30:
		ecg_lbl.text = "STATUS: CAUTION"
		ecg_lbl.modulate = Color(0.95, 0.80, 0.30)
	else:
		ecg_lbl.text = "STATUS: DANGER"
		ecg_lbl.modulate = Color(0.95, 0.25, 0.25)

	ammo_lbl.text = "%d / ∞" % GameManager.ammo
	if reticle and player:
		reticle.visible = player.is_aiming and not player.in_car

	if btn_car and player and car:
		if player.in_car:
			btn_car.visible = true
			btn_car.text = "EXIT"
		else:
			var near := player.global_position.distance_to(car.global_position) <= 5.2
			btn_car.visible = near
			btn_car.text = "CAR"
	if btn_siren and player:
		btn_siren.visible = player.in_car

	if GameManager.current_chapter == 0:
		if not GameManager.has_uniform:
			obj_lbl.text = "1. Наденьте форму (Стул)"
		elif not GameManager.has_gear:
			obj_lbl.text = "2. Возьмите Glock-17 и фонарь"
		else:
			obj_lbl.text = "3. Выйдите через дверь"
	else:
		obj_lbl.text = "Предохранители: %d / %d" % [GameManager.fuses_collected, GameManager.fuses_needed]

func _on_fire_pressed() -> void:
	if player: player.fire_glock()

func _on_reload_pressed() -> void:
	if player: player.start_reload()

func _on_aim_pressed() -> void:
	if player: player.is_aiming = not player.is_aiming

func _on_light_pressed() -> void:
	if player and GameManager.has_gear:
		player.light_on = not player.light_on
		player.flashlight.visible = player.light_on

func _on_sprint_pressed() -> void:
	if player: player.is_sprinting = not player.is_sprinting

func _on_crouch_pressed() -> void:
	if player: player.is_crouching = not player.is_crouching

func _on_turn_pressed() -> void:
	if player: player.yaw += PI

func _on_car_pressed() -> void:
	if player and car and car.has_method("toggle_enter_exit"):
		car.toggle_enter_exit(player)

func _on_siren_pressed() -> void:
	if car and car.has_method("toggle_siren"):
		car.toggle_siren()

func _on_pause_pressed() -> void:
	GameManager.is_paused = not GameManager.is_paused
