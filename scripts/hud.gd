extends CanvasLayer

@export var player_path: NodePath
@onready var player: PlayerController = get_node_or_null(player_path)

@onready var hp_bar: ProgressBar = $TopLeft/VBox/HPBar
@onready var ammo_lbl: Label = $BottomBar/AmmoLabel
@onready var obj_lbl: Label = $TopLeft/VBox/ObjLabel

func _process(_delta: float) -> void:
	hp_bar.value = GameManager.hp
	ammo_lbl.text = "%d / ∞" % GameManager.ammo
	if GameManager.current_chapter == 0:
		if not GameManager.has_uniform:
			obj_lbl.text = "1. Наденьте форму (Стул)"
		elif not GameManager.has_gear:
			obj_lbl.text = "2. Возьмите Glock-17 и фонарь (Стол)"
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
