extends CharacterBody3D

@export var player_path: NodePath
var player: Node3D = null
var stun_timer := 0.0
var speed := 2.9

func _ready() -> void:
	var s_scene: PackedScene = load("res://assets/models/stranger.glb")
	if s_scene:
		add_child(s_scene.instantiate())
	if player_path:
		player = get_node_or_null(player_path)

func _physics_process(delta: float) -> void:
	if GameManager.is_paused or player == null:
		return
	if stun_timer > 0.0:
		stun_timer -= delta
		return
	var to_p := player.global_position - global_position
	to_p.y = 0.0
	var dist := to_p.length()
	if dist > 1.35:
		var dir := to_p.normalized()
		velocity = dir * speed
		look_at(global_position + dir, Vector3.UP)
		move_and_slide()
	elif dist <= 1.35:
		GameManager.hp = max(0.0, GameManager.hp - 18.0 * delta)
