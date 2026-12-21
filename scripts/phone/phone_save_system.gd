extends Node
class_name PhoneSaveSystem

## Persistent JSON storage for all iPhone OS apps, reminders, notes, alarms,
## installed optional apps, wallet log, voice memos, and player activity stats.

const SAVE_PATH := "user://nyc_phone_state.json"

var data: Dictionary = {}

func _init() -> void:
	load_state()

func get_default_state() -> Dictionary:
	return {
		"wallpaper_idx": 0,
		"dnd": false,
		"low_power": false,
		"orientation_lock": true,
		"notes": [
			{"title": "План на день", "text": "Проверить Ford F-150 Raptor на полигоне и заглянуть в магазин 24/7."},
			{"title": "Код квартиры", "text": "Доступ: 1234"},
		],
		"reminders": [
			{"text": "Протестировать Raptor в дождь", "done": false},
			{"text": "Ответить Ширли в Telegram", "done": false},
			{"text": "Заглянуть в деревню RE4", "done": false},
		],
		"calendar_events": [
			{"day": 21, "title": "Тест-драйв Raptor на полигоне"},
			{"day": 22, "title": "Встреча с Дэвидом (20:00)"},
			{"day": 25, "title": "Гонка в центре NYC"},
		],
		"alarms": [
			{"time": "08:00", "label": "Подъём", "enabled": true},
			{"time": "22:30", "label": "Ночной заезд", "enabled": false},
		],
		"voice_memos": [
			{"title": "Заметка #1", "dur": "00:08", "time": "19:45"},
		],
		"installed_apps": [
			"wallet", "health", "compass", "voicememos", "files",
		],
		"wallet_history": [
			{"label": "Стартовый баланс", "amount": 3500, "time": "19:50"},
		],
		"stats": {
			"steps": 420,
			"distance_m": 312.5,
		},
	}

func load_state() -> void:
	data = get_default_state()
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var txt: String = f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if parsed is Dictionary:
		for k in (parsed as Dictionary).keys():
			data[k] = parsed[k]

func save_state() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
