class_name GameSettings
extends RefCounted

## Постоянные настройки KINGCRAFT (user://settings.cfg)
## + оптимизация громкости Master-шины для динамиков телефона без наушников.

const CFG_PATH: String = "user://settings.cfg"

const DEFAULT_RENDER_DIST: int = 2
const DEFAULT_SENSITIVITY: float = 1.0
const DEFAULT_IS_NIGHT: bool = false
const DEFAULT_VOLUME_PCT: int = 125 # Повышенная громкость для динамиков телефона
const DEFAULT_AMBIENT_ON: bool = true
const DEFAULT_SFX_ON: bool = true

static var render_distance: int = DEFAULT_RENDER_DIST
static var sensitivity: float = DEFAULT_SENSITIVITY
static var is_night: bool = DEFAULT_IS_NIGHT
static var volume_pct: int = DEFAULT_VOLUME_PCT
static var ambient_enabled: bool = DEFAULT_AMBIENT_ON
static var sfx_enabled: bool = DEFAULT_SFX_ON

static var _loaded: bool = false
static var _fx_ready: bool = false


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(CFG_PATH) == OK:
		render_distance = clampi(int(cfg.get_value("graphics", "render_distance", DEFAULT_RENDER_DIST)), 2, 4)
		is_night = bool(cfg.get_value("graphics", "is_night", DEFAULT_IS_NIGHT))
		sensitivity = clampf(float(cfg.get_value("controls", "sensitivity", DEFAULT_SENSITIVITY)), 0.7, 1.9)
		volume_pct = clampi(int(cfg.get_value("audio", "volume_pct", DEFAULT_VOLUME_PCT)), 0, 150)
		ambient_enabled = bool(cfg.get_value("audio", "ambient_enabled", DEFAULT_AMBIENT_ON))
		sfx_enabled = bool(cfg.get_value("audio", "sfx_enabled", DEFAULT_SFX_ON))
	apply_audio_bus()


static func save() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("graphics", "render_distance", render_distance)
	cfg.set_value("graphics", "is_night", is_night)
	cfg.set_value("controls", "sensitivity", sensitivity)
	cfg.set_value("audio", "volume_pct", volume_pct)
	cfg.set_value("audio", "ambient_enabled", ambient_enabled)
	cfg.set_value("audio", "sfx_enabled", sfx_enabled)
	cfg.save(CFG_PATH)


static func reset_defaults() -> void:
	render_distance = DEFAULT_RENDER_DIST
	sensitivity = DEFAULT_SENSITIVITY
	is_night = DEFAULT_IS_NIGHT
	volume_pct = DEFAULT_VOLUME_PCT
	ambient_enabled = DEFAULT_AMBIENT_ON
	sfx_enabled = DEFAULT_SFX_ON
	apply_audio_bus()
	save()


static func apply_audio_bus() -> void:
	var master_idx: int = AudioServer.get_bus_index("Master")
	if master_idx < 0:
		return

	# Добавляем EQ для разборчивости на маленьких динамиках телефона + Limiter против хрипа
	if not _fx_ready:
		_fx_ready = true
		var eq: AudioEffectEQ6 = AudioEffectEQ6.new()
		# Лёгкий подъём середины и верхней середины (1 kHz – 3.2 kHz), чтобы звуки были хорошо слышны без наушников
		eq.set_band_gain_db(0, -1.5) # 32 Hz (убираем лишний саб-бас)
		eq.set_band_gain_db(1, 0.5)  # 100 Hz
		eq.set_band_gain_db(2, 2.5)  # 320 Hz
		eq.set_band_gain_db(3, 4.0)  # 1 kHz (основа разборчивости)
		eq.set_band_gain_db(4, 3.8)  # 3.2 kHz (шаги, удары, UI-клики)
		eq.set_band_gain_db(5, 1.5)  # 10 kHz
		AudioServer.add_bus_effect(master_idx, eq)

		var lim: AudioEffectLimiter = AudioEffectLimiter.new()
		lim.ceiling_db = -0.6
		lim.threshold_db = -2.0
		AudioServer.add_bus_effect(master_idx, lim)

	if volume_pct <= 0:
		AudioServer.set_bus_mute(master_idx, true)
		AudioServer.set_bus_volume_db(master_idx, -60.0)
	else:
		AudioServer.set_bus_mute(master_idx, false)
		# 100% -> +2.5 dB, 125% -> +4.4 dB, 150% -> +6.0 dB (чисто за счёт limiter)
		var db: float = linear_to_db(float(volume_pct) / 100.0) + 2.5
		AudioServer.set_bus_volume_db(master_idx, clampf(db, -36.0, 6.5))
