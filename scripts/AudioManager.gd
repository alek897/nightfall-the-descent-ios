extends Node

# Все звуки предварительно обработаны для громкого и чистого звучания
# на встроенном динамике iPhone без наушников (Ogg Vorbis).

const PATH_UI_BACK: String = "res://assets/audio/ui_back.ogg"
const PATH_UI_APPLY: String = "res://assets/audio/ui_apply.ogg"
const PATH_NOTIFICATION: String = "res://assets/audio/notification.ogg"
const PATH_FIREPLACE: String = "res://assets/audio/fireplace_loop.ogg"
const PATH_STEP_WOOD_1: String = "res://assets/audio/step_wood_1.ogg"
const PATH_STEP_WOOD_2: String = "res://assets/audio/step_wood_2.ogg"
const PATH_STEP_CARPET: String = "res://assets/audio/step_carpet.ogg"
const PATH_CROUCH: String = "res://assets/audio/crouch.ogg"
const PATH_RIFLE_RELOAD: String = "res://assets/audio/rifle_reload.ogg"
const PATH_AK74_SHOT: String = "res://assets/audio/ak74_shot.ogg"
const PATH_CAR_DOOR_START: String = "res://assets/audio/car_door_start.ogg"

const POOL_SIZE: int = 14
const POOL_3D_SIZE: int = 18
const COMBAT_DIR: String = "res://assets/audio/combat/"
# свои записи (крики "Стоять! Полиция!" и т.п.) кладите сюда: call0_1.ogg, cop_pain_1.mp3 ...
const VOICE_DIR: String = "res://assets/audio/voice/"

var _stream_ui_back: AudioStreamOggVorbis = null
var _stream_ui_apply: AudioStreamOggVorbis = null
var _stream_notification: AudioStreamOggVorbis = null
var _stream_fireplace: AudioStreamOggVorbis = null
var _stream_step_wood_1: AudioStreamOggVorbis = null
var _stream_step_wood_2: AudioStreamOggVorbis = null
var _stream_step_carpet: AudioStreamOggVorbis = null
var _stream_crouch: AudioStreamOggVorbis = null
var _stream_rifle_reload: AudioStreamOggVorbis = null
var _stream_ak74_shot: AudioStreamOggVorbis = null
var _stream_car_door_start: AudioStreamOggVorbis = null

var _sfx_players: Array[AudioStreamPlayer] = []
var _next_player_idx: int = 0
var _pool_3d: Array[AudioStreamPlayer3D] = []
var _next_3d: int = 0
var _bank: Dictionary = {}
var _wood_toggle: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

# громкость (дБ), дальность полной громкости и предел слышимости по видам звука
const MIX := {"call": [-3.0, 7.0, 49.0], "longgun": [0.0, 16.0, 160.0], "sidearm": [-1.0, 13.0, 140.0], "cop_shout": [-9.0, 2.5, 45.0], "cop_pain": [-9.0, 2.0, 30.0], "cop_death": [-8.0, 2.5, 40.0],
	"player_pain": [-10.0, 2.0, 20.0], "punch": [-6.0, 2.5, 30.0], "whoosh": [-8.0, 1.5, 12.0],
	"shell": [-6.0, 1.5, 12.0], "bodyfall": [-3.0, 3.0, 35.0], "pistol": [0.0, 14.0, 160.0]}

# все боевые звуки грузятся при старте, а не в момент первого выстрела
const PRELOAD_BANKS := ["draw_ak","draw_sg","draw_pm","strap","land","call0","call1","call2","call3","longgun","sidearm","detach","insert","snap","bodyfall", "cap_land", "cap_off", "car_crash", "cop_death", "cop_pain", "door_close", "door_open", "engine_loop", "engine_start", "glass_shatter", "glasses_land", "glasses_off", "heli_alarm", "heli_explosion", "heli_fire", "heli_gun", "heli_horn", "heli_metal", "heli_radio", "heli_rotor", "heli_turbine", "impact_concrete", "impact_flesh", "impact_glass", "impact_metal", "impact_wood", "pistol", "player_pain", "punch", "punch_heavy", "ricochet", "shell", "siren_wail", "siren_yelp", "skid_loop", "tyre_burst", "weapon_drop", "weapon_knock", "whizz", "whoosh"]

func _make_bus(bus: String, wet: float, room: float) -> void:
	if AudioServer.get_bus_index(bus) >= 0:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, bus)
	AudioServer.set_bus_send(i, "Master")
	var r := AudioEffectReverb.new()
	r.room_size = room
	r.wet = wet
	r.dry = 1.0
	r.damping = 0.7
	AudioServer.add_bus_effect(i, r)

func _ready() -> void:
	AudioServer.set_bus_mute(0, false)
	_make_bus("World", 0.1, 0.55)
	_rng.randomize()
	process_mode = Node.PROCESS_MODE_ALWAYS

	for i in range(4,14):
		_bank_get("call%d"%i)
	for bank in PRELOAD_BANKS:
		_bank_get(bank)

	_stream_ui_back = load(PATH_UI_BACK) as AudioStreamOggVorbis
	_stream_ui_apply = load(PATH_UI_APPLY) as AudioStreamOggVorbis
	_stream_notification = load(PATH_NOTIFICATION) as AudioStreamOggVorbis
	_stream_fireplace = load(PATH_FIREPLACE) as AudioStreamOggVorbis
	_stream_step_wood_1 = load(PATH_STEP_WOOD_1) as AudioStreamOggVorbis
	_stream_step_wood_2 = load(PATH_STEP_WOOD_2) as AudioStreamOggVorbis
	_stream_step_carpet = load(PATH_STEP_CARPET) as AudioStreamOggVorbis
	_stream_crouch = load(PATH_CROUCH) as AudioStreamOggVorbis
	_stream_rifle_reload = load(PATH_RIFLE_RELOAD) as AudioStreamOggVorbis
	_stream_ak74_shot = load(PATH_AK74_SHOT) as AudioStreamOggVorbis
	_stream_car_door_start = load(PATH_CAR_DOOR_START) as AudioStreamOggVorbis

	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.name = "SFXPlayer_%d" % i
		p.bus = "Master"
		add_child(p)
		_sfx_players.append(p)

	for i in POOL_3D_SIZE:
		var p3 := AudioStreamPlayer3D.new()
		p3.name = "SFX3D_%d" % i
		p3.bus = "World"
		p3.unit_size = 7.0
		p3.max_distance = 90.0
		p3.max_db = 4.0
		p3.attenuation_filter_cutoff_hz = 9000.0
		add_child(p3)
		_pool_3d.append(p3)

# банк вариантов звука: name_1, name_2 ... Свои записи из voice/ имеют приоритет
func _bank_get(sound: String) -> Array:
	if _bank.has(sound):
		return _bank[sound]
	var list: Array = []
	for dir in [VOICE_DIR, COMBAT_DIR]:
		for i in range(1, 9):
			for ext in [".ogg", ".wav", ".mp3"]:
				var path: String = "%s%s_%d%s" % [dir, sound, i, ext]
				if ResourceLoader.exists(path):
					list.append(load(path))
					break
		if not list.is_empty():
			break
	_bank[sound] = list
	return list

## звук в точке мира со случайным вариантом и лёгким разбросом тона
func play_at(sound: String, at: Vector3, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if not at.is_finite():
		return  # битая позиция может навсегда заглушить весь звук
	var list: Array = _bank_get(sound)
	if list.is_empty() or _pool_3d.is_empty():
		return
	var chosen: AudioStreamPlayer3D = null
	for p3 in _pool_3d:
		if not p3.playing:
			chosen = p3
			break
	if chosen == null:
		chosen = _pool_3d[_next_3d]
		_next_3d = (_next_3d + 1) % POOL_3D_SIZE
	chosen.stream = list[_rng.randi() % list.size()]
	chosen.global_position = at
	var mix: Array = [volume_db - 4.0, 4.0, 70.0]
	for key in MIX:
		if sound.begins_with(key):
			mix = [MIX[key][0] + clampf(volume_db, -3.0, 3.0), MIX[key][1], MIX[key][2]]
			break
	var vol: float = mix[0]
	chosen.unit_size = mix[1]
	chosen.max_distance = mix[2]
	chosen.attenuation_filter_cutoff_hz = 5000.0
	# за стеной звук глуше и тише
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, at, 1)
		var hit := cam.get_world_3d().direct_space_state.intersect_ray(q)
		if hit and hit.position.distance_to(at) > 1.0:
			vol -= 7.0
			chosen.attenuation_filter_cutoff_hz = 1200.0
	chosen.volume_db = vol
	chosen.pitch_scale = pitch if sound.begins_with("call") else pitch * _rng.randf_range(0.93, 1.07)
	chosen.play()

## звук "у уха" игрока (свои удары, боль)
func play_sfx(sound: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var list: Array = _bank_get(sound)
	if list.is_empty():
		return
	# голос игрока идёт изо рта, а не "в уши"
	var scene := get_tree().current_scene
	var who: Node3D = scene.get_node_or_null("Player") if scene != null else null
	if who != null and sound.begins_with("player_"):
		play_at(sound, who.global_position + Vector3.UP * 1.62, volume_db, pitch)
		return
	if sound.begins_with("whoosh"):
		volume_db -= 7.0
	_play_2d(list[_rng.randi() % list.size()], volume_db, pitch * _rng.randf_range(0.95, 1.05))

## бесшовная петля (сирены)
func make_loop(sound: String) -> AudioStreamOggVorbis:
	var list: Array = _bank_get(sound)
	if list.is_empty() or not (list[0] is AudioStreamOggVorbis):
		return null
	var w: AudioStreamOggVorbis = (list[0] as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
	w.loop = true
	return w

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
	var base_db: float = -15.0
	if surface in ["grit","paving","tile","asphalt"]:
		play_sfx(surface,-19.0+2.6*gait_mode,randf_range(.92,1.08))
		return
	if surface == "carpet":
		stream = _stream_step_carpet
		base_db = -19.0
	else:
		_wood_toggle = not _wood_toggle
		stream = _stream_step_wood_1 if _wood_toggle else _stream_step_wood_2
		base_db = -14.0

	if gait_mode == 1:
		base_db += 2.0
	elif gait_mode == 2:
		base_db += 5.0

	var vol := base_db + _rng.randf_range(-1.2, 0.8)
	var pitch := _rng.randf_range(0.94, 1.06)
	if gait_mode == 2:
		pitch += 0.04
	_play_2d(stream, vol, pitch)

func play_crouch() -> void:
	_play_2d(_stream_crouch, -12.0, _rng.randf_range(0.95, 1.06))

func play_rifle_reload() -> void:
	_play_2d(_stream_rifle_reload, -6.0, 1.0)

func play_ak74_shot() -> void:
	play_sfx("longgun", -1.0)
	_play_2d(_stream_ak74_shot, -7.0, _rng.randf_range(0.95, 1.06))

func play_pm_shot() -> void:
	play_sfx("sidearm", -1.0)
	play_sfx("pistol", -8.0)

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
		var fire_stream: AudioStreamOggVorbis = _stream_fireplace.duplicate() as AudioStreamOggVorbis
		if fire_stream != null:
			fire_stream.loop = true
			player_3d.stream = fire_stream

	parent.add_child(player_3d)
	return player_3d

var _serial := [0,0]
const CAST := [[0,1,4,5,6,7,8,9,10,11],[2,3,12,13]]
var _radio_free := 0

func assign_voice(unit: Node, group: int) -> void:
	var serial: int = _serial[group]
	_serial[group] += 1
	var cast: Array = CAST[group]
	var used := {}
	for actor in get_tree().get_nodes_in_group("police"):
		if actor.has_meta("speaker") and actor.get("hp") > 0:
			used[actor.get_meta("speaker")] = true
	var id: int = cast[serial%cast.size()]
	for candidate in cast:
		if not used.has(candidate):
			id = candidate
			break
	unit.set_meta("speaker",id)
	unit.set_meta("timbre",1.0 + [0.0,-0.055,0.05,-0.09,0.085][int(serial/cast.size())%5])

func callout(unit: Node, point: Vector3) -> void:
	var now := Time.get_ticks_msec()
	var cam := get_viewport().get_camera_3d()
	if cam == null or point.distance_to(cam.global_position)>46.0 or now < _radio_free:
		return
	var bank := "call%d" % int(unit.get_meta("speaker",0))
	var sounds := _bank_get(bank)
	if sounds.is_empty():
		return
	var n := (int(unit.get_meta("line",-1))+1)%sounds.size()
	unit.set_meta("line",n)
	var key := bank+"_"+str(n)
	_bank[key] = [sounds[n]]
	var pitch := float(unit.get_meta("timbre",1.0))
	_radio_free = now + int(1000.0*sounds[n].get_length()/pitch)+430
	play_at(key,point,0.0,pitch)
