extends Node
class_name MapSaveManager

## Persistent JSON map save/load/list/delete + session autosave in user://map_editor_maps/.

const MAPS_DIR := "user://map_editor_maps/"
const AUTOSAVE_PATH := "user://map_editor_autosave.json"

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(MAPS_DIR)

func sanitize_name(raw: String) -> String:
	var s := raw.strip_edges()
	if s == "":
		s = "new_map"
	var out := ""
	for i in range(s.length()):
		var ch := s[i]
		if ch.is_valid_identifier() or ch == "-" or ch == " ":
			out += "_" if ch == " " else ch
	if out == "":
		out = "map_" + str(int(Time.get_unix_time_from_system()))
	return out

func save_map(map_name: String, payload: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(MAPS_DIR)
	var clean := sanitize_name(map_name)
	var data := payload.duplicate(true)
	data["map_name"] = map_name
	data["saved_at"] = Time.get_datetime_string_from_system()
	var path := MAPS_DIR + clean + ".json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	return true

func autosave(payload: Dictionary) -> void:
	var f := FileAccess.open(AUTOSAVE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()

func load_autosave() -> Dictionary:
	return _read_json(AUTOSAVE_PATH)

func load_map(file_name: String) -> Dictionary:
	var p := file_name if file_name.begins_with("user://") else (MAPS_DIR + file_name)
	return _read_json(p)

func delete_map(file_name: String) -> bool:
	var p := MAPS_DIR + file_name
	if FileAccess.file_exists(p):
		return DirAccess.remove_absolute(p) == OK
	return false

func list_maps() -> Array[Dictionary]:
	var res: Array[Dictionary] = []
	var d := DirAccess.open(MAPS_DIR)
	if d == null:
		return res
	d.list_dir_begin()
	var fn := d.get_next()
	while fn != "":
		if not d.current_is_dir() and fn.ends_with(".json"):
			var data := _read_json(MAPS_DIR + fn)
			res.append({
				"file": fn,
				"name": String(data.get("map_name", fn.get_basename())),
				"saved_at": String(data.get("saved_at", "")),
				"objects": (data.get("objects", []) as Array).size(),
			})
		fn = d.get_next()
	d.list_dir_end()
	return res

func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var txt := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}
