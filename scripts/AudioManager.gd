extends Node

# Все звуки предварительно обработаны для громкого и чистого звучания
# на встроенном динамике iPhone без наушников (48 kHz, 16-bit PCM WAV).

const STREAM_UI_BACK: AudioStreamWAV = preload("res://assets/audio/ui_back.wav")
const STREAM_UI_APPLY: AudioStreamWAV = preload("res://assets/audio/ui_apply.wav")
const STREAM_NOTIFICATION: AudioStreamWAV = preload("res://assets/audio/notification.wav")
const STREAM_FIREPLACE: AudioStreamWAV = preload("res://assets/audio/fireplace_loop.wav")
const STREAM_STEP_WOOD_1: AudioStreamWAV = preload("res://assets/audio/step_wood_1.wav")
const STREAM_STEP_WOOD_2: AudioStreamWAV = preload("res://assets/audio/step_wood_2.wav")
const STREAM_STEP_CARPET: AudioStreamWAV = preload("res://assets/audio/step_carpet.wav")
const STREAM_CROUCH: AudioStreamWAV = preload("res://assets/audio/crouch.wav")
const STREAM_RIFLE_RELOAD: AudioStreamWAV = preload("res://assets/audio/rifle_reload.wav")
const STREAM_CAR_DOOR_START: AudioStreamWAV = preload("res://assets/audio/car_door_start.wav")

const POOL_SIZE: int = 8

var _sfx_players: Array[AudioStreamPlayer] = []
var _next_player_idx: int = 0
var _wood_toggle: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	process_mode = Node.PROCESS_MODE_ALWAYS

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
	_play_2d(STREAM_UI_BACK, volume_db, pitch_scale)

func play_ui_apply(volume_db: float = -1.0, pitch_scale: float = 1.0) -> void:
	_play_2d(STREAM_UI_APPLY, volume_db, pitch_scale)

func play_notification(volume_db: float = -1.5, pitch_scale: float = 1.0) -> void:
	_play_2d(STREAM_NOTIFICATION, volume_db, pitch_scale)

func play_footstep(surface: String, gait_mode: int = 0) -> void:
	var stream: AudioStream
	var base_db: float = -2.5
	if surface == "carpet":
		stream = STREAM_STEP_CARPET
		base_db = -3.0
	else:
		_wood_toggle = not _wood_toggle
		stream = STREAM_STEP_WOOD_1 if _wood_toggle else STREAM_STEP_WOOD_2
		base_db = -2.0

	# Чуть громче и выше на беге/спринте для реалистичной динамики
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
	_play_2d(STREAM_CROUCH, 0.0, _rng.randf_range(0.95, 1.06))

func play_rifle_reload() -> void:
	_play_2d(STREAM_RIFLE_RELOAD, 0.5, 1.0)

func play_car_door_start() -> void:
	_play_2d(STREAM_CAR_DOOR_START, 0.5, 1.0)

## Создаёт 3D-источник звука камина с зацикливанием и затуханием по дистанции.
func create_fireplace_3d(parent: Node3D, world_pos: Vector3) -> AudioStreamPlayer3D:
	var fire_stream: AudioStreamWAV = STREAM_FIREPLACE.duplicate() as AudioStreamWAV
	if fire_stream != null:
		fire_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		fire_stream.loop_begin = 0
		# 48 kHz mono 16-bit PCM = 2 байта на сэмпл
		if fire_stream.format == AudioStreamWAV.FORMAT_16_BITS:
			fire_stream.loop_end = int(fire_stream.data.size() / 2)
		elif fire_stream.format == AudioStreamWAV.FORMAT_8_BITS:
			fire_stream.loop_end = fire_stream.data.size()

	var player_3d := AudioStreamPlayer3D.new()
	player_3d.name = "FireplaceAudio3D"
	player_3d.stream = fire_stream
	player_3d.position = world_pos
	player_3d.bus = "Master"
	# Хорошо слышно по всей комнате на динамике iPhone, громче у самого камина
	player_3d.volume_db = -1.5
	player_3d.unit_size = 3.2
	player_3d.max_distance = 13.0
	player_3d.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	player_3d.autoplay = true
	player_3d.max_db = 2.0
	parent.add_child(player_3d)
	return player_3d
