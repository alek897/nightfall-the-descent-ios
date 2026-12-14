extends Node

var master_volume: float = 0.85
var cam_sensitivity: float = 1.0
var quality_high: bool = true

func apply_volume(v: float) -> void:
	master_volume = clamp(v, 0.0, 1.0)
	var bus := AudioServer.get_bus_index("Master")
	if bus != -1:
		if master_volume <= 0.01:
			AudioServer.set_bus_mute(bus, true)
		else:
			AudioServer.set_bus_mute(bus, false)
			AudioServer.set_bus_volume_db(bus, linear_to_db(master_volume))
