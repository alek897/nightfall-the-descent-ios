extends OmniLight3D

## Мерцающий свет для горящих бочек и редких костров в «Зоне-01 (Пустошь)».

@export var base_energy: float = 1.5
@export var flicker_amount: float = 0.32
@export var flicker_speed: float = 6.5

var _time_offset: float = 0.0
var _t: float = 0.0


func _ready() -> void:
	light_color = Color("#ff7a29")
	light_energy = base_energy
	omni_range = 8.0
	omni_attenuation = 1.25
	shadow_enabled = false
	_time_offset = randf() * 100.0


func _process(delta: float) -> void:
	_t += delta * flicker_speed
	var s1: float = sin(_t + _time_offset) * 0.55
	var s2: float = sin(_t * 2.73 + _time_offset * 1.4) * 0.30
	var s3: float = sin(_t * 5.41 + _time_offset * 0.7) * 0.15
	light_energy = maxf(0.4, base_energy + (s1 + s2 + s3) * flicker_amount)
