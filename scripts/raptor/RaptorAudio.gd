class_name RaptorAudio
extends Node

## Звуки машины: двигатель по оборотам, визг шин, двери, стартер, удары.

const DIR := "res://assets/audio/combat/"

var _engine: AudioStreamPlayer3D
var _skid: AudioStreamPlayer3D
var _door: AudioStreamPlayer3D
var _running := false

func _ready() -> void:
	_engine = _player(_loop("engine_loop_1"), 75.0)
	_skid = _player(_loop("skid_loop_1"), 45.0)
	_door = _player(null, 30.0)

func _loop(n: String) -> AudioStreamWAV:
	var src := load(DIR + n + ".wav") as AudioStreamWAV
	if src == null:
		return null
	var w: AudioStreamWAV = src.duplicate()
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = int(w.get_length() * w.mix_rate) - 1
	return w

func _player(stream: AudioStream, dist: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.max_distance = dist
	p.unit_size = 8.0
	p.stream = stream
	add_child(p)
	return p

# узел без позиции — держим источники на машине
func _process(_delta: float) -> void:
	var car := get_parent() as Node3D
	if car != null and car.global_position.is_finite():
		for p in [_engine, _skid, _door]:
			p.global_position = car.global_position + Vector3.UP

func set_running(on: bool) -> void:
	if on == _running:
		return
	_running = on
	if on:
		AudioManager.play_at("engine_start", (get_parent() as Node3D).global_position, 2.0)
		if _engine.stream != null:
			_engine.play()
	else:
		_engine.stop()
		_skid.stop()

func update_engine(rpm: float, max_rpm: float, throttle: float) -> void:
	var norm: float = clampf(rpm / maxf(max_rpm, 1.0), 0.1, 1.0)
	_engine.pitch_scale = lerpf(0.65, 2.3, norm)
	_engine.volume_db = lerpf(-13.0, -3.0, clampf(throttle * 0.7 + norm * 0.3, 0.0, 1.0))

func update_skid(slip: float) -> void:
	if _skid.stream == null:
		return
	if slip > 0.2:
		if not _skid.playing:
			_skid.play()
		_skid.volume_db = lerpf(-18.0, -5.0, slip)
		_skid.pitch_scale = lerpf(0.9, 1.1, slip)
	elif _skid.playing:
		_skid.stop()

func play_door(open: bool) -> void:
	_door.stream = load(DIR + ("door_open_1.wav" if open else "door_close_1.wav"))
	_door.pitch_scale = randf_range(0.95, 1.05)
	_door.play()

func play_crash(hard: float) -> void:
	var at: Vector3 = (get_parent() as Node3D).global_position + Vector3.UP
	AudioManager.play_at("car_crash", at, lerpf(-4.0, 6.0, hard), lerpf(1.2, 0.85, hard))
