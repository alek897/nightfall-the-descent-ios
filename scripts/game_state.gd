extends Node

var audio_enabled: bool = true
var notifications_enabled: bool = false
var selected_language: String = "Согласно языку"
var selected_mode: String = "Рейтинговый: Классический"
var selected_map: String = "Эрангель"
var perspective: String = "3-е лицо"
var squad_size: int = 4
var player_name: String = "〖 LUCIFER 〗"
var player_level: int = 56
var g_currency: int = 1152
var uc_currency: int = 0
var version_text: String = "4.7.0.21832"
var region_text: String = "Европа"
var graphics_text: String = "HD"

func toggle_audio() -> bool:
	audio_enabled = not audio_enabled
	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, not audio_enabled)
	return audio_enabled

func toggle_notifications() -> bool:
	notifications_enabled = not notifications_enabled
	return notifications_enabled

func get_utc_timestamp() -> String:
	var dt := Time.get_datetime_dict_from_system(true)
	return "%04d/%02d/%02d %02d:%02d (UTC+0)" % [
		dt["year"],
		dt["month"],
		dt["day"],
		dt["hour"],
		dt["minute"]
	]
