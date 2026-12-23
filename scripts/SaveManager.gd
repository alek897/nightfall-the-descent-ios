class_name SaveManager
extends RefCounted

## Сохранение и загрузка мира KINGCRAFT (модифицированные блоки + состояние игрока).
## Хранится в user://kingcraft_world.save (JSON).

const SAVE_PATH: String = "user://kingcraft_world.save"


static func save_world(
	world_seed: int,
	is_night: bool,
	player_pos: Vector3,
	player_yaw: float,
	player_pitch: float,
	player_hp: float,
	modified_blocks: Dictionary,
	extra: Dictionary = {}
) -> bool:
	var f: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return false

	var blocks_arr: Array = []
	for k in modified_blocks.keys():
		var p: Vector3i = k
		blocks_arr.append([p.x, p.y, p.z, int(modified_blocks[k])])

	var payload: Dictionary = {
		"version": 1,
		"seed": world_seed,
		"is_night": is_night,
		"pos": [player_pos.x, player_pos.y, player_pos.z],
		"yaw": player_yaw,
		"pitch": player_pitch,
		"hp": player_hp,
		"blocks": blocks_arr,
	}
	payload.merge(extra)
	f.store_string(JSON.stringify(payload))
	f.close()
	return true


static func load_world() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var f: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return {}
	var txt: String = f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed as Dictionary


static func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)
