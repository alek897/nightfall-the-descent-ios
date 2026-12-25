class_name RaptorAudio
extends Node

## Звуковая подсистема Ford Raptor F150 (pitch двигателя по оборотам, шины, двери).
## Безопасно работает даже если .wav/.ogg файлы ещё не добавлены в проект.

@export var engine_stream: AudioStream
@export var skid_stream: AudioStream
@export var door_stream: AudioStream

var _engine_player: AudioStreamPlayer3D
var _skid_player: AudioStreamPlayer3D
var _door_player: AudioStreamPlayer3D

func _ready() -> void:
	_engine_player = AudioStreamPlayer3D.new()
	_engine_player.max_distance = 75.0
	_engine_player.stream = engine_stream
	add_child(_engine_player)

	_skid_player = AudioStreamPlayer3D.new()
	_skid_player.max_distance = 45.0
	_skid_player.stream = skid_stream
	add_child(_skid_player)

	_door_player = AudioStreamPlayer3D.new()
	_door_player.max_distance = 22.0
	_door_player.stream = door_stream
	add_child(_door_player)

	if _engine_player.stream != null:
		_engine_player.play()

func update_engine(rpm: float, max_rpm: float, throttle: float) -> void:
	if _engine_player == null or _engine_player.stream == null:
		return
	var norm: float = clampf(rpm / maxf(max_rpm, 1.0), 0.12, 1.0)
	_engine_player.pitch_scale = lerpf(0.68, 2.15, norm)
	_engine_player.volume_db = lerpf(-14.0, -2.0, clampf(throttle * 0.7 + norm * 0.3, 0.0, 1.0))

func update_skid(slip_ratio: float) -> void:
	if _skid_player == null or _skid_player.stream == null:
		return
	if slip_ratio > 0.22:
		if not _skid_player.playing:
			_skid_player.play()
		_skid_player.volume_db = lerpf(-18.0, -4.0, clampf((slip_ratio - 0.22) * 1.4, 0.0, 1.0))
	elif _skid_player.playing:
		_skid_player.stop()

func play_door(open: bool) -> void:
	if _door_player == null or _door_player.stream == null:
		return
	_door_player.pitch_scale = 1.05 if open else 0.88
	_door_player.play()
