class_name Mob
extends CharacterBody3D

## Базовый класс для будущих оригинальных существ Кристалии (этап 2).
## На этапе 1 мобы ещё не спавнятся, но архитектура уже готова.

enum State {
	IDLE,
	WANDER,
	FLEE,
	INTERACT,
}

@export var display_name: String = "Существо"
@export var max_health: float = 20.0
@export var move_speed: float = 2.6
@export var gravity_scale: float = 1.0

var health: float = 20.0
var state: State = State.IDLE
var _state_timer: float = 0.0
var _target_dir: Vector3 = Vector3.ZERO
var _gravity: float = 18.0


func _ready() -> void:
	health = max_health
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity")) * gravity_scale
	on_spawn()


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	_ai_tick(delta)
	move_and_slide()
	_update_visuals(delta)


## Переопределяется в наследниках (кристальные светляки, каменные голики и т.д.).
func on_spawn() -> void:
	pass


func _ai_tick(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		_state_timer = randf_range(2.0, 5.0)
		state = State.WANDER if randf() > 0.45 else State.IDLE
		if state == State.WANDER:
			var ang: float = randf() * TAU
			_target_dir = Vector3(cos(ang), 0.0, sin(ang))
		else:
			_target_dir = Vector3.ZERO

	var desired: Vector3 = _target_dir * move_speed
	velocity.x = move_toward(velocity.x, desired.x, delta * 8.0)
	velocity.z = move_toward(velocity.z, desired.z, delta * 8.0)


func _update_visuals(_delta: float) -> void:
	pass


func take_damage(amount: float) -> void:
	health = maxf(0.0, health - amount)
	if health <= 0.0:
		on_death()


func on_death() -> void:
	queue_free()
