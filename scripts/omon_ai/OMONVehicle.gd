class_name OMONVehicle
extends VehicleBody3D

enum TacticalMode { ARRIVE, UNLOAD, CHASE, ROADBLOCK, IDLE }

signal unloaded()

@export var tactical_mode: TacticalMode = TacticalMode.IDLE
@export var max_chase_speed: float = 18.0

var target_pos: Vector3 = Vector3.ZERO
var squad_members: Array[Node3D] = []

func begin_arrival(stop_at: Vector3, squad: Array[Node3D]) -> void:
	target_pos = stop_at
	squad_members = squad
	tactical_mode = TacticalMode.ARRIVE

func begin_chase(target: Node3D) -> void:
	if is_instance_valid(target):
		target_pos = target.global_position
		tactical_mode = TacticalMode.CHASE

func begin_roadblock(block_pos: Vector3) -> void:
	target_pos = block_pos
	tactical_mode = TacticalMode.ROADBLOCK
	engine_force = 0.0
	brake = 80.0
