extends CanvasLayer

@export var player_path: NodePath
@onready var player: PlayerController = get_node_or_null(player_path)

@onready var hp_bar: ProgressBar = $TopLeft/VBox/HPBar
@onready var ecg_lbl: Label = $TopLeft/VBox/ECGLabel
@onready var ammo_lbl: Label = $BottomRight/AmmoLabel
@onready var obj_lbl: Label = $TopLeft/VBox/ObjLabel
@onready var reticle: Control = $Reticle
@onready var joy_bg: Control = $JoyZone/JoyBG
@onready var joy_knob: Control = $JoyZone/JoyBG/JoyKnob

var _joy_touch_idx := -1
var _look_touch_idx := -1
var _joy_center := Vector2.ZERO
const JOY_RADIUS := 54.0

func _ready() -> void:
	if joy_bg:
		_joy_center = joy_bg.global_position + joy_bg.size * 0.5

func _input(event: InputEvent) -> void:
	if player == null or GameManager.is_paused:
		return
	var half_w := get_viewport().get_visible_rect().size.x * 0.44
	if event is InputEventScreenTouch:
		if event.pressed:
			if event.position.x < half_w and _joy_touch_idx == -1:
				_joy_touch_idx = event.index
				_joy_center = joy_bg.global_position + joy_bg.size * 0.5
				_update_joy(event.position)
			elif event.position.x >= half_w and _look_touch_idx == -1:
				_look_touch_idx = event.index
		else:
			if event.index == _joy_touch_idx:
				_joy_touch_idx = -1
				player.move_input = Vector2.ZERO
				if joy_knob:
					joy_knob.position = (joy_bg.size - joy_knob.size) * 0.5
			elif event.index == _look_touch_idx:
				_look_touch_idx = -1
	elif event is InputEventScreenDrag:
		if event.index == _joy_touch_idx:
			_update_joy(event.position)
		elif event.index == _look_touch_idx:
			player.add_look_delta(event.relative.x, event.relative.y)

func _update_joy(pos: Vector2) -> void:
	var delta := pos - _joy_center
	var dist := delta.length()
	if dist > JOY_RADIUS:
		delta = delta.normalized() * JOY_RADIUS
	if joy_knob:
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
		reticle.visible = player.is_aiming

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

func _on_pause_pressed() -> void:
	GameManager.is_paused = not GameManager.is_paused
