class_name DodgeVehicle
extends OMONRaptorVehicle

## Dodge Charger полиции РФ: двери, стёкла, колёса, сирена и взрыв наследуются от Raptor.

func _ready() -> void:
	super._ready()
	max_engine_force = 3900
	max_speed_kmh = 193
	_wheelbase = 2.95
	max_steer_low_speed_deg = 37
	max_brake_force = 115
	mass = 2100.0

func _load_raptor_model() -> void:
	model_path = "res://assets/models/dodge_police.glb"
	target_length_m = 5.1
	super._load_raptor_model()

func _build_chassis_collider() -> void:
	for d in [[Vector3(1.9, 0.55, 5.0), Vector3(0.0, 0.62, 0.0)], [Vector3(1.6, 0.5, 2.2), Vector3(0.0, 1.14, -0.3)]]:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = d[0]
		col.shape = box
		col.position = d[1]
		add_child(col)

# патруль открывает только передние двери (один коп — только водительскую)
func open_all_doors(open: bool) -> void:
	set_door("fl", open)
	if not open or get_meta("crew", []).size() != 1:
		set_door("fr", open)
