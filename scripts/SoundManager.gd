class_name SoundManager
extends Node

## Менеджер звуков Кристалии на базе загруженных WAV-файлов ElevenLabs.
## Использует пул из 6 плееров для стабильных 60 FPS на iPhone 11.

const SFX_POOL_SIZE: int = 6

var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_idx: int = 0

var _ambient_breeze: AudioStreamPlayer
var _ambient_water: AudioStreamPlayer
var _ambient_underwater: AudioStreamPlayer
var _last_dig_hit_time: float = 0.0
var _last_burn_sfx_time: float = 0.0


func _ready() -> void:
	GameSettings.ensure_loaded()
	_load_stream("step_grass", "res://assets/audio/step_grass.wav")
	_load_stream("step_wood", "res://assets/audio/step_wood.wav")
	_load_stream("land", "res://assets/audio/land.wav")
	_load_stream("block_place", "res://assets/audio/block_place.wav")
	_load_stream("dirt_break", "res://assets/audio/dirt_break.wav")
	_load_stream("dig_hit", "res://assets/audio/dig_hit.wav")
	_load_stream("ui_slot", "res://assets/audio/ui_slot.wav")
	_load_stream("ambient_breeze", "res://assets/audio/ambient_breeze.wav", true)
	_load_stream("ambient_water", "res://assets/audio/ambient_water.wav", true)
	_load_stream("underwater_loop", "res://assets/audio/underwater_loop.wav", true)
	_load_stream("break_crystal", "res://assets/audio/break_crystal.wav")
	_load_stream("break_stone", "res://assets/audio/break_stone.wav")
	_load_stream("break_wood", "res://assets/audio/break_wood.wav")
	_load_stream("step_sand", "res://assets/audio/step_sand.wav")
	_load_stream("step_stone", "res://assets/audio/step_stone.wav")
	_load_stream("swim_stroke", "res://assets/audio/swim_stroke.wav")
	_load_stream("water_splash", "res://assets/audio/water_splash.wav")
	_load_stream("player_hurt", "res://assets/audio/player_hurt.wav")
	_load_stream("ui_save", "res://assets/audio/ui_save.wav")
	_load_stream("goremor_idle", "res://assets/audio/goremor_idle.wav")
	_load_stream("goremor_hurt", "res://assets/audio/goremor_hurt.wav")
	_load_stream("goremor_death", "res://assets/audio/goremor_death.wav")
	_load_stream("goremor_burn", "res://assets/audio/goremor_burn.wav")

	for i in range(SFX_POOL_SIZE):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.name = "SFX_%d" % i
		add_child(p)
		_pool.append(p)

	_ambient_breeze = AudioStreamPlayer.new()
	_ambient_breeze.name = "AmbientBreeze"
	_ambient_breeze.volume_db = -6.5
	if _streams.has("ambient_breeze"):
		_ambient_breeze.stream = _streams["ambient_breeze"]
		add_child(_ambient_breeze)
		_ambient_breeze.play()
	else:
		add_child(_ambient_breeze)

	_ambient_water = AudioStreamPlayer.new()
	_ambient_water.name = "AmbientWater"
	_ambient_water.volume_db = -36.0
	if _streams.has("ambient_water"):
		_ambient_water.stream = _streams["ambient_water"]
		add_child(_ambient_water)
		_ambient_water.play()
	else:
		add_child(_ambient_water)

	_ambient_underwater = AudioStreamPlayer.new()
	_ambient_underwater.name = "AmbientUnderwater"
	_ambient_underwater.volume_db = -48.0
	if _streams.has("underwater_loop"):
		_ambient_underwater.stream = _streams["underwater_loop"]
		add_child(_ambient_underwater)
		_ambient_underwater.play()
	else:
		add_child(_ambient_underwater)


func _load_stream(key: String, path: String, make_loop: bool = false) -> void:
	if not ResourceLoader.exists(path):
		return
	var res: Resource = load(path)
	if res is AudioStreamWAV:
		var wav: AudioStreamWAV = (res as AudioStreamWAV).duplicate()
		if make_loop:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			var bytes_per_sample: int = 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
			var ch: int = 2 if wav.stereo else 1
			var total_frames: int = int(wav.data.size() / maxi(1, bytes_per_sample * ch))
			if total_frames > 0:
				wav.loop_end = total_frames
		_streams[key] = wav
	elif res is AudioStream:
		_streams[key] = res


func _play(key: String, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	if not GameSettings.sfx_enabled:
		return
	if not _streams.has(key) or _pool.is_empty():
		return
	var p: AudioStreamPlayer = _pool[_pool_idx]
	_pool_idx = (_pool_idx + 1) % _pool.size()
	p.stream = _streams[key]
	p.volume_db = vol_db
	p.pitch_scale = pitch
	p.play()


func play_step(block_id: int) -> void:
	if block_id == BlockRegistry.WOOD or block_id == BlockRegistry.PLANKS or block_id == BlockRegistry.BUSH:
		_play("step_wood", -2.0, randf_range(0.92, 1.08))
	elif block_id == BlockRegistry.STONE or block_id == BlockRegistry.BRICK or block_id == BlockRegistry.PEBBLES:
		_play("step_stone", -1.5, randf_range(0.92, 1.10))
	elif block_id == BlockRegistry.CRYSTAL or block_id == BlockRegistry.LANTERN:
		_play("step_stone", -1.0, randf_range(1.24, 1.40))
	elif block_id == BlockRegistry.SAND:
		_play("step_sand", -2.0, randf_range(0.92, 1.10))
	else:
		_play("step_grass", -2.5, randf_range(0.90, 1.12))


func play_land() -> void:
	_play("land", 0.0, randf_range(0.92, 1.06))


func play_place(block_id: int) -> void:
	var pitch: float = randf_range(0.92, 1.08)
	if block_id == BlockRegistry.CRYSTAL or block_id == BlockRegistry.LANTERN:
		pitch = randf_range(1.25, 1.42)
	elif block_id == BlockRegistry.STONE or block_id == BlockRegistry.BRICK or block_id == BlockRegistry.PEBBLES:
		pitch = randf_range(0.78, 0.90)
	elif block_id == BlockRegistry.SAND:
		pitch = randf_range(0.86, 0.98)
	_play("block_place", 0.5, pitch)


func play_break(block_id: int) -> void:
	var pitch: float = randf_range(0.92, 1.08)
	match block_id:
		BlockRegistry.GRASS:
			pitch = randf_range(1.02, 1.16)
		BlockRegistry.STONE, BlockRegistry.BRICK, BlockRegistry.PEBBLES:
			_play("break_stone", 1.0, randf_range(0.90, 1.10))
			return
		BlockRegistry.WOOD, BlockRegistry.PLANKS, BlockRegistry.BUSH:
			_play("break_wood", 1.0, randf_range(0.90, 1.10))
			return
		BlockRegistry.SAND:
			pitch = randf_range(1.12, 1.26)
		BlockRegistry.LEAVES:
			pitch = randf_range(1.20, 1.36)
		BlockRegistry.CRYSTAL, BlockRegistry.LANTERN:
			_play("break_crystal", 0.8, randf_range(0.94, 1.08))
			return
	_play("dirt_break", 1.0, pitch)


func play_dig_hit() -> void:
	var now: float = float(Time.get_ticks_msec()) * 0.001
	if now - _last_dig_hit_time < 0.20:
		return
	_last_dig_hit_time = now
	_play("dig_hit", -2.5, randf_range(0.88, 1.14))


func play_mob_hit() -> void:
	_play("dig_hit", 1.5, randf_range(0.65, 0.80))


func play_ui_slot() -> void:
	_play("ui_slot", -1.0, randf_range(0.96, 1.06))


func play_save() -> void:
	if _streams.has("ui_save"):
		_play("ui_save", 0.0, randf_range(0.98, 1.04))
	else:
		_play("ui_slot", -0.5, 1.25)


func play_water_splash() -> void:
	_play("water_splash", 0.5, randf_range(0.90, 1.08))


func play_swim_stroke() -> void:
	_play("swim_stroke", -1.5, randf_range(0.90, 1.12))


func play_player_hurt() -> void:
	_play("player_hurt", 1.5, randf_range(0.92, 1.06))


func play_goremor_idle(dist_ratio: float = 0.5) -> void:
	var vol: float = lerpf(-0.5, -14.0, clampf(dist_ratio, 0.0, 1.0))
	_play("goremor_idle", vol, randf_range(0.88, 1.08))


func play_goremor_hurt() -> void:
	_play("goremor_hurt", 1.5, randf_range(0.88, 1.12))


func play_goremor_death() -> void:
	_play("goremor_death", 2.0, randf_range(0.92, 1.05))


func play_goremor_burn() -> void:
	var now: float = float(Time.get_ticks_msec()) * 0.001
	if now - _last_burn_sfx_time < 0.95:
		return
	_last_burn_sfx_time = now
	_play("goremor_burn", -1.5, randf_range(0.92, 1.08))


func update_ambient(player_y: float, delta: float, head_underwater: bool = false) -> void:
	if not GameSettings.ambient_enabled:
		_ambient_breeze.volume_db = -60.0
		_ambient_water.volume_db = -60.0
		_ambient_underwater.volume_db = -60.0
		return
	var dist_to_water: float = maxf(0.0, player_y - float(Chunk.WATER_LEVEL + 1))
	var water_factor: float = clampf(1.0 - dist_to_water / 8.0, 0.0, 1.0)
	if head_underwater:
		_ambient_underwater.volume_db = lerpf(_ambient_underwater.volume_db, -2.0, clampf(delta * 4.5, 0.0, 1.0))
		_ambient_water.volume_db = lerpf(_ambient_water.volume_db, -36.0, clampf(delta * 4.0, 0.0, 1.0))
		_ambient_breeze.volume_db = lerpf(_ambient_breeze.volume_db, -38.0, clampf(delta * 4.0, 0.0, 1.0))
	else:
		_ambient_underwater.volume_db = lerpf(_ambient_underwater.volume_db, -48.0, clampf(delta * 4.0, 0.0, 1.0))
		var target_water_db: float = lerpf(-32.0, -4.0, water_factor)
		_ambient_water.volume_db = lerpf(_ambient_water.volume_db, target_water_db, clampf(delta * 3.0, 0.0, 1.0))
		var target_breeze_db: float = lerpf(-6.0, -11.5, water_factor * 0.6)
		_ambient_breeze.volume_db = lerpf(_ambient_breeze.volume_db, target_breeze_db, clampf(delta * 2.0, 0.0, 1.0))
