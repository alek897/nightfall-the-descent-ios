class_name RaptorController
extends Node

## Связка клавиатуры (WASD + Space + E) и сенсорного UI iPhone с RaptorVehicle.

@export var vehicle: RaptorVehicle
var touch_throttle: float = 0.0
var touch_brake: float = 0.0
var touch_steer: float = 0.0
var touch_boost := false
var touch_handbrake: bool = false

func _physics_process(_delta: float) -> void:
	if vehicle == null or vehicle.drive_state != RaptorVehicle.DriveState.DRIVING or vehicle._driver_node == null:
		return
	var kb_throttle: float = 1.0 if Input.is_key_pressed(KEY_W) else 0.0
	var kb_brake: float = 1.0 if Input.is_key_pressed(KEY_S) else 0.0
	var kb_steer: float = (1.0 if Input.is_key_pressed(KEY_A) else 0.0) - (1.0 if Input.is_key_pressed(KEY_D) else 0.0)
	var kb_hb: bool = Input.is_key_pressed(KEY_SPACE)

	vehicle.throttle_input = clampf(maxf(kb_throttle, touch_throttle), 0.0, 1.0)
	vehicle.brake_input = clampf(maxf(kb_brake, touch_brake), 0.0, 1.0)
	vehicle.steer_input = clampf(kb_steer if absf(kb_steer) > 0.01 else touch_steer, -1.0, 1.0)
	vehicle.handbrake_input = kb_hb or touch_handbrake
	vehicle.boost_input = touch_boost or Input.is_key_pressed(KEY_SHIFT)
