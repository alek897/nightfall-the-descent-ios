extends Node

# Все звуки предварительно обработаны для громкого и чистого звучания
# на встроенном динамике iPhone без наушников (48 kHz, 16-bit PCM WAV).

const PATH_UI_BACK: String = "res://assets/audio/ui_back.wav"
const PATH_UI_APPLY: String = "res://assets/audio/ui_apply.wav"
const PATH_NOTIFICATION: String = "res://assets/audio/notification.wav"
const PATH_FIREPLACE: String = "res://assets/audio/fireplace_loop.wav"
const PATH_STEP_WOOD_1: String = "res://assets/audio/step_wood_1.wav"
const PATH_STEP_WOOD_2: String = "res://assets/audio/step_wood_2.wav"
const PATH_STEP_CARPET: String = "res://assets/audio/step_carpet.wav"
const PATH_CROUCH: String = "res://assets/audio/crouch.wav"
const PATH_RIFLE_RELOAD: String = "res://assets/audio/rifle_reload.wav"
const PATH_AK74_SHOT: String = "res://assets/audio/ak74_shot.wav"
const PATH_CAR_DOOR_START: String = "res://assets/audio/car_door_start.wav"

const POOL_SIZE: int = 8

var _stream_ui_back: AudioStreamWAV = null
var _stream_ui_apply: AudioStreamWAV = null
var _stream_notification: AudioStreamWAV = null
var _stream_fireplace: AudioStreamWAV = null
var _stream_step_wood_1: AudioStreamWAV = null
var _stream_step_wood_2: AudioStreamWAV = null
var _stream_step_carpet: AudioStreamWAV = null
var _stream_crouch: AudioStreamWAV = null
var _stream_rifle_reload: AudioStreamWAV = null
var _stream_ak74_shot: AudioStreamWAV = null
var _stream_car_door_start: AudioStreamWAV = null

var _sfx_players: Array[AudioStreamPlayer] = []
var _next_player_idx: int = 0
var _wood_toggle: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	process_mode = Node.PROCESS_MODE_ALWAYS

	_stream_ui_back = load(PATH_UI_BACK) as AudioStreamWAV
	_stream_ui_apply = load(PATH_UI_APPLY) as AudioStreamWAV
	_stream_notification = load(PATH_NOTIFICATION) as AudioStreamWAV
	_stream_fireplace = load(PATH_FIREPLACE) as AudioStreamWAV
	_stream_step_wood_1 = load(PATH_STEP_WOOD_1) as AudioStreamWAV
	_stream_step_wood_2 = load(PATH_STEP_WOOD_2) as AudioStreamWAV
	_stream_step_carpet = load(PATH_STEP_CARPET) as AudioStreamWAV
	_stream_crouch = load(PATH_CROUCH) as AudioStreamWAV
	_stream_rifle_reload = load(PATH_RIFLE_RELOAD) as AudioStreamWAV
	_stream_ak74_shot = load(PATH_AK74_SHOT) as AudioStreamWAV
	_stream_car_door_start = load(PATH_CAR_DOOR_START) as AudioStreamWAV

	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.name = "SFXPlayer_%d" % i
		p.bus = "Master"
		add_child(p)
		_sfx_players.append(p)

func _get_player() -> AudioStreamPlayer:
	for p in _sfx_players:
		if not p.playing:
			return p
	var chosen := _sfx_players[_next_player_idx]
	_next_player_idx = (_next_player_idx + 1) % POOL_SIZE
	return chosen

func _play_2d(stream: AudioStream, volume_db: float = 0.0, pitch_scale: float = 1.0) -> void:
	if stream == null:
		return
	var p := _get_player()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch_scale
	p.play()

func play_ui_back(volume_db: float = -1.0, pitch_scale: float = 1.0) -> void:
	_play_2d(_stream_ui_back, volume_db, pitch_scale)

func play_ui_apply(volume_db: float = -1.0, pitch_scale: float = 1.0) -> void:
	_play_2d(_stream_ui_apply, volume_db, pitch_scale)

func play_notification(volume_db: float = -1.5, pitch_scale: float = 1.0) -> void:
	_play_2d(_stream_notification, volume_db, pitch_scale)

func play_footstep(surface: String, gait_mode: int = 0) -> void:
	var stream: AudioStream
	var base_db: float = -2.5
	if surface == "carpet":
		stream = _stream_step_carpet
		base_db = -3.0
	else:
		_wood_toggle = not _wood_toggle
		stream = _stream_step_wood_1 if _wood_toggle else _stream_step_wood_2
		base_db = -2.0

	if gait_mode == 1:
		base_db += 1.5
	elif gait_mode == 2:
		base_db += 3.0

	var vol := base_db + _rng.randf_range(-1.2, 0.8)
	var pitch := _rng.randf_range(0.94, 1.06)
	if gait_mode == 2:
		pitch += 0.04
	_play_2d(stream, vol, pitch)

func play_crouch() -> void:
	_play_2d(_stream_crouch, 0.0, _rng.randf_range(0.95, 1.06))

func play_rifle_reload() -> void:
	_play_2d(_stream_rifle_reload, 0.5, 1.0)

func play_ak74_shot() -> void:
	_play_2d(_stream_ak74_shot, 1.0, _rng.randf_range(0.95, 1.06))

func play_pm_shot() -> void:
	_play_2d(_stream_ak74_shot, 0.8, _rng.randf_range(1.4, 1.55))

func play_car_door_start() -> void:
	_play_2d(_stream_car_door_start, 0.5, 1.0)

## Создаёт 3D-источник звука камина с зацикливанием и затуханием по дистанции.
func create_fireplace_3d(parent: Node3D, world_pos: Vector3) -> AudioStreamPlayer3D:
	var player_3d := AudioStreamPlayer3D.new()
	player_3d.name = "FireplaceAudio3D"
	player_3d.position = world_pos
	player_3d.bus = "Master"
	player_3d.volume_db = -1.5
	player_3d.unit_size = 3.2
	player_3d.max_distance = 13.0
	player_3d.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	player_3d.autoplay = true
	player_3d.max_db = 2.0

	if _stream_fireplace != null:
		var fire_stream: AudioStreamWAV = _stream_fireplace.duplicate() as AudioStreamWAV
		if fire_stream != null:
			fire_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			fire_stream.loop_begin = 0
			if fire_stream.format == AudioStreamWAV.FORMAT_16_BITS:
				fire_stream.loop_end = int(fire_stream.data.size() / 2)
			elif fire_stream.format == AudioStreamWAV.FORMAT_8_BITS:
				fire_stream.loop_end = fire_stream.data.size()
			player_3d.stream = fire_stream

	parent.add_child(player_3d)
	return player_3d
