extends Node

## Autoload singleton VoiceManager (Godot 4.3, Stage 7).
## Handles police & dispatch voice lines (27 Russian lines) with:
## - Single-speaker priority queue (no overlapping voices)
## - Per-phrase (15s) and per-cop (4s) cooldowns via PoliceConfig
## - Radio audio bus (band-pass + distortion) for dispatch/radio lines
## - Fallback chain: res://voice/<id>.mp3 -> DisplayServer.tts_speak (ru) -> subtitles

signal subtitle_requested(speaker: String, text: String, duration_s: float)
signal subtitle_cleared()

enum Priority {
	LOW = 1,
	NORMAL = 2,
	HIGH = 3,
	CRITICAL = 4
}

const RADIO_BUS_NAME := "Radio"

# 27 Russian police & dispatch voice lines: id -> {speaker, text, radio, priority}
const LINES := {
	# --- Patrol & Warning (1-6) ---
	"patrol_calm": {"speaker": "Офицер", "text": "На районе пока спокойно, продолжаю патруль.", "radio": false, "priority": Priority.LOW},
	"spot_suspect": {"speaker": "Офицер", "text": "Эй! Стоять на месте! Полиция Нью-Йорка!", "radio": false, "priority": Priority.NORMAL},
	"warn_weapon": {"speaker": "Офицер", "text": "Брось оружие! Сейчас же на землю!", "radio": false, "priority": Priority.HIGH},
	"warn_hands_up": {"speaker": "Офицер", "text": "Руки за голову, чтобы я их видел!", "radio": false, "priority": Priority.HIGH},
	"warn_last": {"speaker": "Офицер", "text": "Последнее предупреждение! Не двигаться!", "radio": false, "priority": Priority.HIGH},
	"witness_call": {"speaker": "Диспетчер", "text": "Внимание всем экипажам, вызов от очевидца.", "radio": true, "priority": Priority.NORMAL},

	# --- Arrest & Surrender (7-10) ---
	"surrender_ok": {"speaker": "Офицер", "text": "Умное решение. Не дёргайся, наручники.", "radio": false, "priority": Priority.HIGH},
	"arrest_done": {"speaker": "Офицер", "text": "Подозреваемый задержан. Везу в участок.", "radio": true, "priority": Priority.CRITICAL},
	"arrest_resist": {"speaker": "Офицер", "text": "Он сопротивляется! Беру силой!", "radio": false, "priority": Priority.HIGH},
	"player_wasted": {"speaker": "Диспетчер", "text": "Подозреваемый нейтрализован, вызывайте скорую.", "radio": true, "priority": Priority.CRITICAL},

	# --- Chase & Combat (11-18) ---
	"chase_start": {"speaker": "Офицер", "text": "Он бежит! Начинаю преследование!", "radio": false, "priority": Priority.NORMAL},
	"open_fire": {"speaker": "Офицер", "text": "Огонь на поражение!", "radio": false, "priority": Priority.HIGH},
	"shots_fired": {"speaker": "Офицер", "text": "По нам стреляют! Нужна поддержка!", "radio": true, "priority": Priority.HIGH},
	"reloading": {"speaker": "Офицер", "text": "Перезаряжаюсь! Прикройте!", "radio": false, "priority": Priority.NORMAL},
	"cop_hit": {"speaker": "Офицер", "text": "Аргх! Я ранен!", "radio": false, "priority": Priority.HIGH},
	"cop_down": {"speaker": "Диспетчер", "text": "Офицер ранен! Всем свободным — код три!", "radio": true, "priority": Priority.CRITICAL},
	"flanking": {"speaker": "Офицер", "text": "Обхожу с фланга, держи его!", "radio": false, "priority": Priority.NORMAL},
	"melee_strike": {"speaker": "Офицер", "text": "А ну лежать, урод!", "radio": false, "priority": Priority.NORMAL},

	# --- Escalation: Vehicles, SWAT, Helicopter, Roadblock (19-24) ---
	"backup_unit": {"speaker": "Диспетчер", "text": "Отправляю ближайший патрульный экипаж.", "radio": true, "priority": Priority.NORMAL},
	"car_pursuit": {"speaker": "Офицер", "text": "Веду погоню на машине, перекрывайте квартал!", "radio": true, "priority": Priority.HIGH},
	"car_ram": {"speaker": "Диспетчер", "text": "Разрешён силовой таран. Остановите его!", "radio": true, "priority": Priority.HIGH},
	"swat_deploy": {"speaker": "Диспетчер", "text": "Высылаем спецназ SWAT к вашему квадрату.", "radio": true, "priority": Priority.CRITICAL},
	"heli_active": {"speaker": "Вертолёт", "text": "Борт один в воздухе, держу цель в прожекторе.", "radio": true, "priority": Priority.HIGH},
	"roadblock_up": {"speaker": "Диспетчер", "text": "Блокпосты выставлены, пути отхода перекрыты.", "radio": true, "priority": Priority.HIGH},

	# --- Search & Escape (25-27) ---
	"lost_visual": {"speaker": "Офицер", "text": "Потерял визуальный контакт. Проверяю переулки.", "radio": true, "priority": Priority.NORMAL},
	"search_area": {"speaker": "Диспетчер", "text": "Всем постам: прочёсывайте сектор поиска.", "radio": true, "priority": Priority.NORMAL},
	"escaped": {"speaker": "Диспетчер", "text": "Подозреваемый скрылся. Отбой тревоги.", "radio": true, "priority": Priority.NORMAL}
}

var config: PoliceConfig = null
var _player: AudioStreamPlayer = null
var _ru_voice_id: String = ""
var _phrase_last_time: Dictionary = {}
var _cop_last_time: Dictionary = {}
var _active_priority: int = 0
var _active_until: float = 0.0
var _subtitle_timer: float = 0.0

func _ready() -> void:
	if config == null:
		config = PoliceConfig.new()
	_ensure_radio_bus()
	_player = AudioStreamPlayer.new()
	_player.name = "VoicePlayer"
	add_child(_player)
	_player.finished.connect(_on_audio_finished)
	_detect_russian_tts_voice()

func _process(delta: float) -> void:
	if _subtitle_timer > 0.0:
		_subtitle_timer -= delta
		if _subtitle_timer <= 0.0:
			subtitle_cleared.emit()
	if _active_priority > 0 and _now() >= _active_until:
		if not _player.playing:
			_active_priority = 0

func play_line(line_id: String, speaker_id: String = "global", force: bool = false) -> bool:
	if not LINES.has(line_id):
		return false
	var entry: Dictionary = LINES[line_id]
	var prio: int = int(entry["priority"])
	var now := _now()

	if not force:
		# Single speaker / priority gate
		if now < _active_until and prio <= _active_priority:
			return false
		# Per-phrase cooldown
		var p_last: float = float(_phrase_last_time.get(line_id, -999.0))
		if (now - p_last) < config.voice_phrase_cooldown_s:
			return false
		# Per-cop cooldown (skip for global dispatcher calls)
		if speaker_id != "global":
			var c_last: float = float(_cop_last_time.get(speaker_id, -999.0))
			if (now - c_last) < config.voice_cop_cooldown_s:
				return false

	_phrase_last_time[line_id] = now
	if speaker_id != "global":
		_cop_last_time[speaker_id] = now

	var text: String = String(entry["text"])
	var speaker_label: String = String(entry["speaker"])
	var use_radio: bool = bool(entry["radio"])
	var est_dur: float = clampf(float(text.length()) * 0.068 + 0.9, 1.8, 5.5)

	_stop_current()
	_active_priority = prio
	_active_until = now + est_dur

	# 1) Try pre-recorded MP3/WAV asset
	var path_mp3 := "res://voice/%s.mp3" % line_id
	if ResourceLoader.exists(path_mp3):
		var stream := load(path_mp3) as AudioStream
		if stream != null:
			_player.bus = RADIO_BUS_NAME if use_radio else "Master"
			_player.stream = stream
			_player.play()
			var s_len := stream.get_length()
			if s_len > 0.2:
				est_dur = s_len
				_active_until = now + s_len
			_emit_subtitle(speaker_label, text, est_dur)
			return true

	# 2) Fallback: native iOS/OS Russian TTS if available
	if _ru_voice_id != "" and DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		DisplayServer.tts_stop()
		DisplayServer.tts_speak(text, _ru_voice_id, 65 if use_radio else 80, 1.0, 1.0, 0, true)

	# 3) Always emit subtitles cleanly (no errors when MP3/TTS absent)
	_emit_subtitle(speaker_label, text, est_dur)
	return true

func stop_all() -> void:
	_stop_current()
	_active_priority = 0
	_active_until = 0.0
	_subtitle_timer = 0.0
	subtitle_cleared.emit()

func _stop_current() -> void:
	if _player != null and _player.playing:
		_player.stop()
	if DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		DisplayServer.tts_stop()

func _emit_subtitle(speaker: String, text: String, duration_s: float) -> void:
	_subtitle_timer = duration_s
	subtitle_requested.emit(speaker, text, duration_s)

func _on_audio_finished() -> void:
	_active_priority = 0
	_active_until = 0.0

func _ensure_radio_bus() -> void:
	if AudioServer.get_bus_index(RADIO_BUS_NAME) != -1:
		return
	var idx := AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, RADIO_BUS_NAME)
	AudioServer.set_bus_send(idx, "Master")
	AudioServer.set_bus_volume_db(idx, -1.5)

	var bp := AudioEffectBandPassFilter.new()
	bp.cutoff_hz = 1450.0
	bp.resonance = 1.6
	AudioServer.add_bus_effect(idx, bp)

	var dist := AudioEffectDistortion.new()
	dist.mode = AudioEffectDistortion.MODE_CLIP
	dist.drive = 0.22
	dist.post_gain = 0.0
	AudioServer.add_bus_effect(idx, dist)

func _detect_russian_tts_voice() -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		return
	var voices := DisplayServer.tts_get_voices_for_language("ru")
	if not voices.is_empty():
		_ru_voice_id = String(voices[0])

func _now() -> float:
	return float(Time.get_ticks_msec()) * 0.001
